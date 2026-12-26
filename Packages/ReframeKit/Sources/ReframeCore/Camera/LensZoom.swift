import Foundation

/// One stop on the zoom row, such as 0.5 or 2.
public struct LensStop: Equatable, Sendable, Identifiable {
    /// What people call it: 1 for the main lens.
    public let zoom: Double
    /// What the camera calls it.
    public let deviceFactor: Double

    public var id: Double { zoom }

    /// Short, the way it looks on the row: ".5", "1", "2".
    public var label: String {
        let rounded = (zoom * 10).rounded() / 10
        let text = rounded == rounded.rounded() ? String(Int(rounded)) : String(rounded)
        return text.hasPrefix("0.") ? String(text.dropFirst()) : text
    }
}

/// Zoom arithmetic for phones with several lenses.
public enum LensZoom {
    /// The device zoom factor that people know as "1x".
    ///
    /// A multi-lens camera counts from its widest lens. When that is the ultra-wide, a factor of 1.0
    /// means 0.5x to the person holding the phone, and the main lens takes over at the first switch point.
    public static func mainLensFactor(startsAtUltraWide: Bool, switchOverFactors: [Double]) -> Double {
        guard startsAtUltraWide, let first = switchOverFactors.first else { return 1 }
        return first
    }

    /// The stops worth a button: every lens, and every sharp crop from the middle of a sensor.
    public static func stops(
        startsAtUltraWide: Bool,
        switchOverFactors: [Double],
        sharpCropFactors: [Double] = [],
        maximum: Double
    ) -> [LensStop] {
        let main = mainLensFactor(startsAtUltraWide: startsAtUltraWide, switchOverFactors: switchOverFactors)
        let factors = Set([1] + switchOverFactors + sharpCropFactors).filter { $0 <= maximum }.sorted()
        var stops: [LensStop] = []
        for factor in factors {
            // Two stops that read almost the same would only be confusing.
            if let last = stops.last, factor / last.deviceFactor < 1.2 { continue }
            stops.append(LensStop(zoom: factor / main, deviceFactor: factor))
        }
        return stops
    }
}
