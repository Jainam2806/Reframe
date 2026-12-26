import Foundation

/// Björn Ottosson's OkLab, a colour space where equal steps look equal. Hue changes in it do not change brightness,
/// which is what makes a look feel like film and not like a filter.
/// Formulas: bottosson.github.io/posts/oklab/ (public domain).
struct OkLab: Equatable, Sendable {
    var light: Double
    /// Green to red.
    var red: Double
    /// Blue to yellow.
    var yellow: Double

    init(light: Double, red: Double, yellow: Double) {
        self.light = light
        self.red = red
        self.yellow = yellow
    }

    /// From a colour with 0 to 1 for each channel.
    init(_ color: Tint, in space: ScreenSpace) {
        let linear = space.toLinear(
            SIMD3(
                Self.linear(color.red),
                Self.linear(color.green),
                Self.linear(color.blue)
            )
        )
        let (red, green, blue) = (linear.x, linear.y, linear.z)
        let long = cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue)
        let medium = cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue)
        let short = cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue)
        light = 0.2104542553 * long + 0.7936177850 * medium - 0.0040720468 * short
        self.red = 1.9779984951 * long - 2.4285922050 * medium + 0.4505937099 * short
        yellow = 0.0259040371 * long + 0.7827717662 * medium - 0.8086757660 * short
    }

    /// Colours the screen cannot show lose strength, not hue.
    func color(in space: ScreenSpace) -> Tint {
        func isShowable(_ lab: OkLab) -> Bool {
            let channels = lab.channels(in: space)
            return channels.min() >= -0.0005 && channels.max() <= 1.0005
        }
        if isShowable(self) { return clamped(in: space) }
        var low = 0.0
        var high = 1.0
        for _ in 0..<12 {
            let middle = (low + high) / 2
            if isShowable(weakened(to: middle)) { low = middle } else { high = middle }
        }
        return weakened(to: low).clamped(in: space)
    }

    var chroma: Double { hypot(red, yellow) }
    /// Degrees: about 30 is red, 110 yellow, 145 green, 260 blue.
    var hue: Double {
        let degrees = atan2(yellow, red) * 180 / .pi
        return degrees < 0 ? degrees + 360 : degrees
    }

    func turned(by degrees: Double, strength: Double = 1) -> OkLab {
        let angle = degrees * .pi / 180
        return OkLab(
            light: light,
            red: (red * cos(angle) - yellow * sin(angle)) * strength,
            yellow: (red * sin(angle) + yellow * cos(angle)) * strength
        )
    }

    private func weakened(to share: Double) -> OkLab {
        OkLab(light: min(max(light, 0), 1), red: red * share, yellow: yellow * share)
    }

    private func channels(in space: ScreenSpace) -> SIMD3<Double> {
        let long = pow(light + 0.3963377774 * red + 0.2158037573 * yellow, 3)
        let medium = pow(light - 0.1055613458 * red - 0.0638541728 * yellow, 3)
        let short = pow(light - 0.0894841775 * red - 1.2914855480 * yellow, 3)
        return space.fromLinear(
            SIMD3(
                4.0767416621 * long - 3.3077115913 * medium + 0.2309699292 * short,
                -1.2684380046 * long + 2.6097574011 * medium - 0.3413193965 * short,
                -0.0041960863 * long - 0.7034186147 * medium + 1.7076147010 * short
            )
        )
    }

    private func clamped(in space: ScreenSpace) -> Tint {
        let channels = channels(in: space)
        return Tint(
            red: Self.encoded(channels.x),
            green: Self.encoded(channels.y),
            blue: Self.encoded(channels.z)
        )
    }

    private static func linear(_ value: Double) -> Double {
        value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
    }

    private static func encoded(_ value: Double) -> Double {
        let value = min(max(value, 0), 1)
        return value <= 0.0031308 ? value * 12.92 : 1.055 * pow(value, 1 / 2.4) - 0.055
    }
}

/// The colours a file or a screen can hold. iPhone photos use the wider Display P3.
public enum ScreenSpace: Sendable {
    case standard, displayP3

    /// To the red, green and blue of an ordinary screen, where wide colours get values outside 0 to 1.
    fileprivate func toLinear(_ color: SIMD3<Double>) -> SIMD3<Double> {
        guard self == .displayP3 else { return color }
        return color.x * SIMD3(1.2249401763, -0.0420569547, -0.0196375546)
            + color.y * SIMD3(-0.2249401763, 1.0420569547, -0.0786360456)
            + color.z * SIMD3(0, 0, 1.0982736001)
    }

    fileprivate func fromLinear(_ color: SIMD3<Double>) -> SIMD3<Double> {
        guard self == .displayP3 else { return color }
        return color.x * SIMD3(0.8224619687, 0.0331941989, 0.0170826307)
            + color.y * SIMD3(0.1775380313, 0.9668058011, 0.0723974407)
            + color.z * SIMD3(0, 0, 0.9105199286)
    }
}
