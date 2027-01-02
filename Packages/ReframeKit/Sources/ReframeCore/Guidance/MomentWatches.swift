/// Notices when friends jump, so the light stays on for the best moment.
struct JumpWatch: Sendable {
    /// Head and feet of the people while they stood in the right place, on average.
    private var standing: (top: Double, bottom: Double)?
    private var since: Double?
    /// Where they stood, from the left.
    private var place: Double?

    /// Whoever jumps comes up where they stood. Anything else is the phone that moves.
    func isAside(_ subject: Subject) -> Bool { place.map { abs($0 - subject.anchor.x) >= 0.05 } ?? true }

    /// Everyone goes up together, head and feet, and comes down again.
    mutating func isUp(_ subject: Subject, at time: Double, tuning: GuidanceEngine.Tuning) -> Bool {
        guard subject.kind == .people else {
            land()
            return false
        }
        // The average, because friends never leave the ground at the same moment.
        let count = Double(subject.people.count)
        let now = (
            top: subject.people.map(\.box.y).reduce(0, +) / count,
            bottom: subject.people.map(\.box.maxY).reduce(0, +) / count
        )
        let ground = standing ?? now
        guard min(ground.top - now.top, ground.bottom - now.bottom) > tuning.jumpHeight else {
            // The ground follows downward at once and upward slowly, or it would rise along with the jump.
            standing = (max(now.top, ground.top - 0.004), max(now.bottom, ground.bottom - 0.004))
            since = nil
            place = subject.anchor.x
            return false
        }
        standing = ground
        let start = since ?? time
        since = start
        return time - start < tuning.jumpTime
    }

    /// Nobody is in the air, as far as is known.
    mutating func land() { self = JumpWatch() }
}

/// Knows whether the subject stands on the mirror line of the place, without changing its mind over a trifle.
struct AxisWatch: Sendable {
    private var axis: Double?
    private(set) var isHeld = false
    private var doubts = 0
    /// One look says that there is a mirror line, and the next one decides.
    var isWondering: Bool { axis == nil && doubts == 1 }

    /// It takes two looks in a row to believe in a mirror line, and two to give it up. Forests and ridges look
    /// symmetrical for a moment now and then.
    mutating func note(_ symmetry: Symmetry, tuning: GuidanceEngine.Tuning) {
        let limit = axis == nil ? tuning.symmetry.upperBound : tuning.symmetry.lowerBound
        let isThere = symmetry.strength >= limit
        doubts = isThere == (axis != nil) ? 0 : doubts + 1
        if doubts >= 2 {
            axis = isThere ? symmetry.axis : nil
            doubts = 0
        } else if isThere, axis != nil {
            axis = symmetry.axis
        }
    }

    /// - Parameter symmetry: Nil in the frames where nobody looked.
    mutating func holds(_ subject: Subject, symmetry: Symmetry?, tuning: GuidanceEngine.Tuning) -> Bool {
        if let symmetry { note(symmetry, tuning: tuning) }
        let reach = isHeld ? tuning.axisReach.upperBound : tuning.axisReach.lowerBound
        isHeld = axis.map { abs($0 - subject.anchor.x) <= reach } ?? false
        return isHeld
    }
}

/// Waits for people who are cut off to get into the picture, and gives in when there is no more room to be had.
struct RoomWatch: Sendable {
    private var since: Double?
    private var lastCut: Double?
    /// From now on the light may go on although somebody is cut off.
    private(set) var isAccepted = false

    mutating func wait(for subject: Subject, isCut: Bool, in scene: SceneReading, tuning: GuidanceEngine.Tuning) {
        // Once accepted, nobody else asks any more.
        if isCut || isAccepted && subject.losesPeople(margin: tuning.composer.cutAtTheSide.upperBound, side: scene.side)
        {
            lastCut = scene.time
        }
        guard let lastCut, scene.time - lastCut < tuning.roomMemory else {
            self = RoomWatch()
            return
        }
        let start = since ?? scene.time
        since = start
        let patience = scene.side == .front ? tuning.frontRoomPatience : tuning.roomPatience
        if scene.time - start >= patience { isAccepted = true }
    }
}

/// Remembers the view next to somebody between two looks, because things are not looked for in every frame.
struct ViewWatch: Sendable {
    private var seen: (box: FrameRect, time: Double)?
    private static let memory = 0.6

    /// Stays with the view it has, so that one on each side does not swing the arrow.
    mutating func beside(_ subject: Subject, in scene: SceneReading) -> FrameRect? {
        let views = scene.views(beside: subject.people)
        let kept = seen.flatMap { old in views.first { $0.overlap(with: old.box) > 0.3 } }
        if let box = kept ?? (seen == nil ? views.first : nil) {
            seen = (box, scene.time)
        } else if let old = seen, scene.time - old.time > Self.memory {
            seen = views.first.map { ($0, scene.time) }
        }
        return seen?.box
    }
}

