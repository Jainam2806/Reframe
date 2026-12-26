import CoreImage
import ImageIO
import ReframeCore
import Testing
import UIKit

@testable import RenderKit

@Suite("Finishing a photo file")
struct PhotoFinisherTests {
    /// A sideways file like the camera writes: wide pixels and a note that says to turn them.
    private func original() throws -> Data {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.4, green: 0.6, blue: 0.8, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        let notes: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "Test lens"],
        ]
        CGImageDestinationAddImage(destination, try #require(picture.cgImage), notes as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("comes out upright, in the right shape and with its notes")
    func file() throws {
        let look = try #require(FilmLook.all.dropFirst().first)
        let finish = PhotoFinish(look: look, shape: .square, stamp: "26 12 '26")
        let data = try PhotoFinisher().finish(try original(), as: finish)
        let notes = try properties(of: data)
        #expect(notes[kCGImagePropertyPixelWidth] as? Int == 600)
        #expect(notes[kCGImagePropertyPixelHeight] as? Int == 600)
        #expect(notes[kCGImagePropertyOrientation] as? Int ?? 1 == 1)
        let exif = notes[kCGImagePropertyExifDictionary] as? [CFString: Any]
        #expect(exif?[kCGImagePropertyExifLensModel] as? String == "Test lens")
    }

    @Test("every border keeps the shape people post in", arguments: PhotoBorder.allCases, PhotoShape.allCases)
    func borders(border: PhotoBorder, shape: PhotoShape) throws {
        let finish = PhotoFinish(shape: shape, border: border)
        let notes = try properties(of: try PhotoFinisher().finish(try original(), as: finish))
        let width = try #require(notes[kCGImagePropertyPixelWidth] as? Double)
        let height = try #require(notes[kCGImagePropertyPixelHeight] as? Double)
        if let ratio = shape.ratio { #expect(abs(width / height - ratio) < 0.01) }
    }

    @Test("a small version is small, and nonsense is refused")
    func small() throws {
        let data = try PhotoFinisher().finish(try original(), as: PhotoFinish(), longestSide: 400)
        #expect(try properties(of: data)[kCGImagePropertyPixelHeight] as? Int == 400)
        #expect(throws: PhotoFinisher.Failure.unreadable) {
            try PhotoFinisher().finish(Data([1, 2, 3]), as: PhotoFinish())
        }
    }
}
