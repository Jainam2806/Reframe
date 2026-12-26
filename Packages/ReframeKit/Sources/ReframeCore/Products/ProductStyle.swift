/// How photos for a shop are framed: the same shape, room and place for every product.
public struct ProductStyle: Codable, Equatable, Sendable {
    /// Where the product sits.
    public enum Placement: String, CaseIterable, Codable, Sendable {
        case centre
        /// On the thirds line it is nearest to, with room beside it for words.
        case third
    }

    public var shape: PhotoShape
    /// Room on every side, as a share of the finished photo.
    public var margin: Double
    public var placement: Placement

    /// Less room than this looks cramped, more makes the product tiny.
    public static let margins = 0.04...0.24

    public init(shape: PhotoShape = .square, margin: Double = 0.12, placement: Placement = .centre) {
        self.shape = shape
        self.margin = min(max(margin, Self.margins.lowerBound), Self.margins.upperBound)
        self.placement = placement
    }

    /// Where across the finished photo the product goes.
    func position(for box: FrameRect) -> Double {
        switch placement {
        case .centre: 0.5
        case .third: box.centre.x < 0.5 ? 1.0 / 3 : 2.0 / 3
        }
    }

    /// The largest the product may be, as a share of the finished photo.
    func room(at position: Double) -> (width: Double, height: Double) {
        (2 * (min(position, 1 - position) - margin), 1 - 2 * margin)
    }

    /// The part of the photo to keep, so that every product comes out the same size at the same place.
    ///
    /// Nil when the product is cut off or the photo has too little around it. The usual cut is better then.
    /// - Parameter ratio: Width divided by height of the whole photo.
    public func cut(ofRatio photo: Double, around box: FrameRect) -> FrameRect? {
        guard photo > 0, box.width > 0, box.height > 0 else { return nil }
        let ratio = shape.ratio ?? photo
        let place = position(for: box)
        let room = room(at: place)
        // Everything in photo heights, so that a square is a square.
        let width = max(box.width * photo / room.width, box.height / room.height * ratio)
        let height = width / ratio
        let cut = FrameRect(
            x: box.centre.x - place * width / photo,
            y: box.centre.y - height / 2,
            width: width / photo,
            height: height
        )
        // A cut that throws away most of the photo would come out soft.
        guard cut.x >= 0, cut.y >= 0, cut.maxX <= 1, cut.maxY <= 1, cut.width * cut.height >= 0.2 else { return nil }
        return cut
    }
}
