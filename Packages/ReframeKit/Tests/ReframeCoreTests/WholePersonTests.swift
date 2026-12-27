import Testing

@testable import ReframeCore

/// A person who is really there, seen by a phone that does what it is told.
///
/// How many face boxes tall somebody is differs a lot. Heads fit 5.7 times into a child of two and 7.5 times into a
/// teenager (Applied Sciences 2024, 14(16), 7185), and a face box is smaller than a head by a factor nobody publishes.
private struct Stroll {
    let faces: Double
    /// The middle of the picture and its size, in units of the first picture.
    var middle = FramePoint(x: 0.5, y: 0.5)
    var size = 1.0
    let person: FrameRect

    /// - Parameter shown: The share of the person that is in the first picture.
    init(faces: Double = 10, shown: Double, width: Double = 0.32, x: Double = 0.34, top: Double = 0.1) {
        self.faces = faces
        let height = (1 - top) / shown
        person = FrameRect(x: x - height * width / 2 * 4 / 3, y: top, width: height * width * 4 / 3, height: height)
    }

    private func seen(_ box: FrameRect) -> FrameRect {
        let left = middle.x - size / 2
        let top = middle.y - size / 2
        return FrameRect(
            x: (box.x - left) / size,
            y: (box.y - top) / size,
            width: box.width / size,
            height: box.height / size
        )
    }

    /// Where the soles are in the picture. Above 1 they are not in it.
    var feet: Double { seen(person).maxY }

    func reading(at time: Double, hasFace: Bool, _ random: inout SeededRandom) -> SceneReading {
        let height = person.height / faces
        let face = FrameRect(
            x: person.centre.x - height / 2,
            y: person.y + height * 0.35,
            width: height,
            height: height
        )
        let body = seen(person).clipped
        return SceneReading(
            time: time,
            faces: hasFace ? [Play.shaken(seen(face), by: 0.003, &random)] : [],
            bodies: [Play.shaken(body, by: 0.005, &random)]
        )
    }

    mutating func follow(_ advice: GuidanceState.Advice?) {
        let step = 0.004
        switch advice?.move {
        case .turnLeft: middle.x -= step * size
        case .turnRight: middle.x += step * size
        case .tiltUp: middle.y -= step * size
        case .tiltDown: middle.y += step * size
        case .stepBack, .zoomOut: size *= 1.006
        case .comeCloser, .zoomIn: size /= 1.006
        case .turnSideways, .turnUpright, nil: break
        }
    }
}

@Suite("Whole people")
struct WholePersonTests {
    private typealias Moment = (state: GuidanceState, feet: Double)

    private func play(
        _ stroll: Stroll,
        seconds: Double = 40,
        hasFace: (Double) -> Bool = { _ in true }
    ) -> [Moment] {
        var stroll = stroll
        var random = SeededRandom(seed: 5)
        var engine = GuidanceEngine()
        return (0..<Int(seconds * 12)).map { index in
            let time = Double(index) / 12
            let state = engine.update(stroll.reading(at: time, hasFace: hasFace(time), &random))
            let feet = stroll.feet
            stroll.follow(state.advice)
            return (state, feet)
        }
    }

    /// Lit in the end, and never without feet. A box that trembles sees them a moment before they are in.
    private func expectFeet(_ story: [Moment], _ what: Comment) {
        let worst = story.filter(\.state.isAligned).map(\.feet).max()
        #expect(worst.map { $0 <= 1.01 } == true, "\(what): feet at \(worst ?? -1)")
        #expect(story.last?.state.isAligned == true, what)
    }

    @Test(
        "the light waits for the feet, however tall somebody is in faces",
        arguments: [7.5, 8.5, 9.3, 10, 10.5],
        [0.8, 0.87, 0.92, 0.97]
    )
    func waitsForTheFeet(faces: Double, shown: Double) {
        let story = play(Stroll(faces: faces, shown: shown))
        expectFeet(story, "\(faces) faces, \(shown) shown")
        #expect(story.contains { $0.state.advice?.move == .stepBack })
    }

    @Test("the same from behind, for people of any width", arguments: [0.24, 0.32, 0.36], [0.87, 0.92, 0.97])
    func fromBehind(width: Double, shown: Double) {
        expectFeet(play(Stroll(shown: shown, width: width)) { _ in false }, "\(width) wide, \(shown) shown")
    }

