import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import ReframeCore

/// Makes the finished photo from the original file: look, cut, border and date.
public struct PhotoFinisher: PhotoFinishing {
    public enum Failure: Error { case unreadable, notWritten }

    /// Expensive to make, so everything shares them.
    private static let context = CIContext(options: [.cacheIntermediates: false])
    /// Slower, for the background, where the graphics chip is off limits.
    private static let slowContext = CIContext(options: [.useSoftwareRenderer: true, .cacheIntermediates: false])
    private static let colors = CGColorSpace(name: CGColorSpace.displayP3) ?? CGColorSpaceCreateDeviceRGB()

    private let isInBackground: @Sendable () async -> Bool
    /// Reads a photo with its extra brightness. A simulator cannot do that, so tests bring their own.
    private let readBright: @Sendable (Data) -> CIImage?

    public init(isInBackground: @escaping @Sendable () async -> Bool = { false }) {
        self.init(isInBackground: isInBackground) { data in
            CIImage(data: data, options: [.applyOrientationProperty: true, .expandToHDR: true])
        }
    }

    init(isInBackground: @escaping @Sendable () async -> Bool, readBright: @escaping @Sendable (Data) -> CIImage?) {
        self.isInBackground = isInBackground
        self.readBright = readBright
    }

    /// - Parameters:
    ///   - longestSide: Makes a smaller version, for the screen.
    ///   - seed: Moves the grain. The same photo with the same seed comes out the same.
    public func finish(
        _ original: Data,
        as finish: PhotoFinish,
        longestSide: Double? = nil,
        seed: Int = 0
    ) throws(Failure) -> Data {
        try write(original, as: finish, longestSide: longestSide, seed: seed, with: Self.context)
    }

