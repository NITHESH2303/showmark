import AppKit
import CoreGraphics
import Foundation
import FreefallCore

/// Whether a Background task was only "open this app": then the app comes
/// forward once the task ends, because seeing it is what was asked. A task
/// that does more keeps it behind, and so does typing elsewhere meanwhile:
/// the user's keys must never land in the app that opened.
struct OpenOnly {
    private var task: String?
    private var opened: URL?
    private var more = false

    /// True when this is a new task: the brain repeats "active".
    @discardableResult
    mutating func begin(_ id: String) -> Bool {
        guard id != task else { return false }
        task = id
        opened = nil
        more = false
        return true
    }

    mutating func ran(_ command: Command, openedApp: URL?) {
        switch command {
        case .open:
            if let openedApp { opened = openedApp } else { more = true }
        case .say, .done, .note, .wait, .inspect, .taskAdd, .taskActivate, .taskDone, .pointAt, .pointElement, .draw, .clearInk:
            break
        default:
            more = true
        }
    }

    mutating func typed() { more = true }

    /// The app to bring forward, once.
    mutating func end(_ id: String) -> URL? {
        guard id == task else { return nil }
        defer { task = nil; opened = nil; more = false }
        return more ? nil : opened
    }
}

/// The app the user is in: the one in front, or, while our own box is in
/// front, the one they came from.
final class UserApp {
    static let shared: UserApp = {
        let u = UserApp()
        if let front = Apps.frontmost?.processIdentifier { u.activated(front) }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { n in
            if let app = n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication { u.activated(app.processIdentifier) }
        }
        return u
    }()

    private let own: pid_t
    private let alive: (pid_t) -> Bool
    private let lock = NSLock()
    private var last: pid_t?

    init(own: pid_t = getpid(), alive: @escaping (pid_t) -> Bool = { NSRunningApplication(processIdentifier: $0)?.isTerminated == false }) {
        self.own = own
        self.alive = alive
    }

    func activated(_ pid: pid_t) {
        guard pid != own else { return }
        lock.lock()
        last = pid
        lock.unlock()
    }

    func pid(front: pid_t?) -> pid_t? {
        if let front, front != own { return front }
        lock.lock()
        defer { lock.unlock() }
        return last.flatMap { alive($0) ? $0 : nil }
    }
}

/// Decides whether a Return answers the approval box. It must be the user's
/// own, plain, and not part of something being typed: any other key just
/// before the box or while it shows means Return belongs to that text.
struct ReturnGuard {
    static let quiet = 1.5
    let shownAt: Double
    private var typing: Bool

    init(shownAt: Double, typedAt: Double?) {
        self.shownAt = shownAt
        typing = typedAt.map { shownAt - $0 < Self.quiet } ?? false
    }

    mutating func approves(_ input: ObservedInput, modified: Bool, isRepeat: Bool, posting: Bool) -> Bool {
        guard input.kind == .keyDown, !input.isOurs, !posting else { return false }
        guard input.keyCode == 36 || input.keyCode == 76 else {
            typing = true
            return false
        }
        return !typing && !modified && !isRepeat && input.time - shownAt >= BuddyModel.approveSettle
    }
}

/// Listens for Return while the box asks to quit or close something. Unlike
/// `UserInputTap` it can hold a key back: the Return that approves must not
/// also reach the window in front (it would send a half-written message).
/// Every other key passes untouched.
final class ReturnTap {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var rule: ReturnGuard
    private let clock: SessionClock
    private let onReturn: () -> Bool

    /// `onReturn` answers the box; false when it is no longer waiting.
    init(clock: SessionClock, typedAt: Double?, onReturn: @escaping () -> Bool) {
        self.clock = clock
        self.onReturn = onReturn
        rule = ReturnGuard(shownAt: clock.now(), typedAt: typedAt)
    }

    deinit { stop() }

    func start() -> Bool {
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<ReturnTap>.fromOpaque(refcon).takeUnretainedValue()
            return me.takes(type, event) ? nil : Unmanaged.passUnretained(event)
        }
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                        eventsOfInterest: CGEventMask(1) << CGEventType.keyDown.rawValue,
                                        callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        else { return false }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
        guard CGEvent.tapIsEnabled(tap: t) else {
            stop()
            return false
        }
        return true
    }

    private func takes(_ type: CGEventType, _ event: CGEvent) -> Bool {
        guard type == .keyDown else {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }  // macOS paused it
            return false
        }
        guard let input = UserInputTap.observe(type, event, time: clock.now()) else { return false }
        let modified = !event.flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand]).isEmpty
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        return rule.approves(input, modified: modified, isRepeat: isRepeat, posting: InjectedInput.shared.posting) && onReturn()
    }

    func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
    }
}

extension Executor {
    /// `press cmd+q` exactly, with nothing held.
    static func isQuit(_ cmd: Command) -> Bool {
        guard case .press(let keys) = cmd else { return false }
        return Set(keys.map { $0.lowercased() }) == ["cmd", "q"]
    }

    /// Asks the app to quit, as its own Quit menu does (it can still ask to
    /// save), and waits for it to go. Keys posted to an app that is behind
    /// give no answer; this does.
    static func politeQuit(_ pid: pid_t) -> Bool {
        guard let app = NSRunningApplication(processIdentifier: pid), app.terminate() else { return false }
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if kill(pid, 0) != 0 { return true }
            usleep(50_000)
        }
        return false
    }
}

extension ClientSession {
    /// How long a quit or close question waits. Nothing happens without a yes.
    static let quitWait = 30.0

    /// The box's words for a line that quits an app or closes a window.
    static func question(action: String?, app: String?) -> String? {
        switch action {
        case "quit": return "Quit \(app ?? "this app")?"
        case "close": return app.map { "Close this in \($0)?" } ?? "Close this?"
        default: return nil
        }
    }
}
