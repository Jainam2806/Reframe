import Foundation
import ImageIO
import ReframeCore
import UniformTypeIdentifiers

/// Looks at a photo the way the live picture is looked at. The photo stays in memory and is gone afterwards.
public struct StillReader: PhotoReader {
    /// Enough for a small face, and quick to read.
    private static let longestSide = 1_600
    /// Enough to look up a pose.
    private static let pictureSide = 600

    public init() {}

    @concurrent
    public func framing(of photo: Data) async -> PhotoFraming? {
        guard let image = Self.decode(photo, longestSide: Self.longestSide), image.height > 0,
            let small = Self.decode(photo, longestSide: Self.pictureSide), let picture = Self.encode(small)
        else { return nil }
        let reading = await SceneAnalyzer().read(image)
        return FramingTarget(photo: reading, ratio: Double(image.width) / Double(image.height))
            .map { PhotoFraming(target: $0, picture: picture) }
    }

    /// Upright, however the camera was held.
    private static func decode(_ photo: Data, longestSide: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: longestSide,
        ]
        guard let source = CGImageSourceCreateWithData(photo as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func encode(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        let type = UTType.jpeg.identifier as CFString
        guard let file = CGImageDestinationCreateWithData(data, type, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, nil)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}
