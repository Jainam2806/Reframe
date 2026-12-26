import Foundation

extension Composer {
    /// How much more than the finished photo the camera should see.
    private static let cutRoom = 1.25

    /// The frame that gives a product its place and its room in the finished shape.
    ///
    /// The camera shows more than the shop photo will keep, so the size is measured against the part that is kept.
    static func product(
        _ subject: Subject,
        style: ProductStyle,
        pictureRatio: Double,
        keeping current: FrameSuggestion?,
        tuning: Tuning
    ) -> FrameSuggestion {
        let box = subject.box
        let kept = style.shape.crop(ofRatio: pictureRatio)
        // Near the middle the side could flip with every tremble, so the one in use stays for a while.
        let isNearTheMiddle = abs(box.centre.x - 0.5) < 0.08
        let place =
            style.placement == .third && isNearTheMiddle
            ? current?.column.position ?? style.position(for: box) : style.position(for: box)
        let room = style.room(at: place)
        let wanted = max(box.width / (kept.width * room.width), box.height / (kept.height * room.height))
        // The exact room comes from the cut, and the cut needs something around it to work with.
        let scale =
            subject.isSizeKnown
            ? min(max(wanted * cutRoom, tuning.scaleLimits.lowerBound), tuning.scaleLimits.upperBound) : 1
        let across = kept.x + kept.width * place
        let frame = FrameRect(
            x: box.centre.x - across * scale,
            y: box.centre.y - scale / 2,
            width: scale,
            height: scale
        )
        return FrameSuggestion(
            frame: frame,
            column: place == 0.5 ? .centre : place < 0.5 ? .left : .right,
            score: 1,
            needsRoom: wanted > 1,
            anchor: box.centre
        )
    }
}
