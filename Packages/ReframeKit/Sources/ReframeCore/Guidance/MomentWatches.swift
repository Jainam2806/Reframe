/// Notices when friends jump, so the light stays on for the best moment.
struct JumpWatch: Sendable {
    /// Head and feet of the people while they stood in the right place, on average.
    private var standing: (top: Double, bottom: Double)?
    private var since: Double?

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
        if isCut || isAccepted && subject.losesPeople(margin: tuning.composer.cutAtTheSide.upperBound) {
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
