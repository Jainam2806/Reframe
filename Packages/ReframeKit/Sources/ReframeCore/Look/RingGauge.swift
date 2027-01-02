import Foundation

/// The ring of marks around the shutter.
///
/// It lights up on the side to move toward and closes as the framing gets better,
/// so direction and distance read as one shape, even from the corner of an eye.
public struct RingGauge: Equatable, Sendable {
    public static let count = 60

    /// Where the light starts, in clockwise degrees from the top. Nil when there is no side, as for coming closer.
    /// The light then starts from four sides at once, so size never looks like direction.
    public var heading: Double?
    /// The lit share of the ring.
    public var fill: Double

    public init(heading: Double? = nil, fill: Double = 0) {
        self.heading = heading
        self.fill = fill
    }

    public init(state: GuidanceState) {
        guard let advice = state.advice else {
            // Going dark right before the goal would say that something is wrong.
            self.init(fill: state.isAligned ? 1 : state.isHolding ? 0.97 : 0)
            return
        }
        // Never empty, so the side always shows, and never full before it is right.
        self.init(heading: advice.move.heading, fill: 0.12 + 0.73 * (1 - advice.amount))
    }

    /// The ring as a clock: full at first, and the last light is at the top.
    public init(timeLeft: Double) { self.init(heading: 0, fill: min(max(timeLeft, 0), 1)) }

    /// How brightly a mark shines, 0 to 1. The end of the light is soft, so it glides instead of jumping.
    public func strength(of mark: Int) -> Double {
        guard fill > 0 else { return 0 }
        guard fill < 1 else { return 1 }
        let angle = Double(mark) / Double(Self.count) * 360
        let distance: Double
        let reach: Double
        if let heading {
            let turn = abs(angle - heading).truncatingRemainder(dividingBy: 360)
            distance = min(turn, 360 - turn)
            reach = fill * 180
        } else {
            let turn = angle.truncatingRemainder(dividingBy: 90)
            distance = min(turn, 90 - turn)
            reach = fill * 45
        }
        return min(1, max(0, (reach - distance) / 8 + 0.5))
    }

    public func isLit(_ mark: Int) -> Bool { strength(of: mark) >= 0.5 }
}

extension Move {
    /// The side of the picture this move goes to, in clockwise degrees from the top.
    public var heading: Double? {
        switch self {
        case .tiltUp: 0
        case .turnRight: 90
        case .tiltDown: 180
        case .turnLeft: 270
        case .comeCloser, .zoomIn, .stepBack, .zoomOut, .turnSideways, .turnUpright: nil
        }
    }
}
