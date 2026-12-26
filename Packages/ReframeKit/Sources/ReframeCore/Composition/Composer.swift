import Foundation

/// A better framing of what the camera sees now.
public struct FrameSuggestion: Equatable, Sendable {
    /// Where across the frame the subject goes.
    public enum Column: Equatable, Sendable, CaseIterable {
        case left, centre, right

        var position: Double {
            switch self {
            case .left: 1.0 / 3
            case .centre: 0.5
            case .right: 2.0 / 3
            }
        }
    }

    /// The suggested frame, in units of the current picture. It keeps the picture's shape.
    public var frame: FrameRect
    public var column: Column
    /// How good the framing is, 0 to 1.
    public var score: Double
    /// True when part of the subject is cut off or crowded and only more distance helps.
    public var needsRoom: Bool

    /// The point on the subject that the frame is built around, in units of the current picture.
    public var anchor: FramePoint

    /// How large the suggested frame is next to the current one. Under 1 means closer.
    public var scale: Double { frame.width }
}

/// Builds and scores framings with rules that photographers use:
/// eyes on the upper third, space above the head, room at the edges and whole feet.
public enum Composer {
    public struct Tuning: Sendable {
        public var eyeLine = 1.0 / 3
        public var headroom = 0.06
        public var edgeRoom = 0.05
        /// The share of the frame's height that a face should take when it is all there is of a person.
        public var faceHeight = 0.09...0.32
        /// A half-length shot may take in more of the place, so a smaller face is fine there.
        public var faceHeightHalfLength = 0.05...0.32
        /// A whole person taller than this needs room. A small one is left alone: someone small in front of
        /// a mountain is a travel photo and not a mistake.
        public var tallestPerson = 0.82
        /// Below this, a whole person is part of a view, and only their place from left to right matters.
        public var personInAView = 0.42
        public var objectSize = 0.28...0.68
        /// The most it asks for at once. Further than this is a different photo.
        public var scaleLimits = 0.35...1.6
        /// A body box this close to the bottom means the legs run out of the picture.
        public var cutBelow = 0.97
        /// Someone who shows this many face heights and is cut off has lost their feet or shins, which looks
        /// like an accident. Fewer is a half-length shot, more would be a whole person.
        public var cutAtTheFeet = 5.6...8.5
        /// What a centred subject scores next to one on a thirds line, when small and when large.
        public var centreWhenSmall = 0.72
        public var centreWhenLarge = 1.02
        /// How much a longer move costs, so the nearest good framing wins.
        public var moveCost = 0.45

        public init() {}
    }

    /// The best framing. `keeping` is the column already on screen, which wins ties so the advice stays calm.
    public static func suggest(
        for subject: Subject,
        side: CameraSide = .back,
        keeping current: FrameSuggestion.Column? = nil,
        loyalty: Double = 0.1,
        tuning: Tuning = Tuning()
    ) -> FrameSuggestion {
        let options = FrameSuggestion.Column.allCases.map { framing(subject, in: $0, side: side, tuning: tuning) }
        let ranked = options.map { option in
            (option, option.score + (option.column == current ? loyalty : 0))
        }
        // The array always holds three options, so the fallback never runs.
        return ranked.max { $0.1 < $1.1 }?.0 ?? framing(subject, in: .centre, side: side, tuning: tuning)
    }

    static func framing(
        _ subject: Subject,
        in column: FrameSuggestion.Column,
        side: CameraSide,
        tuning: Tuning
    ) -> FrameSuggestion {
        let size = sizeAdvice(for: subject, side: side, tuning: tuning)
        let scale = size.scale
        let anchor = subject.anchor
        let row = row(for: subject, anchor: anchor, size: size, tuning: tuning)

        // Slide the frame so the whole subject stays inside, even if it then misses the exact line.
        let half = subject.box.width / scale / 2
        let offset = (subject.box.centre.x - anchor.x) / scale
        let reach = tuning.edgeRoom + half
        let across = reach < 0.5 ? min(max(column.position, reach - offset), 1 - reach - offset) : 0.5 - offset

        let frame = FrameRect(x: anchor.x - across * scale, y: anchor.y - row * scale, width: scale, height: scale)
        let missed = abs(across - column.position)
        let move = hypot(frame.centre.x - 0.5, frame.centre.y - 0.5) + abs(log(scale)) * 0.3
        let placement = placement(of: subject, in: column, side: side, scale: scale, tuning: tuning)
        let score = min(1, max(0, placement - missed * 2 - move * tuning.moveCost))
        return FrameSuggestion(frame: frame, column: column, score: score, needsRoom: size.needsRoom, anchor: anchor)
    }

