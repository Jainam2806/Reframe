import Foundation

/// The ring of marks around the shutter.
///
/// It lights up on the side to move toward and closes as the framing gets better,
/// so direction and distance read as one shape, even from the corner of an eye.
public struct RingGauge: Equatable, Sendable {
    public static let count = 60

    /// Where the light starts, in clockwise degrees from the top. Nil when there is no side, as for coming closer.
    public var heading: Double?
    /// The lit share of the ring.
    public var fill: Double

    public init(heading: Double? = nil, fill: Double = 0) {
        self.heading = heading
        self.fill = fill
    }

    public init(state: GuidanceState) {
        guard let advice = state.advice else {
            self.init(fill: state.isAligned ? 1 : 0)
            return
        }
        // Never empty, so the side always shows, and never full before it is right.
        self.init(heading: advice.move.heading, fill: 0.12 + 0.73 * (1 - advice.amount))
    }

    public func isLit(_ mark: Int) -> Bool {
        guard fill > 0 else { return false }
        let angle = Double(mark) / Double(Self.count) * 360
        var distance = abs(angle - (heading ?? 0)).truncatingRemainder(dividingBy: 360)
        distance = min(distance, 360 - distance)
        return distance <= fill * 180 + 0.001
    }
}

extension Move {
    /// The side of the picture this move goes to, in clockwise degrees from the top.
    public var heading: Double? {
        switch self {
        case .tiltUp: 0
        case .turnRight: 90
        case .tiltDown: 180
        case .turnLeft: 270
        case .comeCloser, .zoomIn, .stepBack: nil
        }
    }
}
