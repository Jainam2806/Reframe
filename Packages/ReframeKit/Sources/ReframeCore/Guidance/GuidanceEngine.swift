import Foundation

/// Turns what the camera sees into calm, one-at-a-time advice.
///
/// Feed it every reading. It never talks to the camera or the screen, so tests can play whole scenes through it.
public struct GuidanceEngine: Sendable {
    public struct Tuning: Sendable {
        public var composer = Composer.Tuning()
        public var tracker = TrackerTuning()

        /// How close counts as right, in shares of the picture. Leaving takes a larger error than arriving.
        public var arrive = 0.035
        public var leave = 0.06
        /// A move that has started goes on until its error is this small, so the next one starts clean.
        public var finish = 0.018
        /// While walking, only an aim that is off by this much is worth interrupting for.
        public var interruptWalk = 0.12
        /// How much a size error weighs next to a position error.
        public var sizeWeight = 0.3
        /// While the light is on, it takes this much more to believe that legs are cut off.
        public var trustInTheLight = 1.08
        /// Seconds the framing has to hold before the shutter lights up.
        public var settle = 0.3
        /// Seconds the shutter stays lit while the subject is not found, which covers a blink.
        public var blink = 0.35
        /// A frame this small is too far to walk, so the zoom does it. Below the first it says zoom,
        /// above the second it says walk again.
        public var zoomInstead = 0.6...0.75
        /// Zoomed in this far or more, there is view to win by zooming out, and nobody has to walk backwards for it.
        /// Below the first it says step back again.
        public var zoomOutInstead = 1.05...1.2
        /// Finish one move before starting the next, unless another error is this many times larger.
        public var loyalty = 1.8
        /// Below the first the words turn gentle, above the second they turn back.
        public var smallMove = 0.3...0.45
        /// The error at which an arrow has its full length.
        public var longMove = 0.35
        /// The share of a background with edges in it that is called busy, and the share where it is calm again.
        public var busyBackdrop = 0.2...0.28

        /// A jump lifts head and feet by at least this much, and is over after this many seconds.
        public var jumpHeight = 0.02
        public var jumpTime = 0.9
        /// A row of at least this many people, this wide and this low, fits better in a picture held sideways.
        public var rowOfPeople = 3
        public var rowWidth = 0.85
        public var rowHeight = 0.45
        /// Seconds that turning the phone is suggested. Whoever keeps it upright has a reason to.
        public var turnOffer = 4.0
        /// How much a row that got the suggestion may differ from those limits before it goes away.
        public var rowSlack = 0.05
        /// Seconds with nobody in view after which a new row gets the suggestion again.
        public var newScene = 5.0
        /// A place this alike on both sides is symmetrical, and stops being it below the first.
        public var symmetry = 0.65...0.85
        /// How close to the mirror line somebody stands on it, and where they have left it.
        public var axisReach = 0.07...0.11
        /// Seconds that people who are cut off hold back the light. After that there is no more room to be had, or
        /// they are strangers. An arm is at its longest sooner.
        public var roomPatience = 8.0
        public var frontRoomPatience = 4.0
        /// Seconds without anybody cut off after which the next time counts from the start.
        public var roomMemory = 4.0

        public init() {}
    }

    public let tuning: Tuning
    /// Set while products are photographed. People are not looked for then.
    public let product: ProductStyle?
    private var tracker: SubjectTracker
    private var last: FrameSuggestion?
    private var move: Move?
    private var isSmall = false
    private var zoom = 1.0
    private var closeSince: Double?
    private var lastSure = -Double.infinity
    private var isAligned = false
    private var isBackdropBusy = false
    private var jump = JumpWatch()
    /// When turning the phone was first suggested. It is said once and not again for the same scene.
    private var turnSince: Double?
    private var lastSubject: Double?
    private var axis = AxisWatch()
    private var room = RoomWatch()
    private var view = ViewWatch()
    private var merger = HintWatch<Merger>()
    private var closeness = ClosenessWatch()
    private var closeUp = HintWatch<Bool>()

    public init(tuning: Tuning = Tuning(), product: ProductStyle? = nil) {
        self.tuning = tuning
        self.product = product
        var tracking = tuning.tracker
        // A product is cut out exactly, so its size says nothing about whether it is one.
        if product != nil {
            tracking.objectArea = 0.0008...1
            tracking.objectWidth = 1...1
        }
        tracker = SubjectTracker(tuning: tracking)
    }

