import ReframeCore
import SwiftUI
import UIKit

/// Asks for one tip about light or background.
struct TipButton: View {
    let model: TipModel
    let hold: DeviceHold
    let side: CameraSide

    var body: some View {
        IconButton(title: "Tip", symbol: "lightbulb", hold: hold) {
            model.goesAway = !UIAccessibility.isVoiceOverRunning
            model.ask(hold: hold, side: side)
        }
        .symbolEffect(.pulse, isActive: model.state == .thinking)
        .accessibilityValue(model.state == .thinking ? Text("Thinking") : Text(verbatim: ""))
        .accessibilityHint("Says one thing about the light or the background")
        .accessibilityIdentifier("tip-button")
    }
}

/// The tip at the lower edge of the picture, where it covers no face. It leaves by itself, or with a tap.
struct TipCard: View {
    let model: TipModel
    let hold: DeviceHold

    var body: some View {
        GeometryReader { space in
            if let words {
                let isTurned = hold.isLandscape
                Button {
                    model.dismiss()
                } label: {
                    Label(words, systemImage: symbol)
                        .font(.callout.weight(.medium))
                        .multilineTextAlignment(.leading)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background { Ground().clipShape(.rect(cornerRadius: 18)) }
                }
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityIdentifier("tip")
                .frame(maxWidth: (isTurned ? space.size.height : space.size.width) - 40)
                .rotationEffect(.degrees(hold.contentRotation))
                .position(place(in: space.size))
                .transition(.opacity)
                .onAppear { AccessibilityNotification.Announcement(words).post() }
            }
        }
        .responds(to: model.state)
    }

    /// The edge that is at the bottom for the person.
    private func place(in size: CGSize) -> CGPoint {
        let inset = 48.0
        return switch hold {
        case .portrait: CGPoint(x: size.width / 2, y: size.height - inset - 56)
        case .upsideDown: CGPoint(x: size.width / 2, y: inset)
        case .landscapeLeft: CGPoint(x: inset, y: size.height / 2)
        case .landscapeRight: CGPoint(x: size.width - inset, y: size.height / 2)
        }
    }

    private var words: String? {
        switch model.state {
        case .idle, .thinking: nil
        case .shown(let tip, let side): tip.words(for: side)
        case .none: "No tip this time. Try again."
        }
    }

    private var symbol: String {
        if case .shown(let tip, _) = model.state { tip.symbol } else { "lightbulb.slash" }
    }
}

extension TipModel {
    /// True while there is something to read on the picture.
    var isShowing: Bool { state != .idle && state != .thinking }
}
