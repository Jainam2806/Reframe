import Foundation
import Testing

@testable import ReframeCore

/// Nobody moves, and only the detector trembles.
@Suite("Still scenes")
struct StillSceneTests {
    @Test("nobody moves, so the advice does not either", arguments: [0.003, 0.006, 0.01])
    func stillness(noise: Double) {
        func check(_ name: String, _ frame: @escaping (Double, inout SeededRandom) -> SceneReading) {
            for seed in 1...3 {
                let story = Play.story(Play.watch(seconds: 20, seed: UInt64(seed), frame))
                #expect(story.count <= 3, "\(name): \(story.prefix(8))")
            }
        }
        for middle in [0.4, 0.4167, 0.43, 0.58] {
            check("a thing at \(middle)") { time, random in
                let box = FrameRect(x: 0.2, y: middle - 0.15, width: 0.3, height: 0.3)
                return SceneReading(time: time, objects: [Subject(object: Play.shaken(box, by: noise, &random))])
            }
        }
        for height in [0.38, 0.40, 0.42, 0.44, 0.46] {
            let figure = Figure(x: 0.34, top: 0.93 - height, height: height)
            check("someone \(height) tall, low in the picture") { time, random in
                SceneReading(
                    time: time,
                    faces: [Play.shaken(figure.face, by: noise / 3, &random)],
                    bodies: [Play.shaken(figure.body, by: noise, &random)]
                )
            }
        }
        for faces in [5.0, 5.4, 5.6, 5.8, 6.2, 8.4, 9] {
            let face = 0.85 / faces
            check("someone cut off after \(faces) faces") { time, random in
                SceneReading(
                    time: time,
                    faces: [
                        Play.shaken(
                            FrameRect(x: 0.5 - face / 2, y: 0.17, width: face, height: face),
                            by: noise / 2,
                            &random
                        )
                    ],
                    bodies: [Play.shaken(FrameRect(x: 0.35, y: 0.15, width: 0.3, height: 0.85), by: noise, &random)]
                )
            }
        }
        for bottom in [0.95, 0.96, 0.97, 0.98] {
            let figure = Figure(x: 0.34, top: 0.2, height: bottom - 0.2, faceShare: 0.13)
            check("feet at \(bottom)") { time, random in
                SceneReading(
                    time: time,
                    faces: [Play.shaken(figure.face, by: noise / 3, &random)],
                    bodies: [Play.shaken(figure.body, by: noise, &random)]
                )
            }
        }
    }

    @Test("two friends side by side stay two friends, even when one is missed now and then", arguments: [1, 0.9, 0.8])
    func couple(rate: Double) {
        let friends = [Figure(x: 0.35, top: 0.3, height: 0.6), Figure(x: 0.47, top: 0.33, height: 0.57)]
        for seed in 1...3 {
            let states = Play.watch(seconds: 15, seed: UInt64(seed)) { time, random in
                var reading = SceneReading(time: time)
                for friend in friends.shuffled(using: &random) {
                    if Double.random(in: 0...1, using: &random) < rate {
                        reading.faces.append(Play.shaken(friend.face, by: 0.003, &random))
                    }
                    if Double.random(in: 0...1, using: &random) < rate {
                        reading.bodies.append(Play.shaken(friend.body, by: 0.005, &random))
                    }
                }
                return reading
            }
            #expect(Play.story(states).count <= 5, "\(Play.story(states))")
        }
    }

    @Test("the light outlasts a blink and goes out soon after the subject has gone")
    func lightGoesOut() throws {
        let friend = Figure(x: 0.667, top: 0.29, height: 0.6)
        let states = Play.watch(seconds: 2.5) { time, _ in
            let isBlink = (1.0...1.2).contains(time)
            return isBlink || time > 1.8
                ? SceneReading(time: time) : SceneReading(time: time, faces: [friend.face], bodies: [friend.body])
        }
        #expect(states[Int(0.6 * 12)...Int(1.8 * 12)].allSatisfy { $0.isAligned })
        #expect(states[Int(2.3 * 12)...].allSatisfy { !$0.isAligned })
    }
}
