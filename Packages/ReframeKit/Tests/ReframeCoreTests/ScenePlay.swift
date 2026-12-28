@testable import ReframeCore

/// What the scene tests share: people who stand and move, and a detector that trembles.
struct Figure {
    var body: FrameRect
    var face: FrameRect

    init(x: Double, top: Double, height: Double, faceShare: Double = 0.1) {
        let face = height * faceShare
        self.face = FrameRect(x: x - face / 2, y: top + height * 0.03, width: face, height: face)
        body = FrameRect(x: x - height * 0.16, y: top, width: height * 0.32, height: height)
    }
}

enum Play {
    /// Moves every edge a little and keeps it in the picture, like a detector does.
    static func shaken(_ box: FrameRect, by noise: Double, _ random: inout SeededRandom) -> FrameRect {
        func moved(_ edge: Double) -> Double {
            min(1, max(0, edge + Double.random(in: -noise...noise, using: &random)))
        }
        let left = moved(box.x)
        let top = moved(box.y)
        return FrameRect(x: left, y: top, width: moved(box.maxX) - left, height: moved(box.maxY) - top)
    }

    static func label(_ state: GuidanceState) -> String {
        state.isAligned ? "now" : state.advice.map { "\($0.move)" } ?? "nothing"
    }

    /// What the person is told, without repeats.
    static func story(_ states: [GuidanceState]) -> [String] {
        states.map(label).reduce(into: []) { story, next in if story.last != next { story.append(next) } }
    }

    static func watch(
        seconds: Double,
        seed: UInt64 = 1,
        rate: Double = 12,
        _ frame: (Double, inout SeededRandom) -> SceneReading
    ) -> [GuidanceState] {
        var random = SeededRandom(seed: seed)
        var engine = GuidanceEngine()
        return (0..<Int(seconds * rate)).map { engine.update(frame(Double($0) / rate, &random)) }
    }
}

extension GuidanceState {
    /// Whether somebody was in the picture a moment ago is worth knowing, and nothing that anybody sees.
    var saysNothing: Bool {
        var state = self
        state.people = 0
        return state == .nothing
    }
}
