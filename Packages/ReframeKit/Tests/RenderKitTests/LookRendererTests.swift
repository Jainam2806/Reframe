import CoreImage
import ReframeCore
import Testing

@testable import RenderKit

@Suite("Rendering a look")
struct LookRendererTests {
    private let context = CIContext()

    /// A sky, a skin tone, a leaf and a lamp in one picture.
    private func scene(width: Double) -> CIImage {
        let height = width * 0.75
        func patch(_ x: Double, _ y: Double, _ red: Double, _ green: Double, _ blue: Double) -> CIImage {
            CIImage(color: CIColor(red: red, green: green, blue: blue))
                .cropped(to: CGRect(x: x * width, y: y * height, width: width / 2, height: height / 2))
        }
        return patch(0, 0, 0.30, 0.45, 0.16).composited(over: patch(0.5, 0, 0.73, 0.48, 0.34))
            .composited(over: patch(0, 0.5, 0.40, 0.58, 0.82)).composited(over: patch(0.5, 0.5, 0.96, 0.93, 0.85))
    }

    /// The average colour of a part of the picture, 0 to 1.
    private func average(_ image: CIImage, in part: CGRect) -> [Double] {
        let area = CGRect(
            x: part.minX * image.extent.width,
            y: part.minY * image.extent.height,
            width: part.width * image.extent.width,
            height: part.height * image.extent.height
        )
        let filter = CIFilter(
            name: "CIAreaAverage",
            parameters: [
                kCIInputImageKey: image, kCIInputExtentKey: CIVector(cgRect: area),
            ]
        )
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let output = filter?.outputImage else { return [] }
        context.render(
            output,
            toBitmap: &pixel,
            rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8,
            colorSpace: CGColorSpace(name: CGColorSpace.displayP3)
        )
        return pixel.prefix(3).map { Double($0) / 255 }
    }

    private static let parts = [
        CGRect(x: 0.1, y: 0.1, width: 0.3, height: 0.3), CGRect(x: 0.6, y: 0.1, width: 0.3, height: 0.3),
        CGRect(x: 0.1, y: 0.6, width: 0.3, height: 0.3), CGRect(x: 0.6, y: 0.6, width: 0.3, height: 0.3),
    ]

    @Test("dark hair in front of snow stays dark, except right at the edge", arguments: FilmLook.all)
    func glowOfSnow(look: FilmLook) {
        let size = CGSize(width: 1_000, height: 750)
        let hair = CIImage(color: CIColor(red: 0.1, green: 0.1, blue: 0.1))
            .cropped(to: CGRect(x: 0, y: 0, width: 500, height: size.height))
        let snow = CIImage(color: CIColor(red: 1, green: 1, blue: 1)).cropped(to: CGRect(origin: .zero, size: size))
        let picture = hair.composited(over: snow)
        var plain = look
        plain.glow.amount = 0
        plain.grain.amount = 0
        var glowing = look
        glowing.grain.amount = 0
        // One to two hundredths of the long side away from the snow.
        let near = CGRect(x: 0.48, y: 0.4, width: 0.01, height: 0.2)
        let before = average(LookRenderer(look: plain).render(picture), in: near)
        let after = average(LookRenderer(look: glowing).render(picture), in: near)
        for (dark, lit) in zip(before, after) { #expect(lit - dark < 0.06, "\(look.name)") }
        guard look.id == "dusk" else { return }
        let edge = CGRect(x: 0.495, y: 0.4, width: 0.005, height: 0.2)
        let red = average(LookRenderer(look: glowing).render(picture), in: edge)[0]
        #expect(red - average(LookRenderer(look: plain).render(picture), in: edge)[0] > 0.03, "the edge still glows")
    }

    @Test("the small preview and the large photo look the same", arguments: FilmLook.all)
    func previewMatchesPhoto(look: FilmLook) {
        let renderer = LookRenderer(look: look)
        let preview = renderer.render(scene(width: 480), seed: 1)
        let photo = renderer.render(scene(width: 2_400), seed: 1)
        for part in Self.parts {
            for (small, large) in zip(average(preview, in: part), average(photo, in: part)) {
                #expect(abs(small - large) < 0.02)
            }
        }
    }

    @Test("keeps the size of the picture and has no holes", arguments: FilmLook.all)
    func extent(look: FilmLook) {
        let source = scene(width: 480)
        let result = LookRenderer(look: look).render(source, seed: 3)
        #expect(result.extent == source.extent)
        #expect(average(result, in: CGRect(x: 0, y: 0, width: 1, height: 1)).allSatisfy { $0 > 0.15 && $0 < 0.95 })
    }

    @Test("Silver is grey and Natural is untouched")
    func extremes() throws {
        let source = scene(width: 480)
        let silver = LookRenderer(look: try #require(FilmLook.all.last)).render(source)
        for part in Self.parts {
            let color = average(silver, in: part)
            #expect((color.max() ?? 1) - (color.min() ?? 0) < 0.05)
        }
        #expect(LookRenderer(look: .natural).render(source) === source)
    }

    @Test("grain changes the texture, not the brightness", arguments: FilmLook.all)
    func grain(look: FilmLook) {
        var smooth = look
        smooth.grain.amount = 0
        let grey = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5))
            .cropped(to: CGRect(x: 0, y: 0, width: 600, height: 450))
        let middle = CGRect(x: 0.2, y: 0.2, width: 0.6, height: 0.6)
        let pairs = zip(
            average(LookRenderer(look: look).render(grey, seed: 5), in: middle),
            average(LookRenderer(look: smooth).render(grey), in: middle)
        )
        for (grainy, plain) in pairs { #expect(abs(grainy - plain) < 0.015) }
    }
}
