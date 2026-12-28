import Foundation

/// Turns what the camera sees into calm, one-at-a-time advice.
///
/// Feed it every reading. It never talks to the camera or the screen, so tests can play whole scenes through it.
public struct GuidanceEngine: Sendable {
    public let tuning: Tuning
    /// Set while products are photographed. People are not looked for then.
    public let product: ProductStyle?
    /// Another photo to frame like. The rules about good framing wait meanwhile.
    public let target: FramingTarget?
    var tracker: SubjectTracker
    private var last: FrameSuggestion?
    private var move: Move?
    private var isSmall = false
    private var zoom = 1.0
    private var closeSince: Double?
    private var lastSure = -Double.infinity
    var isAligned = false
    private var isBackdropBusy = false
    private var jump = JumpWatch()
    /// When turning the phone was first suggested. It is said once and not again for the same scene.
    private var turnSince: Double?
    private var lastSubject: Double?
    private var axis = AxisWatch()
    private var room = RoomWatch()
    var view = ViewWatch()
    var viewTop = ViewTopWatch()
    var gaze = GazeWatch()
    private var faces = FaceKeeper()
    var merger = HintWatch<Merger>()
    var closeness = ClosenessWatch()
    var closeUp = HintWatch<Bool>()
    var horizon = HorizonWatch()
    var viewGuide = ViewGuide()
    var patience = Patience()

    public init(tuning: Tuning = Tuning(), product: ProductStyle? = nil, target: FramingTarget? = nil) {
        self.tuning = tuning
        self.product = product
        self.target = product == nil ? target : nil
        var tracking = tuning.tracker
        // A product is cut out exactly, so its size says nothing about whether it is one.
        if product != nil {
            tracking.objectArea = 0.0008...1
            tracking.objectWidth = 1...1
        }
        tracker = SubjectTracker(tuning: tracking)
    }

    /// - Parameters:
    ///   - isStraight: False while the horizon is visibly tilted, which is not the moment to shoot.
    ///   - elevation: How far up the camera points, in degrees, if somebody knows.
    public mutating func update(
        _ scene: SceneReading,
        isStraight: Bool = true,
        elevation: Double? = nil
    ) -> GuidanceState {
        let scene = aboutTheSubject(scene)
        if scene.zoom != zoom { jump.land() }
        zoom = scene.zoom
        guard let result = tracker.update(scene), isLikeTheTarget(result.subject) else {
            return nobody(in: scene, isStraight: isStraight, elevation: elevation)
        }
        // A new group may belong somewhere else, so the old place loses its advantage.
        if result.hasChanged {
            last = nil
            patience.somebodyNew()
            gaze = GazeWatch()
            jump.land()
        }
        lastSubject = scene.time
        var subject = result.subject
        lookAround(&subject, in: scene)
        lookFar(&subject, in: scene, elevation: elevation)
        if target != nil { subject = faces.complete(subject) }
        let suggestion = suggestion(for: subject, in: scene)
        let isWaiting = isWaitingForGaze(subject, in: scene, with: suggestion)
        last = suggestion
        room.wait(for: subject, isCut: suggestion.choices.losesPeople, in: scene, tuning: tuning)

        if let turn = turn(for: subject, in: scene) { return turned(turn, subject, side: scene.side) }

        let errors = errors(of: suggestion)
        let isJumping = isAligned && jump.isUp(subject, at: scene.time, tuning: tuning)
        if !isAligned { jump.land() }
        // Only up and down are forgiven, or a phone that moves away would keep the light.
        let counting = isJumping ? errors.filter { !$0.move.isUpOrDown } : errors
        let isGoodEnough = isGoodEnough(suggestion, of: subject, errors: counting)
        let error = counting.map(\.size).max() ?? 0
        updateAlignment(
            // Nothing is right while feet are missing.
            error: suggestion.choices.lacksFeet ? .infinity : error,
            isGoodEnough: isGoodEnough,
            isSure: result.isFresh && (isAligned || !isWaiting),
            isStraight: isStraight,
            at: scene.time
        )
        let clear = worthSaying(errors, needsRoom: suggestion.needsRoom, isWaiting: isWaiting, in: scene)
        var state = GuidanceState(
            subject: subject.box,
            frame: suggestion.frame,
            advice: isAligned || isGoodEnough ? nil : advice(for: clear, suggestion),
            isAligned: isAligned,
            side: scene.side,
            isChosen: tracker.isFollowingAChoice,
            isBackdropBusy: product != nil && isBackdropBusy
        )
        state.reason = state.advice.map { reason(for: $0.move, suggestion, of: subject) }
        finish(&state, about: subject, at: scene.time)
        return state
    }