    private func write(
        _ original: Data,
        as finish: PhotoFinish,
        longestSide: Double?,
        seed: Int,
        with context: CIContext
    ) throws(Failure) -> Data {
        guard var image = CIImage(data: original, options: [.applyOrientationProperty: true]) else {
            throw .unreadable
        }
        let properties = image.properties
        if properties[kCGImagePropertyHasAlpha as String] as? Bool == true {
            // A drawing without a ground would come out black.
            image = image.composited(over: CIImage(color: .white).cropped(to: image.extent))
        }
        if let longestSide {
            let scale = min(1, longestSide / max(image.extent.width, image.extent.height))
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale), highQualityDownsample: true)
        }
        let result = compose(image, as: finish, seed: seed)
        // The pixels are upright now, so the note about turning them has to go.
        var kept = properties
        kept[kCGImagePropertyOrientation as String] = 1
        // Photos gets the place beside the file, and nobody else gets it. The second one can name a town.
        kept[kCGImagePropertyGPSDictionary as String] = nil
        kept[kCGImagePropertyIPTCDictionary as String] = nil
        if var tiff = kept[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            tiff[kCGImagePropertyTIFFOrientation as String] = 1
            kept[kCGImagePropertyTIFFDictionary as String] = tiff
        }
        let options: [CIImageRepresentationOption: Any] = [
            CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.92
        ]
        if longestSide == nil, let bright = brightVersion(of: original, as: finish, seed: seed) {
            // Both together make one file that glows on a bright screen and looks right on every other.
            var both = options
            both[.hdrImage] = bright.settingProperties([:])
            // Apple's own note says how bright the old file was, and this one says it in its own way.
            var notes = kept
            notes[kCGImagePropertyMakerAppleDictionary as String] = nil
            let plain = result.settingProperties(notes)
            if let data = try? context.heif10Representation(of: plain, colorSpace: Self.colors, options: both) {
                return data
            }
        }
        // A photo without the glow is better than one without its border.
        let finished = result.settingProperties(kept)
        if let data = try? context.heif10Representation(of: finished, colorSpace: Self.colors, options: options) {
            return data
        }
        // Without the encoder for the small format, a JPEG is better than nothing.
        guard let data = context.jpegRepresentation(of: finished, colorSpace: Self.colors, options: options) else {
            throw .notWritten
        }
        return data
    }

    /// The same photo with the extra brightness that an iPhone saves next to it. A film look is made for ordinary
    /// brightness, so it goes without.
    private func brightVersion(of original: Data, as finish: PhotoFinish, seed: Int) -> CIImage? {
        guard finish.look == .natural, let image = readBright(original), image.contentHeadroom > 1 else { return nil }
        // Putting pictures together makes Core Image forget how bright they can be.
        return compose(image, as: finish, seed: seed).settingContentHeadroom(image.contentHeadroom)
    }

    public func version(of original: Data, as finish: PhotoFinish, longestSide: Double?) async -> Data? {
        // Nothing to do means nothing is lost, such as the extra brightness of an HDR photo.
        // Whoever gets it is told that it is HEIC, which a photo from the library may not be.
        let isOurs = PhotoFile(data: original).fileExtension == "heic" && !Self.hasPlace(original)
        if finish.changesNothing, longestSide == nil, isOurs { return original }
        // The same photo always gets the same grain.
        let seed = original.count
        if await !isInBackground() {
            let data = await Darkroom.shared.work {
                // Whoever taps through the looks waits for the last one alone.
                Task.isCancelled
                    ? nil : try? write(original, as: finish, longestSide: longestSide, seed: seed, with: Self.context)
            }
            // The app may have been left meanwhile, and then the graphics chip refused.
            if await !isInBackground() { return data }
        }
        return await Darkroom.shared.work {
            Task.isCancelled
                ? nil : try? write(original, as: finish, longestSide: longestSide, seed: seed, with: Self.slowContext)
        }
    }

    /// The camera writes none. A photo from the library can have one.
    private static func hasPlace(_ photo: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(photo as CFData, nil),
            let notes = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
        else { return false }
        return notes[kCGImagePropertyGPSDictionary] != nil || notes[kCGImagePropertyIPTCDictionary] != nil
    }

    /// The part of the photo that a better framing keeps, straight, with its corner at zero.
    static func apply(_ recut: Recut, to image: CIImage) -> CIImage {
        let whole = image.extent
        guard whole.width > 0, whole.height > 0 else { return image }
        let growth = Recut.growth(turn: recut.turn, ratio: whole.width / whole.height)
        // Core Image counts upward, so clockwise is negative.
        // The corners fit exactly, and a hair more keeps them from fading out.
        let turned = image.clampedToExtent().transformed(
            by: CGAffineTransform(translationX: whole.midX, y: whole.midY)
                .rotated(by: -recut.turn * .pi / 180)
                .scaledBy(x: growth, y: growth)
                .translatedBy(x: -whole.midX, y: -whole.midY)
        )
        let part = CGRect(
            x: (whole.minX + recut.frame.x * whole.width).rounded(),
            y: (whole.minY + (1 - recut.frame.maxY) * whole.height).rounded(),
            width: (recut.frame.width * whole.width).rounded(.down),
            height: (recut.frame.height * whole.height).rounded(.down)
        )
        return turned.cropped(to: part).transformed(by: CGAffineTransform(translationX: -part.minX, y: -part.minY))
    }

    func compose(_ image: CIImage, as finish: PhotoFinish, seed: Int) -> CIImage {
        if let recut = finish.recut, image.extent.height > 0 {
            var rest = finish
            rest.recut = nil
            let ratio = image.extent.width / image.extent.height
            rest.subject = finish.subject.map { recut.place(of: $0, ratio: ratio) }
            return compose(Self.apply(recut, to: image), as: rest, seed: seed)
        }
        let source = image.transformed(
            by: CGAffineTransform(translationX: -image.extent.minX, y: -image.extent.minY)
        )
        let size = source.extent.size
        let layout = finish.layout(width: size.width, height: size.height)
        let canvas = CGRect(x: 0, y: 0, width: layout.canvasWidth, height: layout.canvasHeight)
        // Core Image counts from the bottom left.
        func flipped(_ rect: FrameRect, in height: Double) -> CGRect {
            CGRect(x: rect.x, y: height - rect.maxY, width: rect.width, height: rect.height)
        }
        let cut = flipped(layout.cut, in: size.height)
        let place = flipped(layout.photo, in: canvas.height)
        // The look comes first and sees the whole photo, so a cut never changes the colours.
        var result = LookRenderer(look: finish.look).render(source, seed: seed)
            .cropped(to: cut)
            .transformed(by: CGAffineTransform(translationX: place.minX - cut.minX, y: place.minY - cut.minY))
        if canvas != place {
            result = result.composited(over: CIImage(color: paper(for: finish)).cropped(to: canvas))
        }
        if finish.border == .film {
            for strip in strips(around: place, on: canvas) { result = strip.composited(over: result) }
        }
        if let text = finish.stamp, let stamp = stamp(text, height: layout.stampHeight) {
            let corner = CGAffineTransform(
                translationX: place.maxX - layout.stampMargin - stamp.extent.maxX,
                y: place.minY + layout.stampMargin - stamp.extent.minY
            )
            result = stamp.transformed(by: corner).composited(over: result)
        }
        return result.cropped(to: canvas)
    }

    private func paper(for finish: PhotoFinish) -> CIColor {
        switch finish.border {
        case .white, .none: CIColor(red: 0.98, green: 0.975, blue: 0.96)
        case .black: CIColor(red: 0.03, green: 0.03, blue: 0.035)
        case .film: CIColor(red: 0.07, green: 0.05, blue: 0.04)
        }
    }

    /// The two rows of holes above and below the photo.
    private func strips(around photo: CGRect, on canvas: CGRect) -> [CIImage] {
        let height = min(photo.minY, canvas.height - photo.maxY)
        guard height >= 4 else { return [] }
        let holes = PhotoBorder.perforations(length: canvas.width, stripHeight: height)
        let strip = draw(width: canvas.width, height: height) { context in
            context.setFillColor(CGColor(red: 0.93, green: 0.9, blue: 0.84, alpha: 1))
            for hole in holes {
                let rect = CGRect(
                    x: hole.x * canvas.width,
                    y: hole.y * height,
                    width: hole.width * canvas.width,
                    height: hole.height * height
                )
                let round = min(rect.width, rect.height) * 0.22
                context.addPath(CGPath(roundedRect: rect, cornerWidth: round, cornerHeight: round, transform: nil))
            }
            context.fillPath()
        }
        guard let strip else { return [] }
        return [strip, strip.transformed(by: CGAffineTransform(translationX: 0, y: canvas.height - height))]
    }

    /// Warm digits with a little glow, as if light had burned them in.
    private func stamp(_ text: String, height: Double) -> CIImage? {
        let (bars, width) = DateStamp.bars(for: text)
        guard !bars.isEmpty, height >= 4 else { return nil }
        let line = height * 0.13
        let room = height * 0.6
        return draw(width: width * height + 2 * room, height: height + 2 * room) { context in
            context.translateBy(x: room, y: room)
            context.setLineCap(.round)
            context.setLineWidth(line)
            context.setStrokeColor(CGColor(red: 1, green: 0.55, blue: 0.2, alpha: 0.95))
            context.setShadow(
                offset: .zero,
                blur: height * 0.35,
                color: CGColor(red: 1, green: 0.3, blue: 0.05, alpha: 0.9)
            )
            for bar in bars {
                context.move(to: CGPoint(x: bar.start.x * height, y: (1 - bar.start.y) * height))
                context.addLine(to: CGPoint(x: bar.end.x * height, y: (1 - bar.end.y) * height))
            }
            context.strokePath()
        }
    }

    private func draw(width: Double, height: Double, _ content: (CGContext) -> Void) -> CIImage? {
        let context = CGContext(
            data: nil,
            width: Int(width.rounded(.up)),
            height: Int(height.rounded(.up)),
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: Self.colors,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
        guard let context else { return nil }
        content(context)
        return context.makeImage().map { CIImage(cgImage: $0) }
    }
}

/// Makes one photo at a time, because each takes hundreds of megabytes.
private actor Darkroom {
    static let shared = Darkroom()

    func work(_ job: @Sendable () -> Data?) -> Data? { autoreleasepool { job() } }
}
