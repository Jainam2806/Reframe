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
    @Binding var isZoomed: Bool
    /// Hands over the finished picture, for the share sheet.
    let onFinish: (UIImage) -> Void

    @State private var quick: UIImage?
    @State private var image: UIImage?
    @State private var original: UIImage?
    @State private var wantsOriginal = false
    /// Where the advice began, while it is shown.
    @State private var before: UIImage?
    @State private var wantsBefore = false

    private struct Work: Equatable {
        let finish: PhotoFinish
        let distance: Int
    }

    var body: some View {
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
            } else if shot.before != nil, distance == 0, !isZoomed {
                BeforeButton(isShowing: before != nil) { wantsBefore.toggle() }
                    .padding(.bottom, 12)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: original != nil)
        .animation(.easeInOut(duration: 0.35), value: before != nil)
        .onChange(of: distance) { wantsBefore = false }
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

/// Shows the way from the first look to the photo, there and back.
private struct BeforeButton: View {
    let isShowing: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(
                isShowing ? "Where you started" : "Before",
                systemImage: isShowing ? "arrow.uturn.forward" : "arrow.uturn.backward"
            )
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background { Ground().clipShape(.capsule) }
            .frame(minHeight: Metrics.target)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHint(isShowing ? "Shows your photo again" : "Shows the picture when the advice began")
        .accessibilityIdentifier("before")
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
