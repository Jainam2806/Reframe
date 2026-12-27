import Foundation

/// How far one person's eyes are open in one picture.
public struct EyeReading: Equatable, Sendable {
    /// Where the face is, in the picture as the person holding the phone sees it.
    public var face: FrameRect
    /// The height of the eyes next to their width. Only good for comparing somebody with themselves.
    public var openness: Double
    /// How good the face looks to Apple's model, from its light, sharpness and expression. Only good for comparing
    /// somebody with themselves too.
    public var quality: Double?

    public init(face: FrameRect, openness: Double) {
        self.face = face
        self.openness = openness
    }

    /// - Parameter eyes: The outline of each eye, with x and y in the same unit. The eye that is further open counts,
    ///   because winking is done on purpose.
    public init?(face: FrameRect, eyes: [[FramePoint]]) {
        guard let openness = eyes.compactMap(Self.openness).max() else { return nil }
        self.init(face: face, openness: openness)
    }

    /// The front camera shows a mirror picture and saves a true one.
    public var mirrored: EyeReading {
        var reading = self
        reading.face.x = 1 - face.maxX
        return reading
    }

    /// Works for a tilted head too: the corners are the two points furthest apart.
    static func openness(of outline: [FramePoint]) -> Double? {
        guard outline.count >= 4 else { return nil }
        var corners = (outline[0], outline[0])
        var width = 0.0
        for (index, first) in outline.enumerated() {
            for second in outline[(index + 1)...] where hypot(second.x - first.x, second.y - first.y) > width {
                corners = (first, second)
                width = hypot(second.x - first.x, second.y - first.y)
            }
        }
        guard width > 0 else { return nil }
        let across = (corners.1.x - corners.0.x) / width
        let down = (corners.1.y - corners.0.y) / width
        let heights = outline.map { ($0.y - corners.0.y) * across - ($0.x - corners.0.x) * down }
        return ((heights.max() ?? 0) - (heights.min() ?? 0)) / width
    }
}

/// Reads eyes, in the live picture and in a photo.
public protocol EyeReader: Sendable {
    /// Several looks at everyone in the live picture over about a second. Empty when nobody is there.
    func eyesInView() async -> [[EyeReading]]
    func eyes(in photo: PhotoFile) async -> [EyeReading]
}

/// Finds out who blinked, by comparing each person with themselves a moment later.
///
/// A fixed limit would call some people's open eyes closed, because eyes differ a lot from person to person.
public enum BlinkCheck {
    /// Eyes open less than this share of their usual are closed.
    static let closed = 0.4
    /// Smaller faces, in shares of the picture's width, have eyes of a few dots. Mostly they are strangers.
    static let smallestFace = 0.05
    /// Below this even the usual is hardly open: sunglasses, a hat, or someone asleep.
    static let leastUsual = 0.12
    /// One or two looks could be a blink of their own.
    static let leastLooks = 3

    /// How many people had their eyes closed in the photo and open right after it.
    public static func count(in photo: [EyeReading], after looks: [[EyeReading]]) -> Int {
        photo.filter { person in
            guard person.face.width >= smallestFace else { return false }
            let later =
                looks
                .compactMap { look in
                    look.first { seen in
                        // Friends stand close together. A face that belongs to someone else says nothing.
                        isSame(seen, person) && !photo.contains { $0 != person && gap(seen, $0) < gap(seen, person) }
                    }?.openness
                }
                .sorted()
            guard later.count >= leastLooks else { return false }
            // The first looks can still be in the same blink, so the wider ones count.
            let usual = later[later.count * 3 / 4]
            return usual >= leastUsual && person.openness < usual * closed
        }.count
    }

    private static func isSame(_ one: EyeReading, _ other: EyeReading) -> Bool {
        gap(one, other) < other.face.width && (0.6...1.6).contains(one.face.height / max(other.face.height, 0.001))
    }

    private static func gap(_ one: EyeReading, _ other: EyeReading) -> Double {
        hypot(one.face.centre.x - other.face.centre.x, one.face.centre.y - other.face.centre.y)
    }
}
