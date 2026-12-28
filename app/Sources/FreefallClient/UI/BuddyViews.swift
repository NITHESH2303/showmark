import AppKit
import FreefallCore
import SwiftUI

/// The mark: a pen nib in a 28 pt box, writing at (3, 3), which is the
/// hotspot. It draws on the screen, so it looks like something that draws.
public struct NibShape: Shape {
    public init() {}
    /// A point `along` the nib from its tip and `out` to one side.
    static func at(_ along: CGFloat, _ out: CGFloat, in rect: CGRect) -> CGPoint {
        let k = rect.width / 28, r = CGFloat(0.5).squareRoot()
        return CGPoint(x: rect.minX + (3 + (along + out) * r) * k, y: rect.minY + (3 + (along - out) * r) * k)
    }
    public func path(in rect: CGRect) -> Path {
        func p(_ s: CGFloat, _ w: CGFloat) -> CGPoint { Self.at(s, w, in: rect) }
        var path = Path()
        path.move(to: p(0, 0))
        path.addCurve(to: p(16, 8.6), control1: p(6, 1.4), control2: p(12, 5.6))
        path.addCurve(to: p(23.6, 5.4), control1: p(18.8, 10.6), control2: p(22, 8.4))
        path.addCurve(to: p(23.6, -5.4), control1: p(25.4, 2), control2: p(25.4, -2))
        path.addCurve(to: p(16, -8.6), control1: p(22, -8.4), control2: p(18.8, -10.6))
        path.addCurve(to: p(0, 0), control1: p(12, -5.6), control2: p(6, -1.4))
        path.closeSubpath()
        return path
    }
}

/// The nib's slit and breather hole, cut out in white.
public struct NibSlit: Shape {
    public init() {}
    public func path(in rect: CGRect) -> Path {
        let k = rect.width / 28, a = NibShape.at(1.5, 0, in: rect), c = NibShape.at(14, 0, in: rect)
        var line = Path()
        line.move(to: a)
        line.addLine(to: c)
        var path = line.strokedPath(StrokeStyle(lineWidth: 1 * k, lineCap: .round))
        path.addEllipse(in: CGRect(x: c.x - 1.9 * k, y: c.y - 1.9 * k, width: 3.8 * k, height: 3.8 * k))
        return path
    }
}

/// Inner glyph: pause bars, check or "!".
struct BuddyGlyph: View {
    let state: BuddyState
    var body: some View {
        Group {
            switch state {
            case .paused, .waiting:
                HStack(spacing: 2.2) {
                    RoundedRectangle(cornerRadius: 0.8).frame(width: 2.2, height: 7)
                    RoundedRectangle(cornerRadius: 0.8).frame(width: 2.2, height: 7)
                }
            case .error:
                Text("!").font(.system(size: 10, weight: .heavy))
            case .done:
                Image(systemName: "checkmark").font(.system(size: 7.5, weight: .heavy))
            default:
                EmptyView()
            }
        }
        .foregroundStyle(.white)
        .position(x: 16, y: 16)
        .transition(.scale.combined(with: .opacity))
    }
}

/// The companion body with its state effects. 28 x 28, tip at (3, 3).
public struct BuddyView: View {
    public let state: BuddyState
    public var micLevel: Double = 0
    public var time: Double = 0
    public var breath: Double = 0
    public var burst: Double? = nil  // seconds since a done burst started

    public init(state: BuddyState, micLevel: Double = 0, time: Double = 0, breath: Double = 0, burst: Double? = nil) {
        self.state = state
        self.micLevel = micLevel
        self.time = time
        self.breath = breath
        self.burst = burst
    }

    var glow: (Color, CGFloat, CGFloat) {
        switch state {
        case .waiting, .paused: return (Theme.Palette.hold.opacity(0.45), 7, 4)
        case .error: return (Theme.Palette.cutaway.opacity(0.4), 6, 4)
        case .working: return (Theme.Palette.canopy.opacity(0.55), 10, 6)
        default: return (Theme.Palette.canopy.opacity(0.40), 6, 4)
        }
    }

