import Testing

@testable import ReframeCore

/// Someone standing somewhere, seen through a phone that moves.
private struct Scene {
    var subject: Subject
    var turn = 0.0
    var tilt = 0.0
    /// How much of the world the picture takes in. Larger is further away.
    var width = 1.0

    private func seen(_ box: FrameRect) -> FrameRect {
        let left = (box.x - turn - 0.5) / width + 0.5
        let top = (box.y - tilt - 0.5) / width + 0.5
        let clippedLeft = min(max(left, 0), 1)
        let clippedTop = min(max(top, 0), 1)
        return FrameRect(
            x: clippedLeft,
            y: clippedTop,
            width: min(max(left + box.width / width, 0), 1) - clippedLeft,
            height: min(max(top + box.height / width, 0), 1) - clippedTop
        )
    }

    func reading(at time: Double, noise: Double = 0, using random: inout SeededRandom) -> SceneReading {
        func shaken(_ box: FrameRect) -> FrameRect {
            guard noise > 0 else { return box }
            return FrameRect(
                x: box.x + Double.random(in: -noise...noise, using: &random),
                y: box.y + Double.random(in: -noise...noise, using: &random),
                width: box.width + Double.random(in: -noise...noise, using: &random),
                height: box.height + Double.random(in: -noise...noise, using: &random)
            )
        }
        switch subject.kind {
        case .people:
            return SceneReading(
                time: time,
                faces: subject.people.compactMap(\.face).map { shaken(seen($0)) },
                bodies: subject.people.map { shaken(seen($0.box)) }
            )
        case .object:
            return SceneReading(time: time, objects: [Subject(object: shaken(seen(subject.box)))])
        }
    }

    /// Does what the advice says, at a walking pace.
    mutating func follow(_ advice: GuidanceState.Advice?) {
        guard let advice else { return }
        let step = 0.004 + 0.02 * advice.amount
        switch advice.move {
        case .turnLeft: turn -= step * width
        case .turnRight: turn += step * width
        case .tiltUp: tilt -= step * width
        case .tiltDown: tilt += step * width
        case .comeCloser, .zoomIn: width *= 1 - step
        case .stepBack, .zoomOut: width *= 1 + step
        case .turnSideways, .turnUpright: break
        }
    }
}

@Suite("Guidance")
struct GuidanceEngineTests {
    private static let frameTime = 1.0 / 12

    private static func person(x: Double, top: Double, height: Double) -> Subject {
        Subject(people: [
            Person(
                box: FrameRect(x: x - height * 0.16, y: top, width: height * 0.32, height: height),
                face: FrameRect(x: x - height * 0.05, y: top + height * 0.03, width: height * 0.1, height: height * 0.1)
            )
        ])
    }

    @Test(
        "following the advice always ends in a lit shutter",
        arguments: [
            person(x: 0.5, top: 0.3, height: 0.5),
            person(x: 0.85, top: 0.35, height: 0.6),
            person(x: 0.2, top: 0.5, height: 0.25),
            person(x: 0.5, top: 0.04, height: 0.93),
            Subject(people: [Person(box: FrameRect(x: 0.6, y: 0.4, width: 0.1, height: 0.3))]),
            Subject(object: FrameRect(x: 0.05, y: 0.1, width: 0.2, height: 0.2)),
            Subject(object: FrameRect(x: 0.3, y: 0.3, width: 0.6, height: 0.55)),
            Subject(object: FrameRect(x: 0.42, y: 0.75, width: 0.16, height: 0.14)),
        ]
    )
    func followingAdviceWorks(subject: Subject) {
        let result = Self.playThrough(subject, seed: 7)
        #expect(result.isAligned, "stopped after \(result.moves)")
        #expect(result.moves.count <= 7, "changed its mind too often: \(result.moves)")
    }

