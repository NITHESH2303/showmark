import AppKit
import FreefallCore
import Testing
@testable import FreefallApp

@MainActor
private func freshState(_ suite: String) throws -> (AppState, UserDefaults) {
    let store = try #require(UserDefaults(suiteName: suite))
    store.removePersistentDomain(forName: suite)
    return (AppState(store: store), store)
}

/// The update feed is Freefall's: following it would replace this app with Freefall.
@MainActor @Test func theAppNeverAsksFreefallForUpdates() throws {
    let suite = "ai.freefall.app.own-updates-tests"
    let (state, store) = try freshState(suite)
    defer { store.removePersistentDomain(forName: suite) }
    state.updateDaily = true
    let updates = UpdateController(state: state)
    #expect(!Brand.hasOwnUpdates)
    updates.check(.user)
    updates.dailyTick()
    #expect(updates.phase == .idle && updates.lastCheck == nil)
}

@Test func historyShowsTheWrittenAnswer() {
    var asked = TaskRecord(id: "1", title: "What is this?", state: "done", started: Date(), mode: "guide")
    #expect(HistoryView.answer(of: asked) == nil)
    asked.steps = [Step(id: "a", line: #"answer "It is an **invoice**.""#, text: "Answered", status: .done),
                   Step(id: "b", line: #"point 10 20 "Total""#, text: "Pointed", status: .done)]
    #expect(HistoryView.answer(of: asked) == "It is an **invoice**.")
}

@MainActor @Test func starterQuestionsShowOnlyBeforeTheFirstQuestion() throws {
    let suite = "ai.freefall.app.starter-tests"
    let (state, store) = try freshState(suite)
    defer { store.removePersistentDomain(forName: suite) }
    state.mode = .guide
    state.tasks = []
    state.answer = nil
    state.status = .off
    #expect(!PopoverView(state: state).showsStarters)  // nothing could answer them
    state.status = .connected
    state.provider = "Local"
    #expect(PopoverView(state: state).showsStarters)
    state.answer = "Here."
    #expect(!PopoverView(state: state).showsStarters)
}

/// The saved values stay the same, so everyone's saved mode still loads.
@Test func modesHavePlainNamesAndKeepTheirSavedValues() {
    #expect(InputMode.menuOrder.first == .guide && Set(InputMode.menuOrder) == Set(InputMode.allCases))
    #expect(InputMode.menuOrder.map(\.title) == ["Explain", "Do it for me (Beta)", "Use my mouse", "Practice run"])
    #expect(InputMode.allCases.map(\.rawValue).sorted() == ["background", "drive", "dry-run", "guide"])
}

/// The keyboard goes to the ask field in every mode, even after another text field.
@MainActor @Test(arguments: ["Ask \(Brand.name) to do something", "Ask about your screen"])
func theAskFieldIsFoundByItsOwnWords(_ words: String) {
    let box = NSView(), other = NSTextField(string: ""), ask = NSTextField(string: "")
    other.placeholderString = "Search"
    ask.placeholderString = words
    box.addSubview(other)
    box.addSubview(ask)
    #expect(CommandBoxFocus.askField(in: box) === ask)
}

@MainActor @Test func theApprovalBoxWaitsThirtySecondsAtMost() {
    let name = "approval-wait-\(UUID().uuidString)"
    let store = UserDefaults(suiteName: name)!
    defer { store.removePersistentDomain(forName: name) }
    #expect(AppState(store: store).countdown == 30)
    store.set(60, forKey: "countdown")  // a value saved under the old limit
    #expect(AppState(store: store).countdown == 30)
}
