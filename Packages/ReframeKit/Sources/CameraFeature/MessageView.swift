import SwiftUI

/// One message in the middle of the screen, with at most one thing to do.
struct MessageView: View {
    let message: PhaseMessage
    let action: (PhaseMessage.Action) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: message.symbol)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.tint)
                    .padding(.bottom, 8)
                    .accessibilityHidden(true)
                Text(message.title)
                    .font(.title2.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                Text(message.detail)
                    .foregroundStyle(.secondary)
                if let button = message.button {
                    Button(button.label) { action(button.action) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .foregroundStyle(.black)
                        .padding(.top, 16)
                }
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: 420)
        }
        .defaultScrollAnchor(.center)
        .scrollBounceBehavior(.basedOnSize)
    }
}
