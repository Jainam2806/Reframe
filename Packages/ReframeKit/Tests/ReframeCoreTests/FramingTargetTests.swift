import Foundation
import Testing

@testable import ReframeCore

@Suite("Framing like another photo")
struct FramingTargetTests {
    /// Somebody who stands still in a place, in shares of the first picture's height.
    private struct Friend {
        var x: Double
        var top: Double
        var height: Double
        var hasFace = true
        /// Of the whole height. A child has a larger head.
        var face = 0.1
    }

    /// What a camera sees of them: `across` and `down` are where the picture starts, `size` is its height.
    private struct Camera {
        var across = 0.0
        var down = 0.0
        var size = 1.0
        var ratio = 3.0 / 4

        func sees(_ friends: [Friend], at time: Double = 0) -> SceneReading {
            func box(_ left: Double, _ top: Double, _ width: Double, _ height: Double) -> FrameRect? {
                let x = (left - across) / (size * ratio)
                let y = (top - down) / size
                let right = min(1, x + width / (size * ratio))
                let bottom = min(1, y + height / size)
                let (startX, startY) = (max(0, x), max(0, y))
                guard right > startX, bottom > startY else { return nil }
                return FrameRect(x: startX, y: startY, width: right - startX, height: bottom - startY)
            }
            var scene = SceneReading(time: time, hold: ratio > 1 ? .landscapeLeft : .portrait)
            scene.bodies = friends.compactMap { box($0.x - $0.height * 0.14, $0.top, $0.height * 0.28, $0.height) }
            scene.faces = friends.filter(\.hasFace).compactMap { friend in
                let face = friend.height * friend.face
                return box(friend.x - face / 2, friend.top + face * 0.3, face, face)
            }
            return scene
        }

        mutating func follow(_ advice: GuidanceState.Advice?) {
            guard let advice else { return }
            let step = (0.004 + 0.02 * advice.amount) * size
            let middle = (across + size * ratio / 2, down + size / 2)
            switch advice.move {
            case .turnLeft: across -= step
            case .turnRight: across += step
            case .tiltUp: down -= step
            case .tiltDown: down += step
            case .comeCloser, .zoomIn: resize(by: 0.985, around: middle)
            case .stepBack, .zoomOut: resize(by: 1.015, around: middle)
            case .turnSideways, .turnUpright: break
            }
        }

        private mutating func resize(by factor: Double, around middle: (Double, Double)) {
            size *= factor
            (across, down) = (middle.0 - size * ratio / 2, middle.1 - size / 2)
        }
    }

    /// Follows the advice until the light is on.
    private func play(_ target: FramingTarget, _ friends: [Friend], from start: Camera) -> Camera? {
        var engine = GuidanceEngine(target: target)
        var camera = start
        for frame in 0..<400 {
            let state = engine.update(camera.sees(friends, at: Double(frame) / 12))
            if state.isAligned { return camera }
            camera.follow(state.advice)
        }
        return nil
    }

    private func target(_ camera: Camera, _ friends: [Friend]) throws -> FramingTarget {
        try #require(FramingTarget(photo: camera.sees(friends), ratio: camera.ratio))
    }

    @Test("ends at the framing of the photo, from any start", arguments: [true, false])
    func arrives(hasFace: Bool) throws {
        // Small and low at the right, which no rule would ever ask for.
        let friend = Friend(x: 0.55, top: 0.45, height: 0.4, hasFace: hasFace)
        let photo = Camera()
        let wanted = try target(photo, [friend])
        for (across, down, size) in [(0.0, 0.1, 1.3), (0.2, 0.3, 0.7), (-0.1, 0, 1.2), (0.1, 0.2, 0.8)] {
            let start = Camera(across: across, down: down, size: size)
            let end = try #require(play(wanted, [friend], from: start), "\(across) \(down) \(size)")
            #expect(abs(end.across - photo.across) < 0.05)
            #expect(abs(end.down - photo.down) < 0.05)
            #expect(abs(end.size - photo.size) < 0.12)
        }
    }

    @Test("a photo that was cut at the knees is copied with its cut")
    func knees() throws {
        let friend = Friend(x: 0.4, top: 0.2, height: 1.05)
        let photo = Camera()
        let end = try #require(play(target(photo, [friend]), [friend], from: Camera(across: 0.1, down: 0.1, size: 1.2)))
        #expect(abs(end.size - 1) < 0.12)
        #expect(abs(end.down) < 0.05)
    }

    @Test("another person of another height gets the same place")
    func somebodyElse() throws {
        let wanted = try target(Camera(), [Friend(x: 0.25, top: 0.3, height: 0.6)])
        let child = Friend(x: 0.5, top: 0.5, height: 0.35)
        let end = try #require(play(wanted, [child], from: Camera(size: 1)))
        let seen = Subject(people: end.sees([child]).people)
        let photo = wanted.subject(for: .back)
        #expect(abs(seen.anchor.x - photo.anchor.x) < 0.05)
        #expect(abs(seen.anchor.y - photo.anchor.y) < 0.05)
    }

