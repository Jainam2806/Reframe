import Foundation

/// How another photo is framed: where its people or its thing are, how large, and which way up. Nothing else of it.
public struct FramingTarget: Codable, Equatable, Sendable {
    /// Width divided by height of the photo.
    public let ratio: Double
    /// Who the photo is about for each camera. In a selfie a friend further back counts too.
    private var subjects: [CameraSide: Subject]
    /// The front camera saves what the screen shows, and not the other way round.
    public var savesTheMirror = false
    /// Everybody and everything that stands out in the photo.
    private let boxes: [FrameRect]

    public var kind: Subject.Kind { subject(for: .back).kind }

    /// Where whoever or whatever the photo is about is in it.
    public var place: FrameRect { subject(for: .back).box }

    /// - Parameters:
    ///   - photo: Everything that was found in the photo. A single reading is enough, because a photo holds still.
    ///   - ratio: Width divided by height.
    /// - Returns: Nil when nothing in it stands out.
    public init?(photo: SceneReading, ratio: Double) {
        var subjects: [CameraSide: Subject] = [:]
        for side in [CameraSide.back, .front] { subjects[side] = Self.subject(in: photo, side: side) }
        guard ratio > 0, !subjects.isEmpty else { return nil }
        self.ratio = ratio
        self.subjects = subjects
        boxes =
            photo.people.map(\.box)
            + photo.objects.filter { $0.confidence >= 0.5 && (0.01...0.5).contains($0.box.area) }.map(\.box)
    }

    /// The same for both cameras, when it is known which one took the photo.
    public func taken(with side: CameraSide) -> FramingTarget {
        var target = self
        target.subjects = [.back: subject(for: side), .front: subject(for: side)]
        return target
    }

    /// The same rules as for the live picture decide who a photo is about. They want to see somebody for a moment.
    private static func subject(in photo: SceneReading, side: CameraSide) -> Subject? {
        var tracker = SubjectTracker()
        var photo = photo
        photo.side = side
        var result: SubjectTracker.Result?
        for step in 0..<20 {
            photo.time = Double(step) / 10
            result = tracker.update(photo)
        }
        return result?.subject
    }

    /// A better framing from inside this photo, if there is one.
    public func recut(tilt: Double?, side: CameraSide) -> Recut? {
        Recut.suggest(for: subject(for: side), beside: boxes, tilt: tilt, ratio: ratio)
    }

    /// Which way to hold the phone, or nil when a square photo leaves the choice.
    var isLandscape: Bool? { ratio > 1.1 ? true : ratio < 0.9 ? false : nil }

    /// As it was in the photo.
    func subject(for side: CameraSide) -> Subject {
        subjects[side] ?? subjects.values.first ?? Subject(object: .full)
    }

    /// Where everybody has to be in the picture of this camera. The front one shows a mirror, and most of its
    /// photos are not mirrored. A photo of another shape sits in the middle, with the rest of the picture around it.
    func goal(for side: CameraSide, pictureRatio: Double) -> Subject {
        let width = min(1, ratio / pictureRatio)
        let height = min(1, pictureRatio / ratio)
        let isTurned = side == .front && !savesTheMirror
        return subject(for: side).moved { box in
            FrameRect(
                x: (1 - width) / 2 + (isTurned ? 1 - box.maxX : box.x) * width,
                y: (1 - height) / 2 + box.y * height,
                width: box.width * width,
                height: box.height * height
            )
        }
    }
}

extension Subject {
    func moved(_ move: (FrameRect) -> FrameRect) -> Subject {
        guard kind == .people else { return Subject(object: move(box), confidence: confidence) }
        return Subject(people: people.map { Person(box: move($0.box), face: $0.face.map(move)) })
    }

    /// Runs out of the picture below, and not only close to the edge.
    fileprivate var isCutBelow: Bool { people.contains { $0.box.maxY >= 0.97 } }

    /// Heads and feet of everybody are there. A head alone is not a whole person.
    fileprivate func isWhole(pictureRatio: Double) -> Bool {
        !people.isEmpty && people.allSatisfy { $0.isWhole(pictureRatio: pictureRatio) }
    }

    /// The top of the head in the middle of everybody.
    fileprivate var top: FramePoint {
        let count = Double(max(people.count, 1))
        return FramePoint(
            x: people.map(\.box.centre.x).reduce(0, +) / count,
            y: people.map(\.box.y).reduce(0, +) / count
        )
    }

    /// The widest person who does not run out of the picture at a side.
    fileprivate var breadth: Double? {
        people.map(\.box).filter { $0.x > 0.01 && $0.maxX < 0.99 }.map(\.width).max()
    }
}

extension Composer {
    struct Matching {
        let target: FramingTarget
        let side: CameraSide
        let pictureRatio: Double
        /// What was decided a moment ago.
        var previous: FrameSuggestion.Choices?
        /// There has been time enough to get everybody in.
        var givesUpOnRoom = false
    }

