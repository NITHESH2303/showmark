import FreefallClient
import FreefallCore
import SwiftUI

/// The command box: ask, read the answer, watch the steps. Width 360.
struct PopoverView: View {
    @ObservedObject var state: AppState
    var openSettings: () -> Void = {}
    var openHistory: () -> Void = {}
    /// The tallest the box may be on the screen it opens on
    /// (`CommandBox.maxHeight`); nil for previews and `--shot` renders.
    var maximumHeight: CGFloat?
    @ViewState private var activityHeight: CGFloat = 0
    @FocusState var askFocused: Bool

    /// The controller for the popover or the floating window. AppKit places
    /// the popover from the view's size when the controller is attached, so
    /// the measured size is set first: a size that changed after placing
    /// pushed the box past the screen edge or under the menu bar (#854, #1007).
    func makeController() -> NSHostingController<PopoverView> {
        let host = NSHostingController(rootView: self)
        host.sizingOptions = [.preferredContentSize]
        host.view.setFrameSize(host.preferredContentSize)
        return host
    }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 10)
            if let note = state.brainNote, state.status != .connected {
                brainProblem(note).padding(.horizontal, 14).padding(.bottom, 10)
            }
            if let offer = state.modelOffer {
                modelOffer(offer).padding(.horizontal, 14).padding(.bottom, 10)
            }
            askField.padding(.horizontal, 14)
            controls.padding(.horizontal, 14).padding(.top, 8).padding(.bottom, 12)
            if let note = state.talkMovedNote ?? state.shortcutNote {
                shortcutNotice(note, dismissable: state.talkMovedNote != nil).padding(.horizontal, 14).padding(.bottom, 10)
            }
            if let note = state.updateNote {
                updateNotice(note).padding(.horizontal, 14).padding(.bottom, 10)
            }
            if state.effectiveMode != .guide { liveToggle.padding(.horizontal, 14).padding(.bottom, 12) }
            if maximumHeight != nil {
                // Its natural height until the screen runs out; then only the
                // answer, the steps and Recent scroll, and the controls stay.
                ScrollView {
                    activity.onGeometryChange(for: CGFloat.self, of: { $0.size.height }) { activityHeight = $0 }
                }
                .frame(idealHeight: activityHeight, maxHeight: activityHeight)
                .scrollBounceBehavior(.basedOnSize)
            } else {
                activity
            }
            Divider().overlay(P.hairline)
            footer.padding(.horizontal, 14).padding(.vertical, 10)
        }
        .frame(width: 360)
        .frame(maxHeight: maximumHeight)
        .fixedSize(horizontal: false, vertical: true)
        .background(P.surface.opacity(Theme.Accessibility.reduceTransparency ? 1 : 0))
        // Typing goes to the ask field when the box opens, not to a button
        // (a space pressed the gear); CommandBoxFocus does it in AppKit too.
        .defaultFocus($askFocused, true)
        .onAppear { askFocused = true }
    }

    private var activity: some View {
        VStack(spacing: 0) {
            if let a = state.answer {
                Divider().overlay(P.hairline)
                answerCard(a).padding(14)
            }
            if let t = state.current {
                Divider().overlay(P.hairline)
                now(t).padding(14)
            }
            if showsStarters {
                Divider().overlay(P.hairline)
                starters.padding(14)
            }
            if !state.recent.isEmpty {
                Divider().overlay(P.hairline)
                recent.padding(14)
            }
        }
    }

    var statusText: (String, Color) {
        switch state.status {
        case .off: return ("Not connected", P.ink3)
        case .connecting: return ("Connecting", P.hold)
        case .unreachable: return ("Not reachable", P.cutaway)
        case .connected:
            let s = state.menuBarActivity.displayLabel
            return s == .idle ? ("Ready", P.landed) : (s.word, s.dot)
        }
    }

    /// Why the brain is not there, in plain words, with a retry.
    func brainProblem(_ note: String) -> some View {
        let failed: Bool = { if case .unreachable = state.status { return true }; return false }()
        return HStack(alignment: .top, spacing: 8) {
            if failed {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(P.cutaway)
            } else {
                ProgressView().controlSize(.mini)
            }
            Text(note).font(T.callout).foregroundStyle(P.ink2).fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
            Spacer(minLength: 0)
            if failed { Button("Retry") { state.connect() }.buttonStyle(LinkButton()) }
        }
        .accessibilityElement(children: .combine)
    }

    /// The selected model cannot do real work (the Demo model, or no key):
    /// say so plainly and offer one click to a model that can.
    func modelOffer(_ offer: ModelChoice.Offer) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(P.hold)
                Text(offer.note).font(T.callout).foregroundStyle(P.ink).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 10) {
                Button(offer.title) { if !state.acceptModelOffer() { openSettings() } }.buttonStyle(PrimaryButton())
                if offer.provider != nil {
                    Button("Other models") { openSettings() }.buttonStyle(LinkButton())
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(P.surfaceSunken))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).stroke(P.hold.opacity(0.6), lineWidth: 1))
        .onAppear { if state.chatgptSignIn == .unchecked { state.checkChatGPTPlan() } }
    }

    /// Ready to ask, and nothing asked yet in this sitting.
    var showsStarters: Bool {
        state.effectiveMode == .guide && state.status == .connected && state.answer == nil && state.current == nil && state.recent.isEmpty
    }

    /// One click instead of a blank box: questions that suit any screen.
    var starters: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(text: "Try asking")
            ForEach(Self.starterQuestions, id: \.self) { q in
                Button { state.ask(q) } label: {
                    HStack {
                        Text(q).font(T.body).foregroundStyle(P.ink)
                        Spacer()
                        Image(systemName: "arrow.up.left").font(.system(size: 10, weight: .semibold)).foregroundStyle(P.ink3)
                    }
                    .padding(.horizontal, 10).frame(height: 32)
                    .background(RoundedRectangle(cornerRadius: Theme.Radius.field).fill(P.surfaceSunken))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    static let starterQuestions = ["Explain what is on my screen", "What should I do next here?", "Does anything here look wrong?"]

    var header: some View {
        HStack(spacing: 8) {
            BrandMark(size: 18)
            Text(Brand.name).font(T.headline).foregroundStyle(P.ink)
            Spacer()
            if statusText.0 != "Ready" {  // ready is the normal state: it needs no words
                HStack(spacing: 5) {
                    Circle().fill(statusText.1).frame(width: 6, height: 6)
                    Text(statusText.0).font(T.caption).foregroundStyle(P.ink2)
                }
                .accessibilityElement(children: .combine)
            }
            Button(action: openSettings) {
                Image(systemName: "gearshape").font(.system(size: 13)).foregroundStyle(P.ink2).frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Settings")
        }
    }

    var askField: some View {
        HStack(spacing: 8) {
            Button { state.listening ? state.stopListening() : state.startListening() } label: {
                ZStack {
                    Circle().fill(state.listening ? P.canopy : P.canopySoft)
                    Image(systemName: "mic.fill").font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(state.listening ? .white : P.canopy)
                }
                .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(state.listening ? "Stop listening" : "Talk")
            .help("Talk: hold \(state.companion.talk.display)")
            TextField(state.effectiveMode == .guide ? CommandBoxFocus.explainPlaceholder : CommandBoxFocus.placeholder, text: $state.draft)
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .foregroundStyle(P.ink)
                .focused($askFocused)
                .onSubmit { state.ask(state.draft) }
            if state.effectiveMode == .guide {
                Button(action: state.selectRegion) {
                    Image(systemName: "viewfinder").font(T.body).foregroundStyle(P.canopy).frame(width: 25, height: 28)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ask about a selected region")
                .help(state.companion.askRegion.map { "Ask about one part of the screen (\($0.display))" } ?? "Ask about one part of the screen")
            }
            if !state.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button { state.ask(state.draft) } label: {
                    Image(systemName: "arrow.up").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 26, height: 26).background(Circle().fill(P.canopy))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Ask")
            }
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 12).fill(P.surfaceSunken))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(askFocused ? P.canopy.opacity(0.6) : P.hairline, lineWidth: askFocused ? 1.5 : 0.5))
    }

    /// Under the field: what it may do, and the talk shortcut.
    var controls: some View {
        HStack(spacing: 6) {
            ModeMenu(mode: state.modePick, driveAllowed: state.driveConsent)
            Spacer(minLength: 4)
            HStack(spacing: 5) {
                Text("Hold").font(T.caption).foregroundStyle(P.ink2)
                Keycap(text: state.companion.talk.display)
                Text("to talk").font(T.caption).foregroundStyle(P.ink2)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Talk shortcut: hold \(state.companion.talk.words), from any app")
            .help("Works in any app. " + (state.effectiveMode == .guide ? "" : "Some commands need no AI: " + Freefall.instantExamples.joined(separator: ", ")))
        }
    }

    /// Under the talk hint: the shortcut was changed for this Mac, or the
    /// chosen one is held by macOS or another app (also in Settings > Shortcuts).
    func shortcutNotice(_ note: String, dismissable: Bool) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "keyboard").font(.system(size: 10)).foregroundStyle(P.hold)
            Text(note).font(T.caption).foregroundStyle(P.ink2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if dismissable {
                Button("OK") { state.talkMovedNote = nil }.buttonStyle(LinkButton())
            } else {
                Button("Change") { openSettings() }.buttonStyle(LinkButton())
            }
        }
    }

    /// The opt-in daily check found a newer release: it only tells, the user downloads.
    func updateNotice(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: "arrow.down.circle").font(.system(size: 10)).foregroundStyle(P.sky)
            Text(note).font(T.caption).foregroundStyle(P.ink2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Download…") { state.openUpdate() }.buttonStyle(LinkButton())
            Button("Later") { state.updateNote = nil }.buttonStyle(LinkButton())
        }
        .accessibilityElement(children: .contain)
    }

    /// Live: always-on voice + screen session (README: Live mode).
    var liveToggle: some View {
        HStack(spacing: 8) {
            Circle().fill(state.live ? P.canopy : P.ink3).frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 1) {
                Text("Live").font(T.label).foregroundStyle(P.ink)
                if !state.live, let error = state.liveError {
                    // Why Live did not start or stopped (a missing key, a dead proxy, a closed session), kept after it switched off.
                    Text(error).font(T.caption).foregroundStyle(P.cutaway)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                } else {
                    Text(state.live ? (state.liveDetail ?? "Listening and watching") : "Talk while it watches and acts")
                        .font(T.caption).foregroundStyle(P.ink2).lineLimit(1)
                }
            }
            Spacer()
            Toggle("", isOn: Binding(get: { state.live }, set: { state.setLive($0) }))
                .toggleStyle(.switch).controlSize(.small).labelsHidden()
                .accessibilityLabel("Live mode")
        }
    }

    /// The latest answer in words: copy it, or type it into the field you were in.
    func answerCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(text: state.answerIsProblem ? "What happened" : "Answer",
                          trailing: AnyView(Button("Dismiss") { state.answer = nil }.buttonStyle(LinkButton())))
            AnswerBody(text).textSelection(.enabled)  // all of it: the box grows, then scrolls
            HStack(spacing: 8) {
                Button("Copy") { state.copyAnswer() }.buttonStyle(SecondaryButton())
                if !state.answerIsProblem {  // an error is for reading, never for typing into an app
                    Button("Insert") { state.insertAnswer() }.buttonStyle(SecondaryButton())
                        .help("Types the answer into the field you were in, through the safety checks, in the current mode.")
                    if state.canDoIt {
                        Button("Do it for me (Beta)") { state.doItForMe() }.buttonStyle(PrimaryButton())
                            .help("\(Brand.name) does what you asked, then goes back to Explain. It is given your question, not this answer.")
                    }
                } else {
                    Button("Copy a report") { state.copyReport() }.buttonStyle(SecondaryButton())
                        .help(DiagnosticReport.contents)
                }
                Spacer()
                if let note = state.answerNote { Text(note).font(T.caption).foregroundStyle(P.ink2) }
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(P.surfaceSunken))
    }

    func now(_ t: TaskRecord) -> some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { ctx in
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(text: t.mode == InputMode.guide.rawValue ? "Your question" : "Now")
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(t.title).font(T.headline).foregroundStyle(P.ink).lineLimit(1)
                        Spacer()
                        Text(elapsed(t.duration)).font(T.mono.monospacedDigit()).foregroundStyle(P.ink2)
                        Button { state.stop() } label: {
                            HStack(spacing: 4) {
                                RoundedRectangle(cornerRadius: 1.5).fill(P.cutaway).frame(width: 7, height: 7)
                                Text("Stop").font(T.label).foregroundStyle(P.ink)
                            }
                            .padding(.horizontal, 7).frame(height: 22)
                            .background(Capsule().fill(P.surface))
                            .overlay(Capsule().stroke(P.hairlineStrong, lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Stop task")
                    }
                    if t.steps.isEmpty { waiting(time: ctx.date.timeIntervalSinceReferenceDate).padding(.top, 6) } else {
                    ZStack(alignment: .topLeading) {
                        Rectangle().fill(P.hairlineStrong).frame(width: 1).padding(.leading, 7.5).padding(.vertical, 8)
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(t.steps) { s in
                                stepRow(s, time: ctx.date.timeIntervalSinceReferenceDate)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                            }
                        }
                    }
                    .padding(.top, 8)
                    }
                }
                .padding(10)
                .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(P.surfaceSunken))
                .animation(Theme.Motion.soft, value: t.steps)
            }
        }
    }

    /// Before the first step there is nothing to list, so say what is happening.
    func waiting(time: Double) -> some View {
        HStack(spacing: 7) {
            HStack(spacing: 3) {
                ForEach(0..<3) { i in
                    Circle().fill(P.canopy).frame(width: 5, height: 5)
                        .opacity(Theme.Motion.reduce ? 0.7 : 0.3 + 0.7 * max(0, sin(time * 4 - Double(i) * 0.7)))
                }
            }
            Text("Looking at your screen").font(T.callout).foregroundStyle(P.ink2)
        }
        .accessibilityElement(children: .combine)
    }

    func stepRow(_ s: Step, time: Double) -> some View {
        HStack(spacing: 8) {
            StepGlyph(status: s.status, time: time).background(Circle().fill(P.surfaceSunken))
            Text(s.text).font(s.status == .active || s.status == .waiting ? T.headline : T.body)
                .foregroundStyle(s.status == .todo ? P.ink3 : P.ink).lineLimit(1)
                .help(s.error ?? "")
            Spacer()
            if s.status == .waiting {
                Text("Needs your OK").font(T.mono).foregroundStyle(P.hold)
            } else if s.totalMs > 0 {
                Text(String(format: "%.1f s", s.totalMs / 1000)).font(T.mono.monospacedDigit()).foregroundStyle(P.ink3)
            }
        }
        .frame(height: 24)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(s.status.rawValue), \(String(format: "%.1f", s.totalMs / 1000)) seconds\(s.error.map { ", \($0)" } ?? "")")
    }

    var recent: some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionHeader(text: "Recent", trailing: AnyView(Button("See all", action: openHistory).buttonStyle(LinkButton())))
            ForEach(state.recent) { t in
                HStack(spacing: 8) {
                    TaskGlyph(task: t)
                    Text(t.title).font(T.body).foregroundStyle(P.ink).lineLimit(1).truncationMode(.tail)
                    Spacer()
                    Text(ago(t.started)).font(T.caption).foregroundStyle(P.ink3).frame(width: 34, alignment: .trailing)
                }
                .frame(height: 26)
                .accessibilityElement(children: .combine)
                .accessibilityValue(t.historyStatus.label)
            }
        }
    }

    var footer: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: state.captureMode == .app ? "lock.fill" : "eye").font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(state.menuBarActivity.isActive ? P.canopy : P.ink3)
            VStack(alignment: .leading, spacing: 2) {
                Text(state.status == .connected ? state.sendingText : "Nothing is being sent")
                    .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                if let remote = state.connectedRemoteNote {
                    Text(remote).fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(T.caption).foregroundStyle(P.ink2)
            Spacer(minLength: 8)
            Button("Quit") { NSApp.terminate(nil) }.buttonStyle(LinkButton(color: P.ink3))
        }
        .accessibilityElement(children: .contain)
    }

    func elapsed(_ s: Double) -> String { String(format: "%d:%02d", Int(s) / 60, Int(s) % 60) }

    func ago(_ d: Date) -> String {
        let s = Date().timeIntervalSince(d)
        if s < 3600 { return "\(max(1, Int(s / 60))) m" }
        if s < 86400 { return "\(Int(s / 3600)) h" }
        let f = DateFormatter()
        f.dateFormat = "EEE"
        return f.string(from: d)
    }
}