    public var body: some View {
        let reduce = Theme.Motion.reduce
        ZStack {
            if state == .listening {
                let lv = micLevel
                Circle().stroke(Theme.Palette.canopy, lineWidth: 1.6)
                    .frame(width: 22, height: 22)
                    .scaleEffect(reduce ? 1.3 : 1 + lv * 0.9)
                    .opacity(reduce ? 0.2 + lv * 0.5 : 0.55)
                    .position(x: 16, y: 16)
                if !reduce {
                    Circle().stroke(Theme.Palette.canopy, lineWidth: 1.2)
                        .frame(width: 22, height: 22)
                        .scaleEffect(1.3 + lv * 1.3)
                        .opacity(0.22)
                        .position(x: 16, y: 16)
                }
            }
            if let b = burst, b < 0.6 {
                Circle().stroke(Theme.Palette.landed, lineWidth: 2)
                    .frame(width: 22, height: 22)
                    .scaleEffect(0.6 + 1.6 * (b / 0.6))
                    .opacity(0.5 * (1 - b / 0.6))
                    .position(x: 16, y: 16)
            }
            // Two stacked fills so state colour crossfades instead of interpolating gradients.
            NibShape().fill(Theme.Gradient.body(for: .idle)).opacity(state.usesCanopy ? 1 : 0)
            NibShape().fill(Theme.Gradient.body(for: state)).opacity(state.usesCanopy ? 0 : 1)
            if state == .thinking {
                ShimmerBand(time: time).frame(width: 28, height: 28).clipped().mask(NibShape())
            }
            if !state.hasGlyph { NibSlit().fill(.white.opacity(0.95)) }
            if Theme.Accessibility.increaseContrast {
                NibShape().stroke(Theme.Palette.ink.opacity(0.6), lineWidth: 2.6)
            }
            NibShape().stroke(.white.opacity(0.95), lineWidth: 1.6)
            BuddyGlyph(state: state)
        }
        .frame(width: 28, height: 28)
        .compositingGroup()
        .shadow(color: glow.0, radius: glow.1, y: glow.2)
        .scaleEffect(1 + 0.035 * breath, anchor: UnitPoint(x: 16 / 28, y: 16 / 28))
        .offset(y: -1.5 * breath)
        .animation(.easeInOut(duration: Theme.Duration.fast), value: state)
        .accessibilityHidden(true)
    }
}

extension BuddyState {
    /// These states show a symbol where the nib's slit would be.
    var hasGlyph: Bool { [.paused, .waiting, .error, .done].contains(self) }
    var usesCanopy: Bool { !(self == .waiting || self == .paused || self == .error) }
}

/// A light band sweeping across at 115 degrees every 1.1 s.
struct ShimmerBand: View {
    let time: Double
    var body: some View {
        let phase: Double = time.truncatingRemainder(dividingBy: 1.1) / 1.1
        let colors: [Color] = [Color.clear, Color.white.opacity(0.8), Theme.Palette.sky.opacity(0.5), Color.clear]
        let x: CGFloat = -24 + 48 * CGFloat(phase)
        return LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
            .frame(width: 14, height: 48)
            .rotationEffect(.degrees(25))
            .offset(x: x)
            .frame(width: 28, height: 28)
    }
}

/// Capsule under the buddy: state dot, word, stop button.
public struct LabelPill: View {
    public let state: BuddyState
    public let text: String
    public var time: Double = 0
    public var onStop: () -> Void
    /// At least this wide, Stop kept at the trailing edge (BuddyModel.holdWidth).
    public var minWidth: CGFloat?

    public init(state: BuddyState, text: String, time: Double = 0, minWidth: CGFloat? = nil, onStop: @escaping () -> Void) {
        self.state = state
        self.text = text
        self.time = time
        self.minWidth = minWidth
        self.onStop = onStop
    }

