import Foundation
import Testing
@testable import FreefallApp
@testable import FreefallClient
@testable import FreefallCore

/// What a task found stays on show when it could not be confirmed. The notice
/// used to replace it, so a finished summary read "Please check the result
/// yourself" with no result to check.
@MainActor
struct TaskResultTests {
    static let inconclusive = "Task ended without verification: model said done but step_done was inconclusive (p=0.5)"

    /// A running "Do it for me" task that ran `lines`.
    func ran(_ lines: [String]) -> (AppState, ClientSession) {
        let s = onboardingState()
        s.mode = .background
        s.brainSession = "acting"
        let session = ClientSession(config: SessionConfig())
        s.session = session
        s.wire(session)
        s.taskUpdated(TaskUpdated(taskID: "1", state: "active", title: "check it", origin: "user"))
        for (i, line) in lines.enumerated() {
            s.commandDone(WireCommand(cmdID: "c\(i)", line: line), ExecOutcome(ok: true, via: "draw"))
        }
        return (s, session)
    }

    func end(_ s: AppState, _ state: String) {
        s.taskUpdated(TaskUpdated(taskID: "1", state: state, title: "check it", origin: "user"))
    }

    @Test func anAnswerStaysWhenTheTaskCouldNotBeConfirmed() {
        let (s, session) = ran([#"answer "The article is about X.""#, #"done "Summarized it.""#])
        session.events.error(ErrorEvent(code: "unverified", message: Self.inconclusive))
        end(s, "stopped")
        #expect(s.answer == "The article is about X." && !s.answerIsProblem)
        #expect(s.answerNote == "Done, but I could not confirm it")
    }

    @Test func theClosingLineIsShownWhenItIsTheOnlyResult() {
        let (s, session) = ran([#"open "Motrix""#, #"done "0 downloading, 0 waiting.""#])
        session.events.error(ErrorEvent(code: "unverified", message: Self.inconclusive))
        end(s, "stopped")
        #expect(s.answer == "0 downloading, 0 waiting." && !s.answerIsProblem)
        #expect(s.answerNote == "Done, but I could not confirm it")

        let (ok, _) = ran([#"done "0 downloading, 0 waiting.""#])
        end(ok, "done")
        #expect(ok.answer == "0 downloading, 0 waiting." && ok.answerNote == nil)
        ok.answer = nil
        end(ok, "done")  // the brain repeats finished tasks
        #expect(ok.answer == nil)
    }

    /// A claim the checker saw a reason to doubt is never shown as a result.
    @Test func aDoubtedClaimIsNotAResult() {
        let (s, session) = ran([#"done "Saved the file.""#])
        session.events.error(ErrorEvent(code: "unverified", message: "Task ended without verification: model said done but step_done p=0.20 < 0.5"))
        end(s, "stopped")
        #expect(s.answerIsProblem && s.answer?.contains("p=0.20") == true)
    }

    @Test func anAnswerStaysWhenItRanOutOfSteps() {
        let (s, session) = ran([#"answer "So far: X.""#])
        session.events.error(ErrorEvent(code: "max_turns", message: "Stopped after 14 turns without finishing the task"))
        #expect(s.answer == "So far: X." && s.answerNote == "Ran out of steps before finishing")
    }

    @Test func aTaskWithNoResultStillSaysWhatHappened() {
        let (s, session) = ran(["scroll 1 1 0 100"])
        session.events.error(ErrorEvent(code: "max_turns", message: "Stopped after 14 turns without finishing the task"))
        #expect(s.answerIsProblem)
    }
}
