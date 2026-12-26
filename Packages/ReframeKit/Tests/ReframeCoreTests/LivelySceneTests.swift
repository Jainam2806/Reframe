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
            case .stepBack: width *= 1 + step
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
