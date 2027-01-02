import Testing

@testable import ReframeCore

@Suite("Wide views")
struct WideViewTests {
    @Test("a tiny friend in a wide view goes to a third, and nobody has to come closer", arguments: [false, true])
    func tinyFriend(hasMountain: Bool) {
        let mountain = Subject(object: FrameRect(x: 0.05, y: 0.2, width: 0.9, height: 0.4), confidence: 0.8)
        let walk = Play.walk(
            [Friend(x: 0.88, top: 0.62, height: 0.1)],
            objects: hasMountain ? [mountain] : []
        )
        #expect(walk.isAligned)
        #expect(walk.moves.allSatisfy { !$0.isSizing }, "\(walk.moves)")
        let place = walk.friends[0].body.centre.x
        #expect(abs(place - 1.0 / 3) < 0.05 || abs(place - 2.0 / 3) < 0.05, "\(place)")
    }

    @Test("a tiny stranger who walks by changes nothing")
    func tinyStranger() {
        let states = Play.watch(seconds: 8) { time, random in
            let place = -0.1 + time * 0.16
            let stranger = FrameRect(x: place, y: 0.7, width: 0.03, height: 0.08)
            return SceneReading(
                time: time,
                bodies: (0...0.97).contains(place) ? [Play.shaken(stranger, by: 0.002, &random)] : []
            )
        }
        #expect(states.allSatisfy { $0.saysNothing })
    }

    @Test("a landmark keeps the guidance when tiny people stand near it")
    func tinyPeopleAndLandmark() {
        let tower = FrameRect(x: 0.3, y: 0.2, width: 0.35, height: 0.6)
        let states = Play.watch(seconds: 6) { time, random in
            SceneReading(
                time: time,
                bodies: [FrameRect(x: 0.85, y: 0.75, width: 0.03, height: 0.06)],
                objects: [Subject(object: Play.shaken(tower, by: 0.004, &random), confidence: 0.9)]
            )
        }
        #expect(states.allSatisfy { ($0.subject?.height ?? 1) > 0.5 })
    }

    @Test("a small crowd in the distance is not a friend, also when some of them are missed")
    func tinyCrowd() {
        let states = Play.watch(seconds: 15) { time, random in
            let crowd = [0.2, 0.5, 0.65, 0.8].map { FrameRect(x: $0, y: 0.7, width: 0.03, height: 0.08) }
            return SceneReading(
                time: time,
                bodies: crowd.filter { _ in Double.random(in: 0...1, using: &random) > 0.3 }
            )
        }
        #expect(states.allSatisfy { $0.saysNothing })
    }

    @Test("a tiny friend keeps the guidance while somebody walks by in the distance")
    func tinyFriendAndPasserBy() {
        let friends = [0.3, 0.37].map { FrameRect(x: $0, y: 0.6, width: 0.04, height: 0.1) }
        let states = Play.watch(seconds: 10) { time, random in
            let place = (time - 4) * 0.2
            let stranger = FrameRect(x: place, y: 0.7, width: 0.03, height: 0.08)
            return SceneReading(
                time: time,
                bodies: (friends + ((0...0.97).contains(place) ? [stranger] : []))
                    .map { Play.shaken($0, by: 0.002, &random) }
            )
        }
        #expect(states[36...].allSatisfy { $0.isAligned }, "\(Play.story(states))")
    }

    @Test("a tapped tiny friend stays chosen when somebody larger comes")
    func tappedTinyFriend() {
        let friend = FrameRect(x: 0.3, y: 0.6, width: 0.04, height: 0.1)
        let stranger = FrameRect(x: 0.7, y: 0.5, width: 0.08, height: 0.2)
        var engine = GuidanceEngine()
        engine.choose(at: friend.centre)
        let states = (0..<120).map { index in
            engine.update(
                SceneReading(
                    time: Double(index) / 12,
                    bodies: index > 36 ? [friend, stranger] : [friend],
                    tracked: friend
                )
            )
        }
        #expect(states.allSatisfy { $0.isChosen && $0.subject.map { $0.centre.x < 0.4 } ?? false })
    }

    @Test("a tap on a tiny friend means the friend and not the mountain behind them")
    func tappedInFrontOfTheMountain() {
        let friend = FrameRect(x: 0.45, y: 0.6, width: 0.04, height: 0.1)
        let mountain = FrameRect(x: 0.2, y: 0.3, width: 0.6, height: 0.6)
        var engine = GuidanceEngine()
        engine.choose(at: friend.centre, isAnything: false)
        _ = engine.update(SceneReading(time: 0, bodies: [friend], objects: [Subject(object: mountain)]))
        guard case .start(let box) = engine.takeOrder() else {
            Issue.record("nothing to follow")
            return
        }
        #expect(box.overlap(with: friend) > 0.99)
    }

    @Test("something as wide as the picture gets no advice, until it is tapped")
    func widerThanThePicture() {
        let range = Subject(object: FrameRect(x: 0.02, y: 0.3, width: 0.95, height: 0.3), confidence: 0.9)
        #expect(Play.walk([], objects: [range]).states.allSatisfy { $0.saysNothing })

        var engine = GuidanceEngine()
        engine.choose(at: FramePoint(x: 0.5, y: 0.4))
        let state = engine.update(SceneReading(time: 0, objects: [range], tracked: range.box))
        #expect(state.subject != nil)
    }
}
