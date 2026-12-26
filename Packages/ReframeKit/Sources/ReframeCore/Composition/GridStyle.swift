/// The guide lines drawn over the camera picture.
public enum GridStyle: String, CaseIterable, Sendable {
    case thirds, golden, centre, off

    /// The style after this one, so one button can step through them all.
    public var next: GridStyle {
        let all = Self.allCases
        let index = all.firstIndex(of: self) ?? 0
        return all[(index + 1) % all.count]
    }

    /// Where lines cross the picture, in shares of its width and of its height. Both directions use the same places.
    public var lines: [Double] {
        switch self {
        case .thirds: [1.0 / 3, 2.0 / 3]
        // The golden ratio splits a side at about 38 and 62 percent.
        case .golden: [0.381_966, 0.618_034]
        case .centre: [0.5]
        case .off: []
        }
    }
}
