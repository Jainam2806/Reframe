import ReframeCore
import SwiftUI

/// What the ring and the button in it look like. The camera screen and the first screen share it.
struct RingFace: View {
    let state: GuidanceState
    let symbol: String?
    /// Clockwise degrees that make the arrow and the marks look upright.
    var turn = 0.0
    /// Goes up when the shot lines up, which plays the moment.
    var lineUps = 0
    var showsMarks = true
    /// The share of the timer that is left. The ring is a clock then, and not a guide.
    var timeLeft: Double?

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let diameter: CGFloat = 140
    private static let button: CGFloat = 94

    var body: some View {
        let gauge = timeLeft.map(RingGauge.init(timeLeft:)) ?? RingGauge(state: state)
        ZStack {
            halo
            if showsMarks || timeLeft != nil { marks(gauge) }
            face
            glyph
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .animation(reduceMotion ? nil : .settle, value: state.isAligned)
        .animation(.easeOut(duration: 0.15), value: gauge.heading)
    }

    /// The marks, and what they do in the moment everything is right: they snap inward and send one ring out.
    private func marks(_ gauge: RingGauge) -> some View {
        ZStack {
            // The signal colour is about the framing alone, so the time is in ink.
            RingMarks(
                fill: gauge.fill,
                heading: gauge.heading,
                turn: turn,
                lit: timeLeft == nil ? palette.signal : palette.ink
            )
            .animation(reduceMotion ? nil : .smooth(duration: timeLeft == nil ? 0.18 : 0.3), value: gauge.fill)
            // A new direction fades in. Sweeping there would point at everything in between.
            .id(Meaning(heading: gauge.heading, isClock: timeLeft != nil))
            .transition(.opacity)
        }
        .keyframeAnimator(initialValue: LockMotion(), trigger: lineUps) { [reduceMotion, palette] ring, motion in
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
                .rotationEffect(.degrees(turn))
                .responds(to: turn)
                .accessibilityHidden(true)
        }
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
        case .turnUpright: "rectangle.portrait.rotate"
        }
    }
}

/// What the lit marks stand for. Another meaning is another ring.
private struct Meaning: Hashable {
    let heading: Double?
    let isClock: Bool
}

/// The one place where guidance is allowed to bounce, together with the word.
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
    let lit: Tint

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
                context.stroke(placed, with: .color(Color(lit).opacity(strength)), style: style)
            }
        }
        .accessibilityHidden(true)
    }
}