    @Test("a half-length shot is a choice and lights up where it is", arguments: [0.42, 0.5, 0.58, 0.65])
    func halfLength(shown: Double) {
        for hasFace in [true, false] {
            let story = play(Stroll(shown: shown, width: 0.34), seconds: 12) { _ in hasFace }
            #expect(story.last?.state.isAligned == true, "face: \(hasFace)")
            #expect(story.allSatisfy { $0.state.advice?.move != .stepBack }, "face: \(hasFace)")
        }
    }

    @Test("someone who fits needs a tilt and no walk", arguments: [(0.45, 0.6), (0.6, 0.45), (0.55, 0.5)])
    func onlyTilt(top: Double, height: Double) {
        let story = play(Stroll(shown: (1 - top) / height, top: top), seconds: 15)
        expectFeet(story, "from \(top), \(height) tall")
        #expect(story.allSatisfy { $0.state.advice?.move.isSizing != true })
    }

    @Test("half a person at the side has to come in, and that takes no walk either", arguments: [0.0, 0.05])
    func cutAtTheSide(x: Double) {
        let story = play(Stroll(shown: 0.55, x: x), seconds: 20) { _ in false }
        #expect(story.last?.state.isAligned == true)
        #expect(story.allSatisfy { $0.state.advice?.move != .stepBack })
    }

    @Test("a face that comes and goes does not change the advice", arguments: [(0.4, 10, 0.92), (0.38, 8.5, 0.85)])
    func faceComesAndGoes(width: Double, faces: Double, shown: Double) {
        var random = SeededRandom(seed: 3)
        var engine = GuidanceEngine()
        let stroll = Stroll(faces: faces, shown: shown, width: width)
        let states = (0..<360).map { index in
            let time = Double(index) / 12
            let hasFace = time.truncatingRemainder(dividingBy: 4) < 1.5
            return engine.update(stroll.reading(at: time, hasFace: hasFace, &random))
        }
        #expect(Play.story(states).count <= 3, "\(Play.story(states))")
        #expect(states.allSatisfy { !$0.isAligned })
    }

    @Test("a whole friend next to half a friend: calm, and lit in the end", arguments: [0.56, 0.6, 0.63, 0.68])
    func wholeAndHalf(shown: Double) {
        for seed in 1...9 {
            for top in [0.15, 0.2] {
                let near = Stroll(shown: shown, x: 0.65, top: top)
                let far = Figure(x: 0.3, top: 0.2, height: 0.75)
                // Nobody moves, so the picture stays as it is and the advice has to as well.
                let states = Play.watch(seconds: 20, seed: UInt64(seed)) { time, random in
                    var scene = near.reading(at: time, hasFace: true, &random)
                    scene.faces.append(Play.shaken(far.face, by: 0.003, &random))
                    scene.bodies.append(Play.shaken(far.body, by: 0.005, &random))
                    return scene
                }
                let story = Play.story(states)
                #expect(story.count <= 5, "seed \(seed), top \(top): \(story)")
            }
        }
    }

    @Test("somebody from behind who comes close is a portrait after a moment", arguments: [0.45, 0.55, 0.6])
    func comesClose(shown: Double) {
        let states = Play.watch(seconds: 15) { time, random in
            let height = 0.7 + (0.85 / shown - 0.7) * min(1, max(0, (time - 2) / 4))
            let body = FrameRect(x: 0.36 - height * 0.23, y: 0.15, width: height * 0.46, height: height).clipped
            return SceneReading(time: time, bodies: [Play.shaken(body, by: 0.005, &random)])
        }
        #expect(states.last?.advice?.move != .stepBack)
    }

    @Test("somebody in view from head to toe is as tall as they are, whatever their face says")
    func stature() {
        let child = Person(
            box: FrameRect(x: 0.4, y: 0.4, width: 0.12, height: 0.36),
            face: FrameRect(x: 0.44, y: 0.41, width: 0.05, height: 0.048)
        )
        #expect(child.stature == 0.36)
        #expect(Person(box: FrameRect(x: 0.4, y: 0.6, width: 0.2, height: 0.4), face: child.face).stature == 0.48)
    }
}
