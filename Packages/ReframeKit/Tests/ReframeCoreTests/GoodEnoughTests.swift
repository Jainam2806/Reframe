import Testing

@testable import ReframeCore

/// The rules that keep Reframe quiet when a picture is fine. All places and sizes are made up.
@Suite("Pictures that are fine are left alone")
struct GoodEnoughTests {
    /// What it says after two seconds with these people in the picture.
    private func look(
        at people: [Person],
        viewTop: Double? = nil,
        hold: DeviceHold = .portrait,
        side: CameraSide = .back
    ) -> GuidanceState {
        var engine = GuidanceEngine()
        var state = GuidanceState.nothing
        for frame in 0..<24 {
            var scene = SceneReading(time: Double(frame) / 12, side: side, hold: hold)
            scene.faces = people.compactMap(\.face)
            scene.bodies = people.map(\.box)
            if frame.isMultiple(of: 6) { scene.viewAbove = viewTop.map { .top($0) } ?? .nothing }
            state = engine.update(scene)
        }
        return state
    }

    /// - Parameter shown: How many face heights of them are in the picture.
    private func person(x: Double, top: Double, face: Double, shown: Double, width: Double = 2.6) -> Person {
        let wide = face / 0.75
        return Person(
            box: FrameRect(
                x: x - wide * width / 2,
                y: top,
                width: wide * width,
                height: min(1 - top, face * shown)
            ),
            face: FrameRect(x: x - wide / 2, y: top + face * 0.35, width: wide, height: face)
        )
    }

    @Test("a friend a little off the line gets no orders", arguments: [-0.06, 0, 0.06], [-0.05, 0, 0.05])
    func aLittleOff(across: Double, down: Double) {
        // Half of them in the middle of the picture, eyes on the upper third.
        let friend = person(x: 0.5 + across, top: 0.22 + down, face: 0.16, shown: 9)
        #expect(look(at: [friend]).isAligned)
    }

    @Test("the head at the edge is no matter of taste")
    func headAtTheEdge() {
        #expect(look(at: [person(x: 0.5, top: 0.01, face: 0.24, shown: 9)]).advice?.move == .tiltUp)
    }

    @Test("once a move has begun, it goes on until the picture is right")
    func finishesAMove() {
        var engine = GuidanceEngine()
        var middle = 0.8
        var states: [GuidanceState] = []
        for frame in 0..<60 {
            let box = FrameRect(centre: FramePoint(x: middle, y: 1.0 / 3), width: 0.3, height: 0.3)
            let state = engine.update(SceneReading(time: Double(frame) / 12, objects: [Subject(object: box)]))
            if state.advice?.move == .turnRight { middle -= 0.005 }
            if state.advice?.move == .turnLeft { middle += 0.005 }
            states.append(state)
        }
        #expect(states.last?.isAligned == true)
        #expect(abs(middle - 2.0 / 3) < 0.03)
    }

    @Test("somebody low in front of a temple stays low, and the temple keeps its top")
    func temple() {
        let friend = person(x: 0.5, top: 0.62, face: 0.07, shown: 5.4)
        #expect(look(at: [friend]).advice?.move == .tiltDown, "an empty wall above them")
        #expect(look(at: [friend], viewTop: 0.05).isAligned)
        // With a lot of sky above the roof there is room to aim down, and not further.
        let state = look(at: [friend], viewTop: 0.3)
        #expect(state.advice?.move == .tiltDown)
        #expect(state.frame.map { abs($0.y - 0.23) < 0.01 } == true)
    }

