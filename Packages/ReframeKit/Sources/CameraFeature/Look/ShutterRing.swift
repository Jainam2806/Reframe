import ReframeCore
import SwiftUI

/// The shutter button inside its ring of marks. The ring is the guide and the button always works.
struct ShutterRing: View {
    let guide: GuideModel
    let shotCount: Int
    let isCounting: Bool
    let isEnabled: Bool
    let action: @MainActor () -> Void

    private var state: GuidanceState { guide.shownGuidance }

    var body: some View {
        let gauge = RingGauge(state: state)
        Button(action: action) {
            RingFace(
                state: state,
                symbol: symbol,
                turn: guide.hold.contentRotation,
                lineUps: guide.lineUps,
                showsMarks: guide.preferences.showsGuidance
            )
            .contentShape(.circle)
        }
        .buttonStyle(ShutterPress())
        .disabled(!isEnabled)
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.9), trigger: guide.lineUps)
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.7), trigger: shotCount)
        // Light ticks while getting closer, for eyes that are on the subject. None on the way back.
        .sensoryFeedback(trigger: Int(gauge.fill * 5)) { old, new in
            new > old && state.advice != nil && old > 0 ? .selection : nil
        }
        .accessibilityLabel(isCounting ? "Stop the timer" : "Take photo")
        .accessibilityValue(guide.spokenLine ?? "")
        .accessibilityInputLabels(["Take photo", "Shutter", "Photo"])
        .accessibilityIdentifier("shutter")
    }

    private var symbol: String? {
        if isCounting { return "xmark" }
        if let straightening = guide.straightening {
            return straightening == .turnLeft ? "rotate.left" : "rotate.right"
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