/// Remembers how far the top of a temple is above somebody. Aiming moves both alike, so that does not change.
struct ViewTopWatch: Sendable {
    private var height: Double?
    private var misses = 0
    /// Looks that find nothing before it is forgotten: three seconds.
    private static let patience = 6
    /// Ten seconds for one that is too close to the edge of the picture to be found, or has just left it.
    private static let patienceAtTheEdge = 20

    mutating func top(above subject: Subject, in scene: SceneReading) -> Double? {
        switch scene.viewAbove {
        case .top(let top): (height, misses) = (subject.anchor.y - top, 0)
        case .nothing: misses += 1
        case nil: break
        }
        // A tower alone against the sky is too narrow for that, but it stands out. The higher of the two counts.
        if let tower = Self.tower(above: subject, in: scene).map({ subject.anchor.y - $0 }),
            height.map({ tower > $0 - 0.03 }) ?? true
        {
            (height, misses) = (tower, 0)
        }
        guard let height else { return nil }
        let top = subject.anchor.y - height
        // Whoever leaves this much of it out wants a photo of somebody and not of a temple.
        guard top > -0.12, misses < (top < 0.08 ? Self.patienceAtTheEdge : Self.patience) else {
            self.height = nil
            return nil
        }
        return top
    }

    /// Stands behind them from above their heads down to the ground, and not at the side like a curtain.
    private static func tower(above subject: Subject, in scene: SceneReading) -> Double? {
        guard let heads = subject.people.map(\.box.y).min() else { return nil }
        return scene.objects.filter { object in
            let box = object.box
            // Something that holds somebody is them and what is around them.
            let holdsSomebody = subject.people.contains { box.x < $0.box.x + 0.02 && box.maxX > $0.box.maxX - 0.02 }
            return object.confidence >= 0.5 && box.width > 0.08 && box.height > 0.25 && !holdsSomebody
                && box.y > 0.02 && box.y < heads - 0.15 && box.maxY >= heads && box.x > 0.02 && box.maxX < 0.98
        }.map(\.box.y).min()
    }
}

/// Believes in something after two looks in a row, says so for a while, and then lets it be.
struct HintWatch<Value: Equatable & Sendable>: Sendable {
    private var last: Value?
    private var believed: Value?
    /// When it was first said. Before that, other advice may have been more urgent.
    private var since: Double?
    private var goneSince: Double?
    private var misses = 0

    /// Long enough to read it and take a step.
    private let patience = 5.0
    /// When it is gone for this long, the next one is news again.
    private let rest = 6.0

    mutating func note(_ seen: Value?, at time: Double) {
        defer { last = seen ?? (misses < 2 ? last : nil) }
        guard let seen else {
            misses += 1
            goneSince = goneSince ?? time
            if let goneSince, time - goneSince >= rest { (believed, since) = (nil, nil) }
            return
        }
        misses = 0
        goneSince = nil
        // A second look that agrees. It may also have changed its mind, for example after a step.
        if seen == last { believed = seen }
    }

    /// Call when nothing else has to be said.
    mutating func current(at time: Double) -> Value? {
        guard let believed, misses < 2 else { return nil }
        let start = since ?? time
        since = start
        return time - start < patience ? believed : nil
    }
}

/// How far away somebody is, from the size of their face and the zoom.
struct ClosenessWatch: Sendable {
    private(set) var isTooClose = false

    /// Metres. A photo of a face from 45 centimetres makes people trust it less and like it less than one from
    /// 135 (Bryan, Perona and Adolphs, PLOS ONE 2012). A photo from the waist up with the main lens is about 0.6 away.
    private static let limits = 0.55...0.65
    /// From the brows to the chin and a little more, as Vision draws it, in metres.
    private static let faceHeight = 0.17
    /// How many metres of the scene fit into the height of the picture from one metre away, with the main lens held
    /// upright: 24 millimetres on a frame of 26 by 34.6.
    private static let view = 34.6 / 24

    mutating func note(_ subject: Subject, in scene: SceneReading) {
        guard scene.side == .back, let face = subject.faceHeight, face > 0 else {
            isTooClose = false
            return
        }
        let view = scene.pictureRatio < 1 ? Self.view : Self.view * 3 / 4
        let distance = Self.faceHeight * scene.zoom / (face * view)
        isTooClose = distance < (isTooClose ? Self.limits.upperBound : Self.limits.lowerBound)
    }
}
