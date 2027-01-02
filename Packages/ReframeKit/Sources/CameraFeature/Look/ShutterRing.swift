import ReframeCore
import SwiftUI

/// The shutter button inside its ring of marks. The ring is the guide and the button always works.
struct ShutterRing: View {
    let guide: GuideModel
    let shotCount: Int
    let isCounting: Bool
    /// The share of the timer that is left.
    let timeLeft: Double?
    let isEnabled: Bool
    let action: @MainActor () -> Void

    /// While the timer runs nobody is guided. Whoever pressed is on the way to the others.
    private var state: GuidanceState { isCounting ? .nothing : guide.shownGuidance }

    var body: some View {
        let gauge = RingGauge(state: state)
        Button(action: action) {
            RingFace(
                state: state,
                symbol: symbol,
                turn: guide.hold.contentRotation,
                lineUps: guide.lineUps,
                showsMarks: guide.isGuiding,
                timeLeft: timeLeft
            )
            .contentShape(.circle)
        }
        .buttonStyle(ShutterPress())
        .disabled(!isEnabled)
        .sensoryFeedback(trigger: guide.lineUps) { _, _ in isCounting ? nil : .impact(weight: .medium, intensity: 0.9) }
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.7), trigger: shotCount)
        // Ticks that grow while getting closer, for eyes that are on the subject. None on the way back.
        .sensoryFeedback(trigger: Int(gauge.fill * 5)) { old, new in
            new > old && state.advice != nil
                ? .impact(flexibility: .soft, intensity: 0.3 + 0.6 * gauge.fill) : nil
        }
        .accessibilityLabel(isCounting ? "Stop the timer" : "Take photo")
        .accessibilityValue(guide.spokenLine ?? "")
        .accessibilityInputLabels(["Take photo", "Shutter", "Photo"])
        .accessibilityIdentifier("shutter")
    }

    private var symbol: String? {
        if isCounting { return "xmark" }
        if let straightening = guide.straightening {
            return straightening == .left ? "rotate.left" : "rotate.right"
        }
        return state.isAligned ? "checkmark" : state.advice?.move.symbol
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
