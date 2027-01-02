/// Why a move makes the picture better. It comes from the same numbers as the move, so it cannot say something else.
public enum Reason: Equatable, Sendable, CaseIterable {
    case someoneIsCutOff, feetAreCutOff, isPartlyOut
    case littleRoom, looksSmall
    case nearTheEdge, littleRoomAbove, muchRoomAbove, headIsHigh
    /// The top of what stands behind them.
    case topIsCutOff
    case roomToLookInto, roomForTheView, mirrorLine
    case thirds, middle
    case wideGroup
    /// Products share one place and one size.
    case sameForAll
    /// The framing of another photo is copied.
    case likeThePhoto
    case horizonIsTilted
    /// A view without anybody in it.
    case moreInTheSky, moreOnTheGround, muchSky
}

extension Reason {
    init(
        _ move: Move,
        to suggestion: FrameSuggestion,
        of subject: Subject,
        isProduct: Bool,
        tuning: Composer.Tuning = Composer.Tuning()
    ) {
        switch move {
        case .turnSideways: self = .wideGroup
        case .turnUpright: self = .likeThePhoto
        case _ where isProduct: self = .sameForAll
        case .stepBack, .zoomOut: self = Self.forMoreRoom(suggestion.choices)
        case .comeCloser, .zoomIn: self = .looksSmall
        case .turnLeft, .turnRight: self = Self.across(move, to: suggestion, of: subject, tuning: tuning)
        case .tiltUp, .tiltDown: self = Self.upOrDown(move, to: suggestion, of: subject, tuning: tuning)
        }
    }

    private static func forMoreRoom(_ choices: FrameSuggestion.Choices) -> Reason {
        if choices.losesPeople { return .someoneIsCutOff }
        // When the shoes are there and only close to the edge, nothing is cut off yet.
        return choices.lacksFeet ? .feetAreCutOff : choices.losesFeet ? .nearTheEdge : .littleRoom
    }

    private static func across(
        _ move: Move,
        to suggestion: FrameSuggestion,
        of subject: Subject,
        tuning: Composer.Tuning
    ) -> Reason {
        if suggestion.choices.losesPeople { return .someoneIsCutOff }
        let room = move == .turnLeft ? subject.box.x : 1 - subject.box.maxX
        if room < tuning.edgeRoom { return atTheEdge(room) }
        if suggestion.column == .centre, subject.isOnAxis { return .mirrorLine }
        if subject.gaze == (move == .turnLeft ? .left : .right) { return .roomToLookInto }
        if suggestion.column == .centre { return .middle }
        return leavesRoom(for: subject.view, move, in: suggestion.frame) ? .roomForTheView : .thirds
    }

    /// A box that ends right at the edge goes on outside.
    private static func atTheEdge(_ room: Double) -> Reason { room < 0.005 ? .isPartlyOut : .nearTheEdge }

    /// Whether this third is the one with the view in it, and the way there leads towards it.
    private static func leavesRoom(for view: FrameRect?, _ move: Move, in frame: FrameRect) -> Bool {
        guard let view, (view.centre.x < 0.5) == (move == .turnLeft) else { return false }
        var other = frame
        other.x += (move == .turnLeft ? 1 : -1) * frame.width / 3
        return view.share(in: frame) > view.share(in: other) + 0.05
    }

    private static func upOrDown(
        _ move: Move,
        to suggestion: FrameSuggestion,
        of subject: Subject,
        tuning: Composer.Tuning
    ) -> Reason {
        let box = subject.box
        if subject.kind == .object {
            let room = move == .tiltUp ? box.y : 1 - box.maxY
            if room < tuning.edgeRoom { return atTheEdge(room) }
            return suggestion.choices.row == 0.5 ? .middle : .thirds
        }
        if move == .tiltDown {
            if suggestion.choices.lacksFeet { return .feetAreCutOff }
            let strip = suggestion.choices.isWhole ? tuning.groundBelow : tuning.edgeRoom
            // A group that comes closer needs the room below for its feet first.
            let isNearTheBottom =
                !suggestion.choices.isCutOff && (suggestion.choices.isLost || 1 - box.maxY < strip)
            return isNearTheBottom || suggestion.choices.losesFeet ? .nearTheEdge : .muchRoomAbove
        }
        if box.y < tuning.headroom { return box.y < 0.005 ? .isPartlyOut : .littleRoomAbove }
        if let top = subject.viewTop, top < tuning.roomAboveViews {
            return top < 0.005 ? .topIsCutOff : .littleRoomAbove
        }
        return .headIsHigh
    }
}

extension GuidanceWords {
    /// Read in passing, in the place where the advice was.
    public static func why(_ reason: Reason) -> String {
        switch reason {
        case .someoneIsCutOff: "Someone is cut off"
        case .feetAreCutOff: "Feet are cut off"
        case .isPartlyOut: "Partly out of the picture"
        case .littleRoom: "Too little room around"
        case .looksSmall: "Too small to stand out"
        case .nearTheEdge: "Too close to the edge"
        case .littleRoomAbove: "Too little room above"
        case .muchRoomAbove: "Too much room above"
        case .headIsHigh: "Too high in the picture"
        case .topIsCutOff: "The view's top is cut off"
        case .roomToLookInto: "Room to look into"
        case .roomForTheView: "Leaves room for the view"
        case .mirrorLine: "In line with what is behind"
        case .thirds: "Better a third from the edge"
        case .middle: "Better in the middle"
        case .wideGroup: "A wide group fits sideways"
        case .sameForAll: "Same place in every photo"
        case .likeThePhoto: "Like in your photo"
        case .horizonIsTilted: "The horizon is tilted"
        case .moreInTheSky: "More to see in the sky"
        case .moreOnTheGround: "More to see on the ground"
        case .muchSky: "Too much empty sky"
        }
    }
}
