import CoreImage
import CoreImage.CIFilterBuiltins
import ReframeCore

/// Turns a picture into a film look. The live view and the saved photo go through the same steps.
///
/// Every size is a share of the picture's long side, so a small preview and a large photo come out alike.
public struct LookRenderer: Sendable {
    public let look: FilmLook
    private let cube: Data
    private static let cubeSize = 33

    public init(look: FilmLook) {
        self.look = look
        cube = ColorCube(look: look, in: .displayP3, size: Self.cubeSize).values.withUnsafeBytes { Data($0) }
    }

    /// - Parameter seed: Moves the grain. The same seed gives the same photo again.
    public func render(_ image: CIImage, seed: Int = 0) -> CIImage {
        guard look != .natural else { return image }
        let longSide = max(image.extent.width, image.extent.height)
        var result = colored(image)
        if look.glow.amount > 0 { result = glowing(result, source: image, longSide: longSide) }
        if look.vignette > 0 { result = darkenedAtTheCorners(result) }
        if look.grain.amount > 0 { result = grained(result, longSide: longSide, seed: seed) }
        return result.cropped(to: image.extent)
    }

    private func colored(_ image: CIImage) -> CIImage {
        let filter = CIFilter.colorCubeWithColorSpace()
        filter.inputImage = image
        filter.cubeDimension = Float(Self.cubeSize)
        filter.cubeData = cube
        filter.colorSpace = CGColorSpace(name: CGColorSpace.displayP3)
        return filter.outputImage ?? image
    }

    /// Bright light passes the film, bounces off its back and returns red and blurred.
    private func glowing(_ image: CIImage, source: CIImage, longSide: Double) -> CIImage {
        let threshold = look.glow.threshold
        let slope = 1 / (1 - threshold)
        // What is brighter than the threshold, as a grey picture from 0 to 1.
        let bright = CIFilter.colorMatrix()
        bright.inputImage = source
        let weights = CIVector(x: 0.2126 * slope, y: 0.7152 * slope, z: 0.0722 * slope, w: 0)
        bright.rVector = weights
        bright.gVector = weights
        bright.bVector = weights
        bright.aVector = CIVector(x: 0, y: 0, z: 0, w: 1)
        let offset = -threshold * slope
        bright.biasVector = CIVector(x: offset, y: offset, z: offset, w: 0)
        let clamp = CIFilter.colorClamp()
        clamp.inputImage = bright.outputImage

        let blur = CIFilter.gaussianBlur()
        blur.inputImage = clamp.outputImage?.clampedToExtent()
        blur.radius = Float(longSide * look.glow.radius)

        let tint = CIFilter.colorMatrix()
        tint.inputImage = blur.outputImage?.cropped(to: source.extent)
        let amount = look.glow.amount
        tint.rVector = CIVector(x: amount, y: 0, z: 0, w: 0)
        // Black and white film has the same halo without the colour.
        let isGrey = look.color.saturation == 0
        tint.gVector = CIVector(x: 0, y: amount * (isGrey ? 1 : 0.35), z: 0, w: 0)
        tint.bVector = CIVector(x: 0, y: 0, z: amount * (isGrey ? 1 : 0.12), w: 0)

        let screen = CIFilter.screenBlendMode()
        screen.inputImage = tint.outputImage
        screen.backgroundImage = image
        return screen.outputImage ?? image
    }

    private func darkenedAtTheCorners(_ image: CIImage) -> CIImage {
        let extent = image.extent
        let corner = hypot(extent.width, extent.height) / 2
        let shade = CIFilter.radialGradient()
        shade.center = CGPoint(x: extent.midX, y: extent.midY)
        shade.radius0 = Float(corner * 0.45)
        shade.radius1 = Float(corner)
        shade.color0 = CIColor.white
        let dark = 1 - look.vignette
        shade.color1 = CIColor(red: dark, green: dark, blue: dark)
        let multiply = CIFilter.multiplyBlendMode()
        multiply.inputImage = shade.outputImage?.cropped(to: extent)
        multiply.backgroundImage = image
        return multiply.outputImage ?? image
    }

    private func grained(_ image: CIImage, longSide: Double, seed: Int) -> CIImage {
        guard let noise = CIFilter.randomGenerator().outputImage else { return image }
        // One channel of the noise as grey around the middle, weaker for finer looks.
        let grey = CIFilter.colorMatrix()
        let strength = look.grain.amount * 0.5
        // The noise is see-through at random, which would turn into white specks.
        grey.inputImage = noise.transformed(by: transform(longSide: longSide, seed: seed))
            .cropped(to: image.extent)
            .settingAlphaOne(in: image.extent)
        let weights = CIVector(x: strength, y: 0, z: 0, w: 0)
        grey.rVector = weights
        grey.gVector = weights
        grey.bVector = weights
        grey.aVector = CIVector(x: 0, y: 0, z: 0, w: 0)
        let middle = 0.5 - strength / 2
        grey.biasVector = CIVector(x: middle, y: middle, z: middle, w: 1)
        // Soft light leaves pure black and white alone, like grain on real film.
        let blend = CIFilter.softLightBlendMode()
        blend.inputImage = grey.outputImage?.cropped(to: image.extent)
        blend.backgroundImage = image
        return blend.outputImage ?? image
    }

    private func transform(longSide: Double, seed: Int) -> CGAffineTransform {
        let scale = max(1, longSide * look.grain.size / 1_000)
        // Far apart for neighbouring seeds, so the grain jumps instead of sliding. Whole grains keep it sharp.
        let across = Double(abs(seed % 509) * 193 % 509)
        let down = Double(abs(seed % 503) * 317 % 503)
        return CGAffineTransform(scaleX: scale, y: scale).translatedBy(x: -across, y: -down)
    }
}
