import ReframeCore
import SwiftUI

/// One message in the middle of the screen, with at most one thing to do.
struct MessageView: View {
    let message: PhaseMessage
    let action: (PhaseMessage.Action) -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                Image(systemName: message.symbol)
                    .font(.system(size: 44, weight: .light))
                    .foregroundStyle(.tint)
                    .padding(.bottom, 8)
                    .accessibilityHidden(true)
                Text(message.title)
                    .font(.title2.bold())
                    .foregroundStyle(Color(palette.ink))
                    .accessibilityAddTraits(.isHeader)
                Text(message.detail)
                    .foregroundStyle(Color(palette.quietInk))
                if let button = message.button {
                    Button(button.label) { action(button.action) }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .foregroundStyle(Color(palette.onSignal))
                        .padding(.top, 16)
                }
            }
            .multilineTextAlignment(.center)
            .padding(32)
            .frame(maxWidth: 420)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Covers a slow start. A normal one is over before anything shows.
struct StartingView: View {
    let retry: () -> Void

    @State private var isSlow = false
    @State private var isStuck = false

    var body: some View {
        VStack(spacing: 20) {
            if isSlow {
                ProgressView("Starting the camera")
            }
            if isStuck {
                Button("Try again", action: retry)
                    .buttonStyle(.bordered)
            }
        }
        .task {
            try? await Task.sleep(for: .seconds(0.7))
            guard !Task.isCancelled else { return }
            isSlow = true
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            isStuck = true
        }
    }
}
