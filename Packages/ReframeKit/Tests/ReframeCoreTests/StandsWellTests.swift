import Testing

@testable import ReframeCore

/// Pictures that an experienced photographer would take as they are. All places and sizes are made up.
@Suite("People who stand well are left alone")
struct StandsWellTests {
    private struct Look {
        var side = CameraSide.back
        var hold = DeviceHold.portrait
        var things: [FrameRect] = []
        var viewTop: Double?
        var turn: Double?
        /// Nothing stands out in every look.
        var every = 1

        func states(_ people: [Person], frames: Int = 30) -> [GuidanceState] {
            var engine = GuidanceEngine()
            return (0..<frames).map { frame in
                var scene = SceneReading(time: Double(frame) / 12, side: side, hold: hold)
                scene.faces = people.compactMap(\.face)
                scene.bodies = people.map(\.box)
                if frame.isMultiple(of: every) { scene.objects = things.map { Subject(object: $0, confidence: 0.8) } }
                if frame.isMultiple(of: 6) { scene.viewAbove = viewTop.map { .top($0) } ?? .nothing }
                if let turn, frame.isMultiple(of: 4) {
                    scene.turns = scene.faces.map { FaceTurn(face: $0, amount: turn) }
                }
                return engine.update(scene)
            }
        }

        func says(_ people: [Person]) -> GuidanceState { states(people).last ?? .nothing }
    }

    private func person(_ range: ClosedRange<Double>, top: Double, bottom: Double = 1, face: Double?) -> Person {
        let box = FrameRect(
            x: range.lowerBound,
            y: top,
            width: range.upperBound - range.lowerBound,
            height: bottom - top
        )
        return Person(
            box: box,
            face: face.map { FrameRect(x: box.centre.x - $0 * 0.6, y: top + $0 * 0.35, width: $0 * 1.2, height: $0) }
        )
    }

    @Test(
        "in front of a temple, on a path and as a small shape at sunset, in the middle or near it",
        arguments: [0.44, 0.5, 0.58]
    )
    func inTheMiddle(place: Double) {
        let friend = person(place - 0.09...place + 0.09, top: 0.42, bottom: 0.92, face: 0.05)
        #expect(Look(viewTop: 0.12).says([friend]).isAligned)
        #expect(Look().says([person(place - 0.07...place + 0.07, top: 0.5, bottom: 0.85, face: nil)]).isAligned)
        #expect(Look().says([person(place - 0.05...place + 0.05, top: 0.6, bottom: 0.85, face: nil)]).isAligned)
    }

    @Test("beside a temple, from the waist up")
    func besideTheView() {
        let temple = FrameRect(x: 0.05, y: 0.1, width: 0.32, height: 0.45)
        #expect(Look(things: [temple]).says([person(0.43...0.89, top: 0.3, face: 0.12)]).isAligned)
    }

    @Test("close to the side is still corrected")
    func stillCorrected() {
        #expect(Look().says([person(0.76...0.94, top: 0.42, bottom: 0.92, face: 0.05)]).advice?.move == .turnRight)
        #expect(Look().says([person(0.06...0.24, top: 0.42, bottom: 0.92, face: 0.05)]).advice?.move == .turnLeft)
    }

    @Test("somebody who looks out of the picture gets room, and the light waits until that is known")
    func looksOut() {
        let friend = person(0.15...0.57, top: 0.32, face: 0.13)
        let out = Look(turn: -0.6).states([friend], frames: 36)
        #expect(out.last?.reason == .roomToLookInto && !out.contains { $0.isAligned })
        #expect(Look(turn: 0.6).says([friend]).isAligned)
    }

    @Test("after something else was put right, nobody is sent to a third either", arguments: [0.42, 0.44, 0.58])
    func afterwards(place: Double) {
        let walk = Play.walk([Friend(x: place, top: 0.7, height: 0.45)])
        #expect(walk.isAligned && !walk.moves.contains { $0.isAcross }, "\(walk.moves)")
    }

    @Test("a jump in the middle keeps the light", arguments: [0.4, 0.46, 0.54])
    func jump(place: Double) {
        var engine = GuidanceEngine()
        let states = (0..<48).map { frame in
            let height = (24..<31).contains(frame) ? 0.1 : 0
            let friend = Friend(x: place, top: 0.35 - height, height: 0.55)
            return engine.update(
                SceneReading(time: Double(frame) / 12, faces: [friend.face], bodies: [friend.body], hold: .portrait)
            )
        }
        #expect(states[12...].allSatisfy { $0.isAligned })
    }

