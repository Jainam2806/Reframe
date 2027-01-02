import Testing

@testable import ReframeCore

/// Somebody who is in the picture from head to toe and leaves room for the place around them.
@Suite("Whole people in a place")
struct WideShotTests {
    private func look(
        at friends: [Friend],
        also bodies: [FrameRect] = [],
        hold: DeviceHold = .portrait,
        viewAbove: ViewAbove? = nil,
        seconds: Double = 4
    ) -> GuidanceState {
        var engine = GuidanceEngine()
        var state = GuidanceState.nothing
        for index in 0..<Int(seconds * 10) {
            var scene = SceneReading(time: Double(index) / 10, hold: hold)
            scene.faces = friends.map(\.face)
            scene.bodies = friends.map(\.body) + bodies
            if index % 5 == 0 { scene.viewAbove = viewAbove }
            state = engine.update(scene)
        }
        return state
    }

    @Test("with their feet near the bottom, the sky above is no mistake", arguments: [0.44, 0.48, 0.52, 0.56])
    func standsOnTheGround(height: Double) {
        for feet in [0.86, 0.9, 0.94] {
            let state = look(at: [Friend(x: 0.36, top: feet - height, height: height)])
            #expect(state.advice == nil, "\(height) tall, feet at \(feet)")
            #expect(state.isAligned)
        }
    }

    @Test("without ground below them they still need room for their feet")
    func feetAtTheEdge() {
        let state = look(at: [Friend(x: 0.36, top: 0.5, height: 0.52)])
        #expect(state.advice?.move == .tiltDown)
    }

    @Test("a head close to the top still comes down", arguments: [0.44, 0.52])
    func headAtTheTop(height: Double) {
        #expect(look(at: [Friend(x: 0.36, top: 0.01, height: height)]).advice?.move == .tiltUp)
    }

    private let row = [0.24, 0.32, 0.4, 0.48]
    private func friends(_ height: Double, count: Int = 4, right: Double = 0) -> [Friend] {
        row.prefix(count).map { Friend(x: $0 + right, top: 0.5, height: height, isLandscape: true) }
    }

    @Test("a group whose faces cannot be recognised comes closer, until they can")
    func lostGroup() {
        let walk = Play.walk(friends(0.26), hold: .landscapeLeft)
        #expect(walk.moves.contains { [.comeCloser, .zoomIn].contains($0) })
        #expect(walk.states.contains { $0.reason == .looksSmall })
        #expect(walk.isAligned)
        #expect((walk.friends.map(\.body.height).max() ?? 0) > 0.34)
    }

    @Test("two people, a taller group and one from behind stay as they are")
    func notLost() {
        #expect(look(at: friends(0.26, count: 2), hold: .landscapeLeft).advice == nil)
        #expect(look(at: friends(0.4, right: 0.14), hold: .landscapeLeft).advice == nil)
        let backs = look(at: [], also: friends(0.26).map(\.body), hold: .landscapeLeft)
        #expect(backs.advice?.move.isSizing != true)
    }

    @Test("in front of a temple that is in the picture up to its top, a group may be small")
    func groupAtATemple() {
        #expect(look(at: friends(0.26), hold: .landscapeLeft, viewAbove: .top(0.15)).advice == nil)
        #expect(look(at: friends(0.26), hold: .landscapeLeft, viewAbove: .top(0.05)).advice == nil)
    }

    @Test("people who sit at a table are neither whole nor lost")
    func table() {
        func sitting(_ x: Double, height: Double, face: Double) -> Friend {
            var friend = Friend(x: x, top: 0.45, height: height)
            friend.face = FrameRect(x: x - face * 0.45, y: 0.45 + face * 0.3, width: face * 0.9, height: face)
            return friend
        }
        #expect(look(at: [sitting(0.36, height: 0.45, face: 0.13)]).advice?.move == .tiltDown)
        let friends = [0.3, 0.45, 0.6].map { sitting($0, height: 0.3, face: 0.07) }
        #expect(look(at: friends).advice?.move.isSizing != true)
    }

    @Test("friends who look at the view and back do not make the advice come and go", arguments: [1, 2, 3, 5])
    func lookingAway(seconds: Int) {
        var engine = GuidanceEngine()
        var changes = 0
        var last: Move?
        let group = [0.38, 0.46, 0.54, 0.62].map { Friend(x: $0, top: 0.5, height: 0.26, isLandscape: true) }
        for index in 0..<300 {
            var scene = SceneReading(time: Double(index) / 10, hold: .landscapeLeft)
            scene.bodies = group.map(\.body)
            if index % ((seconds + 2) * 10) < 20 { scene.faces = group.map(\.face) }
            let move = engine.update(scene).advice?.move
            if move != last { changes += 1 }
            last = move
        }
        #expect(changes <= 3)
    }

