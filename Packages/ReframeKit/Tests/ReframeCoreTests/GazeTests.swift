import Foundation
import Testing

@testable import ReframeCore

@Suite("Room to look into")
struct GazeTests {
    /// Eyes and nose of a head that is turned and tilted, seen from the front.
    private func turn(by degrees: Double, tilt: Double = 0) -> Double? {
        let (yaw, roll) = (degrees * .pi / 180, tilt * .pi / 180)
        func seen(_ across: Double, _ down: Double, _ ahead: Double) -> FramePoint {
            let x = across * cos(yaw) + ahead * sin(yaw)
            return FramePoint(
                x: 500 + 80 * (x * cos(roll) - down * sin(roll)),
                y: 500 + 80 * (x * sin(roll) + down * cos(roll))
            )
        }
        let eyes = [-0.5, 0.5].map { middle in [-0.12, 0, 0.12].map { seen(middle + $0, 0, 0) } }
        let nose = [-0.15, 0, 0.15].map { seen($0, 0.6, $0 == 0 ? 0.6 : 0.4) }
        return FaceTurn.amount(eyes: eyes, nose: nose)
    }

    @Test("a turned head points to its side, and a tilted one does not", arguments: [-20.0, 0, 20])
    func measures(tilt: Double) throws {
        let straight = try #require(turn(by: 0, tilt: tilt))
        #expect(abs(straight) < 0.02)
        for degrees in [35.0, 60] {
            let (right, left) = (
                try #require(turn(by: degrees, tilt: tilt)), try #require(turn(by: -degrees, tilt: tilt))
            )
            #expect(right > 0.25)
            #expect(left < -0.25)
        }
        let little = try #require(turn(by: 12, tilt: tilt))
        #expect(abs(little) < 0.15)
    }

    @Test("nothing is measured without two eyes and a nose")
    func missing() {
        let dot = [FramePoint(x: 1, y: 1)]
        #expect(FaceTurn.amount(eyes: [dot], nose: dot) == nil)
        #expect(FaceTurn.amount(eyes: [dot, dot], nose: dot) == nil)
        #expect(FaceTurn.amount(eyes: [dot, [FramePoint(x: 3, y: 1)]], nose: []) == nil)
    }

    private struct Friend {
        var x: Double
        var turn: Double

        func person(moved way: Double) -> Person {
            Person(
                box: FrameRect(x: x + way - 0.08, y: 0.27, width: 0.16, height: 0.58),
                face: FrameRect(x: x + way - 0.035, y: 0.3, width: 0.07, height: 0.052)
            )
        }
    }

    /// Plays a hand that follows the advice. Returns the states and where the first friend ends up.
    private func play(
        _ friends: [Friend],
        seconds: Double = 8,
        side: CameraSide = .back,
        turn: (Double, Friend) -> Double = { $1.turn }
    ) -> (states: [GuidanceState], place: Double) {
        var engine = GuidanceEngine()
        var moved = 0.0
        var states: [GuidanceState] = []
        for frame in 0..<Int(seconds * 12) {
            let time = Double(frame) / 12
            let people = friends.map { $0.person(moved: moved) }
            var scene = SceneReading(time: time, side: side, bodies: people.map(\.box), hold: .portrait)
            scene.faces = people.compactMap(\.face)
            if frame.isMultiple(of: 4) {
                scene.turns = zip(friends, people).compactMap { friend, person in
                    person.face.map { FaceTurn(face: $0, amount: turn(time, friend)) }
                }
            }
            let state = engine.update(scene)
            if state.advice?.move == .turnRight { moved -= 0.006 }
            if state.advice?.move == .turnLeft { moved += 0.006 }
            states.append(state)
        }
        return (states, friends[0].x + moved)
    }

    @Test("a friend at the left who looks out of the picture gets room, and one who looks into it stays")
    func room() {
        let out = play([Friend(x: 0.3, turn: -0.5)])
        #expect(out.place > 0.44)
        #expect(out.states.last?.isAligned == true)
        #expect(play([Friend(x: 0.3, turn: 0.5)]).place == 0.3)
        #expect(play([Friend(x: 0.3, turn: 0)]).place == 0.3)
        // The same at the other side.
        #expect(play([Friend(x: 0.7, turn: 0.5)]).place < 0.56)
        #expect(play([Friend(x: 0.7, turn: -0.5)]).place == 0.7)
    }

