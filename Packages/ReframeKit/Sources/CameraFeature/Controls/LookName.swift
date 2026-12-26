import ReframeCore
import SwiftUI

/// The name of a look, large in the middle of the picture for a moment after a swipe.
struct LookName: View {
    let look: FilmLook
    let swipe: GuideModel.LookSwipe?
    let hold: DeviceHold

    private static let width: CGFloat = 220

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isShowing = false

    var body: some View {
        ZStack {
            if isShowing {
                VStack(spacing: 12) {
                    names
                    places
                }
                .padding(.vertical, 16)
                .background { Ground().clipShape(.rect(cornerRadius: 24)) }
                .transition(.opacity)
            }
        }
        .animation(.snappy(duration: 0.28), value: swipe)
        .animation(.easeOut(duration: 0.2), value: isShowing)
        .rotationEffect(.degrees(hold.contentRotation))
        .sensoryFeedback(.selection, trigger: swipe)
        .task(id: swipe) {
            guard swipe != nil else { return }
            isShowing = true
            try? await Task.sleep(for: .seconds(1.1))
            if !Task.isCancelled { isShowing = false }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// All of them in a row, so each one moves on in the direction of the finger.
    private var names: some View {
        let place = FilmLook.all.firstIndex(of: look) ?? 0
        return ZStack {
            ForEach(Array(FilmLook.all.enumerated()), id: \.element.id) { index, other in
                Text(other.name)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(.white)
                    .offset(x: reduceMotion ? 0 : CGFloat(index - place) * Self.width)
                    .opacity(index == place ? 1 : 0)
            }
        }
        .frame(width: Self.width)
        .clipped()
    }

    /// How many looks there are, and which one this is.
    private var places: some View {
        HStack(spacing: 7) {
            ForEach(FilmLook.all) { other in
                Circle()
                    .fill(.white.opacity(other == look ? 1 : 0.35))
                    .frame(width: 7, height: 7)
            }
        }
    }
}
