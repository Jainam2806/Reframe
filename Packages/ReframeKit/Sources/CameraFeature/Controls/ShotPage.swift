import ReframeCore
import SwiftUI
import UIKit

/// One photo in full. A finger that rests on it shows how the camera saw it.
struct ShotPage: View {
    let shot: TakenPhoto
    let finish: PhotoFinish
    let finisher: (any PhotoFinishing)?
    /// For VoiceOver, for example "Photo 2 of 5".
    let label: String
    /// Whether this is the page in view, right beside it, or far away.
    let distance: Int
    /// The photo turns with the phone, like in Photos.
    let hold: DeviceHold
    /// Goes on by so many photos.
    let turnPage: (Int) -> Void
    @Binding var isZoomed: Bool
    /// How long to show the picture from before the advice, before it turns into the photo by itself. Nil to not begin
    /// with it.
    let startTime: Duration?
    /// Called when that has begun, because once is enough.
    let onStart: () -> Void
    /// A better framing from inside the photo, if there is one.
    let recut: Recut?
    let reframe: (Recut?) -> Void
    /// Hands over the finished picture, for the share sheet.
    let onFinish: (UIImage) -> Void

    @State private var quick: UIImage?
    @State private var image: UIImage?
    @State private var original: UIImage?
    @State private var wantsOriginal = false
    /// Where the advice began, while it is shown.
    @State private var before: UIImage?
    @State private var wantsBefore = false
    @State private var isRevealing = false

    private struct Work: Equatable {
        let finish: PhotoFinish
        let distance: Int
    }

    var body: some View {
        GeometryReader { space in
            let isTurned = hold.isLandscape
            page
                .frame(
                    width: isTurned ? space.size.height : space.size.width,
                    height: isTurned ? space.size.width : space.size.height
                )
                .rotationEffect(.degrees(hold.contentRotation))
                .position(x: space.size.width / 2, y: space.size.height / 2)
                .responds(to: hold)
        }
        // The pages lie side by side on the portrait screen, which is up and down for whoever holds it sideways.
        .simultaneousGesture(
            DragGesture(minimumDistance: 30, coordinateSpace: .global).onEnded { drag in
                turnPage(hold.pages(across: drag.translation.width, down: drag.translation.height))
            },
            isEnabled: hold.isLandscape && !isZoomed && distance == 0
        )
        .animation(.easeOut(duration: 0.15), value: original != nil)
        .animation(.easeInOut(duration: 0.35), value: before != nil)
        .onChange(of: distance) { wantsBefore = false }
        .task { await reveal() }
        .task(id: wantsBefore) {
            guard wantsBefore, let data = shot.before else {
                before = nil
                return
            }
            let next = await ScreenImage.decode(data, longestSide: 900)
            if !Task.isCancelled { before = next }
        }
        .task { quick = await ScreenImage.decode(shot.quickData, longestSide: 900) }
        .task(id: Work(finish: finish, distance: min(distance, 2))) { await develop() }
        .task(id: wantsOriginal) {
            // Large pictures, so this one is only kept while it is looked at.
            guard wantsOriginal else {
                original = nil
                return
            }
            let next = await ScreenImage.decode(shot.photo.file.data, longestSide: 1_600)
            if !Task.isCancelled { original = next }
        }
    }

    /// The photo and what is said about it, the right way up for the person.
    private var page: some View {
        ZStack {
            if let picture = before ?? original ?? image ?? quick {
                ZoomablePhoto(
                    image: picture,
                    label: label,
                    canCompare: !finish.changesNothing && before == nil,
                    isInView: distance == 0,
                    isZoomed: $isZoomed
                ) { wantsOriginal = $0 }
            } else {
                Color.clear
            }
        }
        .overlay(alignment: .bottom) {
            if original != nil {
                Text("Original")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background { Ground().clipShape(.capsule) }
                    .padding(.bottom, 16)
                    .transition(.opacity)
            } else if distance == 0, !isZoomed {
                chips.padding(.bottom, 12).transition(.opacity)
            }
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            if shot.before != nil {
                PhotoChip(
                    title: before == nil ? "Before" : "Where you started",
                    symbol: before == nil ? "arrow.uturn.backward" : "arrow.uturn.forward"
                ) {
                    isRevealing = false
                    wantsBefore.toggle()
                }
                .accessibilityHint("Shows the picture when the advice began, or your photo again")
                .accessibilityIdentifier("before")
            }
            if let recut, before == nil {
                let isOn = finish.recut != nil
                PhotoChip(title: isOn ? "Reframed" : "Reframe", symbol: isOn ? "checkmark" : "crop.rotate") {
                    reframe(isOn ? nil : recut)
                }
                .accessibilityHint(isOn ? "Goes back to the whole photo" : "Straightens it and cuts it better")
                .accessibilityIdentifier("reframe")
            }
        }
    }

    private func reveal() async {
        guard let startTime, shot.before != nil else { return }
        onStart()
        isRevealing = true
        wantsBefore = true
        try? await Task.sleep(for: startTime)
        // A finger may have been faster.
        if isRevealing { wantsBefore = false }
        isRevealing = false
    }

    /// The version for the screen: large enough to zoom in, small enough to be quick.
    private func develop() async {
        // Twelve of them would not fit in memory.
        guard distance < 2 else {
            image = nil
            return
        }
        // The photo in view goes first, and a finger that runs through the row does not start them all.
        try? await Task.sleep(for: .milliseconds(distance == 0 ? 80 : 400))
        guard !Task.isCancelled else { return }
        var data = shot.photo.file.data
        if !finish.changesNothing, let finisher {
            data = await finisher.version(of: data, as: finish, longestSide: 2_800) ?? data
        }
        guard !Task.isCancelled else { return }
        let next = await ScreenImage.decode(data, longestSide: 2_800)
        guard !Task.isCancelled, let next else { return }
        image = next
        onFinish(next)
    }
}

/// The photo's own colours, soft and dark behind it.
struct PhotoGround: View {
    let shot: TakenPhoto

    @Environment(\.palette) private var palette
    @Environment(\.accessibilityReduceTransparency) private var isPlain
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(palette.body)
            if let image, !isPlain {
                Color.clear
                    .overlay { Image(uiImage: image).resizable().scaledToFill().blur(radius: 40) }
                    .clipped()
                    .opacity(0.4)
                    .transition(.opacity)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
        // Tiny, because the blur leaves nothing of it anyway.
        .task {
            let small = await ScreenImage.decode(shot.quickData, longestSide: 80)
            withAnimation(.easeOut(duration: 0.4)) { image = small }
        }
    }
}