    @Test("a photo that lies on its side asks to turn the phone, and a square one does not")
    func turns() throws {
        let friend = Friend(x: 0.5, top: 0.3, height: 0.5)
        func firstMove(_ ratio: Double, live: Double) throws -> Move? {
            var engine = GuidanceEngine(target: try target(Camera(ratio: ratio), [friend]))
            return engine.update(Camera(ratio: live).sees([friend])).advice?.move
        }
        #expect(try firstMove(3.0 / 2, live: 0.75) == .turnSideways)
        #expect(try firstMove(4.0 / 5, live: 4.0 / 3) == .turnUpright)
        #expect(try firstMove(1, live: 0.75)?.isSizing != nil)
        #expect(try firstMove(1, live: 0.75) != .turnSideways)
    }

    @Test("a square photo is matched inside the taller picture")
    func shapes() throws {
        let friend = Friend(x: 0.5, top: 0.2, height: 0.6)
        let photo = Camera(ratio: 1)
        let end = try #require(play(target(photo, [friend]), [friend], from: Camera(across: 0.05, down: 0, size: 1.1)))
        // As wide as the photo, with room above and below.
        #expect(abs(end.size * end.ratio - 1) < 0.1)
        #expect(abs(end.down + end.size / 2 - 0.5) < 0.06)
    }

    @Test("a selfie is copied the right way round, although the picture is a mirror")
    func mirror() throws {
        let friend = Friend(x: 0.2, top: 0.3, height: 1.2)
        let wanted = try target(Camera(), [friend])
        var engine = GuidanceEngine(target: wanted)
        var state = GuidanceState.nothing
        for frame in 0..<10 {
            var scene = Camera().sees([Friend(x: 0.55, top: 0.3, height: 1.2)], at: Double(frame) / 12)
            scene.side = .front
            state = engine.update(scene)
        }
        #expect(state.isAligned)
    }

    @Test(
        "somebody who saves the mirror stands on the same side of the screen as in the photo",
        arguments: [true, false]
    )
    func savedMirror(savesTheMirror: Bool) throws {
        var wanted = try target(Camera(), [Friend(x: 0.2, top: 0.3, height: 1.2)])
        wanted.savesTheMirror = savesTheMirror
        func aligns(x: Double) -> Bool {
            var engine = GuidanceEngine(target: wanted)
            var state = GuidanceState.nothing
            for frame in 0..<10 {
                var scene = Camera().sees([Friend(x: x, top: 0.3, height: 1.2)], at: Double(frame) / 12)
                scene.side = .front
                state = engine.update(scene)
            }
            return state.isAligned
        }
        #expect(aligns(x: 0.2) == savesTheMirror)
        #expect(aligns(x: 0.55) != savesTheMirror)
    }

    @Test("a thing is copied as a thing, and people do not count for it")
    func things() throws {
        var photo = SceneReading(time: 0)
        photo.objects = [Subject(object: FrameRect(x: 0.5, y: 0.5, width: 0.3, height: 0.2))]
        let wanted = try #require(FramingTarget(photo: photo, ratio: 0.75))
        var engine = GuidanceEngine(target: wanted)
        var states: [GuidanceState] = []
        for frame in 0..<12 {
            photo.time = Double(frame) / 12
            states.append(engine.update(photo))
        }
        #expect(states.last?.isAligned == true)
        var people = GuidanceEngine(target: wanted)
        let state = people.update(Camera().sees([Friend(x: 0.4, top: 0.2, height: 0.6)]))
        #expect(state.advice == nil)
        #expect(state.subject == nil)
    }

    @Test("an empty photo cannot be copied")
    func empty() {
        #expect(FramingTarget(photo: SceneReading(time: 0), ratio: 0.75) == nil)
    }

    @Test("the reason is the photo, and product mode does not listen to it")
    func reasons() throws {
        let friend = Friend(x: 0.55, top: 0.45, height: 0.4)
        let wanted = try target(Camera(), [friend])
        var engine = GuidanceEngine(target: wanted)
        #expect(engine.update(Camera(across: 0.2).sees([friend])).reason == .likeThePhoto)
        #expect(GuidanceEngine(product: ProductStyle(), target: wanted).target == nil)
    }

    @Test("nobody is left out when there are more people than in the photo")
    func moreFriends() throws {
        let alone = [Friend(x: 0.25, top: 0.3, height: 0.6)]
        let close = [Friend(x: 0.37, top: 0.25, height: 1.2)]
        let pairs = [
            (alone, [Friend(x: 0.2, top: 0.3, height: 0.6), Friend(x: 0.75, top: 0.3, height: 0.6)]),
            (close, [Friend(x: 0.1, top: 0.25, height: 1.2), Friend(x: 0.65, top: 0.25, height: 1.2)]),
            (close, [0, 0.37, 0.75].map { Friend(x: $0, top: 0.25, height: 1.2) }),
        ]
        for (photo, friends) in pairs {
            for size in [0.9, 1.2] {
                let wanted = try target(Camera(), photo)
                let end = try #require(play(wanted, friends, from: Camera(size: size)), "\(friends.count) \(size)")
                let faces = end.sees(friends).faces
                #expect(faces.count == friends.count)
                #expect(faces.allSatisfy { $0.x > 0.01 && $0.maxX < 0.99 }, "\(faces)")
            }
        }
    }

