/// Something behind a head that seems to grow out of it, or a horizon that cuts through it.
///
/// Photographers call this a merger. Aiming does not help, because head and background move together. A step to the
/// side or a lower phone does. Banerjee and Evans described how a camera finds mergers in 2004 ("Unsupervised merger
/// detection and mitigation in still images"). This way is much simpler and only looks at a small grey picture.
public enum Merger: Codable, Equatable, Sendable {
    /// A pole, a trunk or a peak. The step goes to the side where it already sticks out.
    case standing(isRight: Bool)
    case horizon

    /// A merger and whose head it is at.
    public struct Finding: Codable, Equatable, Sendable {
        public var merger: Merger
        public var head: FrameRect

        public init(_ merger: Merger, at head: FrameRect) {
            self.merger = merger
            self.head = head
        }
    }

    /// Looks around the heads of the largest people.
    ///
    /// - Parameter brightness: Row by row from the top left, 0 to 255. About 96 by 128 is enough.
    /// - Returns: Nothing also when the heads are too small to tell.
    public static func find(brightness: [UInt8], width: Int, height: Int, people: [Person]) -> [Finding] {
        guard brightness.count == width * height else { return [] }
        let picture = GreyPicture(brightness: brightness, width: width, height: height)
        return people.sorted { $0.stature > $1.stature }.prefix(3).compactMap { person in
            let head = picture.places(of: person.head)
            guard head.width >= 5, head.height >= 6 else { return nil }
            // Another person next to the head is no background.
            let others = people.filter { $0 != person }.map { picture.places(of: $0.box) }
            return picture.merger(at: head, others: others).map { Finding($0, at: person.head) }
        }
    }
}

extension Person {
    /// Hair to chin. Without a face it is the top of the body, where the head has to be.
    var head: FrameRect {
        if let face { return PeopleFinder.headBox(of: face) }
        let height = box.height * 0.13
        return FrameRect(x: box.centre.x - box.width * 0.2, y: box.y, width: box.width * 0.4, height: height)
    }
}

/// Whole places in a small picture.
private struct Places {
    var left: Int
    var top: Int
    var width: Int
    var height: Int

    var right: Int { left + width }
    var bottom: Int { top + height }
    var middle: Double { Double(left) + Double(width) / 2 }

    func touches(columns: ClosedRange<Int>, rows: ClosedRange<Int>) -> Bool {
        left <= columns.upperBound && right > columns.lowerBound && top <= rows.upperBound && bottom > rows.lowerBound
    }
}

private struct GreyPicture {
    let brightness: [UInt8]
    let width: Int
    let height: Int

    /// A smaller difference than this does not catch the eye.
    private static let contrast = 22

    func value(_ column: Int, _ row: Int) -> Int { Int(brightness[row * width + column]) }

    func places(of box: FrameRect) -> Places {
        let left = Int((box.x * Double(width)).rounded())
        let top = Int((box.y * Double(height)).rounded())
        return Places(
            left: left,
            top: top,
            width: Int((box.maxX * Double(width)).rounded()) - left,
            height: Int((box.maxY * Double(height)).rounded()) - top
        )
    }

    func merger(at head: Places, others: [Places]) -> Merger? {
        if let offset = pole(above: head, others: others) { return .standing(isRight: offset >= 0) }
        // Before the peak, because a head above a flat horizon looks like one.
        if hasHorizon(through: head, others: others) { return .horizon }
        return peak(above: head, others: others).map { .standing(isRight: $0 >= 0) }
    }

    // MARK: - Poles

    /// A narrow light or dark line that goes up from the head.
    /// - Returns: How far right of the middle of the head it stands.
    private func pole(above head: Places, others: [Places]) -> Double? {
        let last = head.top - 2
        // A lamp may end soon, and half a head is enough to look like a horn. Shorter ones may be anything.
        let length = max(8, head.height / 2)
        guard last - length >= 1, last < height else { return nil }
        let reach = max(2, head.width / 2)
        // One that meets the ear stands beside the head and not on it.
        let aside = head.width / 5
        let left = max(reach + 1, head.left + aside)
        let right = min(width - reach - 2, head.right - 1 - aside)
        guard left < right else { return nil }
        let columns = left...right
        let rows = last - length...last
        guard !others.contains(where: { $0.touches(columns: columns, rows: rows) }) else { return nil }
        for isDark in [true, false] {
            let line = columns.filter { goesUp(from: $0, rows: rows, reach: reach, isDark: isDark, Self.contrast) }
            guard let start = line.first, let end = line.last, end - start <= max(3, head.width * 2 / 3) else {
                continue
            }
            // In a forest, in front of boards or a curtain, the next one waits a step further. It may be fainter, but
            // not as faint as a wire far behind a dark post.
            let clear = [88, 66, 44].first { contrast in
                line.contains { goesUp(from: $0, rows: rows, reach: reach, isDark: isDark, contrast) }
            }
            let fainter = max(Self.contrast / 2, (clear ?? 0) / 3)
            let around = max(reach + 1, left - 2 * head.width)...min(width - reach - 2, right + 2 * head.width)
            let next = around.filter { column in
                guard column < start - 2 || column > end + 2 else { return false }
                // Folds that are as far apart as the reach would hide each other.
                return [reach, max(2, reach * 2 / 3)].contains {
                    goesUp(from: column, rows: rows, reach: $0, isDark: isDark, fainter)
                }
            }
            guard next.count < 3 else { return nil }
            return Double(start + end + 1) / 2 - head.middle
        }
        return nil
    }

