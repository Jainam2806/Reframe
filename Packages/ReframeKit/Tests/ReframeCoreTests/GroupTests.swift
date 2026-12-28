import Foundation
import Testing

@testable import ReframeCore

@Suite("Groups of friends")
struct GroupTests {
    @Test(
        "a group is not lined up while the outer two are cut in half",
        arguments: [DeviceHold.portrait, .landscapeLeft]
    )
    func groupFits(hold: DeviceHold) {
        let height = hold.isLandscape ? 0.6 : 0.5
        let friends = [0.0, 0.25, 0.5, 0.75, 1.0].map {
            Friend(x: $0, top: 0.3, height: height, isLandscape: hold.isLandscape)
        }
        let walk = Play.walk(friends, hold: hold)
        #expect(walk.moves.contains(.stepBack))
        #expect(!walk.wasLitTooEarly)
        #expect(walk.isAligned)
        #expect(walk.friends.allSatisfy { $0.isWhole })
    }

    @Test("one friend cut in half at one side counts too, when the group fills the rest", arguments: [false, true])
    func cutAtOneSide(isMirrored: Bool) {
        let friends = [0.0, 0.29, 0.58, 0.87].map { Friend(x: isMirrored ? 1 - $0 : $0, top: 0.3, height: 0.5) }
        let walk = Play.walk(friends)
        #expect(!walk.wasLitTooEarly)
        #expect(walk.isAligned)
        #expect(walk.friends.allSatisfy { $0.isWhole })
    }

    @Test("a selfie with the outer two cut off asks to hold the phone further away, and gives in when it cannot be")
    func groupSelfie() {
        let friends = [0.02, 0.5, 0.98].map { Friend(x: $0, top: 0.3, height: 1.4) }
        var engine = GuidanceEngine()
        let states = (0..<100).map { index in
            engine.update(
                SceneReading(
                    time: Double(index) / 12,
                    side: .front,
                    faces: [friends[1].face],
                    bodies: friends.map(\.body.clipped)
                )
            )
        }
        #expect(states[36].advice?.move == .stepBack)
        #expect(states.last?.advice?.move != .stepBack)

        let state = Play.walk(friends, side: .front, seconds: 1).states.last
        #expect(state?.isAligned == false)
        #expect(state?.advice?.move == .stepBack)
        #expect(state?.advice.map { GuidanceWords.caption(for: $0, side: .front) } == "Phone further away")
    }

    @Test("two friends close together may lose a shoulder")
    func closeCouple() {
        let couple = [
            Person(
                box: FrameRect(x: 0, y: 0.2, width: 0.52, height: 0.8),
                face: FrameRect(x: 0.16, y: 0.3, width: 0.2, height: 0.15)
            ),
            Person(
                box: FrameRect(x: 0.48, y: 0.2, width: 0.52, height: 0.8),
                face: FrameRect(x: 0.6, y: 0.3, width: 0.2, height: 0.15)
            ),
        ]
        #expect(!Subject(people: couple).losesPeople(margin: 0.02))
        #expect(!Subject(people: [couple[0]]).losesPeople(margin: 0.02))
        let fromBehind = couple.map { Person(box: $0.box) }
        #expect(!Subject(people: fromBehind).losesPeople(margin: 0.02))
    }

    @Test("a long row in an upright picture is told once to turn the phone")
    func longRow() {
        let row = (0..<6).map { Friend(x: 0.08 + Double($0) * 0.168, top: 0.4, height: 0.3) }
        let upright = Play.walk(row)
        #expect(upright.moves.first == .turnSideways)
        #expect(upright.moves.filter { $0 == .turnSideways }.count == 1, "\(upright.moves)")
        #expect(upright.isAligned, "whoever stays upright gets the usual help")
        let seconds = upright.states.filter { $0.advice?.move == .turnSideways }.count / 12
        #expect((3...4).contains(seconds))

        #expect(!Play.walk(row, hold: .landscapeLeft).moves.contains(.turnSideways))
        #expect(!Play.walk(Array(row.prefix(2))).moves.contains(.turnSideways))

        // Right at the limits it stays or goes, and does not tremble.
        let onTheLimit = (0..<5).map { Friend(x: 0.12 + Double($0) * 0.19, top: 0.3, height: 0.44) }
        #expect(Play.walk(onTheLimit).moves.filter { $0 == .turnSideways }.count <= 1)
    }

