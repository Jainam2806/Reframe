import Testing

@testable import ReframeCore

/// The person taps someone or something, and the guidance is about that from then on.
@Suite("Choosing a subject")
struct ChoiceTests {
    private static let rate = 12.0
    private static let left = Figure(x: 0.25, top: 0.2, height: 0.7)
    private static let right = Figure(x: 0.7, top: 0.25, height: 0.65)

    private func scene(_ time: Double, _ people: [Figure], tracked: FrameRect? = nil) -> SceneReading {
        SceneReading(time: time, faces: people.map(\.face), bodies: people.map(\.body), tracked: tracked)
    }

    private func play(
        _ engine: inout GuidanceEngine,
        from start: Double,
        seconds: Double,
        _ frame: (Double) -> SceneReading
    ) -> [GuidanceState] {
        (0..<Int(seconds * Self.rate)).map { engine.update(frame(start + Double($0) / Self.rate)) }
    }

    @Test("a tap on one of two friends makes the photo about that one")
    func onePerson() throws {
        var engine = GuidanceEngine()
        let both = play(&engine, from: 0, seconds: 1) { scene($0, [Self.left, Self.right]) }
        #expect(try #require(both.last?.subject).width > 0.5)
        #expect(both.last?.isChosen == false)

        engine.choose(at: FramePoint(x: 0.7, y: 0.6))
        let chosen = play(&engine, from: 1, seconds: 4) { scene($0, [Self.left, Self.right]) }
        for state in chosen {
            let subject = try #require(state.subject)
            #expect(abs(subject.centre.x - 0.7) < 0.03, "and the other one never joins again")
            #expect(state.isChosen)
        }

        engine.letGo()
        let free = play(&engine, from: 5, seconds: 1) { scene($0, [Self.left, Self.right]) }
        #expect(try #require(free.last?.subject).width > 0.5)
        #expect(free.last?.isChosen == false)
    }

    @Test("the choice stays on someone who walks, also past the other one", arguments: [0.15, 0.4])
    func walking(speed: Double) throws {
        var engine = GuidanceEngine()
        _ = engine.update(scene(0, [Self.left, Self.right]))
        engine.choose(at: Self.left.face.centre)
        let states = play(&engine, from: 0.1, seconds: 0.6 / speed) { time in
            let walker = Figure(x: 0.25 + time * speed, top: 0.2, height: 0.7)
            return scene(time, [Self.right, walker])
        }
        for (index, state) in states.enumerated() {
            let place = 0.25 + (0.1 + Double(index) / Self.rate) * speed
            let subject = try #require(state.subject)
            #expect(abs(subject.centre.x - place) < 0.06, "frame \(index)")
        }
    }

    @Test("someone who comes back within two seconds is still the choice, and later is not")
    func comingBack() {
        for (away, isKept) in [(2.0, true), (3.5, false)] {
            var engine = GuidanceEngine()
            _ = engine.update(scene(0, [Self.left]))
            engine.choose(at: Self.left.body.centre)
            _ = play(&engine, from: 0.1, seconds: 1) { scene($0, [Self.left]) }
            let gone = play(&engine, from: 1.1, seconds: away) { scene($0, []) }
            #expect(gone.last?.isChosen == isKept)
            let back = Figure(x: 0.8, top: 0.2, height: 0.68)
            let states = play(&engine, from: 1.1 + away, seconds: 1) { scene($0, [back]) }
            #expect(states.allSatisfy { $0.isChosen == isKept })
            #expect(abs((states.last?.subject?.centre.x ?? 0) - 0.8) < 0.03)
        }
    }

    @Test("a tap on a thing asks the camera to follow it, and the guidance stays with it")
    func thing() throws {
        var engine = GuidanceEngine()
        let place = FramePoint(x: 0.6, y: 0.7)
        _ = engine.update(scene(0, [Self.left]))
        engine.choose(at: place)
        _ = engine.update(scene(0.1, [Self.left]))
        guard case .start(let box) = engine.takeOrder() else {
            Issue.record("nothing to follow")
            return
        }
        #expect(box.contains(place))
        #expect(engine.takeOrder() == nil, "asked once")

        let states = play(&engine, from: 0.2, seconds: 3) { time in
            let moved = FrameRect(centre: FramePoint(x: 0.6 - time * 0.05, y: 0.7), width: 0.2, height: 0.2)
            return scene(time, [Self.left], tracked: moved)
        }
        #expect(abs(try #require(states.last?.subject).centre.x - 0.45) < 0.03)
        #expect(states.allSatisfy { $0.isChosen })

        _ = play(&engine, from: 3.3, seconds: 3) { scene($0, [Self.left]) }
        #expect(engine.takeOrder() == .stop, "lost, so the camera can stop looking")
        #expect(engine.update(scene(6.4, [Self.left])).isChosen == false)
    }

    @Test("a tap inside something that stands out takes all of it")
    func wholeThing() {
        var engine = GuidanceEngine()
        let vase = FrameRect(x: 0.3, y: 0.3, width: 0.3, height: 0.5)
        engine.choose(at: FramePoint(x: 0.35, y: 0.75))
        _ = engine.update(SceneReading(time: 0, objects: [Subject(object: vase)]))
        #expect(engine.takeOrder() == .start(vase))
    }

    @Test("a tap at the very edge still follows something inside the picture")
    func edge() {
        var engine = GuidanceEngine()
        engine.choose(at: FramePoint(x: 0, y: 1))
        _ = engine.update(SceneReading(time: 0))
        guard case .start(let box) = engine.takeOrder() else {
            Issue.record("nothing to follow")
            return
        }
        #expect(box.x == 0 && abs(box.maxY - 1) < 1e-9 && box.area > 0.009)
    }

