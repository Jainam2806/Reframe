/// Something large that stands complete above everybody's heads, like a temple, a gate or a range of mountains.
///
/// Whoever stands low in front of it stands there on purpose. Aiming down to bring their eyes to the upper third would
/// cut its top off, which is the photo.
public enum ViewAbove: Codable, Equatable, Sendable {
    /// Somebody looked and found nothing like it.
    case nothing
    /// The highest point of it, from 0 at the top of the picture to 1.
    case top(Double)

    /// How much of the width has to be covered, and how much of that has to be on the same side of the brightness.
    private static let covers = 0.75
    private static let agrees = 0.85
    /// Snow against a blue sky is the lighter one. So is a wall below a dark ceiling, so it takes more to believe it.
    private static let coversWhenLighter = 0.9
    /// A smaller difference than this does not catch the eye.
    private static let contrast = 22

    /// - Parameter brightness: Row by row from the top left, 0 to 255. About 96 by 128 is enough.
    public static func find(brightness: [UInt8], width: Int, height: Int, people: [Person]) -> ViewAbove {
        guard width > 8, height > 8, brightness.count == width * height else { return .nothing }
        // Somebody who reaches this far up leaves nothing above them to keep.
        guard let heads = people.map(\.box.y).min(), heads > 0.15 else { return .nothing }
        let last = Int(heads * Double(height)) - 3
        // Sky has to be left above it, or it runs out of the picture already.
        let first = max(2, height / 25)
        guard last > first else { return .nothing }
        func value(_ column: Int, _ row: Int) -> Int { Int(brightness[row * width + column]) }

        var tops: [(column: Int, row: Int)] = []
        var darker = 0
        var bands = 0
        for column in 0..<width {
            let edge = (1...last).first { abs(value(column, $0 + 1) - value(column, $0 - 1)) > contrast }
            guard let edge, edge >= first else { continue }
            tops.append((column, edge))
            let sky = value(column, edge - 1)
            if value(column, edge + 2) < sky { darker += 1 }
            // A rail, an awning or a cloud has the same sky or wall below it again.
            let below = (edge + 3...edge + max(6, height / 8)).filter { $0 < height }.map { value(column, $0) }
            if below.contains(where: { abs($0 - sky) < contrast / 2 }) { bands += 1 }
        }
        let share = Double(tops.count) / Double(width)
        let dark = Double(darker) / Double(max(1, tops.count))
        guard share >= covers && dark >= agrees || share >= coversWhenLighter && dark <= 1 - agrees,
            bands * 2 < tops.count, !isStraight(tops)
        else { return .nothing }
        // A wire or a bird is higher than the roof and no part of it.
        return .top(Double(tops.map(\.row).sorted()[tops.count / 20]) / Double(height))
    }

    /// The edge between a wall and the ceiling, seen from any side. A long flat roof looks the same and is not kept.
    private static func isStraight(_ tops: [(column: Int, row: Int)]) -> Bool {
        let count = Double(tops.count)
        let middle = tops.reduce(0) { $0 + Double($1.column) } / count
        let level = tops.reduce(0) { $0 + Double($1.row) } / count
        let spread = tops.reduce(0) { $0 + (Double($1.column) - middle) * (Double($1.column) - middle) }
        let slope = tops.reduce(0) { $0 + (Double($1.column) - middle) * (Double($1.row) - level) } / max(1, spread)
        let near = tops.filter { abs(level + slope * (Double($0.column) - middle) - Double($0.row)) <= 2 }
        return near.count * 10 >= tops.count * 9
    }
}
