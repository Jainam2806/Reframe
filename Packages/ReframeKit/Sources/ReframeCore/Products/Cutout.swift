/// Which parts of a small picture belong to one thing.
public struct Cutout: Equatable, Sendable {
    public let width: Int
    public let height: Int
    /// Row by row from the top left.
    public let isCovered: [Bool]

    /// Nil when the numbers do not add up to a picture.
    public init?(width: Int, height: Int, isCovered: [Bool]) {
        guard width > 0, height > 0, isCovered.count == width * height else { return nil }
        self.width = width
        self.height = height
        self.isCovered = isCovered
    }

    /// The share of the picture that is covered.
    public var share: Double { Double(isCovered.count { $0 }) / Double(isCovered.count) }

    /// The smallest box around it, or nil when nothing is covered.
    public var box: FrameRect? {
        var left = width
        var right = -1
        var top = height
        var bottom = -1
        for row in 0..<height {
            for column in 0..<width where isCovered[row * width + column] {
                left = min(left, column)
                right = max(right, column)
                top = min(top, row)
                bottom = max(bottom, row)
            }
        }
        guard right >= left else { return nil }
        return FrameRect(
            x: Double(left) / Double(width),
            y: Double(top) / Double(height),
            width: Double(right - left + 1) / Double(width),
            height: Double(bottom - top + 1) / Double(height)
        )
    }

    /// The product among everything that stands out: the largest thing near the middle, and what belongs to it.
    /// Two shoes are one product. A crumb next to them is not part of it.
    public static func product(among cutouts: [Cutout]) -> Cutout? {
        func weight(_ cutout: Cutout) -> Double {
            guard let centre = cutout.box?.centre else { return 0 }
            let distance = max(abs(centre.x - 0.5), abs(centre.y - 0.5)) * 2
            return cutout.share * (1 - 0.6 * min(1, distance))
        }
        guard let main = cutouts.max(by: { weight($0) < weight($1) }), main.share > 0 else { return nil }
        let parts = cutouts.filter {
            $0.width == main.width && $0.height == main.height && $0.share >= main.share * 0.35
        }
        let covered = main.isCovered.indices.map { index in parts.contains { $0.isCovered[index] } }
        return Cutout(width: main.width, height: main.height, isCovered: covered)
    }
}

/// Says how restless the background of a product is.
public enum Backdrop {
    /// The grain of a wooden table stays under this, printed cloth and piles of things do not.
    private static let strongEdge = 20

    /// The share of the background that has edges in it: near 0 for a plain wall, a sixth for a wooden table,
    /// a third and more for a full desk.
    ///
    /// Soft shadows and light that fades have no edges, so they do not count.
    /// - Parameters:
    ///   - brightness: One value for each place of the cutout, 0 to 255.
    ///   - kept: The part of the picture that the finished photo keeps.
    public static func clutter(brightness: [UInt8], around cutout: Cutout, kept: FrameRect = .full) -> Double {
        let width = cutout.width
        let height = cutout.height
        guard brightness.count == width * height else { return 0 }
        let columns = max(0, Int(kept.x * Double(width)))..<min(width - 1, Int(kept.maxX * Double(width)))
        let rows = max(0, Int(kept.y * Double(height)))..<min(height - 1, Int(kept.maxY * Double(height)))
        // The outline of the product and its own shadow are edges too.
        let near = max(2, width / 24)
        let isProduct = grown(cutout, by: near)
        var background = 0
        var busy = 0
        for row in rows {
            for column in columns {
                let index = row * width + column
                guard !isProduct[index] else { continue }
                background += 1
                let across = abs(Int(brightness[index]) - Int(brightness[index + 1]))
                let down = abs(Int(brightness[index]) - Int(brightness[index + width]))
                if max(across, down) >= strongEdge { busy += 1 }
            }
        }
        // With hardly any background left there is nothing to complain about.
        guard Double(background) > 0.05 * Double(width * height) else { return 0 }
        return Double(busy) / Double(background)
    }

    private static func grown(_ cutout: Cutout, by reach: Int) -> [Bool] {
        let width = cutout.width
        let height = cutout.height
        // First along the rows, then along the columns, which is much less work than looking at every neighbour.
        var wide = cutout.isCovered
        for row in 0..<height {
            for column in 0..<width where cutout.isCovered[row * width + column] {
                for near in max(0, column - reach)...min(width - 1, column + reach) { wide[row * width + near] = true }
            }
        }
        var result = wide
        for row in 0..<height {
            for column in 0..<width where wide[row * width + column] {
                for near in max(0, row - reach)...min(height - 1, row + reach) { result[near * width + column] = true }
            }
        }
        return result
    }
}