    @Test("somebody near the middle who looks left goes to the right, and the other way round")
    func sides() {
        #expect(play([Friend(x: 0.41, turn: -0.5)]).place > 0.41)
        #expect(play([Friend(x: 0.59, turn: 0.5)]).place < 0.59)
    }

    @Test("a glance changes nothing, and neither does looking around once the light is on")
    func glances() {
        let glance = play([Friend(x: 0.3, turn: 0)]) { time, _ in (0.4...1.1).contains(time) ? -0.6 : 0 }
        #expect(glance.place == 0.3)
        let later = play([Friend(x: 0.3, turn: 0)]) { time, _ in time > 2 ? -0.6 : 0 }
        #expect(later.states.suffix(60).allSatisfy { $0.isAligned })
    }

    @Test("friends who look at each other, a crowd nobody can read, and selfies stay as they are")
    func groups() {
        let apart = play([Friend(x: 0.25, turn: 0), Friend(x: 0.42, turn: 0)]).place
        #expect(play([Friend(x: 0.25, turn: 0.6), Friend(x: 0.42, turn: -0.6)]).place == apart)
        #expect(play([Friend(x: 0.3, turn: -0.6)], side: .front).states.last?.frame.map { abs($0.x) < 0.35 } == true)
        let front = play([Friend(x: 0.5, turn: -0.6)], side: .front)
        #expect(front.place == 0.5)
    }

    private func changes(in states: [GuidanceState]) -> Int {
        let moves = states.compactMap { $0.advice?.move }
        return zip(moves, moves.dropFirst()).filter { $0 != $1 }.count
    }

    @Test("somebody who keeps looking around still gets the light, and advice that keeps its mind")
    func restless() throws {
        for period in [0.7, 0.8, 1.3, 2, 3] {
            for start in [0.3, 0.34, 0.42, 0.5, 0.66] {
                for other in [0, 0.5] {
                    let played = play([Friend(x: start, turn: 0)], seconds: 14) { time, _ in
                        Int(time / period).isMultiple(of: 2) ? -0.5 : other
                    }
                    let first = try #require(played.states.firstIndex { $0.isAligned }, "\(period) from \(start)")
                    // The hand needs five seconds from one third to the other.
                    #expect(first < 12 * 7, "\(period) from \(start)")
                    #expect(changes(in: Array(played.states[..<first])) <= 1, "\(period) from \(start)")
                }
            }
        }
    }

    @Test("whoever looks away from the start is never sent the wrong way first", arguments: [0.42, 0.45, 0.5])
    func firstWord(start: Double) {
        let moves = play([Friend(x: start, turn: -0.5)]).states.compactMap { $0.advice?.move }
        #expect(moves.contains(.turnLeft))
        #expect(!moves.contains(.turnRight))
    }

    @Test("someone too large for the thirds does not wait for a gaze")
    func large() throws {
        var engine = GuidanceEngine()
        let box = FrameRect(x: 0.2, y: 0.12, width: 0.6, height: 0.88)
        let face = FrameRect(x: 0.4, y: 0.24, width: 0.2, height: 0.15)
        let first = (0..<24).first { frame in
            var scene = SceneReading(time: Double(frame) / 12, faces: [face], bodies: [box])
            scene.turns = [FaceTurn(face: face, amount: -0.5)]
            return engine.update(scene).isAligned
        }
        #expect(try #require(first) < 8)
    }

    @Test("the side never swings back and forth")
    func calm() {
        for start in stride(from: 0.2, through: 0.8, by: 0.05) {
            for turn in [-0.6, -0.2, 0.2, 0.6] {
                #expect(changes(in: play([Friend(x: start, turn: turn)]).states) <= 1, "from \(start), turned \(turn)")
            }
        }
    }
}
