/// A position in a picture: 0 to 1 from the left and from the top.
public struct FramePoint: Equatable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public static let centre = FramePoint(x: 0.5, y: 0.5)
}

/// An area of a picture in the same 0 to 1 units. It may reach outside the picture.
public struct FrameRect: Equatable, Sendable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public init(centre: FramePoint, width: Double, height: Double) {
        self.init(x: centre.x - width / 2, y: centre.y - height / 2, width: width, height: height)
    }

    public static let full = FrameRect(x: 0, y: 0, width: 1, height: 1)

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var centre: FramePoint { FramePoint(x: x + width / 2, y: y + height / 2) }
    public var area: Double { width * height }

    public func union(_ other: FrameRect) -> FrameRect {
        let left = min(x, other.x)
        let top = min(y, other.y)
        return FrameRect(x: left, y: top, width: max(maxX, other.maxX) - left, height: max(maxY, other.maxY) - top)
    }

    /// How much two areas overlap: 0 for not at all, 1 for identical.
    public func overlap(with other: FrameRect) -> Double {
        let width = min(maxX, other.maxX) - max(x, other.x)
        let height = min(maxY, other.maxY) - max(y, other.y)
        guard width > 0, height > 0 else { return 0 }
        let shared = width * height
        return shared / (area + other.area - shared)
    }

    public func contains(_ point: FramePoint) -> Bool {
        point.x >= x && point.x <= maxX && point.y >= y && point.y <= maxY
    }
}