    mutating func isOnAxis(_ subject: Subject, in scene: SceneReading) -> Bool {
        let was = axis.isHeld
        let isNow = axis.holds(subject, symmetry: scene.symmetry, tuning: tuning)
        // The middle was only better because of the mirror line.
        if was, !isNow { last = nil }
        return isNow
    }

    mutating func judgeBackdrop(_ clutter: Double) {
        let limits = tuning.busyBackdrop
        isBackdropBusy = clutter >= (isBackdropBusy ? limits.lowerBound : limits.upperBound)
    }

    private mutating func nobody(in scene: SceneReading, isStraight: Bool, elevation: Double?) -> GuidanceState {
        forgetScene(in: scene)
        viewGuide.note(scene, elevation: elevation)
        var nothing = GuidanceState(side: scene.side, isChosen: tracker.isFollowingAChoice)
        if viewGuide.sawSomebody(at: scene.time) { nothing.people = nil }
        let isAlone = lastSubject.map { scene.time - $0 > ViewGuide.afterSomebody } ?? true
        guard product == nil, target == nil, isAlone, !tracker.isFollowingAChoice else { return nothing }
        var state = viewGuide.guide(scene, elevation: elevation, isStraight: isStraight, tuning: tuning) ?? nothing
        state.people = nothing.people
        return state
    }

    /// Nobody is in view.
    private mutating func forgetScene(in scene: SceneReading) {
        // The tracker keeps its memory, because someone who is covered comes back.
        let before = self
        reset()
        tracker = before.tracker
        horizon = before.horizon
        viewGuide = before.viewGuide
        if before.patience.isInterrupted { patience = before.patience }
        guard let lastSubject = before.lastSubject, scene.time - lastSubject < tuning.newScene else { return }
        // The place is still the same one.
        self.lastSubject = lastSubject
        turnSince = before.turnSince
        axis = before.axis
        if let symmetry = scene.symmetry { axis.note(symmetry, tuning: tuning) }
        room = before.room
        merger = before.merger
        closeUp = before.closeUp
        patience = before.patience
    }

    func suggestion(for subject: Subject, in scene: SceneReading) -> FrameSuggestion {
        if let target {
            var how = Composer.Matching(target: target, side: scene.side, pictureRatio: scene.pictureRatio)
            how.previous = last?.choices
            how.givesUpOnRoom = room.isAccepted
            return Composer.matching(how, with: subject, tuning: tuning.composer)
        }
        guard let product else {
            var composer = tuning.composer
            if room.isAccepted { composer.cutAtTheSide = -1 ... -1 }
            if isAligned {
                // One trembling box must not switch the light off.
                composer.showsLegs *= tuning.trustInTheLight
                composer.longBody *= tuning.trustInTheLight
            }
            return Composer.suggest(
                for: subject,
                side: scene.side,
                keeping: last,
                pictureRatio: scene.pictureRatio,
                tuning: composer
            )
        }
        return Composer.product(
            subject,
            style: product,
            pictureRatio: scene.pictureRatio,
            keeping: last,
            tuning: tuning.composer
        )
    }

    /// Makes what is at this place the subject, in the picture as the person sees it.
    /// - Parameter isAnything: Also follows something that is neither a person nor stands out.
    public mutating func choose(at place: FramePoint, isAnything: Bool = true) {
        tracker.choose(at: place, isAnything: isAnything)
    }

    /// Goes back to finding the subject by itself.
    public mutating func letGo() { tracker.letGo() }

    /// What the camera has to start or stop following since the last call.
    public mutating func takeOrder() -> TrackingOrder? { tracker.takeOrder() }

    /// Forget everything, for example when the person turns the phone or switches cameras.
    public mutating func reset() {
        self = GuidanceEngine(tuning: tuning, product: product, target: target)
    }

    // MARK: - Moments

