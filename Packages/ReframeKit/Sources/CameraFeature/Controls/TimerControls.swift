import ReframeCore
import SwiftUI

struct TimerButton: View {
    let setting: TimerSetting
    let hold: DeviceHold
    let action: () -> Void

    var body: some View {
        IconButton(title: "Timer", symbol: symbol, hold: hold, action: action)
            .accessibilityValue(setting.words)
            .accessibilityIdentifier("timer")
            .sensoryFeedback(.selection, trigger: setting)
    }

    private var symbol: String {
        switch setting {
        case .off: "timer"
        case .short: "3.circle.fill"
        case .long: "10.circle.fill"
        }
    }
}

extension TimerSetting {
    var words: String {
        switch self {
        case .off: "Timer off"
        case .short: "Timer 3 seconds"
        case .long: "Timer 10 seconds"
        }
    }
}

/// The seconds that are left, large enough to read from where people pose for a selfie, and above their faces.
struct CountdownView: View {
    let timer: SelfTimer
    let hold: DeviceHold

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { space in
            let place = hold.toScreen(FramePoint(x: 0.5, y: 0.16))
            if let left = timer.secondsLeft {
                digits(left).position(x: place.x * space.size.width, y: place.y * space.size.height)
            }
        }
        .allowsHitTesting(false)
        // The seconds are counted aloud.
        .accessibilityHidden(true)
    }

    private func digits(_ left: Int) -> some View {
        VStack(spacing: 0) {
            Text("\(left)")
                .font(.system(size: 110, weight: .bold, design: .rounded).monospacedDigit())
                .contentTransition(reduceMotion ? .opacity : .numericText(countsDown: true))
                .animation(.snappy(duration: 0.25), value: left)
            if let said = timer.said {
                Text(said.words).font(.title.bold()).multilineTextAlignment(.center)
            }
        }
        .foregroundStyle(.white)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .padding(.horizontal, 22)
        // People read it from ten steps away, often with snow or a white wall behind it.
        .background { Ground().clipShape(.rect(cornerRadius: 36)) }
        .fixedSize()
        .rotationEffect(.degrees(hold.contentRotation))
    }
}
