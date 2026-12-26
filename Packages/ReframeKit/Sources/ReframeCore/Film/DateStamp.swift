import Foundation

/// The date in the corner, like cameras of the nineties burned it into the film.
public struct DateStamp: Equatable, Sendable {
    /// In which order day, month and year come.
    public enum Style: String, CaseIterable, Sendable {
        case off
        case dayFirst
        case monthFirst
        case yearFirst
    }

    /// The height of the digits in shares of the photo's short side, so the stamp is as large on every shape.
    public static let height = 0.034
    /// The distance to the corner, in the same shares.
    public static let margin = 0.055

    public static func text(for date: Date, style: Style, calendar: Calendar = .current) -> String? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard style != .off, let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        let short = "'" + String(format: "%02d", year % 100)
        return switch style {
        case .off: nil
        case .dayFirst: "\(day) \(month) \(short)"
        case .monthFirst: "\(month) \(day) \(short)"
        case .yearFirst: "\(short) \(month) \(day)"
        }
    }

    /// One bar of a digit, as a line between two points. The digit is 1 high.
    public struct Bar: Equatable, Sendable {
        public let start: FramePoint
        public let end: FramePoint
    }

    /// The bars that spell a text, drawn with the seven segments of a clock. No font needed.
    public static func bars(for text: String) -> (bars: [Bar], width: Double) {
        var bars: [Bar] = []
        var left = 0.0
        for character in text {
            switch character {
            case "'":
                bars.append(bar(left + 0.1, 0.02, left + 0.05, 0.22))
                left += 0.26
            case " ":
                left += 0.42
            default:
                guard let digit = character.wholeNumberValue, let lit = segments[digit] else { continue }
                bars += lit.map { segment in
                    let (start, end) = lines[segment]
                    return bar(left + start.x, start.y, left + end.x, end.y)
                }
                left += digitWidth + 0.2
            }
        }
        return (bars, max(0, left - 0.2))
    }

    private static let digitWidth = 0.5
    /// Bars end before the corner, so they stay apart like on a display.
    private static let gap = 0.07

    private static func bar(_ startX: Double, _ startY: Double, _ endX: Double, _ endY: Double) -> Bar {
        Bar(start: FramePoint(x: startX, y: startY), end: FramePoint(x: endX, y: endY))
    }

    /// Top, upper right, lower right, bottom, lower left, upper left, middle.
    private static let lines: [(FramePoint, FramePoint)] = {
        let right = digitWidth
        return [
            (FramePoint(x: gap, y: 0), FramePoint(x: right - gap, y: 0)),
            (FramePoint(x: right, y: gap), FramePoint(x: right, y: 0.5 - gap)),
            (FramePoint(x: right, y: 0.5 + gap), FramePoint(x: right, y: 1 - gap)),
            (FramePoint(x: gap, y: 1), FramePoint(x: right - gap, y: 1)),
            (FramePoint(x: 0, y: 0.5 + gap), FramePoint(x: 0, y: 1 - gap)),
            (FramePoint(x: 0, y: gap), FramePoint(x: 0, y: 0.5 - gap)),
            (FramePoint(x: gap, y: 0.5), FramePoint(x: right - gap, y: 0.5)),
        ]
    }()

    private static let segments: [Int: [Int]] = [
        0: [0, 1, 2, 3, 4, 5], 1: [1, 2], 2: [0, 1, 6, 4, 3], 3: [0, 1, 6, 2, 3], 4: [5, 6, 1, 2],
        5: [0, 5, 6, 2, 3], 6: [0, 5, 4, 3, 2, 6], 7: [0, 1, 2], 8: [0, 1, 2, 3, 4, 5, 6], 9: [6, 5, 0, 1, 2, 3],
    ]
}
