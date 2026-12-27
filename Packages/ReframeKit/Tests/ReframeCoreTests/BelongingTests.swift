import Testing

@testable import ReframeCore

@Suite("Who belongs to the group")
struct BelongingTests {
    private struct Someone {
        var x: Double
        var top: Double
        var height: Double
        var hasFace = true

        var body: FrameRect { FrameRect(x: x - height * 0.16, y: top, width: height * 0.32, height: height).clipped }
        /// Children have larger heads for their height.
        var face: FrameRect {
            let size = height * (height < 0.4 ? 0.12 : 0.1)
            return FrameRect(x: x - size / 2, y: top + height * 0.03, width: size, height: size)
        }
    }

    /// How many people the guidance frames after three seconds.
    private func width(of people: [Someone], seconds: Double = 3) -> FrameRect? {
        var engine = GuidanceEngine()
        var state = GuidanceState.nothing
        for index in 0..<Int(seconds * 12) {
            state = engine.update(
                SceneReading(
                    time: Double(index) / 12,
                    faces: people.filter(\.hasFace).map(\.face),
                    bodies: people.map(\.body)
                )
            )
        }
        return state.subject
    }

    private static let friend = Someone(x: 0.4, top: 0.3, height: 0.6)

    @Test("a stranger further back stays out, with the phone at eye level or at the chest", arguments: [0.05, 0.25])
    func stranger(eyeLevel: Double) throws {
        for share in [0.45, 0.55] {
            // Everything shrinks towards the height of the phone.
            let height = 0.6 * share
            let level = 0.3 + 0.6 * eyeLevel
            let stranger = Someone(x: 0.75, top: level - height * eyeLevel, height: height, hasFace: false)
            let box = try #require(width(of: [Self.friend, stranger]))
            #expect(box.maxX < 0.6, "\(share) as tall")
        }
    }

    @Test("a child beside them belongs, also from behind", arguments: [0.4, 0.5, 0.65], [true, false])
    func child(share: Double, hasFace: Bool) throws {
        let height = 0.6 * share
        let child = Someone(x: 0.62, top: 0.9 - height, height: height, hasFace: hasFace)
        let box = try #require(width(of: [Self.friend, child]))
        #expect(box.maxX > 0.6)
    }

    @Test("a smaller stranger cut off at the side does not move the group")
    func atTheEdge() throws {
        let stranger = Someone(x: 0.99, top: 0.36, height: 0.45, hasFace: false)
        #expect(try #require(width(of: [Self.friend, stranger])).maxX < 0.6)
        let friend = Someone(x: 0.97, top: 0.3, height: 0.58)
        #expect(try #require(width(of: [Self.friend, friend])).maxX > 0.9, "a friend as tall still counts")
    }

    @Test("a person who is missed for a moment does not turn into a thing")
    func missed() {
        var engine = GuidanceEngine()
        for index in 0..<48 {
            let time = Double(index) / 12
            var scene = SceneReading(time: time)
            if time < 2 {
                scene.faces = [Self.friend.face]
                scene.bodies = [Self.friend.body]
            }
            scene.objects = [Subject(object: Self.friend.body, confidence: 0.9)]
            let state = engine.update(scene)
            if time > 2.7, time < 3.8 { #expect(state.subject == nil, "at \(time)") }
        }
    }
}

/// People in a place measured in metres, seen from a phone.
private struct Scenery {
    struct Someone {
        /// To the side, away from the phone, and how high they stand.
        var x: Double
        var distance: Double
        var height = 1.7
        var ground = 0.0
        var hasFace = true
        var faceHeight = 0.17
    }

    var people: [Someone]
    var phoneHeight = 1.45
    /// Where the horizon is in the picture.
    var horizon = 0.4

    private func boxes(of someone: Someone) -> (body: FrameRect, face: FrameRect?) {
        let scale = 24 / 34.6 / someone.distance
        let wide = scale * 4 / 3
        let top = horizon + (phoneHeight - someone.ground - someone.height) * scale
        let centre = 0.5 + someone.x * wide
        let body = FrameRect(x: centre - 0.25 * wide, y: top, width: 0.5 * wide, height: someone.height * scale)
        let size = someone.faceHeight * scale
        let face = FrameRect(x: centre - size * 0.55, y: top + size * 0.35, width: size * 1.1, height: size)
        let isVisible = someone.hasFace && face.x > 0 && face.maxX < 1 && face.y > 0 && face.maxY < 1
        return (body.clipped, isVisible ? face : nil)
    }

