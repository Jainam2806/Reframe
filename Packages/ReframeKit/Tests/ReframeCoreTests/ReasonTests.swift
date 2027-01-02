import Testing

@testable import ReframeCore

@Suite("Why")
struct ReasonTests {
    private func person(x: Double, y: Double, height: Double, face: Double, width: Double? = nil) -> Person {
        let wide = width ?? height * 0.36
        return Person(
            box: FrameRect(x: x - wide / 2, y: y, width: wide, height: height),
            face: FrameRect(x: x - face * 2 / 3, y: y + face * 0.35, width: face * 4 / 3, height: face)
        )
    }

    private func state(
        _ people: [Person],
        hold: DeviceHold = .portrait,
        change: (inout SceneReading) -> Void = { _ in }
    ) -> GuidanceState {
        var engine = GuidanceEngine()
        var state = GuidanceState.nothing
        for frame in 0..<30 {
            var scene = SceneReading(time: Double(frame) / 12, bodies: people.map(\.box), hold: hold)
            scene.faces = people.compactMap(\.face)
            change(&scene)
            state = engine.update(scene)
        }
        return state
    }

    @Test("feet that are missing are the reason to aim down and to step back")
    func feet() {
        let spare = state([person(x: 0.35, y: 0.3, height: 0.7, face: 0.09)])
        #expect(spare.advice?.move == .tiltDown)
        #expect(spare.reason == .feetAreCutOff)
        let tight = state([person(x: 0.35, y: 0.03, height: 0.97, face: 0.12)])
        #expect(tight.advice?.move == .stepBack)
        #expect(tight.reason == .feetAreCutOff)
    }

    @Test("a friend who is half out of the picture is the reason to make room")
    func friends() {
        let row = [0.02, 0.35, 0.65, 0.98].map { person(x: $0, y: 0.3, height: 0.6, face: 0.08) }
        let cut = row.map { person in
            let left = max(0, person.box.x)
            let box = FrameRect(
                x: left,
                y: person.box.y,
                width: min(1, person.box.maxX) - left,
                height: person.box.height
            )
            return Person(box: box, face: person.face.flatMap { $0.x < 0 || $0.maxX > 1 ? nil : $0 })
        }
        let state = state(cut, hold: .landscapeLeft)
        #expect(state.advice?.move == .stepBack)
        #expect(state.reason == .someoneIsCutOff)
    }

    @Test("somebody at the edge, somebody low and somebody without room above the head")
    func places() {
        let edge = state([person(x: 0.12, y: 0.27, height: 0.55, face: 0.07)])
        #expect(edge.advice?.move == .turnLeft)
        #expect(edge.reason == .nearTheEdge)
        let low = state([person(x: 0.35, y: 0.55, height: 0.45, face: 0.12, width: 0.4)])
        #expect(low.advice?.move == .tiltDown)
        #expect(low.reason == .muchRoomAbove)
        let high = state([person(x: 0.35, y: 0.01, height: 0.7, face: 0.09)])
        #expect(high.advice?.move == .tiltUp)
        #expect(high.reason == .littleRoomAbove)
    }

    @Test("somebody who looks out of the picture gets room, and a small thing is too small")
    func looks() {
        let friend = person(x: 0.3, y: 0.27, height: 0.58, face: 0.052, width: 0.16)
        let away = state([friend]) { scene in
            scene.turns = scene.faces.map { FaceTurn(face: $0, amount: -0.5) }
        }
        #expect(away.advice?.move == .turnLeft)
        #expect(away.reason == .roomToLookInto)
        let small = state([]) { scene in
            scene.objects = [Subject(object: FrameRect(x: 0.27, y: 0.27, width: 0.21, height: 0.21))]
        }
        #expect(small.advice?.move.isSizing == true)
        #expect(small.reason == .looksSmall)
    }

    @Test("a view on one side is the reason for the other third")
    func view() {
        for (place, move) in [(0.02, Move.turnLeft), (0.72, .turnRight)] {
            let state = state([person(x: 0.5, y: 0.35, height: 0.5, face: 0.06)]) { scene in
                scene.objects = [Subject(object: FrameRect(x: place, y: 0.2, width: 0.26, height: 0.3))]
            }
            #expect(state.advice?.move == move)
            #expect(state.reason == .roomForTheView)
        }
    }