    public var body: some View {
        HStack(spacing: 7) {
            Circle().fill(state.dot).frame(width: 6, height: 6)
                .opacity(state == .listening ? 0.55 + 0.45 * cos(2 * .pi * time / 1.2) : 1)
            labelText
                .accessibilityLabel("\(Brand.name), \(text)")
            // The word, not only an icon: the way out is obvious (Esc twice
            // does the same through onStop).
            Button(action: onStop) {
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 1.5).fill(Theme.Palette.ink).frame(width: 7, height: 7)
                    Text("Stop").font(Theme.Typography.label).foregroundStyle(Theme.Palette.ink)
                }
                .padding(.horizontal, 8)
                .frame(minWidth: Self.stopHit, minHeight: Self.stopHit)
                .background(Capsule().fill(Theme.Palette.ink.opacity(0.10)))
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop \(Brand.name)")
            .background(GeometryReader { g in
                Color.clear.preference(key: StopFrameKey.self, value: g.frame(in: .named("overlay")))
            })
        }
        // Its own size always: a held width never squeezes "Stop" to "St…".
        .fixedSize()
        .padding(.leading, 10)
        .padding(.trailing, 2)
        .frame(minWidth: minWidth, alignment: .trailing)
        .frame(height: Self.stopHit + 4)
        .floatingSurface(Capsule(), material: .ultraThinMaterial)
        .fixedSize()
        .accessibilityElement(children: .contain)
    }

    /// The Stop button's hit area, points.
    public static let stopHit: CGFloat = 24

    @ViewBuilder var labelText: some View {
        let t = Text(text).font(Theme.Typography.label).foregroundStyle(Theme.Palette.ink)
        if state == .thinking && !Theme.Motion.reduce {
            let phase = time.truncatingRemainder(dividingBy: 1.1) / 1.1
            t.overlay(
                LinearGradient(stops: [.init(color: .clear, location: max(0, phase - 0.25)),
                                       .init(color: Theme.Palette.sky, location: phase),
                                       .init(color: .clear, location: min(1, phase + 0.25))],
                               startPoint: .leading, endPoint: .trailing)
                    .mask(t)
            )
        } else {
            t.contentTransition(.interpolate)
        }
    }
}

/// Countdown ring + summary + Cancel / Now. Replaces the label pill.
public struct ConfirmPill: View {
    public let summary: String
    public let remaining: Double
    public let total: Double
    public var hovering = false
    public var button = "Now"
    public var takesReturn = false
    /// Whether a click on Now counts yet (`BuddyModel.Confirm.armed`); Now
    /// is dimmed until then. It still takes the click, so an ignored one is
    /// logged.
    public var armed = true
    public var onApprove: (BuddyModel.ConfirmSource) -> Void
    public var onCancel: () -> Void

    public init(summary: String, remaining: Double, total: Double, hovering: Bool = false,
                button: String = "Now", takesReturn: Bool = false, armed: Bool = true,
                onApprove: @escaping (BuddyModel.ConfirmSource) -> Void, onCancel: @escaping () -> Void)
    {
        self.summary = summary
        self.remaining = remaining
        self.total = total
        self.hovering = hovering
        self.button = button
        self.takesReturn = takesReturn
        self.armed = armed
        self.onApprove = onApprove
        self.onCancel = onCancel
    }

