import CaptureKit
import CoreImage
import CoreVideo
import ImageIO
import ReframeCore
import Vision

extension SceneAnalyzer {
    /// Cuts out what stands in front, and looks at how restless the rest is.
    func findProduct(
        in pixels: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        shape: PhotoShape,
        for reading: inout SceneReading
    ) async {
        let request = GenerateForegroundInstanceMaskRequest()
        // Nothing in front is a normal answer, and so is a frame that could not be read.
        guard let found = try? await request.perform(on: pixels, orientation: orientation) else { return }
        let size = SmallPicture.size(isLandscape: SmallPicture.isLandscape(pixels, orientation: orientation))
        let cutouts = found.allInstances.compactMap { number in
            (try? found.generateMask(for: IndexSet(integer: number))).flatMap { SmallPicture.cutout($0, size: size) }
        }
        guard let product = Cutout.product(among: cutouts), let box = product.box else { return }
        reading.objects = [Subject(object: box)]
        if let brightness = SmallPicture.brightness(of: pixels, orientation: orientation, size: size) {
            let kept = shape.crop(ofRatio: Double(size.width) / Double(size.height))
            reading.clutter = Backdrop.clutter(brightness: brightness, around: product, kept: kept)
        }
    }
}

extension SceneAnalyzer {
    /// Measures how bright the picture and the faces in it are.
    public func light(in pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) async -> LightFacts? {
        let faces = try? await DetectFaceRectanglesRequest().perform(on: pixels, orientation: orientation)
        let size = SmallPicture.size(isLandscape: SmallPicture.isLandscape(pixels, orientation: orientation))
        guard let brightness = SmallPicture.brightness(of: pixels, orientation: orientation, size: size) else {
            return nil
        }
        return LightFacts(
            brightness: brightness,
            width: size.width,
            height: size.height,
            // The largest face is who the photo is about. Strangers further back stand in other light.
            faces: (faces ?? []).map { FrameRect($0.boundingBox) }.max { $0.area < $1.area }.map { [$0] } ?? []
        )
    }
}