    fileprivate mutating func isRowInUprightPicture(_ subject: Subject, in scene: SceneReading) -> Bool {
        let isOffered = turnSince.map { scene.time - $0 < tuning.turnOffer } ?? false
        // Someone who is walking is not interrupted.
        guard isOffered || turnSince == nil && !isAligned && move?.isSizing != true else { return false }
        let slack = isOffered ? tuning.rowSlack : 0
        guard scene.hold == .portrait, subject.people.count >= tuning.rowOfPeople,
            subject.box.width >= tuning.rowWidth - slack,
            let tallest = subject.people.map(\.stature).max(), tallest <= tuning.rowHeight + slack
        else { return false }
        turnSince = turnSince ?? scene.time
        return true
    }

    // MARK: - Advice

    fileprivate struct MoveError {
        let move: Move
        let size: Double
    }

    private func errors(of suggestion: FrameSuggestion) -> [MoveError] {
        // Measured at the middle of the suggested frame, because coming closer or stepping back keeps
        // that point still. Each move then stays finished once it is done.
        let middle = suggestion.frame.centre
        let across = middle.x - 0.5
        let down = middle.y - 0.5
        let size = log(suggestion.scale)
        return [
            MoveError(move: across > 0 ? .turnRight : .turnLeft, size: abs(across)),
            MoveError(move: down > 0 ? .tiltDown : .tiltUp, size: abs(down)),
            MoveError(move: sizing(for: suggestion.scale), size: abs(size) * tuning.sizeWeight),
        ]
    }

    private func sizing(for scale: Double) -> Move {
        if scale > 1 {
            let limits = tuning.zoomOutInstead
            return zoom >= (move == .zoomOut ? limits.lowerBound : limits.upperBound) ? .zoomOut : .stepBack
        }
        let limit = move == .zoomIn ? tuning.zoomInstead.upperBound : tuning.zoomInstead.lowerBound
        return scale < limit ? .zoomIn : .comeCloser
    }

    /// One move at a time: make room, then aim, then come closer.
    private mutating func advice(for errors: [MoveError], _ suggestion: FrameSuggestion) -> GuidanceState.Advice? {
        let open = errors.filter { $0.size > ($0.move == move ? tuning.finish : tuning.arrive) }
        let walking = open.first { $0.move.isSizing }
        let isWalking = walking != nil && walking?.move == move
        let aiming =
            open
            .filter { !$0.move.isSizing && (!isWalking || $0.size > tuning.interruptWalk) }
            .sorted { $0.size > $1.size }

        let chosen: MoveError?
        if suggestion.needsRoom, let walking {
            // Aiming cannot fix a subject that does not fit.
            chosen = walking
        } else if suggestion.choices.lacksFeet, let down = aiming.first(where: { $0.move == .tiltDown }) {
            chosen = down
        } else if let largest = aiming.first {
            let current = aiming.first { $0.move == move && largest.size < $0.size * tuning.loyalty }
            chosen = current ?? largest
        } else {
            // Walking toward a subject near the edge would push it out of the picture, so this comes last.
            chosen = walking
        }
        guard let chosen else {
            move = nil
            return nil
        }
        let amount = min(1, chosen.size / tuning.longMove)
        // The words change once on the way in, and only change back after a clear step in the wrong direction.
        isSmall = amount < (chosen.move == move && isSmall ? tuning.smallMove.upperBound : tuning.smallMove.lowerBound)
        move = chosen.move
        return GuidanceState.Advice(move: chosen.move, amount: amount, isSmall: isSmall)
    }
}

extension GuidanceEngine {
    private mutating func worthSaying(
        _ errors: [MoveError],
        needsRoom: Bool,
        isWaiting: Bool,
        in scene: SceneReading
    ) -> [MoveError] {
        patience.note(isAligned: isAligned, on: scene.side, at: scene.time)
        // Aiming cannot fix a subject that does not fit, and somebody has decided that it does not have to.
        if needsRoom, patience.accepts(.stepBack) { return [] }
        return errors.filter { error in
            // Not to one side now and to the other in a second.
            if isWaiting, move?.isAcross != true, error.move.isAcross { return false }
            return !patience.accepts(error.move)
        }
    }