    @Test("a grown-up keeps their feet in the photo of a child, and the other way round")
    func child() throws {
        let child = Friend(x: 0.3, top: 0.3, height: 0.6, face: 0.14)
        let adult = Friend(x: 0.4, top: 0.05, height: 1.1)
        let end = try #require(play(target(Camera(), [child]), [adult], from: Camera()))
        let seen = try #require(end.sees([adult]).bodies.first)
        #expect(seen.maxY < 0.96)
        #expect(abs(seen.height - 0.6) < 0.1)
        let small = try #require(
            play(target(Camera(), [Friend(x: 0.3, top: 0.2, height: 0.7)]), [child], from: Camera())
        )
        #expect(abs(try #require(small.sees([child]).bodies.first).height - 0.7) < 0.12)
    }

    @Test("half of somebody from behind is not the same as all of them")
    func behind() throws {
        let friend = Friend(x: 0.4, top: 0.25, height: 1.4, hasFace: false)
        let wanted = try target(Camera(), [friend])
        for size in [1.3, 1.8] {
            let end = try #require(play(wanted, [friend], from: Camera(size: size)), "\(size)")
            #expect(abs(end.size - 1) < 0.2, "\(size) ended at \(end.size)")
        }
        // With a face in only one of the two, their shoulders have to do.
        var turned = friend
        turned.hasFace = true
        let end = try #require(play(wanted, [turned], from: Camera(size: 1.3)))
        #expect(abs(end.size - 1) < 0.2)
    }

    @Test("somebody who turns away keeps the light, and the advice does not turn with them")
    func faceLost() throws {
        let friend = Friend(x: 0.4, top: 0.25, height: 1.2)
        var engine = GuidanceEngine(target: try target(Camera(), [friend]))
        var states: [GuidanceState] = []
        for frame in 0..<240 {
            let time = Double(frame) / 12
            var seen = friend
            seen.hasFace = time.truncatingRemainder(dividingBy: 3) < 1.5
            states.append(engine.update(Camera().sees([seen], at: time)))
        }
        #expect(states.dropFirst(12).allSatisfy { $0.isAligned })
        // Never seen from the front at all: the light still comes at the same place.
        var other = friend
        other.hasFace = false
        #expect(play(try target(Camera(), [friend]), [other], from: Camera()) != nil)
    }

}

extension FramingTargetTests {
    @Test("a selfie of friends starts right where it was taken")
    func groupSelfie() throws {
        let friends = [Friend(x: 0.2, top: 0.35, height: 2.6), Friend(x: 0.52, top: 0.3, height: 1.2)]
        let photo = Camera().sees(friends)
        let wanted = try #require(FramingTarget(photo: photo, ratio: 0.75)).taken(with: .front)
        var engine = GuidanceEngine(target: wanted)
        var state = GuidanceState.nothing
        for frame in 0..<12 {
            var scene = photo
            scene.time = Double(frame) / 12
            scene.side = .front
            func mirrored(_ box: FrameRect) -> FrameRect {
                FrameRect(x: 1 - box.maxX, y: box.y, width: box.width, height: box.height)
            }
            scene.faces = photo.faces.map(mirrored)
            scene.bodies = photo.bodies.map(mirrored)
            state = engine.update(scene)
        }
        #expect(state.isAligned)
    }

    @Test("a plate is copied although a friend sits behind it")
    func thingWithFriend() throws {
        let plate = Subject(object: FrameRect(x: 0.35, y: 0.6, width: 0.3, height: 0.2))
        let wanted = try #require(FramingTarget(photo: SceneReading(time: 0, objects: [plate]), ratio: 0.75))
        var engine = GuidanceEngine(target: wanted)
        var state = GuidanceState.nothing
        for frame in 0..<12 {
            var scene = Camera().sees([Friend(x: 0.37, top: 0.05, height: 0.9)], at: Double(frame) / 12)
            scene.objects = [Subject(object: scene.bodies[0]), plate]
            state = engine.update(scene)
        }
        #expect(state.isAligned)
        #expect(try #require(state.subject).overlap(with: plate.box) > 0.98)
    }

    @Test("whoever keeps the phone upright gets the photo inside the picture after a while")
    func declines() throws {
        let friend = Friend(x: 0.5, top: 0.3, height: 0.5)
        var engine = GuidanceEngine(target: try target(Camera(ratio: 1.5), [friend]))
        let moves = (0..<96).map { engine.update(Camera().sees([friend], at: Double($0) / 12)).advice?.move }
        #expect(moves.first == .turnSideways)
        #expect(moves.last != .turnSideways)
    }
}
