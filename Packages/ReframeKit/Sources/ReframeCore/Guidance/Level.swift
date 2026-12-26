import Foundation

/// What the level guide shows.
public enum LevelReading: Equatable, Sendable {
    /// Clockwise tilt of the phone in degrees, measured from the way it is held.
    case horizon(tilt: Double)
    /// The phone points straight down or up. The offset leans toward the lower edge, -1 to 1 on each screen axis.
    case flat(offset: FramePoint)
}

/// Reports how the phone is held, many times a second.
public protocol GravitySource: Sendable {
    /// Each stream runs until its listener stops, and the sensor rests while nobody listens.
    func readings() -> AsyncStream<Gravity>
}

/// Turns gravity into a level guide and the way the phone is held.
///
/// It remembers its last answer, so a phone held between two positions does not flip back and forth.
public struct LevelTracker: Sendable {
    public struct Tuning: Sendable {
        /// How strongly gravity must point through the screen before the flat guide appears, and to leave it again.
        public var enterFlat = 0.94
        public var leaveFlat = 0.88
        /// Degrees past the halfway point before a new way of holding the phone counts.
        public var holdMargin = 12.0
        /// Degrees at which the picture counts as level, and at which it counts as tilted again.
        public var level = 0.5
        public var tilted = 1.0

        public init() {}
    }

    public private(set) var hold: DeviceHold = .portrait
    public private(set) var isFlat = false
    public private(set) var isLevel = true
    private let tuning: Tuning

    public init(tuning: Tuning = Tuning()) {
        self.tuning = tuning
    }

    public mutating func update(_ gravity: Gravity) -> LevelReading {
        let through = abs(gravity.z)
        isFlat = through > (isFlat ? tuning.leaveFlat : tuning.enterFlat)
        if isFlat {
            // Flat, there is no telling which way is up, so the last hold stays.
            return .flat(offset: FramePoint(x: gravity.x, y: -gravity.y))
        }

        let angle = Self.degrees(atan2(gravity.x, -gravity.y))
        let distance = Self.wrapped(angle - Self.restingAngle(hold))
        if abs(distance) > 45 + tuning.holdMargin {
            hold = Self.nearestHold(to: angle)
        }
        let tilt = Self.wrapped(angle - Self.restingAngle(hold))
        isLevel = abs(tilt) <= (isLevel ? tuning.tilted : tuning.level)
        return .horizon(tilt: tilt)
    }

    /// The angle of gravity on the screen for each hold: 0 is straight down, positive is toward the right edge.
    private static func restingAngle(_ hold: DeviceHold) -> Double {
        switch hold {
        case .portrait: 0
        case .landscapeRight: 90
        case .landscapeLeft: -90
        case .upsideDown: 180
        }
    }

    private static func nearestHold(to angle: Double) -> DeviceHold {
        DeviceHold.allCases.min { first, second in
            abs(wrapped(angle - restingAngle(first))) < abs(wrapped(angle - restingAngle(second)))
        } ?? .portrait
    }

    private static func degrees(_ radians: Double) -> Double { radians * 180 / .pi }

    private static func wrapped(_ degrees: Double) -> Double {
        let turn = degrees.truncatingRemainder(dividingBy: 360)
        if turn > 180 { return turn - 360 }
        if turn <= -180 { return turn + 360 }
        return turn
    }
}