    @Test("the temple is not forgotten when its top gets close to the edge or is missed for a while")
    func templeStays() {
        let friend = person(x: 0.5, top: 0.6, face: 0.07, shown: 5.4)
        for (drift, seen) in [(0.03, 24), (0.0, 12), (0.06, 24)] {
            var engine = GuidanceEngine()
            var states: [GuidanceState] = []
            for frame in 0..<120 {
                let shift = -drift * min(1, Double(max(0, frame - 24)) / 12)
                func moved(_ box: FrameRect) -> FrameRect {
                    FrameRect(x: box.x, y: box.y + shift, width: box.width, height: min(box.height, 1 - box.y - shift))
                }
                var scene = SceneReading(time: Double(frame) / 12, bodies: [moved(friend.box)], hold: .portrait)
                scene.faces = [friend.face].compactMap { $0 }.map(moved)
                if frame.isMultiple(of: 6) { scene.viewAbove = frame < seen ? .top(0.06 + shift) : .nothing }
                states.append(engine.update(scene))
            }
            let soon = states.prefix(24 + 34)
            #expect(!soon.contains { $0.advice?.move == .tiltDown }, "drift \(drift)")
            if drift > 0 { #expect(!states.contains { $0.advice?.move == .tiltDown }, "drift \(drift)") }
            if drift == 0.06 { #expect(states.last?.advice?.move == .tiltUp || states.last?.isAligned == true) }
        }
    }

    @Test("a friend who is half out at one side is not good enough", arguments: [0.88, 0.92])
    func halfOut(end: Double) {
        let left = Person(box: FrameRect(x: 0, y: 0.25, width: 0.2, height: 0.75))
        let right = person(x: end - 0.2, top: 0.24, face: 0.115, shown: 6.2)
        #expect(look(at: [left, right]).advice?.move == .turnLeft)
    }

    @Test("a jump keeps a light that was only good enough")
    func jump() {
        var engine = GuidanceEngine()
        var states: [GuidanceState] = []
        for frame in 0..<36 {
            let height = frame > 24 && frame < 31 ? 0.13 : 0
            let friend = person(x: 0.61, top: 0.24 - height, face: 0.065, shown: 9.6)
            var scene = SceneReading(time: Double(frame) / 12, bodies: [friend.box], hold: .portrait)
            scene.faces = [friend.face].compactMap { $0 }
            states.append(engine.update(scene))
        }
        #expect(states[24].isAligned)
        #expect(states[25...30].allSatisfy { $0.isAligned })
    }

    @Test("room above the head is used before anybody has to walk")
    func tiltsFirst() {
        // Sitting, with a shoe cut off.
        let sitting = person(x: 0.5, top: 0.16, face: 0.11, shown: 9, width: 3.6)
        #expect(look(at: [sitting]).advice?.move == .tiltDown)
        // Standing, with hardly any room above.
        #expect(look(at: [person(x: 0.5, top: 0.08, face: 0.11, shown: 9)]).advice?.move == .stepBack)
    }

    @Test("with feet cut off, down comes before left and right")
    func feetFirst() {
        let leaning = person(x: 0.72, top: 0.38, face: 0.075, shown: 9)
        #expect(look(at: [leaning]).advice?.move == .tiltDown)
    }

    @Test("friends from the waist up are not asked for the feet of the one behind them")
    func mixedGroup() {
        let front = [0.25, 0.75].map { person(x: $0, top: 0.24, face: 0.12, shown: 6.2, width: 2.8) }
        let behind = person(x: 0.5, top: 0.2, face: 0.1, shown: 8, width: 1.6)
        #expect(look(at: front + [behind]).advice?.move != .stepBack)
    }

    @Test("a row of grown-ups fits better sideways")
    func row() {
        let friends = (0..<7).map { person(x: 0.08 + Double($0) * 0.14, top: 0.24, face: 0.052, shown: 9.6) }
        #expect(look(at: friends).advice?.move == .turnSideways)
        #expect(look(at: friends, hold: .landscapeLeft).advice?.move != .turnSideways)
    }

    @Test("a stranger from behind does not join a friend who shows their face")
    func stranger() {
        let friend = person(x: 0.48, top: 0.26, face: 0.06, shown: 9.8)
        let stranger = Person(box: FrameRect(x: 0.78, y: 0.31, width: 0.13, height: 0.38))
        #expect(look(at: [friend, stranger]).subject.map { $0.maxX < 0.7 } == true)
    }

    @Test("a passer-by at the edge does not take the picture from a dog")
    func dog() {
        var engine = GuidanceEngine()
        var state = GuidanceState.nothing
        for frame in 0..<24 {
            let dog = FrameRect(x: 0.3, y: 0.3, width: 0.4, height: 0.6)
            let passer = FrameRect(x: 0, y: 0.02, width: 0.15, height: 0.3)
            state = engine.update(
                SceneReading(time: Double(frame) / 12, bodies: [passer], objects: [Subject(object: dog)])
            )
        }
        #expect(state.subject.map { $0.x > 0.2 } == true)
    }

    @Test("a selfie held sideways may have large faces")
    func sidewaysSelfie() {
        func friend(_ x: Double, face: Double) -> Person {
            let wide = face / (4.0 / 3)
            return Person(
                box: FrameRect(x: x - wide * 1.3, y: 0.1, width: wide * 2.6, height: 0.9),
                face: FrameRect(x: x - wide / 2, y: 0.1 + face * 0.35, width: wide, height: face)
            )
        }
        let state = look(at: [friend(0.35, face: 0.38), friend(0.65, face: 0.36)], hold: .landscapeLeft, side: .front)
        #expect(state.isAligned)
    }
}

@Suite("What stands above everybody")
struct ViewAboveTests {
    private let width = 96
    private let height = 128
    private let people = [Person(box: FrameRect(x: 0.4, y: 0.6, width: 0.2, height: 0.4))]

    private func top(_ colour: (Double, Double) -> Int) -> Double? {
        var random = SeededRandom(seed: 3)
        let dots = (0..<width * height).map { index in
            let x = (Double(index % width) + 0.5) / Double(width)
            let y = (Double(index / width) + 0.5) / Double(height)
            return UInt8(clamping: colour(x, y) + Int.random(in: -4...4, using: &random))
        }
        guard case .top(let top) = ViewAbove.find(brightness: dots, width: width, height: height, people: people)
        else { return nil }
        return top
    }

    @Test("a dome, and mountains darker or lighter than the sky")
    func views() throws {
        let dome = try #require(top { x, y in y > 0.1 + 1.6 * (x - 0.5) * (x - 0.5) ? 120 : 210 })
        #expect(abs(dome - 0.1) < 0.03)
        let ridge: (Double) -> Double = { 0.25 + 0.1 * abs(($0 * 3).truncatingRemainder(dividingBy: 1) - 0.5) }
        let mountains = try #require(top { x, y in y > ridge(x) ? 90 : 200 })
        #expect(abs(mountains - 0.25) < 0.03)
        #expect(top { x, y in y > ridge(x) ? 230 : 110 } != nil, "snow against a blue sky")
    }

    @Test("a wire above the roof does not count")
    func wire() throws {
        let roof = try #require(
            top { x, y in y > 0.3 + 0.3 * abs(x - 0.4) || x > 0.5 && x < 0.52 && y > 0.1 ? 100 : 200 }
        )
        #expect(abs(roof - 0.3) < 0.03)
    }

    @Test("sky alone, a tree that runs out of the picture, and half a house do not")
    func nothing() {
        #expect(top { _, _ in 200 } == nil)
        #expect(top { x, y in (Int(x * 40) + Int(y * 50)).isMultiple(of: 2) ? 60 : 160 } == nil)
        #expect(top { x, y in x < 0.55 && y > 0.2 ? 90 : 200 } == nil)
        #expect(ViewAbove.find(brightness: [1, 2, 3], width: 96, height: 128, people: people) == .nothing)
        let tall = [Person(box: FrameRect(x: 0.3, y: 0.05, width: 0.4, height: 0.9))]
        let grey = [UInt8](repeating: 9, count: width * height)
        #expect(ViewAbove.find(brightness: grey, width: width, height: height, people: tall) == .nothing)
    }

    @Test("a slope that goes on outside the picture has no top in it, a spire right below the edge has")
    func slope() throws {
        #expect(top { x, y in y > 0.05 + 0.5 * x * x ? 90 : 200 } == nil)
        #expect(top { x, y in y > 0.05 + 0.5 * (1 - x) * (1 - x) ? 90 : 200 } == nil)
        let room = try #require(top { x, y in y > 0.15 + 0.5 * x * x ? 90 : 200 }, "all of it is in the picture")
        #expect(abs(room - 0.15) < 0.03)
        let spire = try #require(top { x, y in y > 0.05 + 0.9 * abs(x - 0.5) ? 90 : 200 })
        #expect(spire < 0.1)
    }

    @Test("a tree at the side that runs out of the picture does not hide the temple", arguments: [0.05, 0.06, 0.08])
    func treeAtTheSide(start: Double) {
        let found = top { x, y in
            if x > 0.94 { return (Int(x * 96) + Int(y * 64)).isMultiple(of: 2) ? 50 : 110 }
            return y > start + 0.9 * abs(x - 0.5) ? 90 : 200
        }
        #expect(found != nil)
        let round = top { x, y in
            let crown = 0.15 - (max(0, 0.15 * 0.15 - x * x)).squareRoot()
            return x < 0.15 && y > 0.06 + crown || y > start + 0.15 + 0.9 * abs(x - 0.5) ? 90 : 200
        }
        #expect(round != nil, "a round crown")
    }

    @Test("a ceiling, a curtain rail, an awning and a cloud do not")
    func rooms() {
        #expect(top { _, y in y > 0.11 ? 120 : 220 } == nil, "white ceiling")
        #expect(top { x, y in y > 0.1 + 0.15 * x ? 190 : 90 } == nil, "dark ceiling, seen from the side")
        #expect(top { _, y in y > 0.2 && y < 0.23 ? 70 : 200 } == nil, "rail")
        #expect(
            top { x, y in y > 0.15 && y < 0.2 + 0.03 * (x * 12).truncatingRemainder(dividingBy: 1) ? 90 : 190 } == nil
        )
        #expect(top { x, y in abs(y - 0.2 - 0.05 * (x - 0.5) * (x - 0.5)) < 0.04 ? 240 : 170 } == nil, "cloud")
    }
}