    /// - Parameter isStraight: False while the horizon is visibly tilted, which is not the moment to shoot.
    public mutating func update(_ scene: SceneReading, isStraight: Bool = true) -> GuidanceState {
        // A hand or a face near a product is not what the photo is about.
        let scene = product == nil ? scene : scene.withoutPeople
        if scene.zoom != zoom { jump.land() }
        zoom = scene.zoom
        guard let result = tracker.update(scene) else {
            forgetScene(in: scene)
            return GuidanceState(side: scene.side, isChosen: tracker.isFollowingAChoice)
        }
        // A new group may belong somewhere else, so the old place loses its advantage.
        if result.hasChanged {
            last = nil
            jump.land()
        }
        lastSubject = scene.time
        var subject = result.subject
        lookAround(&subject, in: scene)
        let suggestion = suggestion(for: subject, in: scene)
        last = suggestion
        room.wait(for: subject, isCut: suggestion.choices.losesPeople, in: scene, tuning: tuning)

        if isRowInUprightPicture(subject, in: scene) {
            move = nil
            isAligned = false
            closeSince = nil
            return GuidanceState(
                subject: subject.box,
                advice: GuidanceState.Advice(move: .turnSideways, amount: 1),
                side: scene.side,
                isChosen: tracker.isFollowingAChoice
            )
        }

        let errors = errors(of: suggestion)
        let isJumping = isAligned && jump.isUp(subject, at: scene.time, tuning: tuning)
        if !isAligned { jump.land() }
        updateAlignment(
            // Only up and down are forgiven, or a phone that moves away would keep the light.
            // Nothing is right while feet are missing.
            error: suggestion.choices.lacksFeet
                ? .infinity : errors.filter { !isJumping || !$0.move.isUpOrDown }.map(\.size).max() ?? 0,
            isSure: result.isFresh,
            isStraight: isStraight,
            at: scene.time
        )
        var state = GuidanceState(
            subject: subject.box,
            frame: suggestion.frame,
            advice: isAligned ? nil : advice(for: errors, needsRoom: suggestion.needsRoom),
            isAligned: isAligned,
            side: scene.side,
            isChosen: tracker.isFollowingAChoice,
            isBackdropBusy: product != nil && isBackdropBusy
        )
        if state.advice == nil, subject.kind == .people { state.hint = hint(at: scene.time) }
        state.isHolding = closeSince != nil && !isAligned && state.advice == nil
        return state
    }

    private mutating func isOnAxis(_ subject: Subject, in scene: SceneReading) -> Bool {
        let was = axis.isHeld
        let isNow = axis.holds(subject, symmetry: scene.symmetry, tuning: tuning)
        // The middle was only better because of the mirror line.
        if was, !isNow { last = nil }
        return isNow
    }

    private mutating func judgeBackdrop(_ clutter: Double) {
        let limits = tuning.busyBackdrop
        isBackdropBusy = clutter >= (isBackdropBusy ? limits.lowerBound : limits.upperBound)
    }

    /// Nobody is in view.
    private mutating func forgetScene(in scene: SceneReading) {
        // The tracker keeps its memory, because someone who is covered comes back.
        let before = self
        reset()
        tracker = before.tracker
        guard let lastSubject = before.lastSubject, scene.time - lastSubject < tuning.newScene else { return }
        // The place is still the same one.
        self.lastSubject = lastSubject
        turnSince = before.turnSince
        axis = before.axis
        if let symmetry = scene.symmetry { axis.note(symmetry, tuning: tuning) }
        room = before.room
        merger = before.merger
        closeUp = before.closeUp
    }

    private func suggestion(for subject: Subject, in scene: SceneReading) -> FrameSuggestion {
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
        self = GuidanceEngine(tuning: tuning, product: product)
    }

    // MARK: - Moments

    private mutating func isRowInUprightPicture(_ subject: Subject, in scene: SceneReading) -> Bool {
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

    private struct MoveError {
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
    private mutating func advice(for errors: [MoveError], needsRoom: Bool) -> GuidanceState.Advice? {
        let open = errors.filter { $0.size > ($0.move == move ? tuning.finish : tuning.arrive) }
        let walking = open.first { $0.move.isSizing }
        let isWalking = walking != nil && walking?.move == move
        let aiming =
            open
            .filter { !$0.move.isSizing && (!isWalking || $0.size > tuning.interruptWalk) }
            .sorted { $0.size > $1.size }

        let chosen: MoveError?
        if needsRoom, let walking {
            // Aiming cannot fix a subject that does not fit.
            chosen = walking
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

    private mutating func updateAlignment(error: Double, isSure: Bool, isStraight: Bool, at time: Double) {
        if isSure { lastSure = time }
        if isAligned {
            isAligned = error <= tuning.leave && isStraight && time - lastSure <= tuning.blink
            if !isAligned { closeSince = nil }
            return
        }
        guard error <= tuning.arrive, isStraight else {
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

extension GuidanceEngine {
    /// One at a time, because each asks for a step of its own.
    fileprivate mutating func hint(at time: Double) -> Hint? {
        if closeUp.current(at: time) != nil { return .tooClose }
        return merger.current(at: time).map { .behind($0) }
    }

    /// What is around the subject counts too: a mirror line, a view next to them, and what is behind their heads.
    fileprivate mutating func lookAround(_ subject: inout Subject, in scene: SceneReading) {
        subject.isOnAxis = isOnAxis(subject, in: scene)
        if subject.kind == .people { subject.view = view.beside(subject, in: scene) }
        if let looks = scene.mergers {
            // Whatever grows out of a stranger is not worth a word.
            let own = looks.first { look in subject.people.contains { $0.box.contains(look.head.centre) } }
            merger.note(own?.merger, at: scene.time)
        }
        closeness.note(subject, in: scene)
        closeUp.note(closeness.isTooClose ? true : nil, at: scene.time)
        if let clutter = scene.clutter { judgeBackdrop(clutter) }
    }
}
