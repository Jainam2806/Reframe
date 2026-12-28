/// A place that mirrors itself from left to right, like a doorway, an arch or the front of a temple.
///
/// It is the one kind of place where the middle beats a third.
public struct Symmetry: Codable, Equatable, Sendable {
    /// Where the mirror line stands, from left to right.
    public var axis: Double
    /// 1 when both sides are the same, 0 when they have nothing to do with each other.
    public var strength: Double

    public init(axis: Double, strength: Double) {
        self.axis = axis
        self.strength = strength
    }

    /// How far from the middle a mirror line is looked for. Further out, one side is mostly missing.
    static let reach = 0.1
    /// Less difference than this between places is a wall or a sky. A smooth surface mirrors itself and means nothing.
    static let leastContrast = 0.002

    /// Compares both sides of a small picture.
    ///
    /// - Parameters:
    ///   - brightness: Row by row from the top left, 0 to 255. About 32 by 24 is enough.
    ///   - people: Left out, because a person is much the same on both sides wherever they stand.
    public static func measure(brightness: [UInt8], width: Int, height: Int, without people: [Person]) -> Symmetry? {
        guard width >= 8, height >= 8, brightness.count == width * height else { return nil }
        let hidden = people.map { place(of: $0, width: width, height: height) }
        let isKept = (0..<height).flatMap { row in
            (0..<width).map { column in
                let place = FramePoint(
                    x: (Double(column) + 0.5) / Double(width),
                    y: (Double(row) + 0.5) / Double(height)
                )
                return !hidden.contains { $0.contains(place) }
            }
        }
        // Sky above ground mirrors itself in every wide view, so each row counts from its own average.
        let relief = (0..<height).flatMap { row -> [Double] in
            let places = row * width..<(row + 1) * width
            let kept = places.filter { isKept[$0] }.map { Double(brightness[$0]) / 255 }
            let average = kept.reduce(0, +) / Double(max(1, kept.count))
            return places.map { Double(brightness[$0]) / 255 - average }
        }
        let shift = Int(reach * 2 * Double(width))
        return (width - 1 - shift...width - 1 + shift)
            .compactMap { strength(around: $0, relief: relief, isKept: isKept, width: width) }
            .max { $0.strength < $1.strength }
    }

    /// Where a person may be, with room for elbows, a bag and a shadow. Next to a plain wall any of those would do.
    private static func place(of person: Person, width: Int, height: Int) -> FrameRect {
        var box = person.box
        if let face = person.face, box.height < face.height * 2 {
            // Only a head was found, and the body is under it.
            box.x -= face.width
            box.width += face.width * 2
            box.height = face.height * Person.facesPerBody
        }
        let across = box.width * 0.25 + 1 / Double(width)
        let down = box.height * 0.05 + 1 / Double(height)
        return FrameRect(
            x: box.x - across,
            y: box.y - down,
            width: box.width + across * 2,
            height: box.height + down * 2
        )
    }

    /// - Parameter sum: Two columns that mirror each other add up to this.
    private static func strength(around sum: Int, relief: [Double], isKept: [Bool], width: Int) -> Symmetry? {
        var alike = 0.0
        var contrast = 0.0
        var count = 0
        for start in stride(from: 0, to: relief.count, by: width) {
            for column in max(0, sum - width + 1)...min(width - 1, sum) {
                let (here, there) = (start + column, start + sum - column)
                guard isKept[here], isKept[there] else { continue }
                alike += relief[here] * relief[there]
                contrast += relief[here] * relief[here]
                count += 1
            }
        }
        // With most of the place hidden there is nothing to say about it.
        guard count * 3 > relief.count, contrast / Double(count) >= leastContrast else { return nil }
        return Symmetry(axis: (Double(sum) + 1) / 2 / Double(width), strength: max(0, alike / contrast))
    }
}
