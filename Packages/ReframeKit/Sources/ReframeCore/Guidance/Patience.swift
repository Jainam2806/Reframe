/// Notices when advice leads nowhere. Whoever takes the photo anyway has decided, and is not told the same thing again.
struct Patience: Equatable, Sendable {
    private var accepted: Set<Move> = []
    private var acceptedAt = 0.0
    private var standing: Move?
    private var standingSince = 0.0
    private var least = 0.0
    private var now = 0.0
    private var side: CameraSide?
    /// The picture was covered. Whoever is there afterwards is most likely the same.
    private(set) var isInterrupted = false

    /// Seconds until a decision is forgotten. By then it is another photo of the same people.
    private static let memory = 60.0
    /// Seconds without getting closer.
    private static let stuck = 6.0
    /// Whoever shoots sooner takes a safety shot, and is still on the way.
    private static let heard = 2.5
    /// What counts as getting closer, as a share of the way.
    private static let progress = 0.1

    /// The photo was taken with this advice on the screen.
    mutating func photoTaken() {
        guard let standing, now - standingSince >= Self.heard else { return }
        accepted.insert(standing)
        acceptedAt = now
    }

    mutating func somebodyNew() {
        guard isInterrupted else {
            self = Patience()
            return
        }
        isInterrupted = false
    }

    mutating func interrupt() {
        standing = nil
        isInterrupted = true
    }

    mutating func note(isAligned: Bool, on side: CameraSide, at time: Double) {
        now = time
        // Whoever followed the advice after all wants to hear the next one. A selfie is another photo.
        let isOver = isDecided && time - acceptedAt > Self.memory || self.side.map { $0 != side } ?? false
        if isAligned || isOver { accepted = [] }
        self.side = side
    }

    var isDecided: Bool { !accepted.isEmpty }

    func accepts(_ move: Move) -> Bool { accepted.contains(move.group) }

    /// Whether the same advice has stood for a while and nobody follows it.
    mutating func isStuck(on advice: GuidanceState.Advice?, at time: Double) -> Bool {
        guard let advice, advice.move.group == standing else {
            standing = advice?.move.group
            standingSince = time
            least = advice?.amount ?? 0
            return false
        }
        if advice.amount < least - Self.progress {
            (least, standingSince) = (advice.amount, time)
        }
        return time - standingSince > Self.stuck
    }
}

extension GuidanceEngine {
    /// Call when the shutter is pressed.
    public mutating func photoTaken() {
        // Every product is meant to look the same, and so is a photo like another one.
        if product == nil, target == nil { patience.photoTaken() }
    }

    /// Call when the picture is covered for a while. What somebody decided still holds afterwards.
    public mutating func pause() {
        var patience = patience
        patience.interrupt()
        reset()
        self.patience = patience
    }
}

extension Move {
    /// Feet and zoom are two ways to do the same.
    fileprivate var group: Move {
        switch self {
        case .zoomIn: .comeCloser
        case .zoomOut: .stepBack
        default: self
        }
    }
}
