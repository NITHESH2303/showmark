import AppKit
import FreefallClient
import FreefallCore
import SwiftUI

/// `FreefallApp --render-windows DIR`: the command box in each state, Settings
/// and History to PNG, light and dark. The windows stay far off screen, so
/// nothing appears on the desktop. No brain, no microphone, no real settings.
@MainActor
enum WindowsRender {
    static let suite = "ai.freefall.app.windows-render"
    static let longAnswer = """
    This page is your monthly invoice list. Three things matter here:

    1. **Two invoices are overdue.** They are the rows with the red date.
    2. **Export CSV** saves the whole table, including rows you cannot see yet.
    3. The total at the bottom counts paid invoices only, so it is lower than what you are owed.

    To chase an overdue one, open the row and press **Send reminder**. The customer gets the same message as last time.
    """

    static func explain(_ s: AppState) {
        s.mode = .guide
        s.label = .idle
        s.provider = ChatGPTPlan.providerName
        s.model = "gpt-6-luna"
        s.answer = nil
        s.answerIsProblem = false
        s.draft = ""
        let now = Date()
        func t(_ id: String, _ title: String, _ state: String, _ ago: Double, _ took: Double) -> TaskRecord {
            TaskRecord(id: id, title: title, state: state, started: now.addingTimeInterval(-ago), ended: now.addingTimeInterval(-ago + took), mode: "guide")
        }
        var asked = t("3", "What does this error mean?", "done", 240, 6.1)
        asked.steps = [Step(id: "a", line: #"answer "The payment was declined by the **bank**, not by this site.\n\n1. Check the card's expiry date.\n2. Try again, or use another card.""#, text: "Answered", status: .done),
                       Step(id: "b", line: #"point 420 310 "Expiry date""#, text: "Pointed at Expiry date", status: .done)]
        for i in asked.steps.indices { (asked.steps[i].see, asked.steps[i].send, asked.steps[i].think, asked.steps[i].act) = (84, 20, 4285, 14) }
        s.tasks = [asked, t("2", "Where do I change the billing address?", "stopped", 1500, 2.0),
                   t("1", "Explain this chart in simple words", "done", 7600, 5.4)]
    }

    static func run(to dir: String) -> Bool {
        KeychainStore.service = suite
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
        guard let store = UserDefaults(suiteName: suite) else { return false }
        store.removePersistentDomain(forName: suite)
        Shots.isolateSettings(store: store)
        defer { store.removePersistentDomain(forName: suite) }
        let s = Shots.sample()
        s.consent = Disclosure.Consent(accepted: ["OpenAI", "ChatGPT", "OpenRouter"])
        let states: [(String, () -> Void)] = [
            ("box-empty", { explain(s); s.tasks = [] }),
            ("box-ready", { explain(s) }),
            ("box-thinking", {
                explain(s)
                s.label = .thinking
                s.tasks.insert(TaskRecord(id: "4", title: "What should I do on this page?", state: "active", started: Date().addingTimeInterval(-3), mode: "guide"), at: 0)
            }),
            ("box-answer", { explain(s); s.answer = longAnswer; s.answeredQuestion = "Which invoices are overdue?" }),
            ("box-problem", { explain(s); s.answer = "ChatGPT did not answer in time. Your question was not lost: ask it again."; s.answerIsProblem = true }),
            ("box-offline", { explain(s); s.status = .unreachable("off"); s.brainNote = "The brain did not start." }),
            ("box-act", { _ = Shots.sample() }),
        ]
        var ok = true
        for scheme in ["light", "dark"] {
            app.appearance = NSAppearance(named: scheme == "dark" ? .darkAqua : .aqua)
            for (name, set) in states {
                s.brainNote = nil
                _ = Shots.sample()
                set()
                ok = shot(PopoverView(state: s).background(P.surface), name: "\(name)-\(scheme)", in: out) && ok
            }
            explain(s)
            s.status = .connected
            for p in SettingsView.Pane.allCases {
                ok = shot(SettingsView(state: s, pane: p), name: "settings-\(p.rawValue.lowercased())-\(scheme)", in: out, wait: 0.5) && ok
            }
            ok = shot(HistoryView(state: s), name: "history-\(scheme)", in: out, wait: 0.5) && ok
        }
        return ok
    }

    static func shot<V: View>(_ view: V, name: String, in dir: URL, wait: Double = 0.25) -> Bool {
        let w = SelfTest.window(view)
        w.styleMask = [.borderless]
        w.setContentSize(w.contentView?.fittingSize ?? w.frame.size)
        RunLoop.main.run(until: Date().addingTimeInterval(wait))
        let url = dir.appendingPathComponent("\(name).png")
        SelfTest.png(w, to: url)
        w.orderOut(nil)
        print(url.path)
        return FileManager.default.fileExists(atPath: url.path)
    }
}
