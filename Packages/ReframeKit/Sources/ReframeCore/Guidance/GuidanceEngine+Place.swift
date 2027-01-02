/// What the engine makes of the place around the subject.
extension GuidanceEngine {
    /// Somebody has just turned to a side, and it matters for the framing whether they stay like that.
    mutating func isWaitingForGaze(
        _ subject: Subject,
        in scene: SceneReading,
        with suggestion: FrameSuggestion
    ) -> Bool {
        var turned = subject
        turned.gaze = gaze.question
        // Somebody near the middle may stay there, unless they look out of the picture.
        let across = suggestion.frame.centre.x - 0.5
        let mayLookOut = turned.gaze == (across > 0 ? .right : .left) && abs(across) > tuning.goodEnough
        let isWaiting =
            !isAligned && turned.gaze != nil
            && (mayLookOut || self.suggestion(for: turned, in: scene).column != suggestion.column)
        gaze.wait(isWaiting, at: scene.time)
        return isWaiting
    }

    func reason(for move: Move, _ suggestion: FrameSuggestion, of subject: Subject) -> Reason {
        guard target == nil else { return .likeThePhoto }
        return Reason(move, to: suggestion, of: subject, isProduct: product != nil, tuning: tuning.composer)
    }

    /// One at a time, because each asks for a step of its own.
    mutating func hint(for subject: Subject, at time: Double) -> Hint? {
        // A boat or a hill is part of the view. With people the frame is about them.
        guard subject.kind == .people else {
            // Something big is what the photo is about, and behind a cup on a table there is no sea.
            let isView = product == nil && target == nil && subject.box.height < 0.35
            return isView ? horizon.current(at: time) : nil
        }
        // A close portrait can be just what the other photo is.
        if target == nil, closeUp.current(at: time) != nil { return .tooClose }
        if let behind = merger.current(at: time) { return .behind(behind) }
        return target == nil && passerBy.current(at: time) != nil ? .passerBy : nil
    }

    /// The horizon behind a boat or below the sun.
    mutating func lookFar(_ subject: inout Subject, in scene: SceneReading, elevation: Double?) {
        horizon.note(scene, elevation: elevation)
        viewGuide.note(scene, elevation: elevation)
        // Nobody can zoom in on the sun, and a boat is as large as it is.
        if subject.kind == .object, !tracker.isFollowingAChoice, viewGuide.hasHorizon(at: scene.time) {
            subject.isSizeKnown = false
        }
    }

    /// What is around the subject counts too: a mirror line, a view next to them, and what is behind their heads.
    mutating func lookAround(_ subject: inout Subject, in scene: SceneReading) {
        subject.isOnAxis = isOnAxis(subject, in: scene)
        if scene.side == .back { gaze.note(scene.turns, of: subject.people, isSettled: isAligned, at: scene.time) }
        subject.gaze = gaze.gaze
        if subject.kind == .people {
            subject.view = view.beside(subject, in: scene)
            subject.viewTop = viewTop.top(above: subject, in: scene)
        }
        if let looks = scene.mergers {
            // Whatever grows out of a stranger is not worth a word.
            let own = looks.first { look in subject.people.contains { $0.box.contains(look.head.centre) } }
            merger.note(own?.merger, at: scene.time)
        }
        passerBy.note(tracker.seesPasserBy(beside: subject, at: scene.time) ? true : nil, at: scene.time)
        closeness.note(subject, in: scene)
        closeUp.note(closeness.isTooClose ? true : nil, at: scene.time)
        if let clutter = scene.clutter { judgeBackdrop(clutter) }
    }
}
