import Foundation

/// A long straight edge from one side of the picture to the other, such as the line between sea and sky.
///
/// The picture alone cannot tell a horizon from a table or a wall. The way the phone is held says where the horizon has
/// to be, so only an edge at that height counts.
public struct HorizonLine: Codable, Equatable, Sendable {
    public enum Part: Codable, Equatable, Sendable { case sky, ground }

    /// From 0 at the top of the picture to 1.
    public var row: Double
    /// Where clearly more is going on. Nil when both are alike.
    public var richer: Part?
    /// The water shows what is above it, and then the middle is a good place.
    public var isMirrored: Bool

    public init(row: Double, richer: Part? = nil, isMirrored: Bool = false) {
        self.row = row
        self.richer = richer
        self.isMirrored = isMirrored
    }

    /// Not close to the top or the bottom, where it says little about the photo.
    private static let search = 0.22...0.78
    /// A smaller difference than this does not catch the eye.
    private static let contrast = 18
    /// Blinds, stairs and shelves have more of them.
    private static let mostLines = 3

    /// - Parameter brightness: Row by row from the top left, 0 to 255. About 96 by 128 is enough.
    public static func find(brightness: [UInt8], width: Int, height: Int) -> [HorizonLine] {
        guard width >= 24, height >= 24, brightness.count == width * height else { return [] }
        let picture = Rows(brightness: brightness, width: width, height: height)
        let rows = Int(Double(height) * search.lowerBound)...Int(Double(height) * search.upperBound)
        var groups: [[(row: Int, share: Double)]] = []
        for row in rows {
            guard let share = picture.edge(at: row, contrast: contrast) else { continue }
            if let last = groups.last?.last, row - last.row <= 2 {
                groups[groups.count - 1].append((row, share))
            } else {
                groups.append([(row, share)])
            }
        }
        guard groups.count <= mostLines else { return [] }
        // A soft edge is a few rows high, and a slope of brightness much more.
        return groups.filter { $0.count <= 5 }.map { group in
            let middle = Double(group[0].row + group[group.count - 1].row + 1) / 2
            return HorizonLine(
                row: middle / Double(height),
                richer: picture.richer(than: Int(middle)),
                isMirrored: picture.isMirrored(at: Int(middle))
            )
        }
    }
}

extension HorizonLine {
    /// Where the horizon has to be.
    /// - Parameters:
    ///   - elevation: How far up the camera points, in degrees.
    ///   - zoom: 1 for the main lens.
    static func row(elevation: Double, zoom: Double, pictureRatio: Double) -> Double {
        // How much fits into the height of the picture from one metre away: 24 millimetres on a frame of 26 by 34.6.
        let view = (pictureRatio < 1 ? 34.6 : 26) / 24 / max(zoom, 0.1)
        return 0.5 + tan(elevation * .pi / 180) / view
    }
}

private struct Rows {
    let brightness: [UInt8]
    let width: Int
    let height: Int

    private func value(_ column: Int, _ row: Int) -> Double { Double(brightness[row * width + column]) }

    /// The share of the width that gets darker or lighter right here, when that is nearly all of it.
    func edge(at row: Int, contrast: Int) -> Double? {
        guard row >= 2, row < height - 2 else { return nil }
        func share(_ columns: Range<Int>, _ sign: Double) -> Double {
            let hits = columns.filter { column in
                // It may be a place higher on one side.
                [-1, 0, 1].contains {
                    (value(column, row + $0 + 1) - value(column, row + $0 - 1)) * sign > Double(contrast)
                }
            }
            return Double(hits.count) / Double(columns.count)
        }
        let third = width / 3
        for sign in [1.0, -1] {
            let parts = [0..<third, third..<2 * third, 2 * third..<width].map { share($0, sign) }
            // A boat or a tree may stand in front of it, and only in one place.
            let all = parts.reduce(0, +) / 3
            if all >= 0.85, parts.allSatisfy({ $0 >= 0.65 }) { return all }
        }
        return nil
    }