    @Test("advice works from random starting points", arguments: 0..<300)
    func worksFromAnywhere(seed: Int) {
        var random = SeededRandom(seed: UInt64(seed))
        let height = Double.random(in: 0.15...0.7, using: &random)
        let x = Double.random(in: 0.15...0.85, using: &random)
        let y = Double.random(in: 0...(1 - height), using: &random)
        let subject =
            seed.isMultiple(of: 2)
            ? Self.person(x: x, top: y, height: height)
            : Subject(
                object: FrameRect(centre: FramePoint(x: x, y: y + height / 2), width: height * 0.8, height: height)
            )
        let result = Self.playThrough(subject, seed: UInt64(seed))
        #expect(result.isAligned, "from \(subject.box), stopped after \(result.moves)")
        #expect(result.moves.count <= 8, "from \(subject.box), changed its mind too often: \(result.moves)")
    }

    /// Follows the advice for up to half a minute and reports how it went.
    private static func playThrough(_ subject: Subject, seed: UInt64) -> (isAligned: Bool, moves: [Move]) {
        var scene = Scene(subject: subject)
        var engine = GuidanceEngine()
        var random = SeededRandom(seed: seed)
        var moves: [Move] = []
        for frame in 0..<400 {
            let reading = scene.reading(at: Double(frame) * frameTime, noise: 0.004, using: &random)
            let state = engine.update(reading)
            if state.isAligned { return (true, moves) }
            if let move = state.advice?.move, move != moves.last { moves.append(move) }
            scene.follow(state.advice)
        }
        return (false, moves)
    }

    @Test("holding still gives steady advice, even with shaky detection", arguments: [0.12, 0.3, 0.5, 0.62, 0.8])
    func steadyWhileStill(position: Double) {
        let scene = Scene(subject: Self.person(x: position, top: 0.42, height: 0.45))
        var engine = GuidanceEngine()
        var random = SeededRandom(seed: 3)
        var changes = 0
        var last: Move?
        for frame in 0..<120 {
            let state = engine.update(scene.reading(at: Double(frame) * Self.frameTime, noise: 0.012, using: &random))
            if frame > 0, state.advice?.move != last { changes += 1 }
            last = state.advice?.move
        }
        #expect(changes <= 1)
    }

    @Test("the shutter lights up after a moment, stays lit through a tremble and goes out after a real move")
    func alignment() {
        var engine = GuidanceEngine()
        let third = 1.0 / 3
        func reading(_ time: Double, shift: Double) -> SceneReading {
            let box = FrameRect(centre: FramePoint(x: third + shift, y: third), width: 0.3, height: 0.3)
            return SceneReading(time: time, objects: [Subject(object: box)])
        }

        #expect(!engine.update(reading(0, shift: 0)).isAligned)
        #expect(!engine.update(reading(0.2, shift: 0)).isAligned)
        #expect(engine.update(reading(0.3, shift: 0)).isAligned)
        #expect(engine.update(reading(0.4, shift: 0.02)).isAligned)

        var state = GuidanceState.nothing
        for frame in 0..<10 { state = engine.update(reading(0.5 + Double(frame) * 0.1, shift: -0.12)) }
        #expect(!state.isAligned)
        #expect(state.advice != nil)
    }

    @Test("a short dropout keeps the advice, a long one clears it")
    func dropout() {
        var engine = GuidanceEngine()
        let person = Self.person(x: 0.8, top: 0.3, height: 0.5)
        var random = SeededRandom(seed: 1)
        _ = engine.update(Scene(subject: person).reading(at: 0, using: &random))
        #expect(engine.update(SceneReading(time: 0.3)).subject != nil)
        #expect(engine.update(SceneReading(time: 1)) == .nothing)

        var tuning = GuidanceEngine.Tuning()
        tuning.tracker.patience = 2
        var patient = GuidanceEngine(tuning: tuning)
        _ = patient.update(Scene(subject: person).reading(at: 0, using: &random))
        #expect(patient.update(SceneReading(time: 1)).subject != nil, "the numbers can be changed from outside")
    }

    /// Plays seconds of frames and returns every state.
    private func play(
        _ engine: inout GuidanceEngine,
        from start: Double = 0,
        seconds: Double,
        _ frame: (Double) -> SceneReading
    ) -> [GuidanceState] {
        (0..<Int(seconds / Self.frameTime)).map { index in
            engine.update(frame(start + Double(index) * Self.frameTime))
        }
    }

    private func adviceChanges(_ states: [GuidanceState]) -> Int {
        zip(states, states.dropFirst()).filter { $0.advice?.move != $1.advice?.move }.count
    }

