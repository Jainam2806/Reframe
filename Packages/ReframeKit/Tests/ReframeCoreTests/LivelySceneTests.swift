import Foundation
import Testing

@testable import ReframeCore

/// Scenes with a tremble in every measurement, a phone that moves and people who walk around.
@Suite("Lively scenes")
struct LivelySceneTests {
    // MARK: - Moving the phone

    @Test("turning the phone keeps hold of the person", arguments: [0.2, 0.3, 0.5], [0.15, 0.3, 0.5])
    func panning(height: Double, speed: Double) throws {
        for rate in [12.0, 5] {
            var worst = 0.0
            var random = SeededRandom(seed: 1)
            var engine = GuidanceEngine()
            var frame = 0.0
            while true {
                let time = frame / rate
                let x = 0.85 - max(0, time - 1) * speed
                if x < 0.15 { break }
                let figure = Figure(x: x, top: 0.4, height: height)
                let state = engine.update(
                    SceneReading(
                        time: time,
                        faces: [Play.shaken(figure.face, by: 0.003, &random)],
                        bodies: [Play.shaken(figure.body, by: 0.006, &random)]
                    )
                )
                let subject = try #require(state.subject)
                worst = max(worst, abs(subject.centre.x - x))
                frame += 1
            }
            #expect(worst < speed / rate + 0.03, "at \(rate) frames a second")
        }
    }

    /// Someone brisk who reacts a quarter of a second late, which makes them overshoot.
    private static func brisk(seed: Int, rate: Double) -> (isAligned: Bool, story: [String]) {
        var random = SeededRandom(seed: UInt64(seed))
        let height = Double.random(in: 0.15...0.7, using: &random)
        let start = Figure(
            x: Double.random(in: 0.15...0.85, using: &random),
            top: Double.random(in: 0...(1 - height), using: &random),
            height: height
        )
        var turn = 0.0
        var tilt = 0.0
        var width = 1.0
        func seen(_ box: FrameRect) -> FrameRect {
            FrameRect(
                x: (box.x - turn - 0.5) / width + 0.5,
                y: (box.y - tilt - 0.5) / width + 0.5,
                width: box.width / width,
                height: box.height / width
            )
        }
        var engine = GuidanceEngine()
        var states: [GuidanceState] = []
        let delay = Int((0.25 * rate).rounded(.up))
        for frame in 0..<Int(30 * rate) {
            let state = engine.update(
                SceneReading(
                    time: Double(frame) / rate,
                    faces: [Play.shaken(seen(start.face), by: 0.003, &random)],
                    bodies: [Play.shaken(seen(start.body), by: 0.005, &random)]
                )
            )
            states.append(state)
            if state.isAligned { return (true, Play.story(states)) }
            guard frame >= delay, let advice = states[frame - delay].advice else { continue }
            let step = (0.05 + 0.4 * advice.amount) / rate
            switch advice.move {
            case .turnLeft: turn -= step * width
            case .turnRight: turn += step * width
            case .tiltUp: tilt -= step * width
            case .tiltDown: tilt += step * width
            case .comeCloser, .zoomIn: width *= 1 - step
            case .stepBack, .zoomOut: width *= 1 + step
            case .turnSideways, .turnUpright: break
            }
        }
        return (false, Play.story(states))
    }

    @Test("a late and brisk hand still gets there", arguments: [12.0, 5])
    func briskHand(rate: Double) {
        let results = (0..<200).map { Self.brisk(seed: $0, rate: rate) }
        #expect(results.filter { !$0.isAligned }.isEmpty)
        let restless = results.filter { $0.story.count > 9 }
        #expect(restless.count <= (rate > 10 ? 2 : 20), "\(restless.count), such as \(restless.first?.story ?? [])")
    }

    // MARK: - People who walk by

