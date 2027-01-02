/// One person in the picture.
public struct Person: Codable, Equatable, Sendable {
    /// All that is visible of them, hair included.
    public var box: FrameRect
    public var face: FrameRect?

    public init(box: FrameRect, face: FrameRect? = nil) {
        self.box = box
        self.face = face
    }

    /// Roughly how tall the whole person would be in the picture. A face alone says a lot about that,
    /// so someone cut off at the waist can be compared with someone seen from head to toe.
    public var stature: Double {
        // Nothing has to be guessed about somebody who can be seen from head to toe.
        if let face, box.maxY < 0.95, box.height > face.height * 6 { return box.height }
        return max(box.height, (face?.height ?? 0) * Self.facesPerBody)
    }

    /// Too small to be what the photo is about, unless they are alone in a wide view.
    var isTiny: Bool { stature < PeopleFinder.smallestBody }

    /// A standing adult is about this many Vision face boxes tall: 7.5 heads, and a head is 1.35 face boxes high.
    /// Children are shorter, down to 7.5 at the age of two, so nothing may depend on this being right.
    static let facesPerBody = 10.0

    /// In the picture from head to toe, standing or sitting on the ground, which is about 5 face boxes high. Half a
    /// person behind a table also ends above its edge, and shows less than 4.
    /// - Parameter before: What was decided last. Faces come and go and boxes tremble, so the opposite takes more.
    func isWhole(pictureRatio: Double, before: Bool? = nil) -> Bool {
        guard box.maxY < 0.97 else { return false }
        let slack = before.map { $0 ? 0.92 : 1.25 } ?? 1
        let least = face.map { $0.height * 4.9 } ?? box.width * pictureRatio * 1.6
        return box.height > least * slack
    }
}

/// What the photo is about, in the picture as the person holding the phone sees it.
public struct Subject: Codable, Equatable, Sendable {
    public enum Kind: Codable, Equatable, Sendable {
        case people
        case object
    }

    public var kind: Kind
    /// Everything that has to stay in the frame.
    public var box: FrameRect
    public var people: [Person]
    /// 0 to 1.
    public var confidence: Double
    /// False when the box is only a guess around a tap. Nothing can be said about its size then.
    public var isSizeKnown = true
    /// They stand on the mirror line of a place that is the same on both sides.
    public var isOnAxis = false
    /// Something else worth having in the picture, such as a peak or a temple.
    public var view: FrameRect?
    /// Where all of them look, when it is not at the camera.
    public var gaze: Gaze?
    /// The top of what stands complete behind and above them. It stays in the picture.
    public var viewTop: Double?

    /// Someone, or a group standing together.
    public init(people: [Person]) {
        kind = .people
        self.people = people
        box = people.dropFirst().reduce(people.first?.box ?? .full) { $0.union($1.box) }
        confidence = 1
    }

    public init(object box: FrameRect, confidence: Double = 1) {
        kind = .object
        self.box = box
        people = []
        self.confidence = confidence
    }

    /// True when people run out of the picture and aiming cannot bring them back: they are cut off at both sides, or at
    /// one side with no room left at the other.
    /// A detector ends its boxes at the edge of the picture, so the width of the group never shows this.
    /// - Parameters:
    ///   - margin: How close to the edge still counts, in shares of the picture.
    ///   - side: At arm's length faces are large and close to the edges. As long as they are whole, that is a selfie.
    func losesPeople(margin: Double, side: CameraSide = .back) -> Bool {
        guard kind == .people, people.count > 1 else { return false }
        func isCut(_ person: Person, room: (FrameRect) -> Double) -> Bool {
            guard room(person.box) <= margin else { return false }
            // A shoulder may go in a close photo. A face right at the edge means half a person is missing.
            // Without a face a close pair gets the same freedom.
            return person.face.map { room($0) < $0.width * (side == .front ? 0.35 : 0.5) }
                ?? (people.count > 2 || person.box.maxY < 0.95)
        }
        let isCutLeft = people.contains { isCut($0) { $0.x } }
        let isCutRight = people.contains { isCut($0) { 1 - $0.maxX } }
        // Two people cut off at one side fit after aiming.
        guard people.count > 2 else { return isCutLeft && isCutRight }
        let spare = 0.1
        return isCutLeft && 1 - box.maxX <= spare || isCutRight && box.x <= spare
    }

    /// Half a friend at one side while there is room at the other. A shoulder may run out of the picture.
    func leavesHalfOut(margin: Double, room: Double) -> Bool {
        func isHalf(_ person: Person, space: (FrameRect) -> Double) -> Bool {
            space(person.box) <= margin && person.face.map { space($0) < $0.width * 0.5 } ?? true
        }
        return 1 - box.maxX > room && people.contains { isHalf($0) { $0.x } }
            || box.x > room && people.contains { isHalf($0) { 1 - $0.maxX } }
    }

    /// The height of the largest single face. A group is not one tall face.
    public var faceHeight: Double? { people.compactMap(\.face?.height).max() }

    /// The place that goes on a guide line: between the eyes of everyone in it, or the middle of an object.
    public var anchor: FramePoint {
        guard kind == .people, !people.isEmpty else { return box.centre }
        let eyes = people.map { person in
            if let face = person.face {
                return FramePoint(x: face.centre.x, y: face.y + face.height * 0.35)
            }
            return FramePoint(x: person.box.centre.x, y: person.box.y + person.box.height * 0.07)
        }
        let count = Double(eyes.count)
        return FramePoint(x: eyes.map(\.x).reduce(0, +) / count, y: eyes.map(\.y).reduce(0, +) / count)
    }
}