    @Test(
        "the light stays on while friends jump, together or one after another, high or low",
        arguments: [(0.13, 0.0), (0.09, 0.0), (0.13, 0.1)],
        [8.0, 12, 15]
    )
    func jump(jump: (height: Double, delay: Double), rate: Double) {
        var engine = GuidanceEngine()
        var random = SeededRandom(seed: 9)
        var isLit: [Bool] = []
        for index in 0..<Int(rate * 12) {
            let time = Double(index) / rate
            let friends = (0..<4).map { friend in
                let phase = (time - Double(friend) * jump.delay).truncatingRemainder(dividingBy: 2.5) - 1.5
                let height = (0...0.6).contains(phase) ? jump.height * (1 - pow((phase - 0.3) / 0.3, 2)) : 0
                return Friend(x: 0.26 + Double(friend) * 0.16, top: 0.31 - height, height: 0.45)
            }
            let state = engine.update(
                SceneReading(
                    time: time,
                    faces: friends.map(\.face),
                    bodies: friends.map { Play.shaken($0.body, by: 0.003, &random) }
                )
            )
            isLit.append(state.isAligned)
        }
        let first = isLit.firstIndex(of: true) ?? isLit.count
        #expect(Double(first) < rate)
        #expect(isLit[first...].allSatisfy { $0 })
    }

    @Test("moving the phone aside is no jump")
    func swing() {
        var engine = GuidanceEngine()
        var states: [GuidanceState] = []
        for index in 0..<16 {
            let shift = index < 12 ? 0 : Double(index - 11) * 0.05
            let friends = [0.4, 0.6].map { Friend(x: $0 - shift, top: 0.31 - shift, height: 0.45) }
            states.append(
                engine.update(
                    SceneReading(time: Double(index) / 12, faces: friends.map(\.face), bodies: friends.map(\.body))
                )
            )
        }
        #expect(states[11].isAligned)
        #expect(states[15].isAligned == false)
    }

    @Test("pointing the phone down for longer than a jump puts the light out")
    func notAJump() {
        var engine = GuidanceEngine()
        var states: [GuidanceState] = []
        for index in 0..<48 {
            let time = Double(index) / 12
            let shift = time < 1 ? 0 : 0.15
            let friends = [0.4, 0.6].map { Friend(x: $0, top: 0.31 - shift, height: 0.45) }
            states.append(
                engine.update(SceneReading(time: time, faces: friends.map(\.face), bodies: friends.map(\.body)))
            )
        }
        #expect(states[11].isAligned)
        #expect(states.last?.isAligned == false)
        #expect(states.last?.advice?.move == .tiltUp)
    }

    @Test("waiting for room ends, also when people are missed now and then, and starts over later")
    func givingIn() {
        let row = [0.0, 0.25, 0.5, 0.75, 1.0].map { Friend(x: $0, top: 0.3, height: 0.5) }
        let whole = [0.2, 0.35, 0.5, 0.65, 0.8].map { Friend(x: $0, top: 0.3, height: 0.5) }
        var engine = GuidanceEngine()
        var isLit: [Bool] = []
        for index in 0..<(12 * 45) {
            let time = Double(index) / 12
            let isMissed = time < 15 && time.truncatingRemainder(dividingBy: 5) > 3.8
            let friends = isMissed ? [] : time < 15 || time > 30 ? row : whole
            let state = engine.update(
                SceneReading(
                    time: time,
                    faces: friends.map(\.face).filter { $0.x > 0 && $0.maxX < 1 },
                    bodies: friends.map(\.body.clipped)
                )
            )
            isLit.append(state.isAligned)
        }
        #expect(!isLit[..<(12 * 7)].contains(true))
        #expect(isLit[(12 * 10)..<(12 * 15)].contains(true), "there is no more room to be had")
        #expect(!isLit[(12 * 33)..<(12 * 37)].contains(true), "another time it asks again")
        #expect(isLit.last == true)
    }
}
