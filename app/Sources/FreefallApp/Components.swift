import FreefallClient
import FreefallCore
import SwiftUI

typealias P = Theme.Palette
typealias T = Theme.Typography

/// The nib as a brand mark.
struct BrandMark: View {
    var size: CGFloat = 16
    var body: some View {
        ZStack {
            NibShape().fill(Theme.Gradient.body(for: .idle))
            NibSlit().fill(P.surface)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

struct Keycap: View {
    let text: String
    var lit = false
    var body: some View {
        Text(text)
            .font(T.mono)
            .foregroundStyle(P.ink2)
            .padding(.horizontal, 6)
            .frame(height: 20)
            .background(RoundedRectangle(cornerRadius: 5).fill(P.surface))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(lit ? P.canopy : P.hairlineStrong, lineWidth: lit ? 1.5 : 0.5))
    }
}

/// What the app may do, as one quiet menu. Explaining is the everyday choice;
/// the rest is a click away instead of always on show.
struct ModeMenu: View {
    @Binding var mode: InputMode
    var driveAllowed: Bool
    var body: some View {
        Menu {
            ForEach(InputMode.menuOrder, id: \.self) { m in
                Button { mode = m } label: {
                    Label(m.title, systemImage: mode == m ? "checkmark" : m.symbol)
                    Text(m.note)
                }
                .disabled(m == .drive && !driveAllowed)
            }
            if !driveAllowed { Text("Turn on \u{201C}\(InputMode.drive.title)\u{201D} in Settings > Safety first") }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: mode.symbol).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(P.canopy)
                Text(mode.title).font(T.label).foregroundStyle(P.ink)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold)).foregroundStyle(P.ink3)
            }
            .padding(.horizontal, 9).frame(height: 24)
            .background(Capsule().fill(P.surfaceSunken))
            .contentShape(Capsule())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(mode.note)
        .accessibilityLabel("Mode: \(mode.title)")
    }
}

/// A finished question or task at a glance. Stopping one is a choice, not a
/// failure, so it is grey, not red.
struct TaskGlyph: View {
    let task: TaskRecord
    var body: some View {
        let status = task.historyStatus
        if status.glyph != .failed { StepGlyph(status: status.glyph) } else {
            Image(systemName: "minus").font(.system(size: 7.5, weight: .bold)).foregroundStyle(P.ink3)
                .frame(width: 16, height: 16).background(Circle().fill(P.ink.opacity(0.07)))
                .accessibilityLabel(status.label)
        }
    }
}

extension AppState {
    /// The mode pickers' binding: a change there is the user's pick (chooseMode).
    var modePick: Binding<InputMode> {
        Binding(get: { self.mode }, set: { self.chooseMode($0) })
    }
}

extension InputMode {
    static let menuOrder: [InputMode] = [.guide, .background, .drive, .dryRun]
    var symbol: String {
        switch self {
        case .dryRun: return "eye"
        case .background: return "wand.and.rays"
        case .drive: return "cursorarrow"
        case .guide: return "pencil.tip"
        }
    }
    var title: String {
        switch self {
        case .dryRun: return "Practice run"
        case .background: return "Do it for me (Beta)"
        case .drive: return "Use my mouse"
        case .guide: return "Explain"
        }
    }
    var note: String {
        switch self {
        case .dryRun: return "Shows what it would do. Clicks nothing."
        case .background: return "Works in your apps while your own pointer stays free."
        case .drive: return "Uses your real mouse and keyboard. Move to take over."
        case .guide: return "Answers and draws on your screen. Never clicks."
        }
    }
}

/// 16 pt status glyph for a step or task.
struct StepGlyph: View {
    let status: Step.Status
    var time: Double = 0
    var body: some View {
        ZStack {
            switch status {
            case .done:
                Circle().fill(P.canopySoft)
                Image(systemName: "checkmark").font(.system(size: 7.5, weight: .bold)).foregroundStyle(P.canopy)
            case .active:
                Circle().fill(P.canopySoft)
                Circle().fill(P.canopy).frame(width: 6, height: 6)
                    .opacity(Theme.Motion.reduce ? 1 : 0.5 + 0.5 * cos(time * 4))
            case .waiting:
                Circle().stroke(P.hold, lineWidth: 2).padding(2)
            case .todo:
                Circle().stroke(P.ink3, lineWidth: 1).padding(1.5)
            case .failed:
                Circle().fill(P.cutaway.opacity(0.14))
                Image(systemName: "xmark").font(.system(size: 7, weight: .bold)).foregroundStyle(P.cutaway)
            }
        }
        .frame(width: 16, height: 16)
        .accessibilityHidden(true)
    }
}

struct SectionHeader: View {
    let text: String
    var trailing: AnyView? = nil
    var body: some View {
        HStack {
            Text(text).font(T.caption).foregroundStyle(P.ink3)
            Spacer()
            trailing
        }
    }
}

struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.button)
                .fill(LinearGradient(colors: [P.canopyHi, configuration.isPressed ? P.canopyDeep : P.canopy], startPoint: .top, endPoint: .bottom)))
            .shadow(color: P.canopy.opacity(0.35), radius: 4, y: 2)
    }
}

struct SecondaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(P.ink)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.button).fill(P.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.button).stroke(P.hairlineStrong, lineWidth: 0.5))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct LinkButton: ButtonStyle {
    var color: Color = P.ink2
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(T.callout).foregroundStyle(color).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Switch tinted Canopy in every window state (the system switch greys out
/// in inactive windows, which reads as "off").
struct CanopySwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Spacer()
            Button { configuration.isOn.toggle() } label: {
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? P.canopy : P.ink.opacity(0.12)).frame(width: 32, height: 19)
                    Circle().fill(.white).shadow(color: .black.opacity(0.2), radius: 1, y: 0.5).frame(width: 17, height: 17).padding(1)
                }
                .animation(Theme.Motion.snappy, value: configuration.isOn)
            }
            .buttonStyle(.plain)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}

struct FormHeader: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(T.caption).foregroundStyle(P.ink3) }
}

func formatDuration(_ s: Double) -> String {
    if s < 10 { return String(format: "%.1f s", s) }
    if s < 60 { return String(format: "%.0f s", s) }
    if s < 3600 { return String(format: "%.0f min", s / 60) }
    return String(format: "%.0f h", s / 3600)
}
