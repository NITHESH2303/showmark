import CoreGraphics
import Foundation
import Testing
@testable import FreefallClient
@testable import FreefallCore

/// Opening an app as the whole request brings it forward; quitting asks in
/// plain words, takes Return from the user only, and says done only when the
/// app is gone. Offline: nothing is opened, quit, posted or tapped.
@Suite struct OpenAndQuitTests {
    let calc = URL(fileURLWithPath: "/Applications/Calculator.app")

    // MARK: open

    @Test func anOpenAloneComesForward() {
        var o = OpenOnly()
        o.begin("t1")
        o.ran(.open(target: "Calculator"), openedApp: calc)
        o.ran(.done(text: "Opened"), openedApp: nil)
        let r10 = o.end("t1")
        #expect(r10 == calc)
        let r11 = o.end("t1")
        #expect(r11 == nil, "once")
    }

    @Test func anythingElseInTheTaskKeepsItBehind() {
        for other in [Command.type(text: "hi"), .press(keys: ["cmd", "n"]), .click(x: 1, y: 1, button: .left, count: 1), .pressElement(n: 2)] {
            var o = OpenOnly()
            o.begin("t1")
            o.ran(.open(target: "Calculator"), openedApp: calc)
            o.ran(other, openedApp: nil)
            let r12 = o.end("t1")
            #expect(r12 == nil)
        }
    }

    @Test func typingElsewhereKeepsItBehind() {
        var o = OpenOnly()
        o.begin("t1")
        o.ran(.open(target: "Calculator"), openedApp: calc)
        o.typed()
        let r13 = o.end("t1")
        #expect(r13 == nil)
        // A repeated "active" of the same task does not forget the typing.
        o.begin("t2"); o.typed(); o.begin("t2")
        o.ran(.open(target: "Calculator"), openedApp: calc)
        let r14 = o.end("t2")
        #expect(r14 == nil)
    }

    func executor(_ mode: InputMode = .background) -> Executor {
        let e = Executor(mode: mode, poster: RecordingPoster())
        e.resolveOpen = { _ in .app(path: "/Applications/Calculator.app") }
        e.performOpen = { _, _ in nil }
        e.runningPID = { _ in 4242 }
        return e
    }

    @Test func theSessionBringsItForwardWhenTheTaskEnds() async throws {
        for (state, stop, want) in [("done", false, 1), ("stopped", false, 1), ("stopped", true, 0)] {
            var cfg = SessionConfig()
            cfg.mode = .background
            cfg.captureEnabled = false
            let s = ClientSession(config: cfg)
            let e = s.executor
            e.resolveOpen = { _ in .app(path: "/Applications/Calculator.app") }
            e.performOpen = { _, _ in nil }
            e.runningPID = { _ in 4242 }
            var forward: [URL] = []
            e.showOpened = { forward.append($0) }
            func task(_ state: String) {
                s.handle(Envelope(type: EventType.taskUpdated, ts: 0,
                                  data: ["task_id": "t1", "state": .string(state), "title": "Open Calculator", "origin": "user"]))
            }
            task("active")
            let cmd = WireCommand(cmdID: "c1", line: #"open "Calculator""#)
            s.inFlight = cmd
            s.finish(cmd, e.execute(.open(target: "Calculator"), mapping: nil))
            #expect(forward.isEmpty, "never during the task")
            if stop { s.userStop() }
            task(state)
            #expect(forward.count == want, "\(state) stop=\(stop)")
        }
    }

    // MARK: quit

    @Test func aConfirmedQuitIsDoneOnlyWhenTheAppIsGone() {
        for (gone, error) in [(true, nil), (false, "quit_not_confirmed")] as [(Bool, String?)] {
            let e = executor()
            var quit: [pid_t] = []
            e.performQuit = { quit.append($0); return gone }
            _ = e.execute(.open(target: "Calculator"), mapping: nil)
            let out = e.execute(.press(keys: ["cmd", "q"]), mapping: nil, confirmed: true)
            #expect(quit == [4242] && out.ok == gone && out.error == error && e.postedCount == 0)
        }
    }

    @Test func aQuitNobodyApprovedNeverQuits() {
        let e = executor()
        var quit = 0
        e.performQuit = { _ in quit += 1; return true }
        _ = e.execute(.open(target: "Calculator"), mapping: nil)
        _ = e.execute(.press(keys: ["cmd", "q"]), mapping: nil)
        #expect(quit == 0)
    }

    @Test func theQuestionIsInPlainWords() {
        #expect(ClientSession.question(action: "quit", app: "Calculator") == "Quit Calculator?")
        #expect(ClientSession.question(action: "close", app: "Safari") == "Close this in Safari?")
        #expect(ClientSession.question(action: "quit", app: nil) == "Quit this app?")
        #expect(ClientSession.question(action: nil, app: "Mail") == nil)
    }

    // MARK: Return

    func key(_ code: UInt16, at t: Double, ours: Bool = false) -> ObservedInput {
        ObservedInput(kind: .keyDown, keyCode: code, userData: ours ? Freefall.eventTag : 0, time: t, x: nil, y: nil, flags: nil)
    }

    @Test func returnApprovesWhenTheUserIsNotTyping() {
        for code in [UInt16(36), 76] {
            var g = ReturnGuard(shownAt: 10, typedAt: 5)
            let r1 = g.approves(key(code, at: 11), modified: false, isRepeat: false, posting: false)
            #expect(r1)
        }
    }

    @Test func returnMeantForSomethingElseNeverApproves() {
        let ret: UInt16 = 36
        var early = ReturnGuard(shownAt: 10, typedAt: nil)
        let r2 = early.approves(key(ret, at: 10.3), modified: false, isRepeat: false, posting: false)
        #expect(!r2)
        var midSentence = ReturnGuard(shownAt: 10, typedAt: 9.5)
        let r3 = midSentence.approves(key(ret, at: 12), modified: false, isRepeat: false, posting: false)
        #expect(!r3)
        var typing = ReturnGuard(shownAt: 10, typedAt: nil)
        let r4 = typing.approves(key(0, at: 11), modified: false, isRepeat: false, posting: false)
        #expect(!r4)
        let r5 = typing.approves(key(ret, at: 20), modified: false, isRepeat: false, posting: false)
        #expect(!r5)
        var g = ReturnGuard(shownAt: 10, typedAt: nil)
        let r6 = g.approves(key(ret, at: 12, ours: true), modified: false, isRepeat: false, posting: false)
        #expect(!r6)
        let r7 = g.approves(key(ret, at: 12), modified: false, isRepeat: false, posting: true)
        #expect(!r7)
        let r8 = g.approves(key(ret, at: 12), modified: true, isRepeat: false, posting: false)
        #expect(!r8)
        let r9 = g.approves(key(ret, at: 12), modified: false, isRepeat: true, posting: false)
        #expect(!r9)
    }
}
