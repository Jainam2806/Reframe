import Foundation

/// What is fine as it is. A guide that always finds something is soon ignored.
extension GuidanceEngine {
    /// Whether to leave a picture alone in which nobody has been told to move yet.
    /// - Parameter side: The camera, or nil while somebody jumps. Then only what stood before counts.
    func isGoodEnough(
        _ suggestion: FrameSuggestion,
        of subject: Subject,
        errors: [MoveError],
        on side: CameraSide?
    ) -> Bool {
        let choices = suggestion.choices
        // What somebody was told to change is not suddenly right because they did not.
        guard !patience.isDecided else { return false }
        guard product == nil, target == nil, move == nil, !choices.losesPeople, !choices.lacksFeet else { return false }
        let slack = isAligned ? tuning.noLongerGoodEnough / tuning.goodEnough : 1
        let isNear = errors.allSatisfy { error in
            if error.move.isSizing { return error.size <= (isAligned ? tuning.leave : tuning.arrive) }
            let reason = reason(for: error.move, suggestion, of: subject)
            return error.size <= forgiven(error.move, because: reason, for: subject, suggestion, on: side) * slack
        }
        // Taste ends where something touches the edge.
        let box = subject.box
        let edge = tuning.composer.edgeRoom / 2
        guard isNear, box.y >= edge, subject.viewTop.map({ $0 >= edge }) ?? true else { return false }
        if subject.kind == .object { return box.x >= edge && box.maxX <= 1 - edge && box.maxY <= 1 - edge }
        return !subject.leavesHalfOut(margin: tuning.composer.cutAtTheSide.lowerBound, room: tuning.composer.edgeRoom)
    }

    /// Whether left or right would be said for nothing but taste, after something else was put right.
    func isTaste(_ error: MoveError, _ suggestion: FrameSuggestion, of subject: Subject, on side: CameraSide) -> Bool {
        let room = tuning.composer.edgeRoom
        guard error.move.isAcross, move?.isAcross != true, product == nil, target == nil, !patience.isDecided,
            subject.kind == .people, subject.box.x >= room, subject.box.maxX <= 1 - room,
            !suggestion.choices.losesPeople,
            !subject.leavesHalfOut(margin: tuning.composer.cutAtTheSide.lowerBound, room: room)
        else { return false }
        let reason = reason(for: error.move, suggestion, of: subject)
        return error.size <= forgiven(error.move, because: reason, for: subject, suggestion, on: side)
    }

    /// How far off is still fine, when the reason to move is no more than taste.
    private func forgiven(
        _ move: Move,
        because reason: Reason,
        for subject: Subject,
        _ suggestion: FrameSuggestion,
        on side: CameraSide?
    ) -> Double {
        guard let side, subject.kind == .people else {
            return move.isAcross && subject.isOnAxis ? tuning.arrive : tuning.goodEnough
        }
        // Boxes tremble, and nobody has moved when the light goes out over a hair.
        let hair = isAligned ? 0.015 : 0
        if move.isAcross {
            // Somebody on the mirror line of a doorway is on it or is not.
            guard !subject.isOnAxis else { return tuning.arrive }
            let middle = isAligned ? tuning.stillBetweenTheThirds : tuning.betweenTheThirds
            let room = tuning.composer.edgeRoom - hair
            let hasRoom = isAligned && subject.box.x >= room && subject.box.maxX <= 1 - room
            // Shoulders touch the edge in every selfie, and whoever stands beside a monument wants it in the picture.
            let isTaste =
                reason == .thirds || reason == .middle || side == .front || reason == .nearTheEdge && hasRoom
            return isTaste && middle.contains(subject.anchor.x) ? tuning.fineAcross : tuning.goodEnough
        }
        if move == .tiltDown { return side == .front ? tuning.fineAboveSelfies : tuning.goodEnough }
        // Cut off below, a little room above the head is how most portraits are.
        let isPortrait = !suggestion.choices.isWhole && subject.box.y >= tuning.composer.headroom - hair
        let isTaste = reason == .headIsHigh || reason == .littleRoomAbove && isAligned
        return isPortrait && isTaste ? tuning.fineAcross : tuning.goodEnough
    }
}