    @Test("tourists walking past leave a landmark in charge")
    func touristsAndLandmark() {
        let palace = FrameRect(x: 0.2, y: 0.25, width: 0.6, height: 0.45)
        let states = Play.watch(seconds: 14) { time, random in
            let tourists = [2.0, 9.0].map { -0.05 + (time - $0) * 0.25 }.filter { (0...0.95).contains($0) }
                .map { FrameRect(x: $0, y: 0.75, width: 0.05, height: 0.15) }
            return SceneReading(
                time: time,
                bodies: tourists.map { Play.shaken($0, by: 0.004, &random) },
                objects: [Subject(object: Play.shaken(palace, by: 0.006, &random))]
            )
        }
        #expect(Play.story(states).count <= 3, "\(Play.story(states))")
        #expect(states.last?.isAligned == true)
    }

    @Test("tall people walking past a landmark change nothing either", arguments: [0.45, 0.6])
    func tallWalkerAndLandmark(height: Double) {
        let palace = FrameRect(x: 0.2, y: 0.25, width: 0.6, height: 0.45)
        var pace = ObjectPace()
        let states = Play.watch(seconds: 9) { time, random in
            let x = -0.2 + (time - 2) * 0.25
            let walker = Figure(x: x, top: 0.95 - height, height: height)
            var scene = SceneReading(time: time)
            if (0...1).contains(x) {
                scene.faces = [Play.shaken(walker.face, by: 0.003, &random)]
                scene.bodies = [Play.shaken(walker.body, by: 0.005, &random)]
            }
            if pace.shouldLook(in: scene) {
                scene.objects = [Subject(object: Play.shaken(palace, by: 0.006, &random))]
            }
            return scene
        }
        #expect(Play.story(states).count <= 3, "\(Play.story(states))")
        #expect(states.last?.isAligned == true)
    }

    @Test("a drifting hand still finds a friend who stands in front of a landmark", arguments: [0.0, 0.05, 0.08])
    func slowDrift(speed: Double) throws {
        let palace = FrameRect(x: 0.1, y: 0.15, width: 0.8, height: 0.5)
        let states = Play.watch(seconds: 5) { time, random in
            let friend = Figure(x: 0.7 - time * speed, top: 0.55, height: 0.35)
            return SceneReading(
                time: time,
                faces: time > 1 ? [Play.shaken(friend.face, by: 0.003, &random)] : [],
                bodies: time > 1 ? [Play.shaken(friend.body, by: 0.005, &random)] : [],
                objects: [Subject(object: palace)]
            )
        }
        let subject = try #require(states[Int(3.5 * 12)].subject)
        #expect(subject.width < 0.2)
    }

    @Test("a friend who stops in front of a landmark takes over")
    func friendAndLandmark() throws {
        let palace = FrameRect(x: 0.1, y: 0.15, width: 0.8, height: 0.5)
        let friend = Figure(x: 0.4, top: 0.55, height: 0.35)
        let states = Play.watch(seconds: 5) { time, _ in
            SceneReading(
                time: time,
                faces: time > 1 ? [friend.face] : [],
                bodies: time > 1 ? [friend.body] : [],
                objects: [Subject(object: palace)]
            )
        }
        let subject = try #require(states.last?.subject)
        #expect(subject.width < 0.2)
    }

    @Test("someone walking in front of a friend does not take the guidance", arguments: [0.2, 0.25, 0.35, 0.6])
    func coveredFriend(speed: Double) {
        let friend = Figure(x: 0.667, top: 0.29, height: 0.6)
        var strangerWasTheSubject = false
        let states = Play.watch(seconds: 2 + 1.6 / speed) { time, random in
            let left = -0.3 + (time - 1) * speed
            let stranger = FrameRect(x: left, y: 0.12, width: 0.28, height: 0.88)
            let face = FrameRect(x: left + 0.09, y: 0.15, width: 0.1, height: 0.115)
            let isCovered = left < 0.63 && left + 0.28 > 0.7
            let isInView = (-0.1...0.9).contains(left)
            return SceneReading(
                time: time,
                faces: (isCovered ? [] : [Play.shaken(friend.face, by: 0.003, &random)]) + (isInView ? [face] : []),
                bodies: (isCovered ? [] : [Play.shaken(friend.body, by: 0.005, &random)])
                    + (isInView ? [stranger] : [])
            )
        }
        for state in states {
            if let subject = state.subject, abs(subject.centre.x - 0.667) > 0.06 { strangerWasTheSubject = true }
        }
        #expect(!strangerWasTheSubject)
        #expect(states.last?.isAligned == true)
        #expect(states.allSatisfy { $0.advice == nil })
    }

