import Testing

@testable import ReframeCore

/// One test for each rule about who and what the advice is for, and in which order it comes.
@Suite("Tracking rules")
struct TrackingRuleTests {
    private static let frameTime = 1.0 / 12
    private static let face = FrameRect(x: 0.2, y: 0.33, width: 0.06, height: 0.065)
    private static let body = FrameRect(x: 0.14, y: 0.3, width: 0.2, height: 0.6)

    /// Plays frames through a fresh tracker and returns what it says last.
    private func track(_ frames: [SceneReading]) -> Subject? {
        var tracker = SubjectTracker()
        return frames.map { tracker.update($0)?.subject }.last ?? nil
    }

    private func frames(_ count: Int, from start: Int = 0, _ frame: (Double) -> SceneReading) -> [SceneReading] {
        (start..<start + count).map { frame(Double($0) * Self.frameTime) }
    }

    private func advice(_ engine: inout GuidanceEngine, _ box: FrameRect, at time: Double) -> GuidanceState.Advice? {
        engine.update(SceneReading(time: time, objects: [Subject(object: box)])).advice
    }

    // MARK: - What was missed

    @Test("a missed face moves along with the body")
    func faceIsRemembered() throws {
        let seen = frames(6) { SceneReading(time: $0, faces: [Self.face], bodies: [Self.body]) }
        var moved = Self.body
        moved.x += 0.05
        let person = try #require(track(seen + [SceneReading(time: 0.5, bodies: [moved])])?.people.first)
        let face = try #require(person.face)
        #expect(face.x > Self.face.x + 0.01)
        let later = track(seen + frames(20, from: 6) { SceneReading(time: $0, bodies: [Self.body]) })
        #expect(try #require(later?.people.first).face == nil, "but not forever")
    }

    @Test("a missed body is still there under the head")
    func bodyIsRemembered() throws {
        let seen = frames(6) { SceneReading(time: $0, faces: [Self.face], bodies: [Self.body]) }
        let headOnly = SceneReading(time: 0.5, faces: [Self.face])
        #expect(try #require(track(seen + [headOnly])).box.height > 0.5)
        let later = track(seen + frames(20, from: 6) { SceneReading(time: $0, faces: [Self.face]) })
        #expect(try #require(later).box.height < 0.2, "but not forever")
    }

    // MARK: - Who belongs

    private func friends(share: Double, side: CameraSide) -> SceneReading {
        let tall = FrameRect(x: 0.1, y: 0.2, width: 0.2, height: 0.7)
        let other = FrameRect(x: 0.6, y: 0.3, width: 0.12, height: 0.7 * share)
        return SceneReading(time: 0, side: side, bodies: [tall, other])
    }

    @Test("someone much smaller belongs in a selfie and not in other photos")
    func sideDecides() {
        #expect(track([friends(share: 0.4, side: .back)])?.people.count == 1)
        #expect(track([friends(share: 0.4, side: .front)])?.people.count == 2)
        #expect(track([friends(share: 0.25, side: .front)])?.people.count == 1)
    }

    @Test("once in the group, a friend may stand further back before they drop out")
    func leavingTakesMore() {
        func walkingBack(to share: Double) -> [SceneReading] {
            frames(40) { time in
                var reading = friends(share: max(share, 0.7 - time * 0.2), side: .back)
                reading.time = time
                return reading
            }
        }
        #expect(track(walkingBack(to: 0.43))?.people.count == 2)
        #expect(track(walkingBack(to: 0.3))?.people.count == 1)
    }

    @Test("a thing needs some certainty, and is neither a speck nor the whole view")
    func things() {
        func isFollowed(_ box: FrameRect, confidence: Double = 1) -> Bool {
            track([SceneReading(time: 0, objects: [Subject(object: box, confidence: confidence)])]) != nil
        }
        let vase = FrameRect(x: 0.4, y: 0.4, width: 0.2, height: 0.3)
        #expect(isFollowed(vase))
        #expect(!isFollowed(vase, confidence: 0.3))
        #expect(!isFollowed(FrameRect(x: 0.4, y: 0.4, width: 0.05, height: 0.05)))
        #expect(!isFollowed(FrameRect(x: 0, y: 0, width: 1, height: 0.95)))
    }

    @Test("something that stands out is looked at in every frame until somebody is there")
    func whenToLookForThings() {
        func looks(_ bodies: [FrameRect]) -> Int {
            var pace = ObjectPace()
            pace.note(things: [Subject(object: Self.body)])
            return (0..<24).filter { pace.shouldLook(in: SceneReading(time: Double($0) / 12, bodies: bodies)) }.count
        }
        #expect(looks([]) == 24)
        #expect((10...14).contains(looks([FrameRect(x: 0, y: 0.5, width: 0.1, height: 0.3)])))
        #expect((6...8).contains(looks([Self.body])))
    }

    @Test("a face goes with the body it fits, also when two people overlap")
    func overlappingPeople() {
        let friend = FrameRect(x: 0.3, y: 0.3, width: 0.2, height: 0.6)
        let walker = FrameRect(x: 0.4, y: 0.24, width: 0.22, height: 0.66)
        let walkerFace = FrameRect(x: 0.475, y: 0.26, width: 0.07, height: 0.07)
        for bodies in [[friend, walker], [walker, friend]] {
            let people = SceneReading(time: 0, faces: [walkerFace], bodies: bodies).people
            #expect(people.first { $0.face != nil }?.box.maxX ?? 0 > 0.6)
        }
    }

