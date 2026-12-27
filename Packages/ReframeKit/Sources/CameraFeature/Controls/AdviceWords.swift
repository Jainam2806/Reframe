import ReframeCore
import SwiftUI

/// The words next to the shutter. A tap zooms when the zoom can do what they say, and otherwise tells why.
struct AdviceWords: View {
    let guide: GuideModel
    let shooting: ShootingModel
    let caption: String?

    @Environment(\.palette) private var palette

    var body: some View {
        if let caption, let fix = guide.sizeFix, shooting.canTakeIn(fix.share) {
            Button {
                Task { await shooting.takeIn(fix.share, from: fix.zoom) }
            } label: {
                Label(caption, systemImage: fix.share < 1 ? "plus.magnifyingglass" : "minus.magnifyingglass")
                    .padding(.horizontal, 14)
                    .overlay { Capsule().stroke(Color(palette.ink).opacity(0.5), lineWidth: 1.5) }
                    // The words keep their height, and the finger still gets a comfortable target.
                    .contentShape(.rect.inset(by: -8))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Zooms for you")
            .accessibilityIdentifier("caption")
        } else if let caption, guide.reason != nil {
            // VoiceOver reads the new words by itself, because they are the button's own.
            Button {
                guide.explain()
            } label: {
                Text(caption).contentTransition(.opacity).contentShape(.rect.inset(by: -8))
            }
            .buttonStyle(.plain)
            .accessibilityHint(guide.shownReason == nil ? "Says why" : "")
            .accessibilityIdentifier("caption")
        } else {
            // Without words this only keeps the place free, and is nothing to point at.
            Text(caption ?? " ")
                .contentTransition(.opacity)
                .accessibilityIdentifier(caption == nil ? "" : "caption")
        }
    }
}
