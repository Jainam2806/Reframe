import ReframeCore
import SwiftUI

extension Color {
    init(_ tint: Tint) {
        self.init(.sRGB, red: tint.red, green: tint.green, blue: tint.blue)
    }
}

extension EnvironmentValues {
    /// The look that the live picture shows.
    @Entry public var filmLook = FilmLook.natural
    /// Something lies over the live picture, so it may stand still.
    @Entry public var isPictureCovered = false
    @Entry var palette = Palette.ring
    /// Controls over the picture carry their own dark ground, so they can be read over a bright sky.
    @Entry var isOverPicture = false
}

/// Sizes shared by the whole screen, so the look can change in one place.
enum Metrics {
    static let margin: CGFloat = 20
    static let pictureRadius: CGFloat = 30
    /// The smallest comfortable target for a thumb.
    static let target: CGFloat = 48
    /// Dark enough behind white to be read over snow.
    static let shade = 0.6
}

extension Animation {
    /// For things that move because the person did something.
    static let respond = Animation.snappy(duration: 0.28)
    /// For guidance, which has to feel calm.
    static let settle = Animation.smooth(duration: 0.35)
}

extension View {
    /// Steps back while the system's own control is over the picture.
    func calm(while isAway: Bool) -> some View {
        opacity(isAway ? 0 : 1)
            .allowsHitTesting(!isAway)
            .animation(.easeOut(duration: 0.2), value: isAway)
    }

    /// Moves for something the person did. With Reduce Motion the change is there at once.
    func responds(to value: some Equatable & Sendable) -> some View { modifier(Responding(value: value)) }
}

private struct Responding<Value: Equatable & Sendable>: ViewModifier {
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View { content.animation(reduceMotion ? nil : .respond, value: value) }
}

/// White or coloured, with a dark edge all around. A soft shadow alone fades over snow and white walls.
struct EdgedLine: View {
    var color = Color.white
    var width: CGFloat = 2.5
    var height: CGFloat = 2.5

    var body: some View {
        Capsule()
            .fill(color)
            .frame(width: width, height: height)
            .background { Capsule().fill(.black.opacity(Metrics.shade)).padding(-1.5) }
    }
}

/// The same for a ring.
struct EdgedRing: View {
    var lineWidth: CGFloat = 2

    var body: some View {
        Circle()
            .stroke(.white, lineWidth: lineWidth)
            .background { Circle().stroke(.black.opacity(Metrics.shade), lineWidth: lineWidth + 3) }
    }
}

/// The dark ground behind a control over the picture. Solid for people who ask for more contrast.
struct Ground: View {
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var isSolid

    var body: some View { Color.black.opacity(isSolid || contrast == .increased ? 1 : Metrics.shade) }
}

/// A control that is only an icon. It turns with the phone and stays put on the screen.
struct IconButton: View {
    let title: LocalizedStringKey
    let symbol: String
    var hold: DeviceHold = .portrait
    let action: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.isOverPicture) private var isOverPicture

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.title3.weight(isOverPicture ? .semibold : .regular))
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .contentTransition(.symbolEffect(.replace))
                .rotationEffect(.degrees(hold.contentRotation))
                .responds(to: hold)
                .frame(width: Metrics.target, height: Metrics.target)
                .background {
                    if isOverPicture { Ground().clipShape(.circle).padding(3) }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color(palette.ink))
        .accessibilityShowsLargeContentViewer()
    }
}