    @Test("the top of a temple is cut off only when it is")
    func temple() {
        let friend = person(x: 1.0 / 3, y: 0.35, height: 0.5, face: 0.06)
        #expect(state([friend]) { $0.viewAbove = .top(-0.05) }.reason == .topIsCutOff)
        let inside = state([person(x: 0.12, y: 0.3, height: 0.5, face: 0.06)]) { $0.viewAbove = .top(0.03) }
        #expect(inside.reason != .topIsCutOff)
    }

    @Test("a mirror line comes before a gaze when the middle is the place")
    func mirror() {
        let state = state([person(x: 0.44, y: 0.3, height: 0.5, face: 0.06)]) { scene in
            scene.symmetry = Symmetry(axis: 0.44, strength: 0.95)
            scene.turns = scene.faces.map { FaceTurn(face: $0, amount: -0.5) }
        }
        #expect(state.advice?.move == .turnLeft)
        #expect(state.reason == .mirrorLine)
    }

    /// The reason is worked out apart from the score, so this looks for one that is not true.
    @Test("in thousands of scenes there is a reason for every advice, and it is true")
    func honest() {
        var random = SeededRandom(seed: 30)
        var seen: Set<String> = []
        for round in 0..<3_000 {
            let friends = (0..<Int.random(in: 1...3, using: &random)).map { _ in randomPerson(using: &random) }
            let turn = Double.random(in: -0.8...0.8, using: &random)
            let state = state(friends, hold: round.isMultiple(of: 3) ? .landscapeLeft : .portrait) { scene in
                if round.isMultiple(of: 2) { scene.turns = scene.faces.map { FaceTurn(face: $0, amount: turn) } }
            }
            #expect((state.advice == nil) == (state.reason == nil))
            guard let reason = state.reason, let box = state.subject, let move = state.advice?.move else { continue }
            seen.insert("\(reason)")
            #expect(isTrue(reason, of: box, move: move, turn: turn), "\(reason) \(move) \(box)")
        }
        #expect(seen.count >= 10, "\(seen)")
    }

    private func randomPerson(using random: inout SeededRandom) -> Person {
        let height = Double.random(in: 0.2...0.95, using: &random)
        let x = Double.random(in: 0.05...0.95, using: &random)
        let y = Double.random(in: 0...0.7, using: &random)
        let wide = height * 0.36
        let left = max(0, x - wide / 2)
        var friend = person(x: x, y: y, height: height, face: height * Double.random(in: 0.09...0.3, using: &random))
        friend.box = FrameRect(x: left, y: y, width: min(1, x + wide / 2) - left, height: min(height, 1 - y))
        return friend
    }

    private func isTrue(_ reason: Reason, of box: FrameRect, move: Move, turn: Double) -> Bool {
        let gaps = [box.x, box.y, 1 - box.maxX, 1 - box.maxY]
        return switch reason {
        case .feetAreCutOff: box.maxY >= 0.985
        case .isPartlyOut: gaps.contains { $0 < 0.005 }
        case .someoneIsCutOff: box.x < 0.04 || box.maxX > 0.96
        case .nearTheEdge: gaps.contains { $0 < 0.05 } || move == .tiltDown && gaps[3] < 0.1
        case .littleRoomAbove: box.y < 0.06 && move == .tiltUp
        case .muchRoomAbove: box.y > 0.12 && move == .tiltDown
        case .headIsHigh: box.y < 0.33 && move == .tiltUp
        case .littleRoom: move.isSizing && box.area > 0.2
        case .looksSmall: move.isSizing && box.width < 0.6
        case .roomToLookInto: turn < 0 ? move == .turnLeft : move == .turnRight
        case .thirds, .middle: move == .turnLeft || move == .turnRight
        case .wideGroup: box.width > 0.6 && move == .turnSideways
        default: false
        }
    }

    @Test("the words for a reason are short, and no two are the same")
    func words() {
        let lines = Reason.allCases.map(GuidanceWords.why)
        #expect(Set(lines).count == lines.count)
        for line in lines { #expect(line.count <= 28) }
    }
}
