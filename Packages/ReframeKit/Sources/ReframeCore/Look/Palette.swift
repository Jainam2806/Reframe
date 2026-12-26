import Foundation

/// An sRGB colour as plain numbers, so its contrast can be tested without a screen.
public struct Tint: Equatable, Sendable {
    public let red: Double
    public let green: Double
    public let blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    public init(_ hex: UInt32) {
        red = Double(hex >> 16 & 0xFF) / 255
        green = Double(hex >> 8 & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    /// The WCAG contrast ratio: 1 for the same colour, 21 for black on white.
    public func contrast(with other: Tint) -> Double {
        let brighter = max(luminance, other.luminance)
        let darker = min(luminance, other.luminance)
        return (brighter + 0.05) / (darker + 0.05)
    }

    private var luminance: Double {
        func linear(_ channel: Double) -> Double {
            channel <= 0.040_45 ? channel / 12.92 : pow((channel + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

/// The colours of the camera around the picture. See docs/design.md for the reasons behind them.
public struct Palette: Equatable, Sendable {
    /// The camera body around the picture. Dark, so the picture is the brightest thing on the screen.
    public let body: Tint
    public let ink: Tint
    public let quietInk: Tint
    /// Only for guidance: the way to go, and the moment to shoot.
    public let signal: Tint
    /// Marks on top of the signal colour.
    public let onSignal: Tint

    public static let ring = Palette(
        body: Tint(0x101214),
        ink: Tint(0xF7F5F0),
        quietInk: Tint(0xA9ABB0),
        signal: Tint(0xFF6A45),
        onSignal: Tint(0x1B0F0B)
    )
}
