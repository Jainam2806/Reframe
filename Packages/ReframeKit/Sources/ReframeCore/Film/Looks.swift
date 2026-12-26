extension FilmLook {
    /// The photo as the camera made it.
    public static let natural = FilmLook(id: "natural", name: "Natural")

    /// Reframe's own looks, made for people and travel. None of them copies a film or another app.
    public static let all: [FilmLook] = [natural, highland, dusk, chai, monsoon, silver]

    /// The look on the left or right of this one. After the last comes the first.
    public func neighbour(isForward: Bool) -> FilmLook {
        let place = Self.all.firstIndex(of: self) ?? 0
        return Self.all[(place + (isForward ? 1 : Self.all.count - 1)) % Self.all.count]
    }

    /// Clear mountain air: deep blue shadows, warm light, honest skin.
    static let highland = make("highland", "Highland") { look in
        look.tone = Tone(exposure: 0.02, contrast: 0.16, fade: 0.13, white: 0.985)
        look.color.saturation = 1.04
        look.color.warmth = 0.12
        look.color.shadows = Cast(hue: 235, strength: 0.015)
        look.color.highlights = Cast(hue: 80, strength: 0.012)
        look.color.hues = [
            HueShift(hue: 245, reach: 55, turn: 0, saturation: 1, light: -0.02),
            HueShift(hue: 135, reach: 45, turn: -4, saturation: 0.82),
        ]
        look.grain = Grain(amount: 0.18, size: 0.8)
        look.glow = Glow(amount: 0.12, radius: 0.012, threshold: 0.8)
        look.vignette = 0.12
    }

    /// The last half hour of sun, also at noon.
    static let dusk = make("dusk", "Dusk") { look in
        look.tone = Tone(exposure: 0.05, contrast: 0.06, fade: 0.17, white: 0.97)
        look.color.saturation = 1.02
        look.color.warmth = 0.28
        look.color.pink = 0.1
        look.color.shadows = Cast(hue: 330, strength: 0.014)
        look.color.highlights = Cast(hue: 72, strength: 0.022)
        look.color.hues = [
            HueShift(hue: 250, reach: 60, turn: 2, saturation: 0.9),
            HueShift(hue: 135, reach: 45, turn: -4, saturation: 0.78),
        ]
        look.grain = Grain(amount: 0.24, size: 0.95)
        look.glow = Glow(amount: 0.32, radius: 0.018, threshold: 0.72)
        look.vignette = 0.16
    }

    /// Soft and brown, for tables, faces and small rooms.
    static let chai = make("chai", "Chai") { look in
        look.tone = Tone(exposure: 0.06, contrast: -0.06, fade: 0.20, white: 0.955)
        look.color.saturation = 0.86
        look.color.warmth = 0.34
        look.color.shadows = Cast(hue: 60, strength: 0.018)
        look.color.highlights = Cast(hue: 85, strength: 0.014)
        look.color.hues = [
            HueShift(hue: 250, reach: 70, saturation: 0.72),
            HueShift(hue: 140, reach: 50, turn: -8, saturation: 0.62),
        ]
        look.grain = Grain(amount: 0.28, size: 1)
        look.glow = Glow(amount: 0.18, radius: 0.016, threshold: 0.78)
        look.vignette = 0.1
    }

    /// Rain in the hills: quiet, cool and green.
    static let monsoon = make("monsoon", "Monsoon") { look in
        look.tone = Tone(exposure: -0.02, contrast: 0.04, fade: 0.19, white: 0.96)
        look.color.saturation = 0.78
        look.color.warmth = -0.12
        look.color.pink = -0.12
        look.color.shadows = Cast(hue: 195, strength: 0.022)
        look.color.highlights = Cast(hue: 110, strength: 0.008)
        look.color.hues = [
            HueShift(hue: 45, reach: 40, saturation: 1.14),
            HueShift(hue: 135, reach: 50, turn: 4, saturation: 0.72, light: -0.03),
        ]
        look.grain = Grain(amount: 0.26, size: 0.95)
        look.glow = Glow(amount: 0.08, radius: 0.012, threshold: 0.82)
        look.vignette = 0.18
    }

    /// Black and white with weight.
    static let silver = make("silver", "Silver") { look in
        look.tone = Tone(exposure: 0.02, contrast: 0.3, fade: 0.10, white: 0.98)
        look.color.saturation = 0
        look.color.shadows = Cast(hue: 70, strength: 0.004)
        look.color.highlights = Cast(hue: 80, strength: 0.004)
        // Like a yellow filter in front of the lens: darker skies, brighter skin.
        look.color.hues = [
            HueShift(hue: 250, reach: 60, light: -0.09),
            HueShift(hue: 50, reach: 45, light: 0.035),
        ]
        look.grain = Grain(amount: 0.42, size: 1.1)
        look.glow = Glow(amount: 0.1, radius: 0.014, threshold: 0.8)
        look.vignette = 0.2
    }

    private static func make(_ id: String, _ name: String, _ change: (inout FilmLook) -> Void) -> FilmLook {
        var look = FilmLook(id: id, name: name)
        change(&look)
        return look
    }
}
