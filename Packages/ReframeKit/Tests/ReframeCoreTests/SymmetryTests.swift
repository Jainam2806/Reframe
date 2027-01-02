import Testing

@testable import ReframeCore

@Suite("Symmetry")
struct SymmetryTests {
    private struct Picture {
        let values: [UInt8]
        let width: Int
        let height: Int
    }

    /// A small picture with some noise, built from a rule for each place.
    private func picture(
        _ width: Int = 24,
        _ height: Int = 32,
        noise: Double = 0.03,
        _ brightness: (_ x: Double, _ y: Double) -> Double
    ) -> Picture {
        var random = SeededRandom(seed: 3)
        var values: [UInt8] = []
        for row in 0..<height {
            for column in 0..<width {
                let clean = brightness((Double(column) + 0.5) / Double(width), (Double(row) + 0.5) / Double(height))
                let value = clean + Double.random(in: -noise...noise, using: &random)
                values.append(UInt8(min(1, max(0, value)) * 255))
            }
        }
        return Picture(values: values, width: width, height: height)
    }

    private func measure(
        _ picture: Picture,
        without people: [Person] = []
    ) -> Symmetry? {
        Symmetry.measure(brightness: picture.values, width: picture.width, height: picture.height, without: people)
    }

    private let middle = FrameRect(x: 0.4, y: 0.35, width: 0.2, height: 0.5)
    private var friend: Person { Person(box: middle) }

    @Test(
        "a doorway is symmetrical, also with a friend in it, and says where its middle is",
        arguments: [0.45, 0.5, 0.56]
    )
    func doorway(axis: Double) {
        func door(_ x: Double, _ y: Double) -> Double { abs(x - axis) < 0.25 && y > 0.2 ? 0.8 : 0.3 }
        for size in [(24, 32), (32, 24)] {
            let empty = measure(picture(size.0, size.1, door))
            #expect((empty?.strength ?? 0) > 0.8)
            #expect(abs((empty?.axis ?? 0) - axis) < 0.03)
        }
        // The friend wears something dark at one side.
        let doorWithFriend = picture { x, y in
            middle.contains(FramePoint(x: x, y: y)) ? (x < 0.5 ? 0.1 : 0.6) : door(x, y)
        }
        #expect((measure(doorWithFriend, without: [friend])?.strength ?? 0) > 0.8)
    }

    @Test("open views are not symmetrical")
    func views() {
        let layers = picture { _, y in y < 0.4 ? 0.9 : y < 0.6 ? 0.5 : 0.25 }
        let peak = picture(32, 24) { x, y in y > 0.2 + abs(x - 0.68) * 0.9 ? 0.35 : 0.85 }
        let door = picture { x, y in abs(x - 0.25) < 0.15 && y > 0.2 ? 0.8 : 0.3 }
        let sideLight = picture { x, _ in 0.2 + x * 0.6 }
        for view in [layers, peak, door, sideLight] { #expect((measure(view)?.strength ?? 0) < 0.6) }
    }

    @Test("a friend in front of snow is not symmetry, however they stand")
    func plainBackground() {
        let snow = picture { x, y in middle.contains(FramePoint(x: x, y: y)) ? 0.2 : 0.9 }
        #expect((measure(snow)?.strength ?? 0) > 0.8, "which is why people are left out")
        #expect(measure(snow, without: [friend]) == nil)
        #expect(measure(snow, without: [Person(box: .full)]) == nil)
        // A shadow at the feet, a box that misses the elbows, and a face without a body.
        let shadow = FrameRect(x: 0.36, y: 0.84, width: 0.28, height: 0.03)
        let real = picture { x, y in
            let place = FramePoint(x: x, y: y)
            return middle.contains(place) ? 0.2 : shadow.contains(place) ? 0.5 : 0.9
        }
        let narrow = Person(box: FrameRect(x: 0.43, y: 0.35, width: 0.14, height: 0.5))
        let face = FrameRect(x: 0.46, y: 0.37, width: 0.08, height: 0.06)
        #expect((measure(real, without: [narrow])?.strength ?? 0) < 0.6)
        #expect(
            (measure(real, without: [Person(box: PeopleFinder.headBox(of: face), face: face)])?.strength ?? 0) < 0.6
        )
    }

    @Test("a friend close to a mirror line goes right onto it, and without one a little beside the middle is fine")
    func onTheLine() {
        func advice(symmetry: Symmetry?, at place: Double) -> (states: [GuidanceState], isLit: Bool) {
            var engine = GuidanceEngine()
            let friend = Figure(x: place, top: 0.33, height: 0.45)
            let states = (0..<24).map { index in
                engine.update(
                    SceneReading(
                        time: Double(index) / 12,
                        faces: [friend.face],
                        bodies: [friend.body],
                        symmetry: index.isMultiple(of: 6) ? symmetry : nil
                    )
                )
            }
            return (states, states.last?.isAligned == true)
        }
        let doorway = Symmetry(axis: 0.5, strength: 0.9)
        #expect(advice(symmetry: doorway, at: 0.5).isLit)
        #expect(!advice(symmetry: doorway, at: 0.44).isLit)
        #expect(advice(symmetry: nil, at: 0.44).isLit)
        #expect(advice(symmetry: Symmetry(axis: 0.5, strength: 0.3), at: 0.44).isLit)
        #expect(advice(symmetry: doorway, at: 1.0 / 3).isLit, "a friend beside the door is fine too")
    }

    @Test("a doubtful measurement does not switch the advice back and forth")
    func steady() {
        var engine = GuidanceEngine()
        let friend = Figure(x: 0.5, top: 0.33, height: 0.45)
        let states = (0..<96).map { index in
            engine.update(
                SceneReading(
                    time: Double(index) / 12,
                    faces: [friend.face],
                    bodies: [friend.body],
                    symmetry: Symmetry(axis: 0.5, strength: index < 6 ? 0.9 : index.isMultiple(of: 2) ? 0.68 : 0.8)
                )
            )
        }
        #expect(states[12...].allSatisfy { $0.isAligned })
    }

    @Test("one wrong measurement changes nothing, and a mirror line that is gone is forgotten")
    func wrongMeasurements() {
        func play(_ strength: (Int) -> Double, isThere: (Int) -> Bool = { _ in true }) -> [GuidanceState] {
            var engine = GuidanceEngine()
            let friend = Figure(x: 0.44, top: 0.33, height: 0.45)
            return (0..<120).map { index in
                engine.update(
                    SceneReading(
                        time: Double(index) / 12,
                        faces: isThere(index) ? [friend.face] : [],
                        bodies: isThere(index) ? [friend.body] : [],
                        symmetry: index.isMultiple(of: 6) ? Symmetry(axis: 0.5, strength: strength(index)) : nil
                    )
                )
            }
        }
        #expect(play { $0 == 12 ? 0.95 : 0 }[12...].allSatisfy { $0.isAligned })
        #expect(play { $0 < 36 ? 0.95 : 0 }[..<36].allSatisfy { !$0.isAligned })
        #expect(!play { $0 < 36 ? 0.95 : 0 }[60...].contains { $0.reason == .thirds }, "never the other way")
        // One friend leaves the doorway, and another one comes along.
        let next = play({ $0 < 36 ? 0.95 : 0 }, isThere: { $0 < 36 || $0 > 72 })
        #expect(next[90...].allSatisfy { $0.isAligned })
    }
}
