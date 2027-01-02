import CoreImage
import ImageIO
import ReframeCore
import SceneAnalysis
import Testing
import UIKit

@testable import RenderKit

@Suite("Finishing a photo file")
struct PhotoFinisherTests {
    /// A sideways file like the camera writes: wide pixels and a note that says to turn them.
    private func original(place: [CFString: Any]? = nil) throws -> Data {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let picture = UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor(red: 0.4, green: 0.6, blue: 0.8, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
        }
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, "public.jpeg" as CFString, 1, nil))
        var notes: [CFString: Any] = [
            kCGImagePropertyOrientation: 6,
            kCGImagePropertyExifDictionary: [kCGImagePropertyExifLensModel: "Test lens"],
        ]
        notes[kCGImagePropertyGPSDictionary] = place
        CGImageDestinationAddImage(destination, try #require(picture.cgImage), notes as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func properties(of data: Data) throws -> [CFString: Any] {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return try #require(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
    }

    @Test("where a photo was taken is never shared, also when nothing else changes")
    func place() async throws {
        let place: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: 10.5, kCGImagePropertyGPSLatitudeRef: "S",
            kCGImagePropertyGPSLongitude: 20.25, kCGImagePropertyGPSLongitudeRef: "E",
        ]
        let photo = try original(place: place)
        #expect(try properties(of: photo)[kCGImagePropertyGPSDictionary] != nil)
        for finish in [PhotoFinish(), PhotoFinish(border: .white)] {
            let version = try #require(await PhotoFinisher().version(of: photo, as: finish, longestSide: nil))
            #expect(try properties(of: version)[kCGImagePropertyGPSDictionary] == nil)
        }
        let facts = try #require(await StillReader().facts(of: photo))
        #expect(facts.place?.latitude == -10.5 && facts.place?.longitude == 20.25 && facts.place?.altitude == nil)
        #expect(facts.width * facts.height == 480_000 && facts.picture != nil && facts.side == .back)
    }

    @Test("an untouched photo stays as it is, and another kind of file becomes the kind it is shared as")
    func untouched() async throws {
        let finisher = PhotoFinisher()
        let photo = try original()
        let shared = try #require(await finisher.version(of: photo, as: PhotoFinish(), longestSide: nil))
        #expect(shared != photo)
        // A Mac without the encoder falls back to the old kind.
        guard PhotoFile(data: shared).fileExtension == "heic" else { return }
        #expect(await finisher.version(of: shared, as: PhotoFinish(), longestSide: nil) == shared)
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

    /// An upright picture with a sun near one corner that is four times as bright as white paper.
    private static let sun = CGPoint(x: 240, y: 320)

    private static func brightPicture() throws -> CIImage {
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        let glare = try #require(CIColor(red: 4, green: 4, blue: 4, colorSpace: space))
        let ground = CIImage(color: CIColor(red: 0.4, green: 0.4, blue: 0.4))
        return CIImage(color: glare)
            .cropped(to: CGRect(x: sun.x - 40, y: sun.y - 40, width: 80, height: 80))
            .composited(over: ground.cropped(to: CGRect(x: 0, y: 0, width: 600, height: 800)))
            .settingContentHeadroom(4)
    }

    /// The brightness at a place, 1 for white paper.
    private func light(at place: CGPoint, in image: CIImage) throws -> Float {
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        var pixel = [Float](repeating: 0, count: 4)
        CIContext().render(
            image,
            toBitmap: &pixel,
            rowBytes: 16,
            bounds: CGRect(origin: place, size: CGSize(width: 1, height: 1)),
            format: .RGBAf,
            colorSpace: space
        )
        return pixel[1]
    }

    /// Whether a file holds the map that tells a bright screen where to glow.
    private func glows(_ data: Data) throws -> Bool {
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        return CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeISOGainMap) != nil
    }

    @Test("a better framing makes a crooked horizon straight and keeps the right part")
    func recut() throws {
        let page = CGRect(x: 0, y: 0, width: 300, height: 400)
        let sea = CIImage(color: .black).cropped(to: CGRect(x: -500, y: -500, width: 1_300, height: 700))
        let view = sea.composited(over: CIImage(color: .white).cropped(to: page.insetBy(dx: -500, dy: -500)))
        // The phone was turned clockwise, so the horizon climbs to the right.
        let crooked = view.transformed(
            by: CGAffineTransform(translationX: 150, y: 200).rotated(by: 4 * .pi / 180).translatedBy(x: -150, y: -200)
        ).cropped(to: page)
        #expect(try light(at: CGPoint(x: 5, y: 197), in: crooked) > 0.9)
        #expect(try light(at: CGPoint(x: 295, y: 203), in: crooked) < 0.1)

        let straight = PhotoFinisher.apply(Recut(turn: 4), to: crooked)
        #expect(straight.extent == page)
        for x in [2.0, 150, 297] {
            #expect(try light(at: CGPoint(x: x, y: 204), in: straight) > 0.9)
            #expect(try light(at: CGPoint(x: x, y: 195), in: straight) < 0.1)
        }
        // The upper two thirds: what was in the middle is now a quarter of the way up.
        let part = PhotoFinisher.apply(
            Recut(frame: FrameRect(x: 0.2, y: 0, width: 2 / 3, height: 2 / 3)),
            to: view.cropped(to: page)
        )
        #expect(part.extent == CGRect(x: 0, y: 0, width: 200, height: 266))
        #expect(try light(at: CGPoint(x: 100, y: 70), in: part) > 0.9)
        #expect(try light(at: CGPoint(x: 100, y: 62), in: part) < 0.1)
        let finished = PhotoFinisher().compose(part, as: PhotoFinish(shape: .square), seed: 0)
        #expect(finished.extent.width == finished.extent.height)
    }

    @Test("a border keeps the extra brightness in its place, and the paper does not glow")
    func brightness() throws {
        let finish = PhotoFinish(border: .white)
        let framed = PhotoFinisher().compose(try Self.brightPicture(), as: finish, seed: 0)
        let layout = finish.layout(width: 600, height: 800)
        let sun = CGPoint(
            x: layout.photo.x + Self.sun.x,
            y: layout.canvasHeight - layout.photo.maxY + Self.sun.y
        )
        #expect(try light(at: sun, in: framed) > 3.5)
        #expect(try light(at: CGPoint(x: framed.extent.width - sun.x, y: sun.y), in: framed) < 0.5)
        #expect(try light(at: CGPoint(x: 2, y: 2), in: framed) < 1.1)
    }

    @Test("a bright photo stays one file with both, except with a film look or for the screen")
    func brightFile() throws {
        let finisher = PhotoFinisher(isInBackground: { false }, readBright: { _ in try? Self.brightPicture() })
        let photo = try original()
        #expect(try glows(try finisher.finish(photo, as: PhotoFinish(border: .white))))
        #expect(try !glows(try finisher.finish(photo, as: PhotoFinish(look: FilmLook.all[1], border: .white))))
        #expect(try !glows(try finisher.finish(photo, as: PhotoFinish(border: .white), longestSide: 400)))
        #expect(try !glows(try PhotoFinisher().finish(photo, as: PhotoFinish(border: .white))), "nothing to keep")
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
