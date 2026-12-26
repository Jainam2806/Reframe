import ReframeCore
import SwiftUI

/// The shutter button inside its ring of marks. The ring is the guide and the button always works.
struct ShutterRing: View {
    let guide: GuideModel
    let shotCount: Int
    let isEnabled: Bool
    let action: @MainActor () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let diameter: CGFloat = 140
    private static let button: CGFloat = 94

    private var state: GuidanceState { guide.shownGuidance }

    var body: some View {
        let gauge = RingGauge(state: state)
        Button(action: action) {
            ZStack {
                halo
                if guide.preferences.showsGuidance { marks(gauge) }
                face
                glyph
            }
            .frame(width: Self.diameter, height: Self.diameter)
            .contentShape(.circle)
        }
        .buttonStyle(ShutterPress())
        .disabled(!isEnabled)
        .animation(reduceMotion ? nil : .settle, value: state.isAligned)
        .animation(.easeOut(duration: 0.15), value: gauge.heading)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.9), trigger: guide.lineUps)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.7), trigger: shotCount)
        // Light ticks while getting closer, for eyes that are on the subject. None on the way back.
        .sensoryFeedback(trigger: Int(gauge.fill * 5)) { old, new in
            new > old && state.advice != nil && old > 0 ? .selection : nil
        }
        .accessibilityLabel("Take photo")
        .accessibilityValue(guide.spokenLine ?? "")
        .accessibilityInputLabels(["Take photo", "Shutter", "Photo"])
        .accessibilityIdentifier("shutter")
    }

    /// The marks, and what they do in the moment everything is right: they snap inward and send one ring out.
    private func marks(_ gauge: RingGauge) -> some View {
        ZStack {
            RingMarks(fill: gauge.fill, heading: gauge.heading, turn: guide.hold.contentRotation)
                .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: gauge.fill)
                // A new direction fades in. Sweeping there would point at everything in between.
                .id(gauge.heading)
                .transition(.opacity)
        }
        .keyframeAnimator(initialValue: LockMotion(), trigger: guide.lineUps) { [reduceMotion, palette] ring, motion in
            ring
                .scaleEffect(reduceMotion ? 1 : 1 - motion.push)
                .background {
                    if !reduceMotion, motion.wave > 0 {
                        Circle()
                            .stroke(Color(palette.signal), lineWidth: 3)
                            .scaleEffect(1 + motion.wave * 0.35)
                            .opacity(1 - motion.wave)
                    }
                }
        } keyframes: { _ in
            KeyframeTrack(\.push) {
                CubicKeyframe(0.07, duration: 0.12)
                SpringKeyframe(0, duration: 0.3, spring: Spring(duration: 0.3, bounce: 0.25))
            }
            KeyframeTrack(\.wave) {
                LinearKeyframe(0.01, duration: 0.1)
                CubicKeyframe(1, duration: 0.4)
                MoveKeyframe(0)
            }
        }
    }

    private var halo: some View {
        Circle()
            .fill(Color(palette.signal).opacity(state.isAligned ? 0.16 : 0))
            .scaleEffect(state.isAligned && !reduceMotion ? 1.12 : 1)
    }

    /// Lit from above like a real button, so it looks like something to press.
    private var face: some View {
        Circle()
            .fill(
                Color(state.isAligned ? palette.signal : palette.ink).gradient
                    .shadow(.inner(color: .white.opacity(0.7), radius: 1, y: 1))
                    .shadow(.inner(color: .black.opacity(0.22), radius: 4, y: -3))
            )
            .frame(width: Self.button, height: Self.button)
            .shadow(color: .black.opacity(0.5), radius: 3, y: 2)
    }

    @ViewBuilder private var glyph: some View {
        if let symbol {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Color(palette.onSignal))
                .contentTransition(.symbolEffect(.replace))
                .rotationEffect(.degrees(guide.hold.contentRotation))
                .responds(to: guide.hold)
                .accessibilityHidden(true)
        }
    }

    private var symbol: String? {
        if let straightening = guide.straightening {
            return straightening == .turnLeft ? "rotate.left" : "rotate.right"
        }
        return state.isAligned ? "checkmark" : state.advice?.move.symbol
    }
}

extension Move {
    /// Arrows with one head are for aiming. Two heads are about size.
    var symbol: String {
        switch self {
        case .turnLeft: "arrow.left"
        case .turnRight: "arrow.right"
        case .tiltUp: "arrow.up"
        case .tiltDown: "arrow.down"
        case .comeCloser: "arrow.up.left.and.arrow.down.right"
        case .zoomIn: "plus.magnifyingglass"
        case .zoomOut: "minus.magnifyingglass"
        case .stepBack: "arrow.down.right.and.arrow.up.left"
        case .turnSideways: "rectangle.landscape.rotate"
        }
    }
}

/// The one place where guidance is allowed to bounce.
private struct LockMotion {
    /// How far the marks move inward, as a share of the ring.
    var push = 0.0
    /// How far the ring that spreads out has come, from 0 to 1.
    var wave = 0.0
}

/// The marks. They get longer and brighter as the light reaches them.
private struct RingMarks: View, @MainActor Animatable {
    var fill: Double
    let heading: Double?
    let turn: Double

    @Environment(\.palette) private var palette
    @Environment(\.colorSchemeContrast) private var contrast

    var animatableData: Double {
        get { fill }
        set { fill = newValue }
    }

    var body: some View {
        let gauge = RingGauge(heading: heading, fill: fill)
        Canvas { context, size in
            let centre = CGPoint(x: size.width / 2, y: size.height / 2)
            for mark in 0..<RingGauge.count {
                let strength = gauge.strength(of: mark)
                let angle = Angle.degrees(Double(mark) / Double(RingGauge.count) * 360 + turn)
                var line = Path()
                line.move(to: CGPoint(x: 0, y: -size.height / 2 + 2))
                line.addLine(to: CGPoint(x: 0, y: -size.height / 2 + 10 + 5 * strength))
                let placed = line.applying(
                    CGAffineTransform(translationX: centre.x, y: centre.y).rotated(by: angle.radians)
                )
                let style = StrokeStyle(lineWidth: 3, lineCap: .round)
                let unlit = Color(palette.ink).opacity((contrast == .increased ? 0.5 : 0.28) * (1 - strength))
                context.stroke(placed, with: .color(unlit), style: style)
                context.stroke(placed, with: .color(Color(palette.signal).opacity(strength)), style: style)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Gives under the thumb like a real shutter.
private struct ShutterPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .opacity(!isEnabled ? 0.45 : configuration.isPressed && reduceMotion ? 0.7 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
            .animation(.easeOut(duration: 0.15), value: isEnabled)
    }
}
