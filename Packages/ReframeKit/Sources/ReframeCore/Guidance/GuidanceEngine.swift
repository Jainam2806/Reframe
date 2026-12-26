import Foundation

/// One thing to do with the phone.
public enum Move: Equatable, Sendable, CaseIterable {
    case turnLeft, turnRight, tiltUp, tiltDown, comeCloser, zoomIn, stepBack, zoomOut

    /// True for the moves that change how large the subject is.
    public var isSizing: Bool {
        switch self {
        case .comeCloser, .zoomIn, .stepBack, .zoomOut: true
        case .turnLeft, .turnRight, .tiltUp, .tiltDown: false
        }
    }
}

/// What the guidance overlay shows.
public struct GuidanceState: Equatable, Sendable {
    public struct Advice: Equatable, Sendable {
        public var move: Move
        /// How far to go: 1 for a long way, near 0 when almost there.
        public var amount: Double
        /// True for the last bit of the way, which gets gentler words.
        public var isSmall: Bool

        public init(move: Move, amount: Double, isSmall: Bool = false) {
            self.move = move
            self.amount = amount
            self.isSmall = isSmall
        }
    }

    /// The subject, in the picture as the person sees it.
    public var subject: FrameRect?
    public var frame: FrameRect?
    public var advice: Advice?
    public var isAligned: Bool
    /// The camera in use. The front one has its own words.
    public var side: CameraSide
    /// True when the person tapped this subject.
    public var isChosen: Bool
    /// True when the background takes attention away from a product.
    public var isBackdropBusy: Bool

    public init(
        subject: FrameRect? = nil,
        frame: FrameRect? = nil,
        advice: Advice? = nil,
        isAligned: Bool = false,
        side: CameraSide = .back,
        isChosen: Bool = false,
        isBackdropBusy: Bool = false
    ) {
        self.subject = subject
        self.frame = frame
        self.advice = advice
        self.isAligned = isAligned
        self.side = side
        self.isChosen = isChosen
        self.isBackdropBusy = isBackdropBusy
    }

    public static let nothing = GuidanceState()
}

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

    public init(tuning: Tuning = Tuning(), product: ProductStyle? = nil) {
        self.tuning = tuning
        self.product = product
        var tracking = tuning.tracker
        // A product is cut out exactly, so its size says nothing about whether it is one.
        if product != nil { tracking.objectArea = 0.0008...1 }
        tracker = SubjectTracker(tuning: tracking)
    }

    /// - Parameter isStraight: False while the horizon is visibly tilted, which is not the moment to shoot.
    public mutating func update(_ scene: SceneReading, isStraight: Bool = true) -> GuidanceState {
        var scene = scene
        if product != nil {
            // A hand or a face near the product is not what the photo is about.
            scene.faces = []
            scene.bodies = []
        }
        zoom = scene.zoom
        guard let result = tracker.update(scene) else {
            // The tracker keeps its memory, because someone who is covered comes back.
            let tracker = tracker
            reset()
            self.tracker = tracker
            return GuidanceState(side: scene.side, isChosen: tracker.isFollowingAChoice)
        }
        // A new group may belong somewhere else, so the old place loses its advantage.
        if result.hasChanged { last = nil }
        let subject = result.subject
        let suggestion =
            product.map {
                Composer.product(
                    subject,
                    style: $0,
                    pictureRatio: scene.pictureRatio,
                    keeping: last,
                    tuning: tuning.composer
                )
            } ?? Composer.suggest(for: subject, side: scene.side, keeping: last, tuning: tuning.composer)
        last = suggestion
        if let clutter = scene.clutter {
            let limits = tuning.busyBackdrop
            isBackdropBusy = clutter >= (isBackdropBusy ? limits.lowerBound : limits.upperBound)
        }

        let errors = errors(of: suggestion)
        updateAlignment(
            error: errors.map(\.size).max() ?? 0,
            isSure: result.isFresh,
            isStraight: isStraight,
            at: scene.time
        )
        return GuidanceState(
            subject: subject.box,
            frame: suggestion.frame,
            advice: isAligned ? nil : advice(for: errors, needsRoom: suggestion.needsRoom),
            isAligned: isAligned,
            side: scene.side,
            isChosen: tracker.isFollowingAChoice,
            isBackdropBusy: product != nil && isBackdropBusy
        )
    }

    /// Makes what is at this place the subject, in the picture as the person sees it.
    public mutating func choose(at place: FramePoint) { tracker.choose(at: place) }

    /// Goes back to finding the subject by itself.
    public mutating func letGo() { tracker.letGo() }

    /// What the camera has to start or stop following since the last call.
    public mutating func takeOrder() -> TrackingOrder? { tracker.takeOrder() }

    /// Forget everything, for example when the person turns the phone or switches cameras.
    public mutating func reset() {
        self = GuidanceEngine(tuning: tuning, product: product)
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