    /// How every point of a row differs from what is around it. That leaves out the light, which changes slowly across
    /// any sky, and the glow of the sun.
    private func detail(at row: Int) -> [Double] {
        var sums = [0.0]
        for column in 0..<width { sums.append(sums[column] + value(column, row)) }
        return (0..<width).map { column in
            // The same distance to both sides, or a slope would count at the edges of the picture.
            let reach = min(width / 8, max(3, min(column, width - 1 - column)))
            let (low, high) = (max(0, column - reach), min(width, column + reach + 1))
            return value(column, row) - (sums[high] - sums[low]) / Double(high - low)
        }
    }

    private func strength(of rows: Range<Int>) -> Double {
        guard !rows.isEmpty else { return 0 }
        let sum = rows.reduce(0) { sum, row in
            sum + detail(at: row).reduce(0) { $0 + abs($1) } / Double(width)
        }
        return sum / Double(rows.count)
    }

    func richer(than row: Int) -> HorizonLine.Part? {
        let sky = strength(of: 0..<max(0, row - 3))
        let ground = strength(of: min(height, row + 3)..<height)
        // Less than this is noise, and a small lead is a matter of taste.
        guard max(sky, ground) >= 4, max(sky, ground) >= min(sky, ground) * 1.6 else { return nil }
        // At sunset the sea has more in it, and the photo is about the sky all the same.
        return sky > ground ? .sky : isBacklit(at: row) ? nil : .ground
    }

    private func isBacklit(at row: Int) -> Bool {
        func mean(_ rows: Range<Int>) -> Double {
            let sum = rows.reduce(0.0) { sum, row in (0..<width).reduce(sum) { $0 + value($1, row) } }
            return sum / Double(max(1, rows.count * width))
        }
        return Skyline.isBacklit(
            land: mean(min(height, row + 2)..<height),
            low: mean(max(0, row - 10)..<max(0, row - 1)),
            high: mean(0..<height / 10)
        )
    }

    func isMirrored(at row: Int) -> Bool {
        let reach = min(height / 4, row - 3, height - row - 4)
        guard reach >= 6 else { return false }
        var (both, above, below) = (0.0, 0.0, 0.0)
        for step in 3...reach {
            for (first, second) in zip(detail(at: row - step), detail(at: row + step)) {
                both += first * second
                above += first * first
                below += second * second
            }
        }
        // Without anything to see on either side there is nothing to mirror.
        let places = Double((reach - 2) * width)
        guard above / places > 9, below / places > 4 else { return false }
        return both / (above * below).squareRoot() > 0.5
    }
}

/// Knows when a horizon cuts the picture in half and one half is worth more.
struct HorizonWatch: Sendable {
    private var hint = HintWatch<HorizonLine.Part>()

    /// How far from the middle still looks like half and half.
    private static let middle = 0.43...0.57
    /// How far off the sensor may be, in degrees, and the reading of the line. More would let in walls and tables.
    private static let slack = (degrees: 1.5, rows: 0.012)

    /// - Parameter elevation: How far up the camera points, in degrees. Nil when nobody knows.
    mutating func note(_ scene: SceneReading, elevation: Double?) {
        guard let lines = scene.horizons, scene.side == .back else { return }
        guard let elevation, let line = Self.match(lines, in: scene, elevation: elevation),
            Self.middle.contains(line.row), !line.isMirrored
        else { return hint.note(nil, at: scene.time) }
        hint.note(line.richer, at: scene.time)
    }

    /// The line that is as high as a horizon has to be.
    static func match(_ lines: [HorizonLine], in scene: SceneReading, elevation: Double) -> HorizonLine? {
        func row(_ elevation: Double) -> Double {
            HorizonLine.row(elevation: elevation, zoom: scene.zoom, pictureRatio: scene.pictureRatio)
        }
        let expected = row(elevation)
        let reach = row(elevation + slack.degrees) - expected + slack.rows
        return lines.filter { abs($0.row - expected) <= reach }
            .min { abs($0.row - expected) < abs($1.row - expected) }
    }

    mutating func current(at time: Double) -> Hint? { hint.current(at: time).map { .halved(richer: $0) } }
}
