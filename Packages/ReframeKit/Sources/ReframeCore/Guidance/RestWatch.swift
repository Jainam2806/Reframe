/// Looks less often while nothing happens, for example at a phone on a table or on a tripod.
///
/// The camera's picture goes on as before. Only looking for people and things waits, until the first change.
public struct RestWatch: Sendable {
    /// Seconds without a change before it slows down, and between two looks from then on.
    private static let calm = 10.0
    private static let rest = 0.35
    /// A hand moves the picture more than this, as a share of it, and a trembling box less.
    private static let stillness = 0.02

    private struct Sight {
        let boxes: [FrameRect]
        let zoom: Double
        let hold: DeviceHold?
        let side: CameraSide
    }

    private var last: Sight?
    private var calmSince: Double?
    private var lastLook = -Double.infinity

    public init() {}

    /// - Parameter isPhoneStill: In a hand there is always something new to come.
    public mutating func isDue(at time: Double, isPhoneStill: Bool) -> Bool {
        let isResting = isPhoneStill && calmSince.map { time - $0 >= Self.calm } ?? false
        guard !isResting || time - lastLook >= Self.rest || time < lastLook else { return false }
        lastLook = time
        return true
    }

    /// Call with what was seen. Things are not looked for every time, so only people and what is followed count.
    public mutating func note(_ scene: SceneReading) {
        let boxes = scene.faces + scene.bodies + [scene.tracked].compactMap { $0 }
        defer {
            // Compared with where everything was when the calm began, or a slow walk would look like none.
            if last == nil || calmSince == scene.time {
                last = Sight(boxes: boxes, zoom: scene.zoom, hold: scene.hold, side: scene.side)
            }
        }
        guard let last, let calmSince, calmSince <= scene.time, last.zoom == scene.zoom, last.hold == scene.hold,
            last.side == scene.side, last.boxes.count == boxes.count,
            zip(last.boxes, boxes).allSatisfy({ Self.isStill($0, $1) })
        else {
            self.calmSince = scene.time
            return
        }
    }

    /// A tap or another camera is a reason to look at once.
    public mutating func wake() { calmSince = nil }

    private static func isStill(_ first: FrameRect, _ second: FrameRect) -> Bool {
        abs(first.x - second.x) < stillness && abs(first.y - second.y) < stillness
            && abs(first.width - second.width) < stillness && abs(first.height - second.height) < stillness
    }
}
