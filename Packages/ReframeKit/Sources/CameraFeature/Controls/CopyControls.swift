import PhotosUI
import ReframeCore
import SwiftUI
import UIKit

/// Fetches the photo that somebody picks. The picker runs outside the app, so Reframe sees this one photo and no other.
@MainActor
@Observable
final class PhotoDesk {
    var isPicking = false
    var item: PhotosPickerItem?

    func read(_ item: PhotosPickerItem, for guide: GuideModel) async {
        // It may still have to come from iCloud.
        await guide.copyFraming { try? await item.loadTransferable(type: Data.self) }
        // So that the same photo can be picked again.
        if self.item == item { self.item = nil }
    }
}

/// Sits with the looks: another way to say what the photo should be like.
struct CopyButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Frame it like a photo", systemImage: "photo.badge.plus")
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
        .accessibilityHint("Pick a photo you like, and Reframe guides you to the same framing")
        .accessibilityIdentifier("copy-photo")
    }
}

/// For whoever took the photo and is not in it.
struct TakeAgainButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Same photo with me", systemImage: "person.fill.badge.plus")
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
        .accessibilityHint("Guides whoever holds the phone to the same framing, with you in it")
        .accessibilityIdentifier("with-me")
    }
}

/// The photo that is copied, small. A tap makes it larger, to look up the pose.
struct CopiedPhotoView: View {
    let photo: CopiedPhoto
    let hold: DeviceHold
    let stop: () -> Void

    @State private var image: UIImage?
    @State private var isLarge = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            withAnimation(reduceMotion ? nil : .settle) { isLarge.toggle() }
        } label: {
            ZStack {
                Ground()
                if let image { Image(uiImage: image).resizable().scaledToFit() }
            }
            .frame(width: isLarge ? 168 : 64, height: isLarge ? 168 : 64)
            .clipShape(.rect(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.7), lineWidth: 1.5) }
            .rotationEffect(.degrees(hold.contentRotation))
            .responds(to: hold)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Framing like your photo")
        .accessibilityHint(isLarge ? "Makes it small" : "Makes it larger")
        .accessibilityIdentifier("copied-photo")
        .overlay(alignment: .topTrailing) {
            Button(action: stop) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background { Ground().clipShape(.circle) }
                    .frame(width: Metrics.target, height: Metrics.target)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .offset(x: 18, y: -18)
            .accessibilityLabel("Stop framing like your photo")
            .accessibilityIdentifier("stop-copying")
        }
        .task(id: photo.number) { image = await ScreenImage.decode(photo.picture, longestSide: 600) }
    }
}
