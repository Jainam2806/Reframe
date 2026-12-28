import Observation
import ReframeCore
import SwiftUI
import UIKit

/// Brings a new photo from the picture to its corner.
@MainActor
@Observable
final class ShotShelf {
    struct Item {
        let shot: TakenPhoto
        let place: Place
        var image: UIImage
    }

    /// Where the photo was on the screen when it was taken. The phone may have turned since.
    struct Place {
        var hold = DeviceHold.portrait
        /// The part of the picture that the photo kept.
        var kept = FrameRect.full
        /// The live picture of the front camera is a mirror, and its photo is not.
        var isMirrored = false
    }

    /// On its way to the corner.
    private(set) var flying: Item?
    /// In the corner.
    private(set) var resting: Item?

    /// Names the corner for the way back and forth between it and the photo in full.
    static let corner = "last-shot"
    static let flight = 0.42
    private static let longestSide = 900

    /// Run once for every new shot. When the next one comes, this one lands at once.
    func bring(_ shot: TakenPhoto, from place: Place, finisher: (any PhotoFinishing)?, flies: Bool) async {
        guard let quick = await ScreenImage.decode(shot.quickData, longestSide: Self.longestSide) else { return }
        var item = Item(shot: shot, place: place, image: quick)
        // A look can come a moment later, because another photo may be in the darkroom. Another shape cannot.
        let isDeveloped = shot.finish.changesNothing || finisher == nil
        let isCut = shot.finish.shape != .original
        if !isDeveloped, isCut, let image = await developed(shot, by: finisher) { item.image = image }
        if flies, !Task.isCancelled {
            flying = item
            try? await Task.sleep(for: .seconds(Self.flight + 0.05))
        }
        // A newer one may be further along already.
        if shot.id > resting?.shot.id ?? 0 { resting = item }
        if flying?.shot.id == shot.id { flying = nil }
        guard !isDeveloped, !isCut, !Task.isCancelled, let image = await developed(shot, by: finisher),
            resting?.shot.id == shot.id
        else { return }
        resting?.image = image
    }

    private func developed(_ shot: TakenPhoto, by finisher: (any PhotoFinishing)?) async -> UIImage? {
        let data = await finisher?.version(of: shot.quickData, as: shot.finish, longestSide: Double(Self.longestSide))
        guard let data else { return nil }
        return await ScreenImage.decode(data, longestSide: Self.longestSide)
    }
}

extension ShotShelf.Place {
    @MainActor
    init(guide: GuideModel, shooting: ShootingModel) {
        self.init(
            hold: guide.hold,
            kept: guide.keptPart ?? .full,
            isMirrored: shooting.abilities.side == .front
        )
    }
}

/// The photos to look at, and the one to begin with.
struct OpenedRoll: Identifiable {
    let id: Int
    let shots: [TakenPhoto]
    /// How long to show the picture from before the advice first, if at all.
    var startTime: Duration?
}

/// Where the flight starts and where it ends.
struct ShotPlaces: PreferenceKey {
    struct Value {
        var picture: Anchor<CGRect>?
        var corner: Anchor<CGRect>?
    }

    static var defaultValue: Value { Value() }

    static func reduce(value: inout Value, nextValue: () -> Value) {
        let next = nextValue()
        value.picture = value.picture ?? next.picture
        value.corner = value.corner ?? next.corner
    }
}

/// The new photo on its way, so nobody wonders whether the shutter worked or where the photo went.
struct ShotFlight: View {
    let shelf: ShotShelf
    let places: ShotPlaces.Value

    var body: some View {
        if let item = shelf.flying, let picture = places.picture, let corner = places.corner {
            GeometryReader { space in
                FlyingShot(item: item, start: start(of: item, in: space[picture]), end: space[corner])
                    .id(item.shot.id)
            }
        }
    }

    private func start(of item: ShotShelf.Item, in picture: CGRect) -> CGRect {
        let part = item.place.hold.toScreen(item.place.kept)
        let across = picture.width * CGFloat(part.x)
        let down = picture.height * CGFloat(part.y)
        let size = CGSize(width: picture.width * CGFloat(part.width), height: picture.height * CGFloat(part.height))
        return CGRect(origin: CGPoint(x: picture.minX + across, y: picture.minY + down), size: size)
    }
}

private struct FlyingShot: View {
    let item: ShotShelf.Item
    let start: CGRect
    let end: CGRect

    @State private var hasLanded = false

    var body: some View {
        let place = hasLanded ? end : start
        TurnedPhoto(image: item.image, hold: item.place.hold, isMirrored: item.place.isMirrored)
            .frame(width: place.width, height: place.height)
            .clipShape(.rect(cornerRadius: hasLanded ? LastShotButton.radius : Metrics.pictureRadius))
            .position(x: place.midX, y: place.midY)
            .onAppear {
                // A curve that really ends, because the corner takes over right then. A spring would still be moving.
                withAnimation(.timingCurve(0.3, 0.7, 0.2, 1, duration: ShotShelf.flight)) { hasLanded = true }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Fills its place with a photo that looks upright to the person, however the phone is held.
struct TurnedPhoto: View {
    let image: UIImage
    let hold: DeviceHold
    var isMirrored = false

    var body: some View {
        GeometryReader { space in
            let size = space.size
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(
                    width: hold.isLandscape ? size.height : size.width,
                    height: hold.isLandscape ? size.width : size.height
                )
                .clipped()
                .scaleEffect(x: isMirrored ? -1 : 1)
                .rotationEffect(.degrees(hold.contentRotation))
                .position(x: size.width / 2, y: size.height / 2)
        }
    }
}