    /// Follows a line up from here. A pole may lean, but only to one side. Twigs wander.
    private func goesUp(from column: Int, rows: ClosedRange<Int>, reach: Int, isDark: Bool, _ contrast: Int) -> Bool {
        var column = column
        var misses = 0
        var lean = 0
        for row in rows.reversed() {
            func strength(_ place: Int) -> Int {
                guard place - reach >= 0, place + reach < width else { return 0 }
                let here = value(place, row)
                let left = value(place - reach, row)
                let right = value(place + reach, row)
                return isDark ? min(left, right) - here : here - max(left, right)
            }
            // Straight up as long as that goes well.
            let steps = strength(column) > contrast ? [0] : [-1, 1].filter { $0 * lean >= 0 }
            guard let step = steps.max(by: { strength(column + $0) < strength(column + $1) }),
                strength(column + step) > contrast
            else {
                misses += 1
                if misses * 7 > rows.count { return false }
                continue
            }
            column += step
            if step != 0 { lean = step }
        }
        return true
    }

    // MARK: - Peaks

    /// The highest point of the skyline right above the head, like a pointed hat.
    private func peak(above head: Places, others: [Places]) -> Double? {
        // As far as the picture goes, on both sides alike.
        let side = min(head.width * 2, head.left, width - head.right)
        guard side >= head.width else { return nil }
        let columns = head.left - side...head.right - 1 + side
        guard head.top > 3 else { return nil }
        guard !others.contains(where: { $0.touches(columns: columns, rows: 0...head.top) }) else { return nil }
        // Lower than the chin is low enough, and the same as no skyline at all.
        let limit = head.bottom
        let heights = columns.map { skyline(at: $0, above: limit) ?? limit }
        // Hair and hats end beside the head, and a mountain goes on.
        let beside = head.width * 7 / 10
        guard heights[side - 1 - beside] < limit, heights[side + head.width + beside] < limit,
            let top = heights.min()
        else { return nil }
        // A slope goes on from column to column. Letters, leaves and waves jump up and down.
        let jumps = zip(heights, heights.dropFirst()).filter { abs($0 - $1) > max(2, head.height / 5) }.count
        guard jumps * 6 <= heights.count else { return nil }
        let tops = heights.indices.filter { heights[$0] <= top + 1 }
        guard let first = tops.first, let last = tops.last, last - first < head.width else { return nil }
        let apex = Double(columns.lowerBound) + Double(first + last + 1) / 2
        let offset = apex - head.middle
        let drop = max(3, head.height / 2)
        guard abs(offset) <= Double(head.width) * 0.45,
            head.top - top >= max(2, head.height / 4), head.top - top <= head.height * 4,
            (heights.first ?? 0) - top >= drop, (heights.last ?? 0) - top >= drop
        else { return nil }
        return offset
    }

    /// The first clear edge from the top down.
    private func skyline(at column: Int, above limit: Int) -> Int? {
        let last = min(limit, height - 3)
        guard last > 1 else { return nil }
        return (1...last).first { row in
            abs(value(column, row + 1) - value(column, row - 1)) > Self.contrast
        }
    }

    // MARK: - Horizons

    /// An edge that meets the head on both sides at the same height, between the hair and the chin.
    private func hasHorizon(through head: Places, others: [Places]) -> Bool {
        let gap = max(1, head.width / 5)
        let reach = min(head.width * 3 / 2, head.left - gap, width - head.right - gap)
        guard reach >= max(4, head.width / 2) else { return false }
        let left = head.left - gap - reach...head.left - gap - 1
        let right = head.right + gap...head.right + gap + reach - 1
        let rows = head.top + head.height / 6...head.bottom - 1
        guard rows.lowerBound >= 3, rows.upperBound < height - 3,
            !others.contains(where: { $0.touches(columns: left, rows: rows) || $0.touches(columns: right, rows: rows) })
        else { return false }
        // An umbrella ends, and a horizon goes on to at least one side of the picture.
        let beyond = [0...max(0, left.lowerBound - 1), min(width - 1, right.upperBound + 1)...width - 1]
            .filter { $0.count >= head.width }
        let lines = rows.filter { row in
            let sides = [edge(in: left, at: row), edge(in: right, at: row)]
            guard abs(sides[0]) > 0.8, sides[0] * sides[1] > 0, abs(sides[1]) > 0.8 else { return false }
            return beyond.isEmpty || beyond.contains { edge(in: $0, at: row) * sides[0] > 0.5 }
        }
        // One edge is a few rows high. Bricks, tiles and blinds have the next one soon.
        guard let first = lines.first, let last = lines.last else { return false }
        return last - first <= 4
    }

    /// From -1 to 1: the share of these columns that get darker or lighter right here.
    private func edge(in columns: ClosedRange<Int>, at row: Int) -> Double {
        let steps = columns.map { column in
            // A horizon may be a place higher on one side.
            let step =
                [-1, 0, 1].map { value(column, row + $0 + 1) - value(column, row + $0 - 1) }
                .max { abs($0) < abs($1) } ?? 0
            return abs(step) > Self.contrast ? (step > 0 ? 1.0 : -1.0) : 0
        }
        return steps.reduce(0, +) / Double(steps.count)
    }
}
