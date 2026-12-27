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

    private static let sun = CGRect(x: 40, y: 200, width: 80, height: 80)

    /// A sideways photo with a sun near one corner that is four times as bright as white paper.
    private func brightOriginal() throws -> Data {
        let size = CGRect(x: 0, y: 0, width: 400, height: 300)
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        let ground = CIImage(color: CIColor(red: 0.4, green: 0.4, blue: 0.4)).cropped(to: size)
        let glare = try #require(CIColor(red: 4, green: 4, blue: 4, colorSpace: space))
        let bright = CIImage(color: glare).cropped(to: Self.sun).composited(over: ground)
        let plain = CIImage(color: .white).cropped(to: Self.sun).composited(over: ground)
            .settingProperties([kCGImagePropertyOrientation as String: 6])
        let colors = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        return try CIContext().heif10Representation(
            of: plain,
            colorSpace: colors,
            options: [.hdrImage: bright.settingContentHeadroom(4)]
        )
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

    private func bright(_ data: Data) throws -> CIImage {
        try #require(CIImage(data: data, options: [.applyOrientationProperty: true, .expandToHDR: true]))
    }

    /// What the different ways to write a bright photo come to. Only here to find out what a simulator can do.
    private func facts() throws -> String {
        let size = CGRect(x: 0, y: 0, width: 400, height: 300)
        let space = try #require(CGColorSpace(name: CGColorSpace.extendedLinearDisplayP3))
        let colors = try #require(CGColorSpace(name: CGColorSpace.displayP3))
        let ground = CIImage(color: CIColor(red: 0.4, green: 0.4, blue: 0.4)).cropped(to: size)
        let glare = try #require(CIColor(red: 4, green: 4, blue: 4, colorSpace: space))
        let bright = CIImage(color: glare).cropped(to: Self.sun).composited(over: ground)
        let plain = CIImage(color: .white).cropped(to: Self.sun).composited(over: ground)
        let turned = [kCGImagePropertyOrientation as String: 6]
        let context = CIContext()
        var lines: [String] = []
        for (name, hdr) in [("raw", bright), ("room4", bright.settingContentHeadroom(4))] {
            for (side, one, two) in [
                ("up", plain, hdr), ("plain6", plain.settingProperties(turned), hdr),
                ("both6", plain.settingProperties(turned), hdr.settingProperties(turned)),
            ] {
                let options: [CIImageRepresentationOption: Any] = [.hdrImage: two]
                let files: [(String, Data?)] = [
                    ("ten", try? context.heif10Representation(of: one, colorSpace: colors, options: options)),
                    (
                        "eight",
                        context.heifRepresentation(of: one, format: .RGBA8, colorSpace: colors, options: options)
                    ),
                    ("jpeg", context.jpegRepresentation(of: one, colorSpace: colors, options: options)),
                ]
                for (kind, data) in files { lines.append("\(name) \(side) \(kind): \(try facts(of: data))") }
            }
        }
        lines.append("light of the drawing: \(try light(at: CGPoint(x: 80, y: 240), in: bright))")
        return lines.joined(separator: " | ")
    }

    private func facts(of data: Data?) throws -> String {
        guard let data, let source = CGImageSourceCreateWithData(data as CFData, nil) else { return "none" }
        let maps = [kCGImageAuxiliaryDataTypeISOGainMap, kCGImageAuxiliaryDataTypeHDRGainMap]
            .map { CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, $0) == nil ? "-" : "map" }
        let image = try #require(CIImage(data: data, options: [.expandToHDR: true]))
        return "\(maps) room \(image.contentHeadroom) sun \(try light(at: CGPoint(x: 80, y: 240), in: image))"
    }

    @Test("a border keeps the extra brightness in its place, and a film look does without")
    func brightness() throws {
        let original = try brightOriginal()
        let table = try facts()
        // Turned upright, the sun is as far from the right as it was from the top.
        let upright = try bright(original)
        #expect(upright.extent.size == CGSize(width: 300, height: 400))
        let sun = CGPoint(x: Self.sun.midY, y: 400 - Self.sun.midX)
        #expect(try light(at: sun, in: upright) > 1.5, "\(table)")

        let finish = PhotoFinish(border: .white)
        let framed = try bright(try PhotoFinisher().finish(original, as: finish))
        let layout = finish.layout(width: 300, height: 400)
        let place = CGPoint(
            x: layout.photo.x + sun.x,
            y: layout.canvasHeight - layout.photo.maxY + sun.y
        )
        #expect(try light(at: place, in: framed) > 1.5)
        #expect(try light(at: CGPoint(x: framed.extent.width - place.x, y: place.y), in: framed) < 0.5)
        #expect(try light(at: CGPoint(x: 2, y: 2), in: framed) < 1.1, "the paper does not glow")

        let look = PhotoFinish(look: FilmLook.all[1])
        #expect(try bright(try PhotoFinisher().finish(original, as: look)).contentHeadroom <= 1)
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