    private mutating func finish(_ state: inout GuidanceState, about subject: Subject, at time: Double) {
        if state.advice == nil { state.hint = hint(for: subject, at: time) }
        state.count(subject)
        state.isHolding = closeSince != nil && !isAligned && state.advice == nil
        state.isStuck = patience.isStuck(on: state.advice, at: time)
        guard state.advice == nil, !state.isAligned, !state.isHolding, patience.isDecided else { return }
        state.isDecided = true
        // A frame that nobody asks for any more is only in the way.
        state.frame = nil
    }

    /// A tap overrules what the photo was about.
    fileprivate func isLikeTheTarget(_ subject: Subject) -> Bool {
        guard let target else { return true }
        return target.kind == subject.kind || tracker.isFollowingAChoice
    }

    /// Which way to turn the phone before anything else.
    fileprivate mutating func turn(for subject: Subject, in scene: SceneReading) -> Move? {
        guard let target else { return isRowInUprightPicture(subject, in: scene) ? .turnSideways : nil }
        guard let isLandscape = target.isLandscape, let hold = scene.hold, hold.isLandscape != isLandscape else {
            return nil
        }
        // Whoever does not turn the phone wants it like this. The photo then sits inside the picture.
        turnSince = turnSince ?? scene.time
        guard let turnSince, scene.time - turnSince < tuning.turnOffer else { return nil }
        return isLandscape ? .turnSideways : .turnUpright
    }

    fileprivate mutating func turned(_ turn: Move, _ subject: Subject, side: CameraSide) -> GuidanceState {
        move = nil
        isAligned = false
        closeSince = nil
        var state = GuidanceState(
            subject: subject.box,
            advice: GuidanceState.Advice(move: turn, amount: 1),
            side: side,
            isChosen: tracker.isFollowingAChoice
        )
        state.reason = target == nil ? .wideGroup : .likeThePhoto
        state.count(subject)
        return state
    }

    /// Whether to leave a picture alone in which nobody has been told to move yet.
    fileprivate func isGoodEnough(_ suggestion: FrameSuggestion, of subject: Subject, errors: [MoveError]) -> Bool {
        let choices = suggestion.choices
        // What somebody was told to change is not suddenly right because they did not.
        guard !patience.isDecided else { return false }
        guard product == nil, target == nil, move == nil, !choices.losesPeople, !choices.lacksFeet else { return false }
        // Somebody on the mirror line of a doorway is on it or is not.
        let across = subject.isOnAxis ? tuning.arrive : tuning.goodEnough
        let limit = isAligned ? tuning.noLongerGoodEnough / tuning.goodEnough : 1
        let isNear = errors.allSatisfy { error in
            switch error.move {
            case .turnLeft, .turnRight: error.size <= across * limit
            case .tiltUp, .tiltDown: error.size <= tuning.goodEnough * limit
            default: error.size <= (isAligned ? tuning.leave : tuning.arrive)
            }
        }
        // Taste ends where something touches the edge.
        let box = subject.box
        let edge = tuning.composer.edgeRoom / 2
        guard isNear, box.y >= edge, subject.viewTop.map({ $0 >= edge }) ?? true else { return false }
        if subject.kind == .object { return box.x >= edge && box.maxX <= 1 - edge && box.maxY <= 1 - edge }
        return !subject.leavesHalfOut(margin: tuning.composer.cutAtTheSide.lowerBound, room: tuning.composer.edgeRoom)
    }

    fileprivate mutating func updateAlignment(
        error: Double,
        isGoodEnough: Bool,
        isSure: Bool,
        isStraight: Bool,
        at time: Double
    ) {
        if isSure { lastSure = time }
        if isAligned {
            isAligned =
                (error <= tuning.leave || isGoodEnough && error.isFinite) && isStraight
                && time - lastSure <= tuning.blink
            if !isAligned { closeSince = nil }
            return
        }
        guard error <= tuning.arrive || isGoodEnough && error.isFinite, isStraight else {
            closeSince = nil
            return
        }
        // A remembered subject may be gone, so only a real sighting can start or finish the wait.
        guard isSure else { return }
        let since = closeSince ?? time
        closeSince = since
        // A hair of slack, because times like 0.1 + 0.2 do not add up exactly.
        isAligned = time - since >= tuning.settle - 1e-6
    }
}
