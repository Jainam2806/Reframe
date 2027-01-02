import CoreGraphics
import Foundation
import ImageIO
import ReframeCore
import Testing

@testable import RenderKit

@Suite("A selfie that was saved as in a mirror")
struct MirroredPhotoTests {
    /// White on the left and black on the right, and a note like the camera writes it.
    private func photo(orientation: Int) throws -> Data {
        let (width, height) = (600, 400)
        let dots = (0..<width * height).map { UInt8($0 % width < width / 2 ? 255 : 0) }
        let provider = try #require(CGDataProvider(data: Data(dots) as CFData))
        let image = try #require(
            CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: false,
                intent: .defaultIntent
            )
        )
        let data = NSMutableData()
        let file = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(file, image, [kCGImagePropertyOrientation: orientation] as CFDictionary)
        #expect(CGImageDestinationFinalize(file))
        return data as Data
    }

    /// The brightness near the left and the right edge, as a person sees the file.
    private func sides(of data: Data) throws -> (left: UInt8, right: UInt8) {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 60,
        ]
        let image = try #require(CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary))
        let (width, height) = (image.width, image.height)
        let context = try #require(
            CGContext(
                data: nil,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: width,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            )
        )
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let dots = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        let middle = height / 2 * context.bytesPerRow
        return (dots[middle + width / 5], dots[middle + width * 4 / 5])
    }

    @Test("stays a mirror picture when it gets a look, and when it is shared without one")
    func look() async throws {
        let look = try #require(FilmLook.all.dropFirst().first)
        for finish in [PhotoFinish(), PhotoFinish(look: look), PhotoFinish(shape: .square)] {
            let plain = try #require(
                await PhotoFinisher().version(of: try photo(orientation: 1), as: finish, longestSide: nil)
            )
            let mirrored = try #require(
                await PhotoFinisher().version(of: try photo(orientation: 2), as: finish, longestSide: nil)
            )
            let (before, after) = (try sides(of: plain), try sides(of: mirrored))
            #expect(before.left > 150 && before.right < 100)
            #expect(after.left < 100 && after.right > 150)
        }
    }
}
