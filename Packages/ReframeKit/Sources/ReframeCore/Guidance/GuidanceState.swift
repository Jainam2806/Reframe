/// One thing to do with the phone.
public enum Move: Equatable, Sendable, CaseIterable {
    case turnLeft, turnRight, tiltUp, tiltDown, comeCloser, zoomIn, stepBack, zoomOut, turnSideways, turnUpright

    /// True for the moves that change how large the subject is.
    public var isSizing: Bool {
        switch self {
        case .comeCloser, .zoomIn, .stepBack, .zoomOut: true
        case .turnLeft, .turnRight, .tiltUp, .tiltDown, .turnSideways, .turnUpright: false
        }
    }
}

extension Move {
    var isUpOrDown: Bool { self == .tiltUp || self == .tiltDown }
    var isAcross: Bool { self == .turnLeft || self == .turnRight }
}

/// Worth saying once everything else is right. It never holds the light back.
public enum Hint: Equatable, Sendable {
    /// Something behind a head that a step to the side or a lower phone would clear.
    case behind(Merger)
    /// From here a nose looks larger and ears smaller than they are.
    case tooClose
    /// Somebody who is not with them is half in the picture.
    case passerBy
    /// The horizon cuts the picture in half, and there is more to see on one side of it.
    case halved(richer: HorizonLine.Part)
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
    /// The framing is right and has to stay that way for a moment before the shutter lights up.
    public var isHolding = false
    public var hint: Hint?
    /// Why the advice is what it is.
    public var reason: Reason?
    /// What people could do who are partly out of the picture.
    public var callOut: CallOut?
    /// How many faces are large enough to see whether their eyes are open.
    public var readableFaces = 0
    /// How many people the photo is about, also those who are far away or look at the view. Nil when somebody is in it
    /// and it is about something else.
    public var people: Int? = 0
    /// The same advice has stood for a while, and nobody follows it.
    public var isStuck = false
    /// Somebody took the photo against the advice, so nothing is said about it for a while.
    public var isDecided = false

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
