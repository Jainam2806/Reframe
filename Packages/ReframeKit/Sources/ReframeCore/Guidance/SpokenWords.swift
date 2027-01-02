/// The guidance as full sentences for VoiceOver, which has no picture to lean on.
extension GuidanceWords {
    /// - Parameter wheel: Which way to turn a crooked phone, like a steering wheel. Nil when nobody knows.
    public static func spoken(for state: GuidanceState, isCrooked: Bool, wheel: Wheel? = nil) -> String? {
        if let advice = state.advice { return spoken(for: advice.move, side: state.side, isSmall: advice.isSmall) }
        if isCrooked {
            return wheel.map { "Turn the phone a little to the \($0.rawValue), like a wheel" } ?? "Straighten the phone"
        }
        // What could be better still is a line of its own, or this one would start again with each of those.
        if state.isAligned { return "Lined up. Take the photo." }
        return state.hint.map(spoken(for:)) ?? (state.isHolding ? hold : state.isDecided ? decided : nil)
    }

    public enum Wheel: String, Sendable { case left, right }

    /// What could be better still while the light is on.
    public static func spokenBeside(_ state: GuidanceState) -> String? {
        state.isAligned ? state.hint.map(spoken(for:)) : nil
    }

    public static func spoken(for move: Move, side: CameraSide = .back, isSmall: Bool = false) -> String {
        let bit = isSmall ? " a bit" : ""
        if side == .front, let direction = direction(of: move) { return "Move the phone\(bit) \(direction)" }
        if side == .front, move == .stepBack { return "Hold the phone\(bit) further away" }
        return switch move {
        case .turnLeft: "Turn the phone\(bit) to the left"
        case .turnRight: "Turn the phone\(bit) to the right"
        case .tiltUp: "Tilt the phone up\(bit)"
        case .tiltDown: "Tilt the phone down\(bit)"
        case .comeCloser: "Come\(bit) closer"
        case .zoomIn: "Zoom in\(bit)"
        case .stepBack: "Step back\(bit), and look behind you first"
        case .zoomOut: "Zoom out\(bit)"
        case .turnSideways: "Turn the phone sideways"
        case .turnUpright: "Hold the phone upright"
        }
    }

    /// Who the photo is about, for the camera view.
    public static func people(_ count: Int) -> String {
        count == 0 ? "Nobody in view" : count == 1 ? "1 person" : "\(count) people"
    }
}

/// Keeps VoiceOver from saying a line again and again while somebody aims.
public struct SpokenLines: Sendable {
    private var last: (line: String, time: ContinuousClock.Instant)?

    public init() {}

    /// The last words have to be true. So only the same line twice in a row is too much.
    public mutating func isNew(_ line: String, at time: ContinuousClock.Instant = .now) -> Bool {
        if let last, last.line == line, last.time.duration(to: time) < .seconds(4) { return false }
        last = (line, time)
        return true
    }
}
