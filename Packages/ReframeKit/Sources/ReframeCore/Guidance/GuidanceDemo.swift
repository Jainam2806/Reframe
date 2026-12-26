/// A few seconds of guidance for the first screen: a friend stands in the middle, and somebody follows the advice.
///
/// The real engine plays it, so the first screen can never promise something the app does not do.
public struct GuidanceDemo: Sendable {
    public struct Beat: Equatable, Sendable {
        /// Which part of the drawn scene the picture shows, from its top left, in pictures.
        public var corner: FramePoint
        public var state: GuidanceState
    }

    /// How often the picture changes, and how large the drawn scene is next to it.
    public static let rate = 12.0
    public static let zoom = 1.7
    /// The person in the drawn scene, in shares of that scene.
    public static let face = FrameRect(x: 0.455, y: 0.47, width: 0.06, height: 0.045)
    public static let body = FrameRect(x: 0.42, y: 0.46, width: 0.13, height: 0.325)

    public let beats: [Beat]
    /// The first piece of advice and the moment to shoot, for people who prefer still pictures.
    public var before: Beat? { beats.first { $0.state.advice != nil } }
    public var after: Beat? { beats.last }

    public init() {
        var engine = GuidanceEngine()
        var beats: [Beat] = []
        var corner = FramePoint(x: 0.66, y: 0.47)
        var speed = 0.0
        var litFor = 0
        // Long enough for every way there. It ends a moment after the light goes on.
        for index in 0..<Int(Self.rate * 8) where litFor < Int(Self.rate * 1.4) {
            func seen(_ box: FrameRect) -> FrameRect {
                FrameRect(
                    x: box.x * Self.zoom - corner.x,
                    y: box.y * Self.zoom - corner.y,
                    width: box.width * Self.zoom,
                    height: box.height * Self.zoom
                )
            }
            let state = engine.update(
                SceneReading(time: Double(index) / Self.rate, faces: [seen(Self.face)], bodies: [seen(Self.body)])
            )
            beats.append(Beat(corner: corner, state: state))
            if state.isAligned { litFor += 1 }
            // Reading the word takes a moment. After that the hand starts gently and slows down on arrival.
            let wanted = Double(index) < Self.rate * 0.9 ? 0 : 0.02 * min(1, (state.advice?.amount ?? 0) * 3)
            speed += (wanted - speed) * 0.35
            switch state.advice?.move {
            case .turnLeft: corner.x -= speed
            case .turnRight: corner.x += speed
            case .tiltUp: corner.y -= speed
            case .tiltDown: corner.y += speed
            default: speed = 0
            }
            corner = FramePoint(x: min(max(corner.x, 0), Self.zoom - 1), y: min(max(corner.y, 0), Self.zoom - 1))
        }
        self.beats = beats
    }
}
