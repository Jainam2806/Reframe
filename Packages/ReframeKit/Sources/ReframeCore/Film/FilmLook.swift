import Foundation

/// A film look as plain numbers. The preview and the saved photo are both made from this, so they match.
public struct FilmLook: Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var tone = Tone()
    public var color = ColorShift()
    public var grain = Grain()
    public var glow = Glow()
    /// How much darker the corners are, 0 to 1.
    public var vignette = 0.0

    /// Light and dark.
    public struct Tone: Equatable, Sendable {
        /// Brighter above 0.
        public var exposure = 0.0
        /// Steeper in the middle above 0.
        public var contrast = 0.0
        /// How bright the deepest black is. Film never gets fully black.
        public var fade = 0.0
        /// How bright the whitest white is.
        public var white = 1.0

        public init(exposure: Double = 0, contrast: Double = 0, fade: Double = 0, white: Double = 1) {
            self.exposure = exposure
            self.contrast = contrast
            self.fade = fade
            self.white = white
        }
    }

    public struct ColorShift: Equatable, Sendable {
        /// 0 is black and white.
        public var saturation = 1.0
        /// Yellow above 0, blue below.
        public var warmth = 0.0
        /// Pink above 0, green below.
        public var pink = 0.0
        /// Colours laid over the dark and the bright parts.
        public var shadows = Cast()
        public var highlights = Cast()
        /// Changes for single colours, such as calmer greens.
        public var hues: [HueShift] = []
    }

    /// A hue in degrees and how strong it is.
    public struct Cast: Equatable, Sendable {
        public var hue = 0.0
        public var strength = 0.0

        public init(hue: Double = 0, strength: Double = 0) {
            self.hue = hue
            self.strength = strength
        }
    }

    public struct HueShift: Equatable, Sendable {
        /// The middle of the range in degrees, and how far it reaches to each side.
        public var hue: Double
        public var reach: Double
        public var turn: Double
        public var saturation: Double
        public var light: Double

        public init(hue: Double, reach: Double = 50, turn: Double = 0, saturation: Double = 1, light: Double = 0) {
            self.hue = hue
            self.reach = reach
            self.turn = turn
            self.saturation = saturation
            self.light = light
        }
    }

    public struct Grain: Equatable, Sendable {
        /// 0 to 1.
        public var amount = 0.0
        /// The size of a grain, in thousandths of the photo's long side.
        public var size = 0.9
    }

    /// The red light that bleeds out of bright edges on real film.
    public struct Glow: Equatable, Sendable {
        public var amount = 0.0
        /// In shares of the photo's long side. On film it is a thin edge. Wider, snow turns dark hair red.
        public var radius = 0.006
        /// Only what is brighter than this glows.
        public var threshold = 0.75
    }

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }

    /// What this look makes of one colour.
    public func develop(_ color: Tint, in space: ScreenSpace = .standard) -> Tint {
        var lab = OkLab(color, in: space)
        let original = lab.light
        lab.light = curve(lab.light)
        // Contrast without this would also make the colours louder.
        let ratio = original > 0.001 ? min(1.6, lab.light / original) : 1
        lab.red *= ratio
        lab.yellow *= ratio

        let hue = lab.hue
        let chroma = lab.chroma / max(ratio, 0.001)
        let isColorful = smoothstep(lab.chroma, from: 0.02, to: 0.07)
        for shift in self.color.hues {
            let distance = abs((hue - shift.hue + 540).truncatingRemainder(dividingBy: 360) - 180)
            let share = (1 - smoothstep(distance, from: shift.reach * 0.35, to: shift.reach)) * isColorful
            lab = lab.turned(by: shift.turn * share, strength: 1 + (shift.saturation - 1) * share)
            lab.light += shift.light * share
        }
        lab.red *= self.color.saturation
        lab.yellow *= self.color.saturation

        // A colour cast over the shadows would hit dark skin hardest, so everything skin-coloured gets less of it.
        let skinDistance = abs((hue - 52 + 540).truncatingRemainder(dividingBy: 360) - 180)
        let isSkinLike = max(isColorful, smoothstep(chroma / max(original, 0.05), from: 0.07, to: 0.14))
        let care = 1 - 0.75 * (1 - smoothstep(skinDistance, from: 18, to: 45)) * isSkinLike

        // Casts fade out toward pure black and white, or paper and a night sky would turn into colour. Black is what
        // was black before, because a faded look lifts it.
        let ends = smoothstep(original, from: 0.05, to: 0.3) * (1 - smoothstep(lab.light, from: 0.85, to: 1) * 0.7)
        lab.yellow += self.color.warmth * 0.05 * ends * care
        lab.red += self.color.pink * 0.05 * ends * care
        let brightness = smoothstep(lab.light, from: 0.25, to: 0.85)
        lab.add(self.color.shadows, share: (1 - brightness) * ends * care)
        lab.add(self.color.highlights, share: brightness * ends * care)
        return lab.color(in: space)
    }

    /// The tone curve on perceived lightness, 0 to 1.
    func curve(_ light: Double) -> Double {
        let exposed = pow(min(max(light, 0), 1), exp(-tone.exposure))
        // An S through the middle grey. Both ends bend gently, like the toe and shoulder of film.
        let middle = 0.6
        let steep = 1 + tone.contrast
        let bent =
            exposed < middle
            ? middle * pow(exposed / middle, steep)
            : 1 - (1 - middle) * pow((1 - exposed) / (1 - middle), steep)
        return tone.white * bent + tone.fade * pow(1 - bent, 4)
    }
}

extension OkLab {
    fileprivate mutating func add(_ cast: FilmLook.Cast, share: Double) {
        let angle = cast.hue * .pi / 180
        red += cos(angle) * cast.strength * share
        yellow += sin(angle) * cast.strength * share
    }
}

func smoothstep(_ value: Double, from low: Double, to high: Double) -> Double {
    let share = min(max((value - low) / (high - low), 0), 1)
    return share * share * (3 - 2 * share)
}

/// A look worked out for a grid of colours, which is how the graphics chip applies it to millions of pixels.
public struct ColorCube: Sendable {
    public let size: Int
    /// Red, green, blue and alpha for every grid point. Red moves fastest.
    public let values: [Float]

    public init(look: FilmLook, in space: ScreenSpace = .displayP3, size: Int = 33) {
        self.size = size
        let last = Double(size - 1)
        var values: [Float] = []
        values.reserveCapacity(size * size * size * 4)
        for blue in 0..<size {
            for green in 0..<size {
                for red in 0..<size {
                    let color = Tint(red: Double(red) / last, green: Double(green) / last, blue: Double(blue) / last)
                    let result = look.develop(color, in: space)
                    values += [Float(result.red), Float(result.green), Float(result.blue), 1]
                }
            }
        }
        self.values = values
    }
}