    @Test("faces decide who is who when bodies overlap")
    func facesDecide() {
        // The friend's body is measured too wide for a moment, so it fits the other person's place better.
        let first = Person(
            box: FrameRect(x: 0.3, y: 0.3, width: 0.2, height: 0.6),
            face: FrameRect(x: 0.37, y: 0.33, width: 0.06, height: 0.06)
        )
        let second = Person(
            box: FrameRect(x: 0.42, y: 0.3, width: 0.2, height: 0.6),
            face: FrameRect(x: 0.5, y: 0.33, width: 0.06, height: 0.06)
        )
        let tracker = PeopleFollower(tuning: TrackerTuning())
        let swapped = Person(box: second.box, face: first.face)
        #expect(tracker.likeness(first, swapped) > tracker.likeness(second, swapped))
    }

    @Test("a new subject gets a fresh judgement", arguments: [0.42, 0.45, 0.5, 0.55, 0.58])
    func freshJudgement(position: Double) {
        let next = FrameRect(centre: FramePoint(x: position, y: 0.5), width: 0.24, height: 0.3)
        func frame(after first: FrameRect?) -> FrameRect? {
            var engine = GuidanceEngine()
            var state = GuidanceState.nothing
            for index in 0..<24 {
                let box = index < 6 ? first ?? next : next
                state = engine.update(SceneReading(time: Double(index) / 12, objects: [Subject(object: box)]))
            }
            return state.frame
        }
        let small = FrameRect(centre: FramePoint(x: 0.12, y: 0.2), width: 0.12, height: 0.12)
        #expect(frame(after: small) == frame(after: nil))
    }

    // MARK: - What to say first

    @Test("room comes first, because aiming cannot fix someone who does not fit")
    func roomFirst() {
        var engine = GuidanceEngine()
        let person = FrameRect(x: 0.05, y: 0.02, width: 0.35, height: 0.94)
        let state = engine.update(SceneReading(time: 0, bodies: [person]))
        #expect(state.advice?.move == .stepBack)
    }

    @Test("while walking closer, a small slip in aim waits and a large one does not")
    func walkingIsNotInterrupted() {
        func small(_ shift: Double) -> FrameRect {
            FrameRect(centre: FramePoint(x: 0.5 + shift, y: 0.5), width: 0.22, height: 0.22)
        }
        var engine = GuidanceEngine()
        #expect(advice(&engine, small(0), at: 0)?.move == .comeCloser)
        var move: Move?
        for frame in 1..<10 { move = advice(&engine, small(0.07), at: Double(frame) / 10)?.move }
        #expect(move == .comeCloser)
        for frame in 10..<24 { move = advice(&engine, small(0.4), at: Double(frame) / 10)?.move }
        #expect(move == .turnRight)
    }

    @Test("far away it says zoom, near it says come closer, and it does not alternate")
    func zoomOrWalk() {
        func box(_ size: Double) -> FrameRect { FrameRect(centre: .centre, width: size, height: size) }
        var far = GuidanceEngine()
        #expect(advice(&far, box(0.13), at: 0)?.move == .zoomIn)
        var near = GuidanceEngine()
        #expect(advice(&near, box(0.2), at: 0)?.move == .comeCloser)
        // Between the two limits, whichever was said first stays.
        var last: Move?
        for frame in 1..<20 { last = advice(&far, box(0.185), at: Double(frame) / 10)?.move }
        #expect(last == .zoomIn)
    }

    @Test("zoomed in, it says zoom out, and only the main lens asks for a step back")
    func zoomOutFirst() {
        let person = FrameRect(x: 0.3, y: 0.02, width: 0.35, height: 0.94)
        func move(_ engine: inout GuidanceEngine, zoom: Double, at time: Double) -> Move? {
            engine.update(SceneReading(time: time, bodies: [person], zoom: zoom)).advice?.move
        }
        var engine = GuidanceEngine()
        #expect(move(&engine, zoom: 1, at: 0) == .stepBack)
        #expect(move(&engine, zoom: 2, at: 0.1) == .zoomOut)
        #expect(move(&engine, zoom: 1.1, at: 0.2) == .zoomOut, "until the zoom has nothing left to give")
        #expect(move(&engine, zoom: 1, at: 0.3) == .stepBack)
        #expect(move(&engine, zoom: 1.1, at: 0.4) == .stepBack)
    }

    @Test("the words turn gentle once on the way in")
    func gentleWords() {
        var engine = GuidanceEngine()
        func isSmall(_ shift: Double, at time: Double) -> Bool? {
            // Half as large as the picture, so that only the aim is off.
            let box = FrameRect(centre: FramePoint(x: 0.5 + shift, y: 0.5), width: 0.5, height: 0.5)
            var answer: Bool?
            for step in 0..<12 { answer = advice(&engine, box, at: time + Double(step) / 12)?.isSmall }
            return answer
        }
        #expect(isSmall(0.17, at: 0) == false)
        #expect(isSmall(0.09, at: 1) == true)
        #expect(isSmall(0.13, at: 2) == true, "a small step back does not change the words")
        #expect(isSmall(0.2, at: 3) == false)
    }

    @Test("the light goes out between the tremble it forgives and a real move", arguments: [0.045, 0.085, 0.125])
    func leaving(shift: Double) {
        var engine = GuidanceEngine()
        let third = 1.0 / 3
        var state = GuidanceState.nothing
        for frame in 0..<24 {
            let place = third + (frame < 12 ? 0 : shift)
            let box = FrameRect(centre: FramePoint(x: place, y: third), width: 0.3, height: 0.3)
            state = engine.update(SceneReading(time: Double(frame) / 12, objects: [Subject(object: box)]))
            if frame == 11 { #expect(state.isAligned) }
        }
        #expect(state.isAligned == (shift < 0.11))
    }
}
