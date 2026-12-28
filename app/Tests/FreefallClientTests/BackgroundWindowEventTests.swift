import AppKit
import Testing
@testable import FreefallClient
@testable import FreefallCore

/// A scroll posted to one app skips the window server, which would have said
/// which window it is for and where in it. Without both, no view gets it.
@MainActor @Suite struct BackgroundWindowEventTests {
    final class Page: NSView { override var isFlipped: Bool { true } }

    final class Pad: NSView {
        var downs: [CGPoint] = []
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { downs.append(event.locationInWindow) }
    }

    /// Live: a search result was clicked twice, "ok" both times, and nothing opened.
    @Test func aClickReachesAWindowThatIsNotInFront() throws {
        _ = NSApplication.shared
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        let pad = Pad(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        w.contentView?.addSubview(pad)
        w.orderFront(nil)
        defer { w.close() }
        let top = try #require(NSScreen.screens.first).frame.height
        let bounds = CGRect(x: w.frame.minX, y: top - w.frame.maxY, width: w.frame.width, height: w.frame.height)
        let poster = CGEventPoster()
        poster.windowAt = { _, _ in (CGWindowID(w.windowNumber), bounds) }
        poster.send = { ev, _ in if let e = NSEvent(cgEvent: ev) { w.sendEvent(e); #expect(e.window === w) } }
        try poster.post(OSEvent(.mouseDown, x: bounds.minX + 200, y: bounds.maxY - 150), to: .process(getpid()))
        #expect(pad.downs == [CGPoint(x: 200, y: 150)])
    }

    @Test func aScrollReachesAWindowThatIsNotInFront() throws {
        _ = NSApplication.shared
        let w = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
        w.isReleasedWhenClosed = false
        let scroller = NSScrollView(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        scroller.documentView = Page(frame: NSRect(x: 0, y: 0, width: 380, height: 6000))
        w.contentView?.addSubview(scroller)
        w.orderFront(nil)
        defer { w.close() }
        let top = try #require(NSScreen.screens.first).frame.height
        let bounds = CGRect(x: w.frame.minX, y: top - w.frame.maxY, width: w.frame.width, height: w.frame.height)
        let point = CGPoint(x: bounds.minX + 200, y: bounds.maxY - 150)
        let ev = try #require(CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 2, wheel1: -10, wheel2: 0, wheel3: 0))
        ev.location = point

        CGEventPoster.address(ev, to: CGWindowID(w.windowNumber), bounds: bounds, at: point)

        let got = try #require(NSEvent(cgEvent: ev))
        #expect(got.window === w)
        #expect(got.locationInWindow == CGPoint(x: 200, y: 150))
    }
}
