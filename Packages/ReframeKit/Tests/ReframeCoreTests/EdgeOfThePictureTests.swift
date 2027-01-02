import Testing

@testable import ReframeCore

/// Half a person at the side of the picture: with the others, or walking by.
@Suite("Who is at the edge")
struct EdgeOfThePictureTests {
    private let friend = Friend(x: 0.36, top: 0.38, height: 0.5)
    private let half = FrameRect(x: 0.84, y: 0.38, width: 0.16, height: 0.5)

    /// - Parameter change: The faces and bodies at this second.
    private func watch(
        seconds: Double = 12,
        shake: Double = 0.004,
        seed: UInt64 = 1,
        _ look: (Double) -> (faces: [FrameRect], bodies: [FrameRect])
    ) -> [GuidanceState] {
        var engine = GuidanceEngine()
        var random = SeededRandom(seed: seed)
        return (0..<Int(seconds * 10)).map { index in
            let time = Double(index) / 10
            let (faces, bodies) = look(time)
            let shaken = bodies.map { Play.shaken($0, by: shake, &random) }
            return engine.update(SceneReading(time: time, faces: faces, bodies: shaken, hold: .portrait))
        }
    }

    @Test("half a stranger is not with them, and it says so once everything else is right", arguments: 1...5)
    func passerBy(seed: UInt64) {
        for end in [0.992, 1.0] {
            let bodies = [friend.body, FrameRect(x: 0.84, y: 0.38, width: end - 0.84, height: 0.5)]
            let states = watch(seed: seed) { _ in ([friend.face], bodies) }
            #expect(states.allSatisfy { $0.people == 1 && $0.advice == nil })
            let said = states.first { $0.hint == .passerBy }
            #expect(said.map(GuidanceWords.beside) == "Someone at the edge: let them pass")
            // Somebody who only walks through is gone before that.
            #expect(states.prefix(14).allSatisfy { $0.hint == nil })
        }
        #expect(watch { _ in ([friend.face], [friend.body]) }.allSatisfy { $0.hint == nil })
    }

    @Test("a friend whose face is missed at first, or who looks away for long, keeps the picture")
    func missedFace() {
        let late = watch { time in (time < 0.2 ? [] : [friend.face], [friend.body, half]) }
        #expect(late.suffix(100).allSatisfy { $0.people == 1 && $0.advice == nil })
        let away = watch { time in ((4...7).contains(time) ? [] : [friend.face], [friend.body, half]) }
        #expect(away.allSatisfy { $0.people == 1 && $0.advice == nil })
    }

    @Test(
        "a large stranger who is there first does not leave the friend without a word",
        arguments: [0.3, 0.36, 0.42, 0.5]
    )
    func largeStranger(height: Double) {
        let small = Friend(x: 0.36, top: 0.92 - height, height: height)
        let large = FrameRect(x: 0.72, y: 0.15, width: 0.28, height: 0.85)
        let states = watch(shake: 0.002) { _ in ([small.face], [small.body, large]) }
        #expect(states.last?.people == 1)
        #expect(states.last?.isAligned == true)
    }

    @Test("a friend at the edge who shows their face comes in, and is never told to pass")
    func friendAtTheEdge() {
        let second = Friend(x: 0.9, top: 0.38, height: 0.5)
        let states = watch { time in
            time < 3
                ? ([friend.face], [friend.body]) : ([friend.face, second.face], [friend.body, second.body.clipped])
        }
        #expect(states.allSatisfy { $0.hint != .passerBy })
        #expect(states.last?.people == 2)
    }

    @Test("whoever stands next to somebody in the picture is with them, whether they show a face or not")
    func closeToAFriend() {
        let other = Friend(x: 0.66, top: 0.38, height: 0.5)
        let states = watch { _ in ([friend.face], [friend.body, other.body, half]) }
        #expect(states.last?.people == 3)
        #expect(states.allSatisfy { $0.hint != .passerBy })
    }

    @Test("somebody who was whole in the picture once is no stranger at its edge")
    func movedToTheEdge() {
        let second = Friend(x: 0.8, top: 0.38, height: 0.5).body
        let states = watch { time in
            var body = second
            if time > 4 { body.x += min(0.1, (time - 4) * 0.05) }
            return ([friend.face], [friend.body, body.clipped])
        }
        #expect(states.last?.people == 2)
    }

    @Test("somebody who crosses between them, or a tiny figure there, does not bring the stranger in")
    func between() {
        let crossing = watch(seconds: 14) { time in
            let walker = Friend(x: -0.1 + (time - 4) * 0.2, top: 0.4, height: 0.45).body.clipped
            return ([friend.face], [friend.body, half] + (time > 4 && walker.width > 0.02 ? [walker] : []))
        }
        #expect(crossing.allSatisfy { $0.people == 1 && $0.advice == nil })
        let tiny = FrameRect(x: 0.72, y: 0.45, width: 0.03, height: 0.08)
        #expect(watch { _ in ([friend.face], [friend.body, half, tiny]) }.allSatisfy { $0.people == 1 })
    }