    private static let friendFace = FrameRect(x: 0.627, y: 0.306, width: 0.08, height: 0.08)
    private static let friendBody = FrameRect(x: 0.56, y: 0.27, width: 0.22, height: 0.6)

    @Test("a stranger walking past does not disturb a finished framing", arguments: [0.35, 0.8])
    func passerBy(speed: Double) {
        var engine = GuidanceEngine()
        _ = play(&engine, seconds: 1) { SceneReading(time: $0, faces: [Self.friendFace], bodies: [Self.friendBody]) }
        let during = play(&engine, from: 1, seconds: 1.4 / speed) { time in
            let left = -0.2 + (time - 1) * speed
            let stranger = FrameRect(x: left, y: 0.25, width: 0.22, height: 0.62)
            let face = FrameRect(x: left + 0.07, y: 0.28, width: 0.08, height: 0.085)
            return SceneReading(time: time, faces: [Self.friendFace, face], bodies: [Self.friendBody, stranger])
        }
        #expect(during.filter(\.isAligned).count > during.count * 8 / 10)
        let after = play(&engine, from: 10, seconds: 1) {
            SceneReading(time: $0, faces: [Self.friendFace], bodies: [Self.friendBody])
        }
        #expect(after.last?.isAligned == true)
        #expect(after.last?.advice == nil)
    }

    @Test("a friend who steps in and stays joins the group")
    func joining() throws {
        var engine = GuidanceEngine()
        let friend = FrameRect(x: 0.2, y: 0.27, width: 0.2, height: 0.6)
        _ = play(&engine, seconds: 1) { SceneReading(time: $0, faces: [Self.friendFace], bodies: [Self.friendBody]) }
        let states = play(&engine, from: 1, seconds: 2.5) {
            SceneReading(time: $0, faces: [Self.friendFace], bodies: [Self.friendBody, friend])
        }
        #expect(try #require(states.last?.subject).x < 0.25)
    }

    @Test("blinks and half-turned heads do not flip the advice", arguments: [0.9, 0.85, 0.6])
    func missedFaces(rate: Double) {
        var random = SeededRandom(seed: 11)
        var engine = GuidanceEngine()
        let bodies = [0.3, 0.52].map { FrameRect(x: $0, y: 0.38, width: 0.2, height: 0.55) }
        let faces = [0.36, 0.58].map { FrameRect(x: $0, y: 0.41, width: 0.06, height: 0.065) }
        let states = play(&engine, seconds: 8) { time in
            SceneReading(
                time: time,
                faces: faces.filter { _ in Double.random(in: 0...1, using: &random) < rate },
                bodies: bodies
            )
        }
        #expect(adviceChanges(states) <= 1)
    }

    @Test("a missed body does not flip the advice either")
    func missedBodies() {
        var random = SeededRandom(seed: 12)
        var engine = GuidanceEngine()
        let states = play(&engine, seconds: 8) { time in
            let isSeen = Double.random(in: 0...1, using: &random) < 0.8
            return SceneReading(
                time: time,
                faces: [FrameRect(x: 0.2, y: 0.33, width: 0.06, height: 0.065)],
                bodies: isSeen ? [FrameRect(x: 0.14, y: 0.3, width: 0.2, height: 0.6)] : []
            )
        }
        #expect(adviceChanges(states) <= 1)
    }

    @Test("a friend seen from behind stays the subject when a tourist faces the camera")
    func fromBehind() throws {
        var engine = GuidanceEngine()
        let friend = FrameRect(x: 0.15, y: 0.2, width: 0.25, height: 0.72)
        let states = play(&engine, seconds: 1) {
            SceneReading(
                time: $0,
                faces: [FrameRect(x: 0.7, y: 0.42, width: 0.028, height: 0.03)],
                bodies: [friend, FrameRect(x: 0.67, y: 0.4, width: 0.09, height: 0.28)]
            )
        }
        let subject = try #require(states.last?.subject)
        #expect(abs(subject.x - friend.x) < 0.02 && abs(subject.maxX - friend.maxX) < 0.02)
    }

