/// The shapes people post in.
public enum PhotoShape: String, CaseIterable, Codable, Sendable {
    case original
    /// The tallest that Instagram shows without cutting, and what the camera takes upright.
    case post
    /// A shop keeps the older, shorter post, so its feed stays even.
    case portrait
    case square
    case story

    /// Width divided by height, or nil to keep the photo as it is.
    public var ratio: Double? {
        switch self {
        case .original: nil
        case .post: 3.0 / 4
        case .portrait: 4.0 / 5
        case .square: 1
        case .story: 9.0 / 16
        }
    }

    /// The largest part of a photo with this shape, in shares of the photo.
    ///
    /// - Parameters:
    ///   - ratio: Width divided by height of the whole photo.
    ///   - subject: Who the photo is about. The cut is made around them, and not blindly in the middle.
    public func crop(ofRatio photo: Double, around subject: FrameRect? = nil) -> FrameRect {
        guard let ratio, photo > 0 else { return .full }
        let width = min(1, ratio / photo)
        let height = min(1, photo / ratio)
        let centre = subject?.centre ?? .centre
        // A photo that was framed on a third stays that way: only move as far as the subject needs.
        func start(_ size: Double, from low: Double, to high: Double, around middle: Double) -> Double {
            let room = min(0.06, max(0, (size - (high - low)) / 2))
            var start = (1 - size) / 2
            if high - low + room * 2 > size {
                start = middle - size / 2
            } else {
                start = min(start, low - room)
                start = max(start, high + room - size)
            }
            return min(max(start, 0), 1 - size)
        }
        let box = subject ?? FrameRect(centre: centre, width: 0, height: 0)
        return FrameRect(
            x: start(width, from: box.x, to: box.maxX, around: centre.x),
            y: start(height, from: box.y, to: box.maxY, around: centre.y),
            width: width,
            height: height
        )
    }
}

/// What goes around a photo.
public enum PhotoBorder: String, CaseIterable, Codable, Sendable {
    case none
    case white
    case black
    case film

    /// Room on each side, in shares of the photo's short side.
    public var insets: Insets {
        switch self {
        case .none: Insets(side: 0, top: 0, bottom: 0)
        case .white, .black: Insets(side: 0.05, top: 0.05, bottom: 0.05)
        case .film: Insets(side: 0.02, top: 0.105, bottom: 0.105)
        }
    }

    public struct Insets: Equatable, Sendable {
        public let side: Double
        public let top: Double
        public let bottom: Double
    }

    /// The holes along one edge of a film strip, as rectangles in shares of the edge's length and the strip's height.
    /// There is always a whole number of them, evenly spread.
    public static func perforations(length: Double, stripHeight: Double) -> [FrameRect] {
        guard length > 0, stripHeight > 0 else { return [] }
        let pitch = stripHeight * 1.25
        let count = max(1, Int((length / pitch).rounded()))
        let step = 1 / Double(count)
        let width = min(step * 0.55, stripHeight * 0.62 / length)
        return (0..<count).map { index in
            FrameRect(x: (Double(index) + 0.5) * step - width / 2, y: 0.26, width: width, height: 0.48)
        }
    }
}