    @Test("turning from a landmark to a friend switches quickly, although the friend stands out as a thing too")
    func fromLandmarkToFriend() {
        let palace = FrameRect(x: 0.15, y: 0.15, width: 0.7, height: 0.5)
        let friend = Figure(x: 0.4, top: 0.2, height: 0.7)
        var tracker = SubjectTracker()
        var kinds: [Subject.Kind?] = []
        for frame in 0..<24 {
            let time = Double(frame) / 12
            var scene = SceneReading(time: time, objects: [Subject(object: palace)])
            if time >= 1 {
                scene = SceneReading(
                    time: time,
                    faces: [friend.face],
                    bodies: [friend.body],
                    objects: [Subject(object: friend.body)]
                )
            }
            kinds.append(tracker.update(scene)?.subject.kind)
        }
        #expect(kinds[5] == .object)
        #expect(kinds[Int(1.75 * 12)] == .people)
    }

    @Test("a taller stranger who crosses in front does not join", arguments: [0.15, 0.2, 0.25, 0.4])
    func tallerWalker(speed: Double) {
        let friend = Figure(x: 0.5, top: 0.3, height: 0.6)
        for seed in 1...4 {
            let states = Play.watch(seconds: 1.4 / speed, seed: UInt64(seed)) { time, random in
                let walker = Figure(x: -0.2 + time * speed, top: 0.27, height: 0.65)
                let isInView = (0.02...0.98).contains(walker.face.centre.x)
                let people = [friend] + (isInView ? [walker] : [])
                return SceneReading(
                    time: time,
                    faces: people.map { Play.shaken($0.face, by: 0.003, &random) },
                    bodies: people.map { Play.shaken($0.body, by: 0.005, &random) }
                )
            }
            let wrong = states.dropFirst(6).filter { abs(($0.subject?.centre.x ?? 0) - 0.5) > 0.06 }
            #expect(wrong.count <= 2, "seed \(seed): \(wrong.count) frames")
        }
    }

    @Test("a smaller friend in the same place is not taken for the one who left")
    func smallerFriendInTheSamePlace() throws {
        let near = Figure(x: 0.5, top: 0.05, height: 0.9)
        let far = Figure(x: 0.5, top: 0.4, height: 0.4)
        let states = Play.watch(seconds: 3) { time, _ in
            if time < 1 { return SceneReading(time: time, faces: [near.face], bodies: [near.body]) }
            if time < 1.35 { return SceneReading(time: time) }
            return SceneReading(time: time, faces: [far.face], bodies: [far.body])
        }
        let subject = try #require(states[Int(1.75 * 12)].subject)
        #expect(subject.height < 0.5)
    }

    @Test("after turning to someone else, the advice is about them right away")
    func newPerson() throws {
        let first = Figure(x: 0.5, top: 0.3, height: 0.6)
        let second = Figure(x: 0.4, top: 0.3, height: 0.55)
        let states = Play.watch(seconds: 3) { time, _ in
            // A quick turn: the first friend leaves on the left, and the other one is there a moment later.
            let turn = max(0, time - 1) * 1.2
            if turn < 0.55 {
                let body = FrameRect(
                    x: first.body.x - turn,
                    y: first.body.y,
                    width: first.body.width,
                    height: first.body.height
                )
                return SceneReading(time: time, bodies: [body])
            }
            return SceneReading(time: time, faces: [second.face], bodies: [second.body])
        }
        let settled = try #require(states[Int(2.3 * 12)].subject)
        #expect(abs(settled.centre.x - 0.4) < 0.05)
    }
}