/// Pictures small enough to go through dot by dot.
enum SmallPicture {
    struct Size: Equatable {
        let width: Int
        let height: Int
    }

    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let grey = CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)
    private static let colour = CGColorSpace(name: CGColorSpace.sRGB)

    static func size(isLandscape: Bool) -> Size {
        isLandscape ? Size(width: 128, height: 96) : Size(width: 96, height: 128)
    }

    static func isLandscape(_ pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> Bool {
        let isWide = CVPixelBufferGetWidth(pixels) > CVPixelBufferGetHeight(pixels)
        return switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: !isWide
        default: isWide
        }
    }

    /// The picture as the person sees it, in dots.
    static func uprightSize(of pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> CGSize {
        let sides = [CVPixelBufferGetWidth(pixels), CVPixelBufferGetHeight(pixels)].sorted()
        let isWide = isLandscape(pixels, orientation: orientation)
        return CGSize(width: sides[isWide ? 1 : 0], height: sides[isWide ? 0 : 1])
    }

    static func uprightSize(of image: CGImage, orientation: CGImagePropertyOrientation) -> CGSize {
        switch orientation {
        case .left, .leftMirrored, .right, .rightMirrored: CGSize(width: image.height, height: image.width)
        default: CGSize(width: image.width, height: image.height)
        }
    }

    /// The mirror line of the place around these people. Strength 0 when there is none.
    static func symmetry(
        of pixels: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        people: [Person]
    ) -> Symmetry? {
        let size =
            isLandscape(pixels, orientation: orientation) ? Size(width: 32, height: 24) : Size(width: 24, height: 32)
        guard let brightness = brightness(of: pixels, orientation: orientation, size: size) else { return nil }
        return Symmetry.measure(
            brightness: brightness,
            width: size.width,
            height: size.height,
            without: people
        ) ?? Symmetry(axis: 0.5, strength: 0)
    }

    /// A small JPEG. The front camera shows a mirror picture and saves the real one, so this is the real one too.
    static func photo(of frame: VideoFrame, orientation: CGImagePropertyOrientation) -> Data? {
        let upright = CIImage(cvPixelBuffer: frame.pixels).oriented(orientation)
        let real = frame.side == .front ? upright.oriented(.upMirrored) : upright
        let scale = min(1, 900 / max(real.extent.width, real.extent.height, 1))
        let small = real.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let space = CGColorSpace(name: CGColorSpace.displayP3) else { return nil }
        return context.jpegRepresentation(of: small, colorSpace: space)
    }

    /// What a view is made of: a horizon, or mountains under a plain sky.
    static func farAway(in pixels: CVPixelBuffer, orientation: CGImagePropertyOrientation) -> FarAway? {
        let size = size(isLandscape: isLandscape(pixels, orientation: orientation))
        guard let grey = brightness(of: pixels, orientation: orientation, size: size), !grey.isEmpty else { return nil }
        var skyline = Skyline.find(brightness: grey, width: size.width, height: size.height)
        if let end = skyline?.row {
            let colours = dots(of: pixels, orientation: orientation, size: size, format: .RGBA8)
            skyline?.isBlue = Skyline.isBlue(colours: colours ?? [], width: size.width, above: end)
        }
        return FarAway(
            horizons: HorizonLine.find(brightness: grey, width: size.width, height: size.height),
            skyline: skyline,
            light: Double(grey.reduce(0) { $0 + Int($1) }) / Double(grey.count) / 255
        )
    }

    struct FarAway {
        let horizons: [HorizonLine]
        let skyline: Skyline?
        /// How bright it is on average, 0 to 1.
        let light: Double
    }

    /// What seems to grow out of somebody's head, and the top of what stands complete above everybody.
    static func aboveHeads(
        in pixels: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        people: [Person]
    ) -> (mergers: [Merger.Finding], view: ViewAbove?) {
        let size = size(isLandscape: isLandscape(pixels, orientation: orientation))
        guard let brightness = brightness(of: pixels, orientation: orientation, size: size) else { return ([], nil) }
        return (
            Merger.find(brightness: brightness, width: size.width, height: size.height, people: people),
            ViewAbove.find(brightness: brightness, width: size.width, height: size.height, people: people)
        )
    }

    /// Vision's mask has numbers from 0 to 1, or from 0 to 255 in its small version.
    static func cutout(_ mask: CVPixelBuffer, size: Size) -> Cutout? {
        guard CVPixelBufferLockBaseAddress(mask, .readOnly) == kCVReturnSuccess else { return nil }
        defer { CVPixelBufferUnlockBaseAddress(mask, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(mask) else { return nil }
        let width = CVPixelBufferGetWidth(mask)
        let height = CVPixelBufferGetHeight(mask)
        let rowBytes = CVPixelBufferGetBytesPerRow(mask)
        let isFloat = CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent32Float
        guard isFloat || CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8 else { return nil }
        var isCovered: [Bool] = []
        isCovered.reserveCapacity(size.width * size.height)
        for row in 0..<size.height {
            let line = base + (2 * row + 1) * height / (2 * size.height) * rowBytes
            for column in 0..<size.width {
                let place = (2 * column + 1) * width / (2 * size.width)
                isCovered.append(
                    isFloat
                        ? line.load(fromByteOffset: place * MemoryLayout<Float>.stride, as: Float.self) > 0.5
                        : line.load(fromByteOffset: place, as: UInt8.self) > 0
                )
            }
        }
        return Cutout(width: size.width, height: size.height, isCovered: isCovered)
    }

    /// How bright each place is, row by row from the top left of the picture as the person sees it.
    static func brightness(
        of pixels: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        size: Size
    ) -> [UInt8]? { dots(of: pixels, orientation: orientation, size: size, format: .L8) }

    /// - Parameter format: Grey with one byte for each dot, or `RGBA8` with four.
    private static func dots(
        of pixels: CVPixelBuffer,
        orientation: CGImagePropertyOrientation,
        size: Size,
        format: CIFormat
    ) -> [UInt8]? {
        let picture = CIImage(cvPixelBuffer: pixels).oriented(orientation)
        guard picture.extent.width > 0, picture.extent.height > 0 else { return nil }
        let scale = CGAffineTransform(
            scaleX: Double(size.width) / picture.extent.width,
            y: Double(size.height) / picture.extent.height
        )
        let small =
            picture
            .transformed(by: CGAffineTransform(translationX: -picture.extent.minX, y: -picture.extent.minY))
            .transformed(by: scale, highQualityDownsample: true)
        let bytes = format == .L8 ? 1 : 4
        var values = [UInt8](repeating: 0, count: size.width * size.height * bytes)
        context.render(
            small.clampedToExtent(),
            toBitmap: &values,
            rowBytes: size.width * bytes,
            bounds: CGRect(x: 0, y: 0, width: size.width, height: size.height),
            format: format,
            colorSpace: format == .L8 ? grey : colour
        )
        return values
    }
}