    @Test("friends with their backs to the camera stay together when a tourist behind them shows a face")
    func backs() {
        let tourist = Friend(x: 0.55, top: 0.4, height: 0.2)
        let states = watch(seconds: 16) { time in
            let isThere = Int(time / 2) % 2 == 1
            return (isThere ? [tourist.face] : [], [friend.body, half] + (isThere ? [tourist.body] : []))
        }
        #expect(states.allSatisfy { $0.people == 2 && $0.hint != .passerBy })
    }

    @Test("a large friend from behind at the edge is not given up for a tourist in the distance")
    func largeFriend() {
        let tourist = Friend(x: 0.3, top: 0.4, height: 0.2)
        let large = FrameRect(x: 0.76, y: 0.2, width: 0.24, height: 0.75)
        for start in [0.0, 4] {
            let states = watch { time in
                time < start ? ([], [large]) : ([tourist.face], [tourist.body, large])
            }
            #expect(states.suffix(110).allSatisfy { $0.hint != .passerBy && $0.advice?.move == .turnRight })
        }
    }

    @Test("a friend from behind who is whole in the picture, close to its edge", arguments: [0.975, 0.985])
    func fromBehind(end: Double) {
        let body = FrameRect(x: end - 0.187, y: 0.38, width: 0.187, height: 0.5)
        let states = watch(shake: 0.002) { _ in ([friend.face], [friend.body, body]) }
        #expect(states.allSatisfy { $0.people == 2 && $0.hint != .passerBy })
    }

    @Test("a stranger whose box trembles at the edge stays one", arguments: 1...5)
    func trembling(seed: UInt64) {
        let body = FrameRect(x: 0.84, y: 0.38, width: 0.152, height: 0.5)
        let states = watch(shake: 0.01, seed: seed) { _ in ([friend.face], [friend.body, body]) }
        #expect(states.suffix(100).allSatisfy { $0.people == 1 })
    }

    @Test("a friend who was whole and showed a face is no stranger after a second out of sight")
    func lostFromSight() {
        let inside = Friend(x: 0.8, top: 0.38, height: 0.5)
        let states = watch(seconds: 14) { time in
            var body = inside.body
            if time > 4 { body.x += min(0.1, (time - 4) * 0.05) }
            let faces = time < 3 ? [friend.face, inside.face] : [friend.face]
            return (faces, time > 7 && time < 8 ? [friend.body] : [friend.body, body.clipped])
        }
        #expect(states.allSatisfy { $0.hint != .passerBy })
        #expect(states.last?.people == 2)
    }

    @Test("half an arm's length apart is together, however close the camera is")
    func closeUp() {
        let near = Friend(x: 0.33, top: 0.12, height: 0.8)
        let other = FrameRect(x: 0.72, y: 0.12, width: 0.28, height: 0.8)
        #expect(watch { _ in ([near.face], [near.body, other]) }.allSatisfy { $0.hint != .passerBy })
    }

    @Test("a stranger who leans in and out does not come and go")
    func leaning() {
        let near = Friend(x: 0.58, top: 0.38, height: 0.5)
        let states = watch(seconds: 16, shake: 0) { time in
            let x = Int(time).isMultiple(of: 2) ? 0.8 : 0.87
            return ([near.face], [near.body, FrameRect(x: x, y: 0.38, width: 1 - x, height: 0.5)])
        }
        #expect(Set(states.suffix(120).map(\.people)).count == 1)
    }

    @Test("while somebody is tapped, nobody else is mentioned")
    func tapped() {
        var engine = GuidanceEngine()
        let states = (0..<120).map { index in
            if index == 5 { engine.choose(at: FramePoint(x: 0.36, y: 0.6)) }
            let time = Double(index) / 10
            return engine.update(
                SceneReading(time: time, faces: [friend.face], bodies: [friend.body, half], hold: .portrait)
            )
        }
        #expect(states.allSatisfy { $0.hint != .passerBy })
    }

    @Test("after a look at a photo a friend is still a friend, and a stranger is not mentioned again")
    func afterAPhoto() {
        var engine = GuidanceEngine()
        func watch(_ seconds: Range<Int>, _ faces: [FrameRect], _ bodies: [FrameRect]) -> [GuidanceState] {
            (seconds.lowerBound * 10..<seconds.upperBound * 10).map {
                engine.update(SceneReading(time: Double($0) / 10, faces: faces, bodies: bodies, hold: .portrait))
            }
        }
        #expect(watch(0..<12, [friend.face], [friend.body, half]).contains { $0.hint == .passerBy })
        engine.pause()
        #expect(watch(20..<30, [friend.face], [friend.body, half]).allSatisfy { $0.hint == nil && $0.people != 2 })

        engine = GuidanceEngine()
        let second = Friend(x: 0.9, top: 0.38, height: 0.5)
        _ = watch(0..<4, [friend.face, second.face], [friend.body, second.body.clipped])
        engine.pause()
        let back = watch(10..<16, [friend.face], [friend.body, second.body.clipped])
        #expect(back.last?.people == 2)
        #expect(back.allSatisfy { $0.hint != .passerBy })
    }
}