    @Test("everyone in a group selfie counts")
    func groupSelfie() throws {
        var engine = GuidanceEngine()
        let faces = [
            FrameRect(x: 0.4, y: 0.35, width: 0.22, height: 0.28),
            FrameRect(x: 0.18, y: 0.3, width: 0.14, height: 0.18),
            FrameRect(x: 0.72, y: 0.31, width: 0.12, height: 0.155),
        ]
        let states = play(&engine, seconds: 1) { SceneReading(time: $0, side: .front, faces: faces) }
        let subject = try #require(states.last?.subject)
        #expect(subject.x < 0.2 && subject.maxX > 0.82)
        #expect(states.allSatisfy { $0.advice.map { !$0.move.isSizing } ?? true })
    }

    @Test("tiny tourists leave the landmark in charge")
    func landmark() {
        var random = SeededRandom(seed: 4)
        var engine = GuidanceEngine()
        let tower = Subject(object: FrameRect(x: 0.52, y: 0.2, width: 0.3, height: 0.6))
        let states = play(&engine, seconds: 6) { time in
            let tourist = FrameRect(x: 0.4, y: 0.78, width: 0.03, height: 0.08)
            let isSeen = Double.random(in: 0...1, using: &random) < 0.9
            return SceneReading(time: time, bodies: isSeen ? [tourist] : [], objects: [tower])
        }
        #expect(states.allSatisfy { $0.subject != nil })
        #expect(adviceChanges(states) <= 1)
    }

    @Test("a subject that has gone does not light the shutter")
    func gone() {
        var engine = GuidanceEngine()
        var states = [engine.update(SceneReading(time: 0, faces: [Self.friendFace], bodies: [Self.friendBody]))]
        states += play(&engine, from: 0.08, seconds: 1) { SceneReading(time: $0) }
        #expect(states.allSatisfy { !$0.isAligned })
        #expect(states.last == GuidanceState.nothing)
    }

    @Test("a tilted horizon keeps the shutter dark until it is straight")
    func tilted() {
        var engine = GuidanceEngine()
        let scene = { (time: Double) in SceneReading(time: time, faces: [Self.friendFace], bodies: [Self.friendBody]) }
        for index in 0..<12 { #expect(!engine.update(scene(Double(index) / 12), isStraight: false).isAligned) }
        var isAligned = false
        for index in 12..<20 { isAligned = engine.update(scene(Double(index) / 12)).isAligned }
        #expect(isAligned)
    }

    @Test("a different thing that stays gets the guidance, a flash does not")
    func takeover() throws {
        var engine = GuidanceEngine()
        let vase = Subject(object: FrameRect(x: 0.1, y: 0.3, width: 0.2, height: 0.3))
        let lamp = Subject(object: FrameRect(x: 0.6, y: 0.3, width: 0.3, height: 0.4))
        _ = play(&engine, seconds: 1) { SceneReading(time: $0, objects: [vase]) }
        let flash = engine.update(SceneReading(time: 1, objects: [vase, lamp]))
        #expect(try #require(flash.subject).x < 0.3)
        let states = play(&engine, from: 1.1, seconds: 1) { SceneReading(time: $0, objects: [lamp]) }
        #expect(try #require(states.last?.subject).x > 0.5)
    }
}

@Suite("1€ filter")
struct OneEuroFilterTests {
    @Test("calms a still value and keeps up with a moving one")
    func calmAndQuick() {
        var filter = OneEuroFilter()
        var random = SeededRandom(seed: 5)
        var still: [Double] = []
        for frame in 0..<60 {
            still.append(filter.filter(0.5 + Double.random(in: -0.01...0.01, using: &random), at: Double(frame) / 12))
        }
        let settled = still.dropFirst(20)
        #expect((settled.max() ?? 1) - (settled.min() ?? 0) < 0.012)

        var value = 0.0
        for frame in 60..<84 { value = filter.filter(0.5 + Double(frame - 59) * 0.015, at: Double(frame) / 12) }
        #expect(abs(value - (0.5 + 24 * 0.015)) < 0.06)
    }

    @Test("ignores a repeated timestamp and starts fresh after a reset")
    func edges() {
        var filter = OneEuroFilter()
        #expect(filter.filter(1, at: 0) == 1)
        #expect(filter.filter(5, at: 0) == 1)
        filter.reset()
        #expect(filter.filter(5, at: 1) == 5)
    }
}