    @Test("boxes that tremble right at a limit do not put the light out", arguments: 1...8)
    func trembling(seed: UInt64) {
        for friend in [person(0.25...0.75, top: 0.066, face: 0.2), person(0.44...0.94, top: 0.3, face: 0.15)] {
            var random = SeededRandom(seed: seed)
            var engine = GuidanceEngine()
            var wasLit = false
            for frame in 0..<96 {
                var scene = SceneReading(time: Double(frame) / 12, hold: .portrait)
                scene.faces = [friend.face].compactMap { $0 }.map { Play.shaken($0, by: 0.004, &random) }
                scene.bodies = [Play.shaken(friend.box, by: 0.004, &random)]
                let isLit = engine.update(scene).isAligned
                #expect(isLit || !wasLit, "\(friend.box), \(frame)")
                wasLit = isLit
            }
        }
    }

    @Test("a portrait with a little room above the head, and not one without", arguments: [0.07, 0.09, 0.12])
    func headroom(top: Double) {
        #expect(Look().says([person(0.25...0.75, top: top, face: 0.2)]).isAligned)
        #expect(Look().says([person(0.25...0.75, top: 0.02, face: 0.2)]).advice?.move == .tiltUp)
    }

    @Test("a selfie with the eyes in the middle, and one beside a monument")
    func selfies() {
        let front = Look(side: .front)
        #expect(front.says([person(0.15...0.85, top: 0.25, face: 0.26)]).isAligned)
        #expect(front.says([0.18, 0.36, 0.54].map { person($0 - 0.14...$0 + 0.14, top: 0.27, face: 0.14) }).isAligned)
        #expect(front.says([person(0...0.56, top: 0.25, face: 0.25)]).advice?.move == .turnLeft)
        #expect(front.says([person(0.15...0.85, top: 0.5, face: 0.26)]).advice?.move == .tiltDown)
    }

    @Test("a tower keeps its top, also when it is not seen in every look, and a lamp post does not count")
    func tower() {
        let friend = person(0.27...0.73, top: 0.46, face: 0.12)
        let tower = FrameRect(x: 0.38, y: 0.06, width: 0.24, height: 0.55)
        for every in [1, 4, 12] {
            let states = Look(things: [tower], every: every).states([friend], frames: 60)
            #expect(states.last?.isAligned == true, "every \(every)")
            #expect(!states.contains { $0.advice?.move == .tiltDown }, "every \(every)")
        }
        #expect(Look().says([friend]).advice?.move == .tiltDown)
        let post = FrameRect(x: 0.46, y: 0.06, width: 0.05, height: 0.6)
        #expect(Look(things: [post]).says([friend]).advice?.move == .tiltDown)
    }

    @Test("a picture on the wall, a curtain and a box around the friend are no tower")
    func noTower() {
        let friend = person(0.27...0.73, top: 0.46, face: 0.12)
        for thing in [
            FrameRect(x: 0.4, y: 0.1, width: 0.16, height: 0.27), FrameRect(x: 0, y: 0.1, width: 0.12, height: 0.8),
            FrameRect(x: 0.2, y: 0.08, width: 0.6, height: 0.9),
        ] {
            #expect(Look(things: [thing]).says([friend]).advice?.move == .tiltDown, "\(thing)")
        }
    }

    @Test("a house in front of the mountains does not lower their top")
    func houseAndRange() {
        let friend = person(0.27...0.73, top: 0.46, face: 0.12)
        let house = FrameRect(x: 0.38, y: 0.28, width: 0.24, height: 0.45)
        for every in [1, 3, 4] {
            let states = Look(things: [house], viewTop: 0.08, every: every).states([friend], frames: 60)
            #expect(!states.contains { $0.advice != nil } && states.last?.isAligned == true, "every \(every)")
        }
    }

    @Test("sitting on the ground is whole")
    func sitting() {
        #expect(Look().says([person(0.23...0.77, top: 0.4, bottom: 0.9, face: 0.5 / 5.2)]).isAligned)
    }

    @Test("a row in front of a temple stays upright")
    func row() {
        let friends = (0..<5).map {
            person(Double($0) * 0.18 + 0.06...Double($0) * 0.18 + 0.2, top: 0.5, bottom: 0.92, face: 0.042)
        }
        #expect(!Look(viewTop: 0.1).states(friends).dropFirst().contains { $0.advice?.move == .turnSideways })
        #expect(Look().says(friends).advice?.move == .turnSideways)
    }
}
