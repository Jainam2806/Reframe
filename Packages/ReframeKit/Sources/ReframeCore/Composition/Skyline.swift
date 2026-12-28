/// Where the open sky ends and mountains, trees or roofs begin.
///
/// Unlike a horizon it may go up and down. It is only found under a plain sky, because clouds have edges of their own,
/// and a sky full of clouds is worth its place in the photo.
public struct Skyline: Codable, Equatable, Sendable {
    /// Half of the skyline is above this row, half below. From 0 at the top of the picture to 1.
    public var row: Double
    /// The highest point, without masts and wires. 0 when it goes on above the picture. Walls and slopes that leave the
    /// picture at its sides are the frame of a view and not its top.
    public var top: Double
    /// The light is behind the land, as at sunset. The sky is the photo then, however plain it is.
    public var isBacklit: Bool
    /// The sky is blue. Snow under a white sky is as bright as the sky, so only the rocks far below its summit are
    /// found, and what looks like empty sky may be a mountain.
    public var isBlue: Bool

    public init(row: Double, top: Double, isBacklit: Bool = false, isBlue: Bool = true) {
        self.row = row
        self.top = top
        self.isBacklit = isBacklit
        self.isBlue = isBlue
    }

    /// Whether it is worth asking for less of this sky.
    var isPlainSky: Bool { isBlue && !isBacklit }

    /// - Parameters:
    ///   - colours: Red, green, blue and one more byte for each dot, row by row from the top left.
    ///   - end: Where the sky ends, from 0 at the top to 1. The part right above it is left out, because it is hazy.
    public static func isBlue(colours: [UInt8], width: Int, above end: Double) -> Bool {
        guard width > 0, colours.count >= width * 4 else { return false }
        let rows = min(max(1, Int(end * 0.7 * Double(colours.count / width / 4))), colours.count / width / 4)
        var blue = 0.0
        for dot in stride(from: 0, to: rows * width * 4, by: 4) {
            let (red, green) = (Double(colours[dot]), Double(colours[dot + 1]))
            let grey = 0.299 * red + 0.587 * green + 0.114 * Double(colours[dot + 2])
            blue += Double(colours[dot + 2]) - grey
        }
        // Clear skies measured 16 to 46, and white ones up to 7.
        return blue / Double(rows * width) > 12
    }

    /// How much brighter or darker the ground is than the sky right above it.
    private static let contrast = 16.0
    /// More steps than this between neighbours, in rows, are leaves or people and not one line.
    private static let roughness = 4.0

    /// - Parameter brightness: Row by row from the top left, 0 to 255. About 96 by 128 is enough.
    public static func find(brightness: [UInt8], width: Int, height: Int) -> Skyline? {
        guard width >= 24, height >= 24, brightness.count == width * height else { return nil }
        var ends = (0..<width).map { end(of: $0, in: brightness, width: width, height: height) }
        // A wall from the top to the bottom has no end either, but it is not as bright as the sky beside it.
        let tops = (0..<width).filter { ends[$0] < height && ends[$0] > 0 }.map { Double(brightness[$0]) }.sorted()
        if let sky = tops.isEmpty ? nil : tops[tops.count / 2] {
            for column in 0..<width where ends[column] == height && abs(Double(brightness[column]) - sky) > contrast {
                ends[column] = 0
            }
        }
        // Without masts: whatever is thinner than two columns is outvoted by its neighbours.
        let smooth = (0..<width).map { column in
            let near = ends[max(0, column - 2)...min(width - 1, column + 2)].sorted()
            return near[near.count / 2]
        }
        let sorted = smooth.sorted()
        let row = sorted[width / 2]
        // The sky has to reach down somewhere, and the ground up to nearly everywhere.
        guard row >= height / 20, smooth.filter({ $0 >= height - 2 }).count <= width / 10,
            smooth.filter({ $0 == 0 }).count <= width / 2
        else { return nil }
        let steps = zip(ends, ends.dropFirst()).map { Double(abs($0 - $1)) }.sorted()
        guard steps[steps.count * 3 / 4] <= roughness * Double(height) / 128 else { return nil }
        return Skyline(
            row: Double(row) / Double(height),
            top: Double(top(of: smooth, height: height)) / Double(height),
            isBacklit: isBacklit(ends, in: brightness, width: width, height: height)
        )
    }

    private static func top(of ends: [Int], height: Int) -> Int {
        let edge = height * 3 / 100
        let inner = ends.drop { $0 <= edge }.reversed().drop { $0 <= edge }.sorted()
        return inner.count > 2 ? inner[1] : 0
    }

    /// Compares the land with the sky right above it, and that sky with the one at the top.
    private static func isBacklit(_ ends: [Int], in brightness: [UInt8], width: Int, height: Int) -> Bool {
        func mean(_ rows: (Int) -> Range<Int>) -> Double {
            var (sum, count) = (0.0, 0)
            for column in 0..<width {
                for row in rows(ends[column]) {
                    sum += Double(brightness[row * width + column])
                    count += 1
                }
            }
            return count > 0 ? sum / Double(count) : 0
        }
        let land = mean { min($0 + 2, height)..<height }
        let low = mean { max(0, $0 - 10)..<max(0, $0 - 1) }
        let high = mean { 0..<min($0, height / 10) }
        return isBacklit(land: land, low: low, high: high)
    }

    /// - Parameters:
    ///   - land: How bright it is below the line on average, 0 to 255.
    ///   - low: The sky right above the line.
    ///   - high: The sky at the top of the picture.
    static func isBacklit(land: Double, low: Double, high: Double) -> Bool { land < low * 0.4 || low - high > 70 }

    /// The first row of a column that is not sky any more.
    private static func end(of column: Int, in brightness: [UInt8], width: Int, height: Int) -> Int {
        func value(_ row: Int) -> Double { Double(brightness[row * width + column]) }
        // The sky changes slowly from the top to the horizon, so it is compared with what was just above.
        var sky = value(0)
        for row in 1..<height - 2 {
            let difference = abs(value(row) - sky)
            // One row alone is a wire or a bird.
            if difference > contrast, abs(value(row + 1) - sky) > contrast, abs(value(row + 2) - sky) > contrast {
                return row <= 1 ? 0 : row
            }
            if difference <= contrast { sky += (value(row) - sky) * 0.4 }
        }
        return height
    }
}
