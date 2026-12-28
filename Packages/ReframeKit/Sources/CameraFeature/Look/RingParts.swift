import ReframeCore
import SwiftUI

/// Draws again by itself when a model changes that is read inside, and leaves everything around it alone. The level
/// changes 30 times a second, and the rest of the screen does not.
struct Watching<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View { content() }
}

/// What a tip was about. When any of this changes, the tip is old.
struct TipMoment: Equatable {
    let hold: DeviceHold
    let shots: Int
    let side: CameraSide
    let isShootingProducts: Bool
    let brightness: Double

    @MainActor
    init(guide: GuideModel, shooting: ShootingModel) {
        hold = guide.hold
        shots = shooting.shotCount
        side = shooting.abilities.side
        isShootingProducts = guide.preferences.isShootingProducts
        brightness = shooting.brightness
    }
}

/// A small mark on the button for the looks.
struct LookIsOn: View {
    @Environment(\.palette) private var palette

    var body: some View {
        Circle()
            .fill(Color(palette.ink))
            .stroke(.black.opacity(Metrics.shade), lineWidth: 1.5)
            .frame(width: 9, height: 9)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
