/// The few words next to the shutter. Short enough to catch in passing.
public enum GuidanceWords {
    public static let aligned = "Now"
    public static let straighten = "Straighten"
    public static let hold = "Hold still"
    /// Beside advice that somebody cannot or would rather not follow.
    public static let anyway = "Or just shoot"
    /// In the place of advice that somebody has decided against.
    public static let decided = "Your choice"
    /// Nothing in view that the rules know about.
    public static let nothingToSay = "No advice here. Just shoot"
    /// Nobody can be found in the dark, and silence would look like "nothing to say".
    public static let tooDark = "Too dark for advice. Shoot and hold still"

    public static func caption(for advice: GuidanceState.Advice, side: CameraSide = .back) -> String {
        if side == .front, let direction = direction(of: advice.move) {
            // Turning the phone moves a mirrored picture the other way, and sliding it moves it the right way.
            return advice.isSmall ? "Phone a bit \(direction)" : "Phone \(direction)"
        }
        if side == .front, advice.move == .stepBack { return "Phone further away" }
        return switch (advice.move, advice.isSmall) {
        case (.turnLeft, false): "Aim left"
        case (.turnLeft, true): "A bit left"
        case (.turnRight, false): "Aim right"
        case (.turnRight, true): "A bit right"
        case (.tiltUp, false): "Aim up"
        case (.tiltUp, true): "A bit up"
        case (.tiltDown, false): "Aim down"
        case (.tiltDown, true): "A bit down"
        case (.comeCloser, false): "Step closer"
        case (.comeCloser, true): "A bit closer"
        case (.zoomIn, false): "Zoom in"
        case (.zoomIn, true): "Zoom in a bit"
        case (.stepBack, false): "Step back"
        case (.stepBack, true): "A bit back"
        case (.zoomOut, false): "Zoom out"
        case (.zoomOut, true): "Zoom out a bit"
        case (.turnSideways, _): "Turn sideways"
        case (.turnUpright, _): "Turn upright"
        }
    }

    public static func caption(for hint: Hint) -> String {
        switch hint {
        case .tooClose: "Very close: step back and zoom in"
        case .behind(.standing(let isRight)): "Something behind the head: step \(isRight ? "right" : "left")"
        case .behind(.horizon): "Horizon behind the head: go lower"
        case .passerBy: "Someone at the edge: let them pass"
        case .halved(.sky): "More sky: aim up"
        case .halved(.ground): "Less sky: aim down"
        }
    }

    public static func spoken(for hint: Hint) -> String {
        switch hint {
        case .tooClose: "From this close, faces come out wide. Look behind you, step back and zoom in instead."
        case .behind(.standing(let isRight)):
            "Something stands right behind the head. Take a step to the \(isRight ? "right" : "left")."
        case .behind(.horizon): "The horizon runs through the head. Hold the phone lower."
        case .passerBy: "Somebody else is half in the picture at the edge. Wait until they have passed."
        case .halved(.sky): "The horizon cuts the picture in half. Tilt the phone up for more sky."
        case .halved(.ground): "The horizon cuts the picture in half. Tilt the phone down for less sky."
        }
    }

    /// The one line to show now. Framing comes before the horizon, because moving changes the horizon anyway.
    public static func caption(for state: GuidanceState, isCrooked: Bool) -> String? {
        if let advice = state.advice { return aboutTheSky(state) ?? caption(for: advice, side: state.side) }
        if isCrooked { return straighten }
        // The light and the words say the same, always. What could be better still is said beside them.
        if state.isAligned { return aligned }
        if let hint = state.hint { return caption(for: hint) }
        return state.isHolding ? hold : state.isDecided ? decided : nil
    }

    /// With nobody in the picture, what to aim at is worth a word.
    private static func aboutTheSky(_ state: GuidanceState) -> String? {
        switch state.reason {
        case .moreInTheSky: "More sky: aim up"
        case .moreOnTheGround, .muchSky: "Less sky: aim down"
        default: nil
        }
    }

    /// What could be better still while the light is on, in small letters beside "Now".
    public static func beside(_ state: GuidanceState) -> String? {
        guard state.isAligned, let hint = state.hint else { return nil }
        // Here is one line for both, and whoever goes backwards looks first.
        return hint == .tooClose && state.side == .back ? "Very close: look behind you, step back" : caption(for: hint)
    }

    /// In small letters beside words that send somebody backwards, who looks at the screen and not at the road or the
    /// edge. With the front camera only the arm moves.
    public static func warning(for state: GuidanceState, isCrooked: Bool) -> String? {
        guard state.side == .back else { return nil }
        let goesBack =
            state.advice.map { $0.move == .stepBack }
            ?? (state.hint == .tooClose && !isCrooked && !state.isAligned)
        guard goesBack else { return nil }
        // Somebody with a wall behind them cannot follow, and may shoot all the same.
        return state.isStuck ? "Look behind you first, or just shoot" : "Look behind you first"
    }

    /// The same line as a full sentence for VoiceOver, which has no picture to lean on.
    public static func spoken(for state: GuidanceState, isCrooked: Bool) -> String? {
        if let advice = state.advice { return spoken(for: advice.move, side: state.side) }
        if isCrooked { return "Straighten the phone" }
        if state.isAligned { return "Lined up. Take the photo." + (state.hint.map { " " + spoken(for: $0) } ?? "") }
        return state.hint.map(spoken(for:)) ?? (state.isHolding ? hold : state.isDecided ? decided : nil)
    }

    public static func spoken(for move: Move, side: CameraSide = .back) -> String {
        if side == .front, let direction = direction(of: move) { return "Move the phone \(direction)" }
        if side == .front, move == .stepBack { return "Hold the phone further away" }
        return switch move {
        case .turnLeft: "Turn the phone to the left"
        case .turnRight: "Turn the phone to the right"
        case .tiltUp: "Tilt the phone up"
        case .tiltDown: "Tilt the phone down"
        case .comeCloser: "Come closer"
        case .zoomIn: "Zoom in"
        case .stepBack: "Step back, and look behind you first"
        case .zoomOut: "Zoom out"
        case .turnSideways: "Turn the phone sideways"
        case .turnUpright: "Hold the phone upright"
        }
    }

    private static func direction(of move: Move) -> String? {
        switch move {
        case .turnLeft: "left"
        case .turnRight: "right"
        case .tiltUp: "up"
        case .tiltDown: "down"
        case .comeCloser, .zoomIn, .stepBack, .zoomOut, .turnSideways, .turnUpright: nil
        }
    }
}
