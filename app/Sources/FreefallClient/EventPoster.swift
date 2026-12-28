import ApplicationServices
import CoreGraphics
import Foundation
import FreefallCore

/// Where OS events go.
public enum PostTarget: Hashable, Sendable {
    /// The HID event stream (drive mode): moves the real pointer.
    case system
    /// One process (background mode): the real pointer does not move.
    case process(pid_t)
}

public protocol EventPoster: AnyObject {
    func post(_ e: OSEvent, to target: PostTarget) throws
}

public enum PostError: Error, CustomStringConvertible, Equatable {
    case createFailed(String)
    case noPostAccess
    public var description: String {
        switch self {
        case .createFailed(let k): return "could not create \(k) event"
        case .noPostAccess: return "no permission to post events (Accessibility)"
        }
    }
}

/// Records events instead of posting them (dry-run and tests).
public final class RecordingPoster: EventPoster {
    public private(set) var log: [(OSEvent, PostTarget)] = []
    public init() {}
    public func post(_ e: OSEvent, to target: PostTarget) throws { log.append((e, target)) }
    public func clear() { log.removeAll() }
}

/// Builds CGEvents tagged with `Freefall.eventTag` and posts them.
public final class CGEventPoster: EventPoster {
    let source: CGEventSource?
    /// Last position we sent to each target, used for button events without coordinates.
    var lastPoint: [PostTarget: CGPoint] = [:]

    /// Replaceable in tests: the window under a point, and where events go.
    var windowAt: (pid_t, CGPoint) -> (id: CGWindowID, bounds: CGRect)? = { CGEventPoster.window(pid: $0, at: $1) }
    var send: ((CGEvent, PostTarget) -> Void)?

    public init() {
        source = CGEventSource(stateID: .privateState)
        source?.userData = Freefall.eventTag
        // Let our events through right after real user input.
        source?.localEventsSuppressionInterval = 0
    }

    public static var canPost: Bool { CGPreflightPostEventAccess() }

    /// Drive posts to the HID stream. macOS never grants that to an app that
    /// only preflights: when the preflight says no, ask (CGRequestPostEventAccess),
    /// which lists Freefall in System Settings and may show the prompt
    /// (public #2379). True when posting is allowed now.
    @discardableResult
    public static func ensurePostAccess(preflight: () -> Bool = { CGPreflightPostEventAccess() },
                                        request: () -> Bool = { CGRequestPostEventAccess() }) -> Bool {
        preflight() || request()
    }

    /// kCGMouseEventWindowUnderMousePointer(ThatCanHandleThisEvent).
    static let windowUnderPointer = CGEventField(rawValue: 91)!
    static let windowThatCanHandle = CGEventField(rawValue: 92)!

    /// The target app's on-screen window under `p`, else its frontmost normal window.
    public static func windowID(pid: pid_t, at p: CGPoint) -> CGWindowID? { window(pid: pid, at: p)?.id }

    static func window(pid: pid_t, at p: CGPoint) -> (id: CGWindowID, bounds: CGRect)? {
        guard let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var fallback: (id: CGWindowID, bounds: CGRect)?
        for w in info {
            guard (w[kCGWindowOwnerPID as String] as? pid_t) == pid, (w[kCGWindowLayer as String] as? Int) == 0,
                let id = w[kCGWindowNumber as String] as? CGWindowID,
                let b = w[kCGWindowBounds as String] as? [String: CGFloat]
            else { continue }
            let r = CGRect(x: b["X"] ?? 0, y: b["Y"] ?? 0, width: b["Width"] ?? 0, height: b["Height"] ?? 0)
            if r.contains(p) { return (id, r) }
            if fallback == nil { fallback = (id, r) }
        }
        return fallback
    }

    /// kCGSEventWindowIDField: the window AppKit hands the event to.
    static let eventWindow = CGEventField(rawValue: 51)!
    private typealias SetWindowLocation = @convention(c) (CGEvent, CGPoint) -> Void
    /// Not in the public headers, so looked up: nil if macOS ever drops it.
    private static let setWindowLocation: SetWindowLocation? =
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGEventSetWindowLocation").map { unsafeBitCast($0, to: SetWindowLocation.self) }

    /// Say which window an event is for and where in it. The window server
    /// does this for real input; an event posted to a process skips it, and a
    /// scroll or a click without both reaches no view.
    static func address(_ ev: CGEvent, to window: CGWindowID, bounds: CGRect, at p: CGPoint) {
        for field in [eventWindow, windowUnderPointer, windowThatCanHandle] { ev.setIntegerValueField(field, value: Int64(window)) }
        setWindowLocation?(ev, CGPoint(x: p.x - bounds.minX, y: p.y - bounds.minY))
    }

