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

    /// What was decided on the way, so that the next frame does not decide the opposite over a trifle.
    var choices = Choices()

    struct Choices: Equatable, Sendable {
        /// A small whole person, who is part of a wider view.
        var isInAView = false
        var isCutOff = false
        var losesFeet = false
        /// People at both sides are cut off.
        var losesPeople = false
        /// Where down the frame an object goes.
        var row: Double?
    }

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
        /// Once a size or a cut has been judged, it takes this much more to judge the opposite.
        /// Bodies are measured with a tremble, and advice must not tremble along.
        public var stubbornness = 0.12
        public var objectSize = 0.28...0.68
        /// How close to the edge a person has to be to count as cut off, and to stop counting.
        public var cutAtTheSide = 0.012...0.035
        /// How much more has to come into the picture then. Nobody can see how much is missing.
        public var roomForPeople = 1.25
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
        /// What the thirds lose when the subject stands on the mirror line of a doorway or a temple front.
        public var offAxis = 0.35
        /// How much a longer move costs, so the nearest good framing wins.
        public var moveCost = 0.45

        public init() {}
    }

    /// The best framing. `keeping` is the one already on screen, which wins ties so the advice stays calm.
    public static func suggest(
        for subject: Subject,
        side: CameraSide = .back,
        keeping current: FrameSuggestion? = nil,
        loyalty: Double = 0.1,
        tuning: Tuning = Tuning()
    ) -> FrameSuggestion {
        let options = FrameSuggestion.Column.allCases.map {
            framing(subject, in: $0, side: side, after: current?.choices, tuning: tuning)
        }
        let ranked = options.map { option in
            (option, option.score + (option.column == current?.column ? loyalty : 0))
        }
        // The array always holds three options, so the fallback never runs.
        return ranked.max { $0.1 < $1.1 }?.0 ?? options[0]
    }

    static func framing(
        _ subject: Subject,
        in column: FrameSuggestion.Column,
        side: CameraSide,
        after previous: FrameSuggestion.Choices? = nil,
        tuning: Tuning
    ) -> FrameSuggestion {
        let size = sizeAdvice(for: subject, side: side, after: previous, tuning: tuning)
        let scale = size.scale
        let anchor = subject.anchor
        let row = row(for: subject, size: size, after: previous, tuning: tuning)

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
        var choices = size.choices
        if subject.kind == .object { choices.row = row }
        return FrameSuggestion(
            frame: frame,
            column: column,
            score: score,
            needsRoom: size.needsRoom,
            choices: choices,
            anchor: anchor
        )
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
        guard column == .centre else { return 1 - 0.25 * share - (subject.isOnAxis ? tuning.offAxis : 0) }
        return tuning.centreWhenSmall + (tuning.centreWhenLarge - tuning.centreWhenSmall) * share
    }

    private static func row(
        for subject: Subject,
        size: SizeAdvice,
        after previous: FrameSuggestion.Choices?,
        tuning: Tuning
    ) -> Double {
        let anchor = subject.anchor
        let above = (anchor.y - subject.box.y) / size.scale
        let below = (max(subject.box.maxY, size.feet ?? 0) - anchor.y) / size.scale
        switch subject.kind {
        case .people:
            let top = above + tuning.headroom
            let feetInView = !size.choices.isCutOff || size.feet != nil
            guard feetInView else { return max(tuning.eyeLine, top) }
            let bottom = 1 - tuning.edgeRoom - below
            // Someone small keeps their height in the view, as long as head and feet have room.
            let wanted = size.choices.isInAView ? anchor.y : tuning.eyeLine
            return max(min(wanted, bottom), top)
        case .object:
            let lines = [1.0 / 3, 0.5, 2.0 / 3]
            let fitting = lines.filter { $0 - above >= tuning.edgeRoom && $0 + below <= 1 - tuning.edgeRoom }
            // The line nearest to where the object already sits. The one in use gets a head start.
            func distance(_ line: Double) -> Double { abs(line - anchor.y) - (line == previous?.row ? 0.05 : 0) }
            return fitting.min { distance($0) < distance($1) } ?? 0.5
        }
    }

    // MARK: - Size

    private struct SizeAdvice {
        var scale = 1.0
        var needsRoom = false
        var choices = FrameSuggestion.Choices()
        /// Where the feet would be when they are cut off and worth bringing back.
        var feet: Double?
    }

    private static func sizeAdvice(
        for subject: Subject,
        side: CameraSide,
        after previous: FrameSuggestion.Choices?,
        tuning: Tuning
    ) -> SizeAdvice {
        switch subject.kind {
        case .object where !subject.isSizeKnown:
            return SizeAdvice()
        case .object:
            return fitted(max(subject.box.width, subject.box.height), to: tuning.objectSize, subject, tuning)
        case .people:
            let previous = previous ?? FrameSuggestion.Choices()
            let isCutOff = subject.box.maxY >= tuning.cutBelow - (previous.isCutOff ? 0.02 : 0)
            // Nobody can step back from their own arm.
            var advice =
                side == .front
                ? SizeAdvice() : peopleAdvice(for: subject, isCutOff: isCutOff, after: previous, tuning: tuning)
            advice.choices.isCutOff = isCutOff
            let margin = tuning.cutAtTheSide
            if subject.losesPeople(margin: previous.losesPeople ? margin.upperBound : margin.lowerBound) {
                advice.scale = max(advice.scale, tuning.roomForPeople)
                advice.needsRoom = true
                advice.choices.losesPeople = true
            }
            return advice
        }
    }

    private static func peopleAdvice(
        for subject: Subject,
        isCutOff: Bool,
        after previous: FrameSuggestion.Choices,
        tuning: Tuning
    ) -> SizeAdvice {
        let tallest = subject.people.map(\.box.height).max() ?? subject.box.height
        func wholePerson() -> SizeAdvice {
            var advice = fitted(tallest, to: 0...tuning.tallestPerson, subject, tuning)
            let limit = tuning.personInAView * (previous.isInAView ? 1 + tuning.stubbornness : 1)
            advice.choices.isInAView = tallest < limit
            return advice
        }
        guard let face = subject.faceHeight else {
            // From behind: whole people can be judged, half ones say too little about their size.
            return isCutOff ? SizeAdvice() : wholePerson()
        }
        if !isCutOff {
            // A close portrait has no body in view, so the face decides.
            return tallest < face * 2 ? fitted(face, to: tuning.faceHeight, subject, tuning) : wholePerson()
        }
        let cut = subject.people.first { losesFeet($0, after: previous, tuning: tuning) }
        if let cut, let height = cut.face?.height {
            let feet = cut.box.y + height * (Person.facesPerBody + 0.4)
            let scale = max(1.08, (feet - cut.box.y) / tuning.tallestPerson)
            var advice = SizeAdvice(scale: min(scale, tuning.scaleLimits.upperBound), needsRoom: true, feet: feet)
            advice.choices.losesFeet = true
            return advice
        }
        return fitted(face, to: tuning.faceHeightHalfLength, subject, tuning)
    }

    private static func losesFeet(
        _ person: Person,
        after previous: FrameSuggestion.Choices,
        tuning: Tuning
    ) -> Bool {
        guard let face = person.face, person.box.maxY >= tuning.cutBelow - (previous.isCutOff ? 0.02 : 0)
        else { return false }
        let slack = previous.losesFeet ? tuning.stubbornness : 0
        let limits = tuning.cutAtTheFeet
        let shown = person.box.height / face.height
        return shown >= limits.lowerBound * (1 - slack) && shown <= limits.upperBound * (1 + slack)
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