    /// How well a column suits the subject: thirds for someone small, the middle for a large or close one.
    private static func placement(
        of subject: Subject,
        in column: FrameSuggestion.Column,
        side: CameraSide,
        scale: Double,
        tuning: Tuning
    ) -> Double {
        // A selfie at arm's length belongs in the middle.
        let width = max(subject.box.width, (subject.faceHeight ?? 0) * 2)
        let share = side == .front ? 1 : min(1, width / scale / 0.5)
        return column == .centre
            ? tuning.centreWhenSmall + (tuning.centreWhenLarge - tuning.centreWhenSmall) * share
            : 1 - 0.25 * share
    }

    private static func row(for subject: Subject, anchor: FramePoint, size: SizeAdvice, tuning: Tuning) -> Double {
        let above = (anchor.y - subject.box.y) / size.scale
        let below = (max(subject.box.maxY, size.feet ?? 0) - anchor.y) / size.scale
        switch subject.kind {
        case .people:
            let top = above + tuning.headroom
            let feetInView = subject.box.maxY < tuning.cutBelow || size.feet != nil
            guard feetInView else { return max(tuning.eyeLine, top) }
            let bottom = 1 - tuning.edgeRoom - below
            // Someone small keeps their height in the view, as long as head and feet have room.
            let wanted = size.isInAView ? anchor.y : tuning.eyeLine
            return max(min(wanted, bottom), top)
        case .object:
            let lines = [1.0 / 3, 0.5, 2.0 / 3]
            let fitting = lines.filter { $0 - above >= tuning.edgeRoom && $0 + below <= 1 - tuning.edgeRoom }
            // The line nearest to where the object already sits.
            return fitting.min { abs($0 - anchor.y) < abs($1 - anchor.y) } ?? 0.5
        }
    }

    // MARK: - Size

    private struct SizeAdvice {
        var scale = 1.0
        var needsRoom = false
        /// True for a small whole person, who is part of a wider view.
        var isInAView = false
        /// Where the feet would be when they are cut off and worth bringing back.
        var feet: Double?
    }

    private static func sizeAdvice(for subject: Subject, side: CameraSide, tuning: Tuning) -> SizeAdvice {
        switch subject.kind {
        case .object:
            return fitted(max(subject.box.width, subject.box.height), to: tuning.objectSize, subject, tuning)
        case .people:
            // Nobody can step back from their own arm.
            if side == .front { return SizeAdvice() }
            return peopleAdvice(for: subject, tuning: tuning)
        }
    }

    private static func peopleAdvice(for subject: Subject, tuning: Tuning) -> SizeAdvice {
        let isWhole = subject.box.maxY < tuning.cutBelow
        let tallest = subject.people.map(\.box.height).max() ?? subject.box.height
        guard let face = subject.faceHeight else {
            // From behind: whole people can be judged, half ones say too little about their size.
            return isWhole ? wholePerson(tallest, subject, tuning) : SizeAdvice()
        }
        if isWhole {
            // A close portrait has no body in view, so the face decides.
            return tallest < face * 2
                ? fitted(face, to: tuning.faceHeight, subject, tuning) : wholePerson(tallest, subject, tuning)
        }
        if let cut = subject.people.first(where: { losesFeet($0, tuning: tuning) }), let height = cut.face?.height {
            let feet = cut.box.y + height * (Person.facesPerBody + 0.4)
            let scale = max(1.08, (feet - cut.box.y) / tuning.tallestPerson)
            return SizeAdvice(scale: min(scale, tuning.scaleLimits.upperBound), needsRoom: true, feet: feet)
        }
        return fitted(face, to: tuning.faceHeightHalfLength, subject, tuning)
    }

    private static func losesFeet(_ person: Person, tuning: Tuning) -> Bool {
        guard let face = person.face, person.box.maxY >= tuning.cutBelow else { return false }
        return tuning.cutAtTheFeet.contains(person.box.height / face.height)
    }

    private static func wholePerson(_ height: Double, _ subject: Subject, _ tuning: Tuning) -> SizeAdvice {
        var advice = fitted(height, to: 0...tuning.tallestPerson, subject, tuning)
        advice.isInAView = height < tuning.personInAView
        return advice
    }

    /// The scale that brings a measure into its range and keeps the whole width in the frame.
    private static func fitted(
        _ measured: Double,
        to range: ClosedRange<Double>,
        _ subject: Subject,
        _ tuning: Tuning
    ) -> SizeAdvice {
        var forSize = 1.0
        if measured > range.upperBound {
            forSize = measured / range.upperBound
        } else if measured < range.lowerBound {
            forSize = measured / range.lowerBound
        }
        let forWidth = subject.box.width / (1 - 2 * tuning.edgeRoom)
        let wanted = max(forSize, forWidth)
        let scale = min(max(wanted, tuning.scaleLimits.lowerBound), tuning.scaleLimits.upperBound)
        return SizeAdvice(scale: scale, needsRoom: wanted > 1)
    }
}
