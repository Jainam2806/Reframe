import Foundation

/// A better framing from inside a photo that was already taken: straight, and with its subject in a better place.
///
/// It only ever takes something away, so it cannot bring back feet or friends that were cut off.
public struct Recut: Equatable, Sendable, Codable {
    /// Degrees that the picture is turned clockwise. What sticks out at the corners is cut off.
    public var turn: Double
    /// The part that is kept, after turning, from 0 to 1. It has the shape of the photo.
    public var frame: FrameRect

    public init(turn: Double = 0, frame: FrameRect = .full) {
        self.turn = turn
        self.frame = frame
    }

    /// A smaller tilt than the first cannot be seen, and a larger one than the second was meant.
    private static let crooked = 0.8...10.0
    /// Worth a cut of its own. Up to here the light says "Now", and nobody should hear afterwards that it was wrong.
    private static let clearlyCrooked = 2.5
    /// How much of the photo has to stay, along each side. Less would show the pixels.
    private static let smallest = 0.66
    /// The same for somebody small, who is there for the view around them.
    private static let smallestView = 0.86
    /// What an edge that had room keeps of it.
    private static let room = 0.02
    /// How much better it has to get before it is worth a word.
    private static let gain = 0.1
    private static let cutCost = 0.5

    /// How much larger the turned picture has to be to fill its old shape.
    public static func growth(turn: Double, ratio: Double) -> Double {
        let angle = abs(turn) * .pi / 180
        return cos(angle) + max(ratio, 1 / ratio) * sin(angle)
    }

    /// Where something in the photo is afterwards.
    /// - Parameter ratio: Width divided by height of the photo.
    public func place(of rect: FrameRect, ratio: Double) -> FrameRect {
        let turned = Self.turned(rect, by: turn, ratio: ratio)
        return FrameRect(
            x: (turned.x - frame.x) / frame.width,
            y: (turned.y - frame.y) / frame.height,
            width: turned.width / frame.width,
            height: turned.height / frame.height
        )
    }

    private static func turned(_ rect: FrameRect, by turn: Double, ratio: Double) -> FrameRect {
        guard turn != 0 else { return rect }
        let angle = turn * .pi / 180
        let growth = growth(turn: turn, ratio: ratio)
        // The middle of each side, because a box around turned corners would be larger than who is in it.
        let points =
            [(rect.centre.x, rect.y), (rect.centre.x, rect.maxY), (rect.x, rect.centre.y)]
            + [(rect.maxX, rect.centre.y)]
        let moved = points.map { x, y in
            let (across, down) = ((x - 0.5) * ratio, y - 0.5)
            return FramePoint(
                x: (across * cos(angle) - down * sin(angle)) * growth / ratio + 0.5,
                y: (across * sin(angle) + down * cos(angle)) * growth + 0.5
            )
        }
        let (left, right) = (moved[2].x, moved[3].x)
        return FrameRect(x: left, y: moved[0].y, width: right - left, height: moved[1].y - moved[0].y)
    }

    /// - Parameters:
    ///   - subject: Who or what the photo is about, if anybody knows.
    ///   - others: Whoever and whatever else stands out. Nobody of them is cut in half.
    ///   - tilt: Degrees that the camera was turned clockwise.
    /// - Returns: Nil when the photo is best as it is.
    public static func suggest(
        for subject: Subject?,
        beside others: [FrameRect] = [],
        tilt: Double?,
        ratio: Double
    ) -> Recut? {
        let turn = tilt.flatMap { crooked.contains(abs($0)) ? $0 : nil } ?? 0
        let straight = Recut(turn: turn)
        let onlyStraight = abs(turn) >= clearlyCrooked ? straight : nil
        guard let subject else { return onlyStraight }
        let moved = subject.moved { straight.place(of: $0, ratio: ratio) }
        // Turning takes the corners, and nobody wants to lose a head for a straight horizon.
        guard turn == 0 || keepsItsRoom(moved.box, from: subject.box) else {
            return suggest(for: subject, beside: others, tilt: nil, ratio: ratio)
        }
        let whole = others.map { straight.place(of: $0, ratio: ratio) }.filter { contains($0, in: .full) }
        let now = score(of: .full, for: moved)
        // Somebody in the middle of a path or a temple stands there on purpose.
        let isCentred = abs(moved.anchor.x - 0.5) < 0.05
        var best: (frame: FrameRect, score: Double)?
        for step in 1...17 {
            let size = 1 - Double(step) * 0.02
            guard size >= (isSmall(moved) ? smallestView : smallest) else { break }
            for column in isCentred ? [.centre] : FrameSuggestion.Column.allCases {
                guard let frame = frame(of: size, column, around: moved),
                    whole.allSatisfy({ contains($0, in: frame) })
                else { continue }
                let score = score(of: frame, for: moved) - (1 - size) * cutCost
                if score > best?.score ?? -.infinity { best = (frame, score) }
            }
        }
        guard let best, best.score > now + gain else { return onlyStraight }
        return Recut(turn: turn, frame: best.frame)
    }

    private static func contains(_ box: FrameRect, in frame: FrameRect) -> Bool {
        frame.x <= box.x && frame.y <= box.y && frame.maxX >= box.maxX && frame.maxY >= box.maxY
    }

    /// Edge by edge, because somebody who is cut at the waist still has a head to lose.
    private static func keepsItsRoom(_ now: FrameRect, from before: FrameRect) -> Bool {
        zip([now.x, now.y, 1 - now.maxX, 1 - now.maxY], [before.x, before.y, 1 - before.maxX, 1 - before.maxY])
            .allSatisfy { now, before in now >= min(room, before) || before < 0.005 }
    }

    /// As near to the wanted place as the photo allows. Nobody gets closer to an edge than photographers like, or than
    /// they were.
    private static func frame(of size: Double, _ column: FrameSuggestion.Column, around subject: Subject) -> FrameRect?
    {
        func slide(_ wanted: Double, _ low: Double, _ high: Double, _ before: Double, _ after: Double) -> Double? {
            let least = max(0, high + min(after * size, max(0, 1 - high)) - size)
            let most = min(1 - size, low - min(before * size, max(0, low)))
            return least <= most + 1e-9 ? min(max(wanted, least), most) : nil
        }
        let (box, eyes) = (subject.box, subject.anchor)
        let row = subject.kind == .people && !isSmall(subject) ? 1.0 / 3 : eyes.y
        guard let x = slide(eyes.x - column.position * size, box.x, box.maxX, 0.05, 0.05),
            let y = slide(eyes.y - row * size, box.y, box.maxY, 0.06, 0.05)
        else { return nil }
        return FrameRect(x: x, y: y, width: size, height: size)
    }

    /// Someone small belongs to a view, and how high they stand in it is part of the view.
    private static func isSmall(_ subject: Subject) -> Bool { subject.box.height < 0.42 }

    private static func score(of frame: FrameRect, for subject: Subject) -> Double {
        let across = (subject.anchor.x - frame.x) / frame.width
        let down = (subject.anchor.y - frame.y) / frame.height
        let tuning = Composer.Tuning()
        let places = FrameSuggestion.Column.allCases.map { column in
            Composer.placement(of: subject, in: column, side: .back, scale: frame.width, tuning: tuning)
                - 2 * max(0, abs(across - column.position) - 0.02)
        }
        guard subject.kind == .people, !isSmall(subject) else { return places.max() ?? 0 }
        return (places.max() ?? 0) - 1.5 * max(0, abs(down - 1.0 / 3) - 0.06)
    }
}