    private func watch(
        hold: DeviceHold = .portrait,
        shake: Double,
        viewAbove: (Int) -> ViewAbove? = { _ in nil },
        _ look: (Double) -> (faces: [FrameRect], bodies: [FrameRect])
    ) -> [GuidanceState] {
        var engine = GuidanceEngine()
        var random = SeededRandom(seed: 1)
        return (0..<160).map { index in
            let (faces, bodies) = look(Double(index) / 10)
            var scene = SceneReading(time: Double(index) / 10, faces: faces, hold: hold)
            scene.bodies = bodies.map { Play.shaken($0, by: shake, &random) }
            if index % 5 == 0 { scene.viewAbove = viewAbove(index / 5) }
            return engine.update(scene)
        }
    }

    @Test("a friend at a table who looks away, and one who kneels, hear one thing", arguments: [0, 0.004, 0.01])
    func steady(shake: Double) {
        let atTheTable = FrameRect(x: 0.3315, y: 0.45, width: 0.337, height: 0.45)
        let face = FrameRect(x: 0.452, y: 0.48, width: 0.096, height: 0.096)
        let table = watch(shake: shake) { (Int($0 / 2).isMultiple(of: 2) ? [face] : [], [atTheTable]) }
        #expect(Play.story(table).count <= 2, "\(Play.story(table))")
        #expect(table.last?.advice?.move == .tiltDown)
        let small = FrameRect(x: 0.3, y: 0.48, width: 0.45 / 5.5, height: 0.45 / 5.5)
        let kneels = FrameRect(x: 0.24, y: 0.45, width: 0.2, height: 0.45)
        #expect(Play.story(watch(shake: shake) { _ in ([small], [kneels]) }).count <= 3)
        let fromBehind = FrameRect(x: 0.24, y: 0.45, width: 0.45 / 1.6 / 0.75, height: 0.45)
        #expect(Play.story(watch(shake: shake) { _ in ([], [fromBehind]) }).count <= 3)
    }

    @Test("a group that comes closer makes room for its feet first, and always says so", arguments: [0.88, 0.9])
    func roomForFeet(feet: Double) {
        let group = [0.38, 0.46, 0.54, 0.62].map { Friend(x: $0, top: feet - 0.26, height: 0.26, isLandscape: true) }
        let states = watch(hold: .landscapeLeft, shake: 0.004) { _ in (group.map(\.face), group.map(\.body)) }
        let reasons = states.compactMap(\.reason)
        #expect(!reasons.isEmpty)
        #expect(!reasons.contains(.muchRoomAbove))
    }

    @Test("a top that trembles at the edge of the picture does not change the advice each time")
    func tremblingTop() {
        let group = [0.38, 0.46, 0.54, 0.62].map { Friend(x: $0, top: 0.5, height: 0.26, isLandscape: true) }
        let states = watch(hold: .landscapeLeft, shake: 0.002) {
            .top($0.isMultiple(of: 2) ? 0.022 : 0.029)
        } _: { _ in
            (group.map(\.face), group.map(\.body))
        }
        #expect(Play.story(states).count <= 3, "\(Play.story(states))")
    }

    @Test("of two who are equally tall it does not matter which is measured taller")
    func equallyTall() {
        let stands = Friend(x: 0.3, top: 0.4, height: 0.5)
        let face = FrameRect(x: 0.56, y: 0.42, width: 0.14, height: 0.105)
        let states = watch(shake: 0.007) { time in
            let isMissed = (Int((time * 10).rounded()) * 7 % 10) < 3
            return (
                isMissed ? [stands.face] : [stands.face, face],
                [stands.body, FrameRect(x: 0.5, y: 0.4, width: 0.28, height: 0.5)]
            )
        }
        #expect(Play.story(states).count <= 4, "\(Play.story(states))")
    }

    @Test("a whole child next to somebody at a table does not make them stand")
    func childAtTheTable() {
        let adult = Person(
            box: FrameRect(x: 0.33, y: 0.45, width: 0.34, height: 0.45),
            face: FrameRect(x: 0.45, y: 0.48, width: 0.1, height: 0.13)
        )
        let child = Person(
            box: FrameRect(x: 0.7, y: 0.58, width: 0.12, height: 0.34),
            face: FrameRect(x: 0.74, y: 0.59, width: 0.04, height: 0.05)
        )
        #expect(!Composer.suggest(for: Subject(people: [adult, child])).choices.isWhole)
        #expect(Composer.suggest(for: Subject(people: [child])).choices.isWhole)
    }

    @Test("a group that fills the width stays as it is")
    func wideGroup() {
        let wide = [0.14, 0.38, 0.62, 0.86].map { Friend(x: $0, top: 0.5, height: 0.26, isLandscape: true) }
        #expect(look(at: wide, hold: .landscapeLeft).advice?.move.isSizing != true)
    }
}
