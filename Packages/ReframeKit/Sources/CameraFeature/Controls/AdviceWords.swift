import ReframeCore
import SwiftUI

/// The words next to the shutter. A tap on them says why. When the zoom can do what they say, a button does it.
struct AdviceWords: View {
    let guide: GuideModel
    let shooting: ShootingModel
    let caption: String?

    var body: some View {
        HStack(spacing: 12) {
            words
            if caption != nil, let fix = guide.sizeFix, shooting.canTakeIn(fix.share) {
                ZoomForMe(isCloser: fix.share < 1) {
                    Task { await shooting.takeIn(fix.share, from: fix.zoom) }
                }
                .transition(.opacity)
            }
        }
    }

    @ViewBuilder private var words: some View {
        if guide.isQuiet, caption == nil {
            QuietButton { guide.speakAgain() }
        } else if caption != nil, guide.canBeQuiet {
            spoken
                // The button under it does nothing any more when the finger leaves.
                .simultaneousGesture(LongPressGesture().onEnded { _ in guide.beQuiet() })
                .accessibilityAction(named: "Quiet until next time") { guide.beQuiet() }
        } else {
            spoken
        }
    }

    @ViewBuilder private var spoken: some View {
        if let caption, guide.reason != nil {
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

/// "Now" is the word everybody waits for, so it comes larger, in the same moment as the marks snap in.
struct Lands: ViewModifier {
    let caption: String?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let isNow = caption == GuidanceWords.aligned
        content
            .fontWidth(isNow || caption == GuidanceWords.hold ? .expanded : nil)
            // Only drawn larger. A larger font would push the shutter away at the worst moment.
            .scaleEffect(isNow ? 1.3 : 1)
            .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.25), value: isNow)
    }
}

/// Shows that the silence is meant, and ends it.
private struct QuietButton: View {
    let action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Label("Quiet", systemImage: "zzz")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color(palette.quietInk))
                .contentShape(.rect.inset(by: -12))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Brings the advice back")
        .accessibilityIdentifier("quiet")
    }
}

/// For people at a railing, or who would rather not walk.
private struct ZoomForMe: View {
    let isCloser: Bool
    let action: () -> Void

    @Environment(\.palette) private var palette

    var body: some View {
        Button(action: action) {
            Label(isCloser ? "Zoom in" : "Zoom out", systemImage: "\(isCloser ? "plus" : "minus").magnifyingglass")
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color(palette.ink))
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .overlay { Capsule().stroke(Color(palette.ink).opacity(0.5), lineWidth: 1.5) }
                // The row keeps its height, and the finger still gets a comfortable target.
                .contentShape(.rect.inset(by: -10))
        }
        .buttonStyle(.plain)
        .accessibilityHint("Zooms for you")
        .accessibilityIdentifier("zoom-for-me")
    }
}

/// What could be better still, once the photo is right. It never takes the place of "Now".
struct SmallHint: View {
    let words: String

    var body: some View {
        Text(words)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background { Ground().clipShape(.rect(cornerRadius: 18)) }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}
