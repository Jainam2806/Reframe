/// The few words next to the shutter. Short enough to catch in passing.
public enum GuidanceWords {
    public static let aligned = "Now"
    public static let straighten = "Straighten"

    public static func caption(for advice: GuidanceState.Advice, side: CameraSide = .back) -> String {
        if side == .front, let direction = direction(of: advice.move) {
            // Turning the phone moves a mirrored picture the other way, and sliding it moves it the right way.
            return advice.isSmall ? "Phone a bit \(direction)" : "Phone \(direction)"
        }
        return switch (advice.move, advice.isSmall) {
        case (.turnLeft, false): "Left"
        case (.turnLeft, true): "A touch left"
        case (.turnRight, false): "Right"
        case (.turnRight, true): "A touch right"
        case (.tiltUp, false): "Up"
        case (.tiltUp, true): "A touch up"
        case (.tiltDown, false): "Down"
        case (.tiltDown, true): "A touch down"
        case (.comeCloser, false): "Closer"
        case (.comeCloser, true): "A bit closer"
        case (.zoomIn, false): "Zoom in"
        case (.zoomIn, true): "Zoom a bit"
        case (.stepBack, false): "Step back"
        case (.stepBack, true): "A bit further"
        }
    }

    /// The one line to show now. Framing comes before the horizon, because moving changes the horizon anyway.
    public static func caption(for state: GuidanceState, level: LevelReading?) -> String? {
        if let advice = state.advice { return caption(for: advice, side: state.side) }
        if let level, !isStraight(level) { return straighten }
        return state.isAligned ? aligned : nil
    }

    /// The full sentence for VoiceOver, which has no picture to lean on.
    public static func spoken(for move: Move, side: CameraSide = .back) -> String {
        if side == .front, let direction = direction(of: move) { return "Move the phone \(direction)" }
        return switch move {
        case .turnLeft: "Turn the phone to the left"
        case .turnRight: "Turn the phone to the right"
        case .tiltUp: "Tilt the phone up"
        case .tiltDown: "Tilt the phone down"
        case .comeCloser: "Come closer"
        case .zoomIn: "Zoom in"
        case .stepBack: "Step back"
        }
    }

    /// A slight tilt is a mistake. A strong one is a choice.
    public static func isStraight(_ level: LevelReading) -> Bool {
        guard case .horizon(let tilt) = level else { return true }
        return !(2...15).contains(abs(tilt))
    }

    private static func direction(of move: Move) -> String? {
        switch move {
        case .turnLeft: "left"
        case .turnRight: "right"
        case .tiltUp: "up"
        case .tiltDown: "down"
        case .comeCloser, .zoomIn, .stepBack: nil
        }
    }
}