    @Test("the choice survives every change of lens", arguments: [(1.0, 2.0), (2, 1), (1, 3), (0.5, 1), (1, 0.5)])
    func zoom(from before: Double, to after: Double) throws {
        for place in [0.42, 0.5, 0.6] {
            var engine = GuidanceEngine()
            func frame(_ time: Double, zoom: Double) -> SceneReading {
                // The world as the main lens sees it, small enough to stay in the picture.
                let people = [
                    Figure(x: place, top: 0.4, height: 0.26), Figure(x: place - 0.12, top: 0.4, height: 0.25),
                ]
                return SceneReading(
                    time: time,
                    faces: people.map { $0.face.zoomed(by: zoom) },
                    bodies: people.map { $0.body.zoomed(by: zoom) },
                    zoom: zoom
                )
            }
            for index in 0..<6 { _ = engine.update(frame(Double(index) / 12, zoom: before)) }
            engine.choose(at: Figure(x: place, top: 0.4, height: 0.26).body.zoomed(by: before).centre)
            for index in 6..<10 { _ = engine.update(frame(Double(index) / 12, zoom: before)) }
            for index in 10..<20 {
                let state = engine.update(frame(Double(index) / 12, zoom: after))
                let subject = try #require(state.subject)
                #expect(state.isChosen)
                #expect(abs(subject.centre.x - (0.5 + (place - 0.5) * after)) < 0.02)
            }
        }
    }

    @Test("someone who is missed in the very frame of the tap is still a person")
    func missedAtTheTap() {
        var engine = GuidanceEngine()
        _ = play(&engine, from: 0, seconds: 0.5) { scene($0, [Self.left]) }
        engine.choose(at: Self.left.body.centre)
        _ = engine.update(scene(0.5, []))
        #expect(engine.takeOrder() == nil)
        #expect(engine.update(scene(0.6, [Self.left])).isChosen)
    }

    @Test("somebody else does not inherit the choice")
    func noInheritance() {
        var engine = GuidanceEngine()
        let other = Figure(x: 0.55, top: 0.22, height: 0.68)
        _ = play(&engine, from: 0, seconds: 0.5) { scene($0, [Self.left, other]) }
        engine.choose(at: Self.left.body.centre)
        _ = play(&engine, from: 0.5, seconds: 0.5) { scene($0, [Self.left, other]) }
        _ = play(&engine, from: 1, seconds: 0.8) { scene($0, [other]) }
        let stranger = Figure(x: 0.85, top: 0.2, height: 0.69)
        let states = play(&engine, from: 1.8, seconds: 0.5) { scene($0, [other, stranger]) }
        #expect(states.allSatisfy { $0.subject == nil })
        let back = play(&engine, from: 2.3, seconds: 0.5) { scene($0, [other, stranger, Self.left]) }
        #expect(abs((back.last?.subject?.centre.x ?? 0) - 0.25) < 0.02)
    }

    /// Many people tap a face before every photo, for the light.
    @Test("a single tap on a friend in the group keeps everybody in the photo")
    func groupStays() throws {
        var engine = GuidanceEngine()
        let row = [0.12, 0.31, 0.5, 0.69, 0.95].map { Figure(x: $0, top: 0.3, height: 0.6) }
        let before = play(&engine, from: 0, seconds: 1.5) { scene($0, row) }
        for (index, friend) in row.enumerated() {
            engine.choose(at: friend.face.centre, isAnything: false)
            let after = play(&engine, from: 1.5 + Double(index), seconds: 1) { scene($0, row) }
            #expect(after.allSatisfy { !$0.isChosen && !$0.isAligned }, "the last one is cut")
            #expect(after.last?.subject == before.last?.subject)
        }
        engine.choose(at: row[2].face.centre)
        #expect(play(&engine, from: 7, seconds: 1) { scene($0, row) }.last?.isChosen == true, "two taps mean it")
    }

    @Test("a single tap follows only what Reframe knows, and a tap on nothing keeps the choice")
    func onlyKnown() {
        var engine = GuidanceEngine()
        engine.choose(at: FramePoint(x: 0.9, y: 0.1), isAnything: false)
        #expect(play(&engine, from: 0, seconds: 0.5) { scene($0, [Self.left]) }.allSatisfy { !$0.isChosen })
        #expect(engine.takeOrder() == nil)

        engine.choose(at: Self.left.body.centre, isAnything: false)
        #expect(play(&engine, from: 0.5, seconds: 0.2) { scene($0, [Self.left]) }.last?.isChosen == false, "already")
        engine.choose(at: Self.left.body.centre)
        #expect(play(&engine, from: 0.7, seconds: 0.3) { scene($0, [Self.left]) }.last?.isChosen == true)
        engine.choose(at: FramePoint(x: 0.9, y: 0.1), isAnything: false)
        #expect(play(&engine, from: 1, seconds: 0.5) { scene($0, [Self.left]) }.allSatisfy { $0.isChosen })

        let vase = FrameRect(x: 0.6, y: 0.3, width: 0.3, height: 0.5)
        engine.choose(at: vase.centre, isAnything: false)
        _ = engine.update(SceneReading(time: 1.6, objects: [Subject(object: vase)]))
        #expect(engine.takeOrder() == .start(vase))
    }

    @Test("a tap on the sky says nothing about size")
    func sky() {
        var engine = GuidanceEngine()
        engine.choose(at: FramePoint(x: 0.9, y: 0.1))
        let states = play(&engine, from: 0, seconds: 1) { time in
            SceneReading(time: time, tracked: FrameRect(x: 0.8, y: 0, width: 0.2, height: 0.2))
        }
        #expect(states.allSatisfy { $0.advice?.move.isSizing != true })
        #expect(states.last?.advice != nil)
    }
}