    /// The frame that puts this subject where the one in the photo was, and as large.
    static func matching(_ how: Matching, with subject: Subject, tuning: Tuning) -> FrameSuggestion {
        let (target, side) = (how.target, how.side)
        let photo = target.subject(for: side)
        let goal = target.goal(for: side, pictureRatio: how.pictureRatio)
        guard subject.kind == .people, goal.kind == .people else {
            let isAlike = subject.kind == goal.kind && subject.isSizeKnown
            let scale = isAlike ? (subject.box.area / max(goal.box.area, 1e-6)).squareRoot() : 1
            return suggestion(from: subject.box.centre, to: goal.box.centre, scale: scale, tuning: tuning)
        }
        var choices = FrameSuggestion.Choices()
        let hasFaces = subject.faceHeight != nil && goal.faceHeight != nil
        var scale = 1.0
        if photo.isWhole(pictureRatio: target.ratio) {
            // Whoever is in the photo from head to toe is copied from head to toe, a tall one and a child alike.
            let tallest = subject.people.map(\.stature).max() ?? 1
            scale = tallest / max(goal.people.map(\.box.height).max() ?? 1, 1e-6)
            if subject.people.contains(where: { $0.box.maxY >= tuning.runsOut }) {
                choices.isCutOff = true
                choices.losesFeet = true
                choices.lacksFeet = true
                scale = max(scale, tuning.roomForFeet)
            }
        } else if hasFaces, let face = subject.faceHeight, let wanted = goal.faceHeight {
            scale = face / wanted
        } else if photo.breadth != nil, let breadth = subject.breadth, let wanted = goal.breadth {
            scale = breadth / wanted
            // Shoulders say little about size. Feet in the picture say that this is not the half of somebody.
            if photo.isCutBelow, !subject.isCutBelow { scale = min(scale, 0.85) }
        }

        // Everybody was in the photo, so nobody is left out now, even when there are more of them.
        let wasComplete =
            !photo.losesPeople(margin: tuning.cutAtTheSide.lowerBound, side: side)
            && !photo.leavesHalfOut(margin: tuning.cutAtTheSide.lowerBound, room: tuning.edgeRoom)
        let edge = min(0.04, photo.box.x, 1 - photo.box.maxX)
        let margin = tuning.cutAtTheSide
        if wasComplete, !how.givesUpOnRoom {
            scale = max(scale, subject.box.width / (1 - 2 * edge))
            if subject.losesPeople(
                margin: how.previous?.losesPeople == true ? margin.upperBound : margin.lowerBound,
                side: side
            ) {
                scale = max(scale, tuning.roomForPeople)
                choices.losesPeople = true
            }
        }
        var result = suggestion(
            from: hasFaces ? subject.anchor : subject.top,
            to: hasFaces ? goal.anchor : goal.top,
            scale: scale,
            tuning: tuning
        )
        if wasComplete { result.frame.keep(subject.box, inside: edge) }
        result.choices = choices
        return result
    }

    private static func suggestion(
        from anchor: FramePoint,
        to place: FramePoint,
        scale: Double,
        tuning: Tuning
    ) -> FrameSuggestion {
        let scale = min(max(scale, tuning.scaleLimits.lowerBound), tuning.scaleLimits.upperBound)
        let frame = FrameRect(
            x: anchor.x - place.x * scale,
            y: anchor.y - place.y * scale,
            width: scale,
            height: scale
        )
        return FrameSuggestion(frame: frame, column: .centre, score: 1, needsRoom: scale > 1, anchor: anchor)
    }
}

extension FrameRect {
    /// Slides to the side until this box is inside, with a share of the width free on both sides.
    fileprivate mutating func keep(_ box: FrameRect, inside edge: Double) {
        let (low, high) = (box.maxX + edge * width - width, box.x - edge * width)
        // Too wide for both sides: the same is missing left and right.
        x = low < high ? min(max(x, low), high) : (low + high) / 2
    }
}

extension GuidanceEngine {
    /// Leaves out what the photo is not about.
    func aboutTheSubject(_ scene: SceneReading) -> SceneReading {
        // A hand or a face near a product is not what the photo is about.
        if product != nil { return scene.withoutPeople }
        guard target?.kind == .object else { return scene }
        // Nor is a friend behind the plate. A person stands out too, but not as a thing.
        var things = scene.withoutPeople
        let people = scene.people
        things.objects.removeAll { thing in people.contains { $0.box.overlap(with: thing.box) > 0.4 } }
        return things
    }
}

/// Knows where a face was when somebody turns away, because a photo with a face is compared by faces.
struct FaceKeeper: Sendable {
    private var known: [Person] = []

    mutating func complete(_ subject: Subject) -> Subject {
        guard subject.kind == .people else { return subject }
        var whole = subject
        whole.people = subject.people.map { person in
            guard person.face == nil,
                let old = known.max(by: { $0.box.overlap(with: person.box) < $1.box.overlap(with: person.box) }),
                old.box.overlap(with: person.box) > 0.3, let face = old.face
            else { return person }
            var person = person
            // How somebody turns changes their width, so the height counts when all of it is there.
            let isWhole = person.box.maxY < 0.97 && old.box.maxY < 0.97
            let growth = isWhole ? person.box.height / old.box.height : person.box.width / old.box.width
            person.face = FrameRect(
                centre: FramePoint(
                    x: person.box.centre.x + (face.centre.x - old.box.centre.x) * growth,
                    y: person.box.y + (face.centre.y - old.box.y) * growth
                ),
                width: face.width * growth,
                height: face.height * growth
            )
            return person
        }
        known = whole.people
        return whole
    }
}

/// What a photo is copied by, and a small version of it to look at.
public struct PhotoFraming: Equatable, Sendable {
    public var target: FramingTarget
    public let picture: Data

    public init(target: FramingTarget, picture: Data) {
        self.target = target
        self.picture = picture
    }
}

/// Finds out how a photo is framed.
public protocol PhotoReader: Sendable {
    /// Nil when the file is no photo or nothing in it stands out.
    func framing(of photo: Data) async -> PhotoFraming?
    /// Nil when the file is no photo.
    func facts(of photo: Data) async -> PhotoFacts?
}

/// What is written in a photo file, next to the picture.
public struct PhotoFacts: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public var place: PhotoPlace?
    public var side = CameraSide.back
    /// Small, so the screen has something at once.
    public var picture: Data?

    public init(width: Int, height: Int) {
        self.width = width
        self.height = height
    }

    /// A long panorama would take more memory than an app gets.
    public var isTooLarge: Bool { width * height > 50_000_000 }
}
