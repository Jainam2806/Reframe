/// The side of the picture that somebody looks to.
public enum Gaze: Codable, Equatable, Sendable {
    case left, right
}

/// How far a face is turned to one side of the picture.
///
/// Vision also reports an angle, and does not say which side a positive one means. Where the nose is between the eyes
/// says the same in the picture's own terms, whichever way the phone is held.
public struct FaceTurn: Codable, Equatable, Sendable {
    public var face: FrameRect
    /// From -1, all the way to the left of the picture, to 1. A nose stands about half as far in front of the eyes as
    /// they are apart, so 0.25 is a head turned by nearly 30 degrees.
    public var amount: Double

    public init(face: FrameRect, amount: Double) {
        self.face = face
        self.amount = amount
    }

    /// - Parameters:
    ///   - eyes: The outline of each eye, in the same units across and down.
    ///   - nose: The outline of the nose.
    /// - Returns: Nil when the eyes are too close together to measure by.
    public static func amount(eyes: [[FramePoint]], nose: [FramePoint]) -> Double? {
        guard eyes.count == 2, let first = middle(of: eyes[0]), let second = middle(of: eyes[1]),
            let tip = middle(of: nose)
        else { return nil }
        let (left, right) = first.x <= second.x ? (first, second) : (second, first)
        let (across, down) = (right.x - left.x, right.y - left.y)
        let distance = across * across + down * down
        guard distance > 0 else { return nil }
        // Along the line between the eyes, so that a tilted head is no turned one.
        let along = (tip.x - (left.x + right.x) / 2) * across + (tip.y - (left.y + right.y) / 2) * down
        return min(1, max(-1, along / distance))
    }

    private static func middle(of points: [FramePoint]) -> FramePoint? {
        guard !points.isEmpty else { return nil }
        let count = Double(points.count)
        return FramePoint(x: points.map(\.x).reduce(0, +) / count, y: points.map(\.y).reduce(0, +) / count)
    }
}

/// Believes that people look to one side after they have done so for a moment. A glance is not a pose.
///
/// It decides once on the way to a photo. People look around while they wait, and the advice would turn with them.
struct GazeWatch: Sendable {
    private(set) var gaze: Gaze?
    private var candidate: Gaze?
    private var since = 0.0
    private var hasDecided = false
    private var waited = 0.0
    private var lastWait: Double?

    /// How far a face has to be turned, and how little is as good as straight ahead.
    private static let turned = 0.15...0.25
    private static let patience = 1.0
    /// All the time that looking around may cost before the light comes on anyway.
    private static let longestWait = 1.2

    /// The side they have just turned to, while nobody knows yet whether they will stay like that.
    var question: Gaze? {
        candidate == gaze || hasDecided || waited >= Self.longestWait ? nil : candidate
    }

    /// Call for every picture, and say whether the answer matters for the framing.
    mutating func wait(_ isWaiting: Bool, at time: Double) {
        if isWaiting, let lastWait { waited += time - lastWait }
        lastWait = isWaiting ? time : nil
    }

    /// - Parameters:
    ///   - turns: Nil in the frames where nobody looked at faces.
    ///   - isSettled: The light is on. Whoever looks around then does not move the frame any more.
    mutating func note(_ turns: [FaceTurn]?, of people: [Person], isSettled: Bool, at time: Double) {
        if isSettled {
            candidate = gaze
            hasDecided = false
            waited = 0
            return
        }
        guard let turns, !hasDecided else { return }
        let own = people.compactMap { person in
            person.face.flatMap { face in turns.first { $0.face.overlap(with: face) > 0.3 }?.amount }
        }
        // Everybody whose face can be read has to look the same way, and that has to be most of them.
        let seen: Gaze? =
            own.count * 2 <= people.count
            ? nil
            : [Gaze.left, .right].first { side in
                let limit = gaze == side ? Self.turned.lowerBound : Self.turned.upperBound
                return own.allSatisfy { (side == .left ? -$0 : $0) >= limit }
            }
        if seen != candidate { (candidate, since) = (seen, time) }
        guard time - since >= Self.patience else { return }
        hasDecided = candidate != nil && candidate != gaze
        gaze = candidate
    }
}