/// Everything found in one camera frame.
public struct SceneReading: Codable, Equatable, Sendable {
    /// Seconds on any steady clock.
    public var time: Double
    public var side: CameraSide
    public var faces: [FrameRect]
    public var bodies: [FrameRect]
    /// Things that stand out, each with how sure the camera is.
    public var objects: [Subject]
    /// The thing the person tapped, as long as the camera recognises it.
    public var tracked: FrameRect?
    /// How restless the background is, 0 to 1, when somebody looked. Only products care.
    public var clutter: Double?
    /// The mirror line of the place, when somebody looked. A strength of 0 means there is none.
    public var symmetry: Symmetry?
    /// How far faces are turned to a side. Nil in the frames where nobody looked.
    public var turns: [FaceTurn]?
    /// Something large above everybody's heads. Nil in the frames where nobody looked.
    public var viewAbove: ViewAbove?
    /// Long straight edges across a place without people. Nil in the frames where nobody looked.
    public var horizons: [HorizonLine]?
    /// Where a plain sky ends. Nil without one, and in the frames where nobody looked.
    public var skyline: Skyline?
    /// Nil in the frames where nobody looked.
    public var isOutdoors: Bool?
    /// How bright the picture is on average, 0 to 1, when nobody is in it. Nil in the frames where nobody looked, and
    /// when somebody made it darker on purpose.
    public var light: Double?
    /// What seems to grow out of heads. Nil in the frames where nobody looked.
    public var mergers: [Merger.Finding]?
    /// The zoom this frame was taken with, 1 for the main lens.
    public var zoom: Double
    /// False when the camera cannot focus on something a hand's width away. Nil when nobody knows.
    public var focusesClose: Bool?
    /// How the phone was held for this frame, if the source knows.
    public var hold: DeviceHold?

    public init(
        time: Double,
        side: CameraSide = .back,
        faces: [FrameRect] = [],
        bodies: [FrameRect] = [],
        objects: [Subject] = [],
        tracked: FrameRect? = nil,
        clutter: Double? = nil,
        symmetry: Symmetry? = nil,
        zoom: Double = 1,
        hold: DeviceHold? = nil
    ) {
        self.time = time
        self.side = side
        self.faces = faces
        self.bodies = bodies
        self.objects = objects
        self.tracked = tracked
        self.clutter = clutter
        self.symmetry = symmetry
        self.zoom = zoom
        self.hold = hold
    }

    /// Width divided by height of the picture. The camera always takes 4 to 3.
    public var pictureRatio: Double { hold?.isLandscape == true ? 4.0 / 3 : 3.0 / 4 }

    /// People large enough to be what the photo is about. Tiny figures in front of a landmark are not.
    public var people: [Person] { PeopleFinder.people(faces: faces, bodies: bodies) }

    /// What stands out besides these people, the clearest first.
    func views(beside people: [Person]) -> [FrameRect] {
        objects.filter { object in
            object.confidence >= 0.4 && (0.015...0.5).contains(object.box.area)
                && !people.contains { $0.box.overlap(with: object.box) > 0.1 || $0.box.contains(object.box.centre) }
        }
        .sorted { $0.confidence > $1.confidence }
        .map(\.box)
    }

    var withoutPeople: SceneReading {
        var scene = self
        scene.faces = []
        scene.bodies = []
        return scene
    }

    /// People too small for that. One or two of them alone still give a wide view its scale.
    var tinyPeople: [Person] {
        bodies.filter { (PeopleFinder.tiniestBody..<PeopleFinder.smallestBody).contains($0.height) }
            .map { Person(box: $0) }
    }

    /// Someone large enough to be what the photo is about, whatever else is in it.
    public var hasClearSubject: Bool { people.contains { $0.stature >= PeopleFinder.surelyTheSubject } }
}

/// Puts faces and bodies together into people.
enum PeopleFinder {
    /// Shares of the picture's height. Smaller than this is a passer-by in the distance.
    static let smallestFace = 0.025
    static let smallestBody = 0.12
    /// Smaller than this could be anything.
    static let tiniestBody = 0.05
    /// Someone this tall is what the photo is about, whatever else is in it.
    static let surelyTheSubject = 0.4

    static func people(faces: [FrameRect], bodies: [FrameRect]) -> [Person] {
        var free = bodies.filter { $0.height >= smallestBody }
        var people: [Person] = []
        // Large faces choose first, so a face behind someone's shoulder does not take their body.
        for face in faces.sorted(by: { $0.area > $1.area }) {
            let head = headBox(of: face)
            let fitting = free.indices.filter { isBody(free[$0], of: face) }
            if let index = fitting.min(by: { misfit(free[$0], face) < misfit(free[$1], face) }) {
                people.append(Person(box: free.remove(at: index).union(head), face: face))
            } else if face.height >= smallestFace {
                people.append(Person(box: head, face: face))
            }
        }
        // Someone seen from behind has no face and still counts.
        return people + free.map { Person(box: $0) }
    }

    /// Face boxes run from the brows to the chin, so the head reaches about a third of that higher.
    static func headBox(of face: FrameRect) -> FrameRect {
        FrameRect(
            x: face.x - face.width * 0.1,
            y: face.y - face.height * 0.35,
            width: face.width * 1.2,
            height: face.height * 1.35
        )
    }

    /// How far a face is from the top middle of a body. When people overlap, more than one body can hold a face.
    private static func misfit(_ body: FrameRect, _ face: FrameRect) -> Double {
        abs(face.centre.x - body.centre.x) + abs(face.y - body.y)
    }

    private static func isBody(_ body: FrameRect, of face: FrameRect) -> Bool {
        let centre = face.centre
        return centre.x >= body.x && centre.x <= body.maxX
            && centre.y > body.y - face.height
            && centre.y < body.y + body.height * 0.5
            // A small face in front of a large body belongs to someone further back.
            && face.height * 14 > body.height
    }
}
