/// Zoom arithmetic for phones with several back lenses.
public enum LensZoom {
    /// The device zoom factor that people know as "1x".
    ///
    /// A multi-lens camera counts from its widest lens. When that is the ultra-wide, a factor of 1.0
    /// means 0.5x to the person holding the phone, and the main lens takes over at the first switch point.
    public static func mainLensFactor(startsAtUltraWide: Bool, switchOverFactors: [Double]) -> Double {
        guard startsAtUltraWide, let first = switchOverFactors.first else { return 1 }
        return first
    }
}