    public var body: some View {
        let secs = Int(remaining.rounded(.up))
        HStack(spacing: 8) {
            ZStack {
                Circle().stroke(hovering ? Theme.Palette.hold.opacity(0.2) : Theme.Palette.ink.opacity(0.12), lineWidth: 2.2)
                Circle().trim(from: 0, to: total > 0 ? remaining / total : 0)
                    .stroke(Theme.Palette.hold, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(secs)").font(Theme.Typography.monoStrong).foregroundStyle(Theme.Palette.ink)
            }
            .frame(width: 22, height: 22)
            Text(summary).font(Theme.Typography.label).foregroundStyle(Theme.Palette.ink).lineLimit(1)
            Rectangle().fill(Theme.Palette.hairlineStrong).frame(width: 0.5, height: 18)
            Button("Cancel", action: onCancel)
                .buttonStyle(PillTextButton(color: Theme.Palette.ink, filled: true))
                .keyboardShortcut(.cancelAction)
            // No Return shortcut: a Return still on its way from the agent's
            // own typed line must never approve. Esc still cancels.
            Button(takesReturn ? "\(button) \u{23CE}" : button) { onApprove(Self.buttonSource()) }
                .buttonStyle(PillTextButton(color: Theme.Palette.canopy, filled: false))
                .opacity(armed ? 1 : 0.4)
        }
        .padding(.leading, 6)
        .padding(.trailing, 6)
        .frame(height: 34)
        .floatingSurface(Capsule(), material: .ultraThinMaterial)
        .fixedSize()
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(Brand.name) asks: \(summary). Not done unless you choose \(button) within \(secs) seconds")
        .accessibilityAction(named: "Cancel", onCancel)
        .accessibilityAction(named: "Do it now") { onApprove(.accessibility) }
    }

    /// A click, or a key on the focused button (full keyboard access).
    static func buttonSource() -> BuddyModel.ConfirmSource {
        switch (NSApp as NSApplication?)?.currentEvent?.type {
        case .keyDown?, .keyUp?: return .key
        default: return .click
        }
    }
}

struct PillTextButton: ButtonStyle {
    let color: Color
    let filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typography.label)
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .frame(height: 22)
            .background(Capsule().fill(filled ? Theme.Palette.ink.opacity(configuration.isPressed ? 0.14 : 0.07) : .clear))
            .contentShape(Capsule())
    }
}

/// Rounded bubble with a tail toward the buddy.
public struct BubbleShape: Shape {
    public var tailOnLeft: Bool
    public func path(in r: CGRect) -> Path {
        let tail: CGFloat = 8
        let rect = CGRect(x: tailOnLeft ? r.minX + tail : r.minX, y: r.minY, width: r.width - tail, height: r.height)
        var p = Path(roundedRect: rect, cornerRadius: min(Theme.Radius.bubble, rect.height / 2), style: .continuous)
        let cy = r.midY
        if tailOnLeft {
            p.move(to: CGPoint(x: rect.minX + 1, y: cy - 5))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: cy), control: CGPoint(x: rect.minX - 2, y: cy - 1))
            p.addQuadCurve(to: CGPoint(x: rect.minX + 1, y: cy + 5), control: CGPoint(x: rect.minX - 2, y: cy + 1))
        } else {
            p.move(to: CGPoint(x: rect.maxX - 1, y: cy - 5))
            p.addQuadCurve(to: CGPoint(x: r.maxX, y: cy), control: CGPoint(x: rect.maxX + 2, y: cy - 1))
            p.addQuadCurve(to: CGPoint(x: rect.maxX - 1, y: cy + 5), control: CGPoint(x: rect.maxX + 2, y: cy + 1))
        }
        return p
    }
}

public struct SpeechBubble: View {
    public let bubble: BuddyModel.Bubble
    public let time: Double
    public let tailOnLeft: Bool

    public var body: some View {
        let shown = String(bubble.text.prefix(bubble.visible(at: time)))
        HStack(spacing: 1) {
            Text(shown)
                .font(Theme.Typography.bubble)
                .foregroundStyle(bubble.style == .transcript ? Theme.Palette.ink2 : Theme.Palette.ink)
            if bubble.style == .transcript {
                Rectangle().fill(Theme.Palette.canopy).frame(width: 1.5, height: 15)
                    .opacity(time.truncatingRemainder(dividingBy: 1) < 0.5 ? 1 : 0)
            }
        }
        .lineLimit(4)
        .frame(maxWidth: 240 - 24, alignment: .leading)
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 9)
        .padding(.leading, 12 + (tailOnLeft ? 8 : 0))
        .padding(.trailing, 12 + (tailOnLeft ? 0 : 8))
        .floatingSurface(BubbleShape(tailOnLeft: tailOnLeft), material: .regularMaterial)
        .opacity(bubble.opacity(at: time))
        .offset(y: -4 * (1 - bubble.opacity(at: time)))
        .accessibilityHidden(true)
    }
}
