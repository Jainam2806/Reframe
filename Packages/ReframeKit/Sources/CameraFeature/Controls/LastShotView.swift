import ImageIO
import ReframeCore
import SwiftUI
import UIKit

/// The last photo over the whole screen: the small version at once, the sharp one a moment later.
struct LastShotView: View {
    let shot: CapturedPhoto

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @State private var sharp: UIImage?

    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color(palette.body).ignoresSafeArea()
            if let image = sharp ?? shot.thumbnail.flatMap({ UIImage(data: $0.data) }) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel("Last photo")
                    .accessibilityIdentifier("photo")
            }
            IconButton(title: "Close", symbol: "xmark") { dismiss() }
                .environment(\.isOverPicture, true)
                .padding(8)
        }
        .accessibilityAction(.escape) { dismiss() }
        .task { sharp = await ScreenImage.decode(shot.file.data, longestSide: 2_800) }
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
