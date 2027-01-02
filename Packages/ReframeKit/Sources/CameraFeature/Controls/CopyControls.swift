import PhotosUI
import ReframeCore
import SwiftUI
import UIKit

/// Fetches the photo that somebody picks. The picker runs outside the app, so Reframe sees this one photo and no other.
@MainActor
@Observable
final class PhotoDesk {
    enum Purpose { case copy, edit }

    var isPicking = false
    var item: PhotosPickerItem?
    private var purpose = Purpose.copy

    func pick(for purpose: Purpose) {
        self.purpose = purpose
        isPicking = true
    }

    func read(_ item: PhotosPickerItem, for guide: GuideModel) async {
        // So that the same photo can be picked again, also for the other purpose.
        self.item = nil
        // It may still have to come from iCloud.
        func load() async -> Data? { try? await item.loadTransferable(type: Data.self) }
        switch purpose {
        case .copy: await guide.copyFraming(of: load)
        case .edit:
            await guide.openOlder {
                // The photo opens over the whole screen, and the picker has to be gone by then.
                try? await Task.sleep(for: .milliseconds(700))
                return await load()
            }
        }
    }
}

/// The two things to do with a photo from the library.
struct PhotoButtons: View {
    let desk: PhotoDesk

    var body: some View {
        // On a small screen they stand one over the other.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { buttons }
            VStack(spacing: 0) { buttons }
        }
    }

    @ViewBuilder private var buttons: some View {
        CopyButton { desk.pick(for: .copy) }
        EditButton { desk.pick(for: .edit) }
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

/// Opens a photo from any day, because Reframe keeps only the newest ones at hand.
struct EditButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Edit a photo", systemImage: "camera.filters")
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
        .accessibilityHint("Pick one, and change its look, shape or border. The old one stays.")
        .accessibilityIdentifier("edit-photo")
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

extension View {
    /// The system's picker, in front of this view.
    func picksPhotos(_ desk: PhotoDesk, for guide: GuideModel, started: @escaping () -> Void) -> some View {
        modifier(PicksPhotos(desk: desk, guide: guide, started: started))
    }
}

private struct PicksPhotos: ViewModifier {
    @Bindable var desk: PhotoDesk
    let guide: GuideModel
    let started: () -> Void

    func body(content: Content) -> some View {
        content
            .photosPicker(
                isPresented: $desk.isPicking,
                selection: $desk.item,
                matching: .images,
                // As it is, with its extra brightness.
                preferredItemEncoding: .current
            )
            .onChange(of: desk.item) { _, item in
                guard let item else { return }
                started()
                Task { await desk.read(item, for: guide) }
            }
    }
}