    /// Whether the guidance frames each of them in the end.
    func isFramed(seed: UInt64) -> [Bool] {
        var random = SeededRandom(seed: seed)
        var engine = GuidanceEngine()
        var state = GuidanceState.nothing
        for index in 0..<72 {
            var scene = SceneReading(time: Double(index) / 12)
            for someone in people {
                let (body, face) = boxes(of: someone)
                scene.bodies.append(Play.shaken(body, by: 0.004, &random))
                if let face { scene.faces.append(face) }
            }
            state = engine.update(scene)
        }
        return people.map { state.subject?.contains(boxes(of: $0).body.centre) ?? false }
    }
}

@Suite("Who belongs to the group, in metres")
struct SceneryTests {
    private static let friend = Scenery.Someone(x: -0.3, distance: 2.5)

    @Test("friends and family stay together", arguments: 1...3)
    func together(seed: UInt64) {
        let scenes: [String: Scenery] = [
            "a child on a wall": Scenery(
                people: [
                    .init(x: -0.4, distance: 3),
                    .init(x: 0.4, distance: 3, height: 0.95, ground: 0.75, faceHeight: 0.13),
                ],
                horizon: 0.5
            ),
            "a child cut off at the side": Scenery(
                people: [
                    .init(x: -0.2, distance: 2.6), .init(x: 0.45, distance: 2.6, height: 1.6),
                    .init(x: 1.2, distance: 2.6, height: 1.1, faceHeight: 0.14),
                ],
                horizon: 0.45
            ),
            "a couple, one in profile": Scenery(
                people: [.init(x: -0.25, distance: 1.1), .init(x: 0.2, distance: 1.1, height: 1.65, hasFace: false)],
                horizon: 0.5
            ),
            "one a few steps behind": Scenery(people: [Self.friend, .init(x: 0.8, distance: 3.9)]),
            "two rows": Scenery(
                people: (0..<3).map { .init(x: Double($0) * 0.6 - 0.6, distance: 3.2, height: 1.2) }
                    + (0..<3).map { .init(x: Double($0) * 0.6 - 0.4, distance: 4.2) }
            ),
        ]
        for (name, scene) in scenes {
            #expect(scene.isFramed(seed: seed).allSatisfy { $0 }, "\(name): \(scene.isFramed(seed: seed))")
        }
    }

    @Test("a stranger stays out, from eye level, from the ground and further down a slope", arguments: 1...3)
    func strangers(seed: UInt64) {
        let scenes: [String: Scenery] = [
            "eye level": Scenery(people: [Self.friend, .init(x: 1.3, distance: 5.5, hasFace: false)]),
            "low phone": Scenery(
                people: [Self.friend, .init(x: 1.6, distance: 6, hasFace: false)],
                phoneHeight: 0.3,
                horizon: 0.75
            ),
            "down a slope": Scenery(people: [Self.friend, .init(x: 1.3, distance: 5.5, ground: -1.2, hasFace: false)]),
        ]
        for (name, scene) in scenes { #expect(scene.isFramed(seed: seed) == [true, false], "\(name)") }
    }

    @Test("a statue that passes for a person now and then keeps the guidance")
    func statue() {
        var engine = GuidanceEngine()
        let box = FrameRect(x: 0.45, y: 0.3, width: 0.25, height: 0.45)
        let states = (0..<240).map { index in
            var scene = SceneReading(time: Double(index) / 12, objects: [Subject(object: box, confidence: 0.9)])
            if index > 24, index % 24 == 0 { scene.bodies = [box] }
            return engine.update(scene)
        }
        #expect(states.dropFirst(24).filter { $0.subject == nil }.count < 12)
    }
}

@Suite("Too close for a face")
struct ClosenessTests {
    /// - Parameter metres: How far away the friend is.
    private func words(metres: Double, zoom: Double = 1, side: CameraSide = .back) -> Set<String> {
        let face = 0.17 * zoom / (metres * 34.6 / 24)
        var engine = GuidanceEngine()
        var said: Set<String> = []
        for index in 0..<180 {
            // Eyes on the upper third, body down to the edge.
            let box = FrameRect(x: 0.5 - face * 0.5, y: 0.333 - face * 0.35, width: face, height: face)
            let body = FrameRect(x: 0.5 - face * 1.3, y: box.y - face * 0.35, width: face * 2.6, height: 1).clipped
            let state = engine.update(
                SceneReading(time: Double(index) / 12, side: side, faces: [box], bodies: [body], zoom: zoom)
            )
            if let words = GuidanceWords.caption(for: state, isCrooked: false) { said.insert(words) }
        }
        return said
    }

    private static let close = "Very close: step back and zoom in"

    @Test("half a metre is too close with the main lens, and the light still comes on")
    func close() {
        #expect(words(metres: 0.45).contains(Self.close))
        #expect(words(metres: 0.45).contains("Now"))
        #expect(!words(metres: 0.75).contains(Self.close))
    }

    @Test("the same face from further away with more zoom is fine, and so is a selfie")
    func zoomed() {
        #expect(!words(metres: 0.9, zoom: 2).contains(Self.close))
        #expect(words(metres: 0.4, zoom: 0.5).contains(Self.close))
        #expect(!words(metres: 0.45, side: .front).contains(Self.close))
    }
}
