/// Seconds that somebody framed. The time under an open photo does not count, or a look at it would end every wait.
struct EngineTime: Sendable {
    /// The picture is one camera held one way. Any other is a new one.
    private struct Picture: Equatable {
        let side: CameraSide
        let hold: DeviceHold?
    }

    enum Return { case samePicture, otherPicture, longAfter }

    private var skipped = 0.0
    private var last: Double?
    private var picture: Picture?
    private var isPaused = false

    /// Seconds after which people and place are most likely others.
    private static let memory = 60.0

    mutating func pause() { isPaused = true }

    /// What somebody comes back to with this reading, after a pause.
    func isBack(with scene: SceneReading) -> Return? {
        guard isPaused, let last, let picture else { return nil }
        if scene.time - skipped - last > Self.memory { return .longAfter }
        return picture == Picture(side: scene.side, hold: scene.hold) ? .samePicture : .otherPicture
    }

    /// The reading with the time that counts. A camera may start its clock again.
    mutating func steady(_ scene: SceneReading) -> SceneReading {
        var scene = scene
        if let last, isPaused || scene.time - skipped < last { skipped = scene.time - last }
        isPaused = false
        scene.time -= skipped
        last = scene.time
        picture = Picture(side: scene.side, hold: scene.hold)
        return scene
    }
}

/// What outlives the moment. Everything else begins again when the subject goes or the picture is covered.
extension GuidanceEngine {
    /// Nobody is in view.
    mutating func forgetScene(in scene: SceneReading) {
        // The tracker keeps its memory, because someone who is covered comes back.
        let before = self
        reset()
        tracker = before.tracker
        keepPlace(of: before)
        if before.patience.isInterrupted { patience = before.patience }
        guard let lastSubject = before.lastSubject, scene.time - lastSubject < tuning.newScene else { return }
        keepScene(of: before)
        if let symmetry = scene.symmetry { axis.note(symmetry, tuning: tuning) }
    }

    /// Call when the picture is covered for a while. What was said and decided still holds afterwards.
    public mutating func pause() {
        let before = self
        reset()
        tracker.recall(from: before.tracker)
        keepPlace(of: before)
        keepScene(of: before)
        // Nobody knows what the phone shows when the picture is back, so the light does not come on by itself.
        viewGuide.cover()
        time.pause()
        patience.interrupt()
    }

    /// Call with every reading. A selfie or the phone held another way is a new picture, and so is everything after a
    /// long break.
    mutating func resume(with scene: SceneReading) -> SceneReading {
        let before = self
        switch time.isBack(with: scene) {
        case .otherPicture:
            reset()
            tracker = before.tracker
            time = before.time
            patience = before.patience
        case .longAfter:
            reset()
            // Somebody may have been picked already.
            tracker = before.tracker
        case .samePicture, nil: break
        }
        return time.steady(scene)
    }

    /// Where the phone is, with or without somebody in the picture.
    private mutating func keepPlace(of before: GuidanceEngine) {
        time = before.time
        horizon = before.horizon
        viewGuide = before.viewGuide
    }

    /// What was offered, waited for and decided about these people in this place.
    private mutating func keepScene(of before: GuidanceEngine) {
        lastSubject = before.lastSubject
        turnSince = before.turnSince
        axis = before.axis
        room = before.room
        merger = before.merger
        closeUp = before.closeUp
        passerBy = before.passerBy
        patience = before.patience
    }
}
