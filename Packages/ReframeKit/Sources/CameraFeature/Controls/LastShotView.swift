import CoreTransferable
import ImageIO
import ReframeCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// The last photo over the whole screen, and the way to share it in the shape a post needs.
struct LastShotView: View {
    let shot: TakenPhoto
    let finisher: (any PhotoFinishing)?
    var waitsForPhotos = false

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.palette) private var palette
    @State private var image: UIImage?
    @State private var shape = PhotoShape.original
    @State private var border = PhotoBorder.none

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                if let image = image ?? UIImage(data: shot.quickData) {
                    ZoomablePhoto(image: image)
                }
                HStack {
                    // The others from this batch are there.
                    IconButton(title: "Open Photos", symbol: "photo.stack") {
                        if let photos = URL(string: "photos-redirect://") { openURL(photos) }
                    }
                    .accessibilityIdentifier("open-photos")
                    Spacer()
                    IconButton(title: "Close", symbol: "xmark") { dismiss() }
                }
                .environment(\.isOverPicture, true)
                .padding(8)
            }
            if waitsForPhotos { photosAccess }
            if finisher != nil { tray }
        }
        .background { Color(palette.body).ignoresSafeArea() }
        .accessibilityAction(.escape) { dismiss() }
        .onAppear { (shape, border) = (shot.finish.shape, shot.finish.border) }
        .task(id: finish) {
            // The version for the screen: large enough to zoom in, small enough to be quick.
            let data = await finisher?.version(of: shot.photo.file.data, as: finish, longestSide: 2_800)
            let next = await ScreenImage.decode(data ?? shot.photo.file.data, longestSide: 2_800)
            if !Task.isCancelled { image = next }
        }
    }

    private var photosAccess: some View {
        Button {
            if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
        } label: {
            Label("Kept in Reframe. Allow Photos to add it.", systemImage: "exclamationmark.circle")
                .font(.subheadline)
                .frame(maxWidth: .infinity, minHeight: Metrics.target)
        }
        .padding(.horizontal, 16)
        .accessibilityHint("Opens Settings")
    }

    private var finish: PhotoFinish {
        var finish = shot.finish
        finish.shape = shape
        finish.border = border
        return finish
    }

    private var tray: some View {
        VStack(spacing: 14) {
            Picker("Shape", selection: $shape) {
                Text("Full").tag(PhotoShape.original)
                Text("4:5").tag(PhotoShape.portrait)
                Text("1:1").tag(PhotoShape.square)
                Text("9:16").tag(PhotoShape.story)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("shape")
            HStack {
                Menu {
                    Picker("Border", selection: $border) {
                        ForEach(PhotoBorder.allCases, id: \.self) { Text($0.name).tag($0) }
                    }
                } label: {
                    Label(border.name, systemImage: "square.inset.filled")
                        .frame(minHeight: Metrics.target)
                }
                .accessibilityLabel("Border")
                .accessibilityValue(border.name)
                .accessibilityIdentifier("border")
                Spacer()
                if let finisher {
                    ShareLink(
                        item: SharedPhoto(original: shot.photo.file.data, finish: finish, finisher: finisher),
                        preview: SharePreview("Photo", image: Image(uiImage: image ?? UIImage()))
                    ) {
                        Label("Share", systemImage: "square.and.arrow.up")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 8)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .foregroundStyle(Color(palette.onSignal))
                    .accessibilityIdentifier("share")
                }
            }
        }
        .padding(16)
        .sensoryFeedback(.selection, trigger: finish)
    }
}

extension PhotoBorder {
    var name: String {
        switch self {
        case .none: String(localized: "No border")
        case .white: String(localized: "White border")
        case .black: String(localized: "Black border")
        case .film: String(localized: "Film strip")
        }
    }
}

/// Made in full size only when an app takes it, so the share sheet opens at once.
private struct SharedPhoto: Transferable {
    let original: Data
    let finish: PhotoFinish
    let finisher: any PhotoFinishing

    private struct NotFinished: Error {}

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .heic) { photo in
            let data = await photo.finisher.version(of: photo.original, as: photo.finish, longestSide: nil)
            guard let data else { throw NotFinished() }
            return data
        }
        .suggestedFileName("Reframe.heic")
    }
}

/// Reads a large photo at the size of the screen. A whole one would take a hundred megabytes.
enum ScreenImage {
    @concurrent
    static func decode(_ data: Data, longestSide: Int) async -> UIImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
            let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }
        return UIImage(cgImage: image)
    }
}