    func tag(_ ev: CGEvent, flags: UInt64) {
        ev.setIntegerValueField(.eventSourceUserData, value: Freefall.eventTag)
        ev.flags = CGEventFlags(rawValue: flags)
    }

    /// The character to attach to an unmodified Return or Tab posted to one
    /// process (background mode). Drive mode's HID events are left as they were.
    static func backgroundKeyCharacter(_ key: String, flags: UInt64, target: PostTarget) -> UniChar? {
        guard case .process = target, flags == 0 else { return nil }
        switch key {
        case "return": return 0x000D
        case "tab": return 0x0009
        default: return nil
        }
    }

    func deliver(_ ev: CGEvent, _ target: PostTarget) {
        if let send { return send(ev, target) }
        switch target {
        case .system: ev.post(tap: .cghidEventTap)
        case .process(let pid): ev.postToPid(pid)
        }
    }

    func mouseTypes(_ b: MouseButton) -> (down: CGEventType, up: CGEventType, drag: CGEventType, cg: CGMouseButton) {
        switch b {
        case .left: return (.leftMouseDown, .leftMouseUp, .leftMouseDragged, .left)
        case .right: return (.rightMouseDown, .rightMouseUp, .rightMouseDragged, .right)
        case .middle: return (.otherMouseDown, .otherMouseUp, .otherMouseDragged, .center)
        }
    }

    func currentPoint(_ target: PostTarget) -> CGPoint {
        if let p = lastPoint[target] { return p }
        return CGEvent(source: nil)?.location ?? .zero
    }

    private var downStrokes: [String: KeyStroke] = [:]

    public func post(_ e: OSEvent, to target: PostTarget) throws {
        let point = (e.x != nil && e.y != nil) ? CGPoint(x: e.x!, y: e.y!) : currentPoint(target)
        switch e.kind {
        case .sleep:
            if e.ms > 0 { usleep(useconds_t(e.ms) * 1000) }
        case .mouseMove, .mouseDown, .mouseUp, .mouseDrag:
            let t = mouseTypes(e.button)
            let type: CGEventType
            switch e.kind {
            case .mouseMove: type = .mouseMoved
            case .mouseDown: type = t.down
            case .mouseUp: type = t.up
            default: type = t.drag
            }
            guard let ev = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: point, mouseButton: t.cg) else {
                throw PostError.createFailed(e.kind.rawValue)
            }
            if e.kind == .mouseDown || e.kind == .mouseUp {
                ev.setIntegerValueField(.mouseEventClickState, value: Int64(e.clickState))
            }
            if case .process(let pid) = target, let w = windowAt(pid, point) {
                Self.address(ev, to: w.id, bounds: w.bounds, at: point)
            }
            tag(ev, flags: e.flags)
            deliver(ev, target)
            lastPoint[target] = point
        case .keyDown, .keyUp:
            // Character keys follow the user's layout (AZERTY code 0 is "q").
            guard let key = e.key, let stroke = downStrokes[key] ?? KeyboardLayout.shared.resolveStroke(key),
                let ev = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(stroke.code), keyDown: e.kind == .keyDown)
            else { throw PostError.createFailed(e.kind.rawValue) }
            // Browsers (Firefox/Gecko, Chromium) inspect the event's Unicode
            // character for unmodified Return/Tab when posted via postToPid.
            if var u = Self.backgroundKeyCharacter(key, flags: e.flags | stroke.flags, target: target) {
                ev.keyboardSetUnicodeString(stringLength: 1, unicodeString: &u)
            }
            tag(ev, flags: e.flags | stroke.flags)
            deliver(ev, target)
            downStrokes[key] = e.kind == .keyDown ? stroke : nil
        case .unicode:
            let units = Array((e.text ?? "").utf16)
            for down in [true, false] {
                guard let ev = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else {
                    throw PostError.createFailed("unicode")
                }
                units.withUnsafeBufferPointer { ev.keyboardSetUnicodeString(stringLength: units.count, unicodeString: $0.baseAddress) }
                tag(ev, flags: e.flags)
                deliver(ev, target)
            }
        case .scroll:
            guard let ev = CGEvent(scrollWheelEvent2Source: source, units: .line, wheelCount: 2, wheel1: Int32(e.dy), wheel2: Int32(e.dx), wheel3: 0) else {
                throw PostError.createFailed("scroll")
            }
            ev.location = point
            if case .process(let pid) = target, let w = windowAt(pid, point) {
                Self.address(ev, to: w.id, bounds: w.bounds, at: point)
            }
            tag(ev, flags: e.flags)
            deliver(ev, target)
        }
    }
}
