import Testing

@testable import ReframeCore

@Suite("What to tell people in front of the camera")
struct CallOutTests {
    private func person(from left: Double, to right: Double, face: ClosedRange<Double>?) -> Person {
        Person(
            box: FrameRect(x: left, y: 0.2, width: right - left, height: 0.7),
            face: face.map { FrameRect(x: $0.lowerBound, y: 0.22, width: $0.upperBound - $0.lowerBound, height: 0.08) }
        )
    }

    @Test("a friend who is half out of the picture brings everybody closer together")
    func groups() {
        let inside = person(from: 0.4, to: 0.6, face: 0.46...0.54)
        let half = person(from: 0.88, to: 1, face: 0.94...1)
        #expect(Subject(people: [inside, half]).callOut == .closerTogether)
        #expect(Subject(people: [inside, person(from: 0.9, to: 1, face: nil)]).callOut == .closerTogether)
        #expect(Subject(people: [half]).callOut == .moreToTheMiddle)
    }

    @Test("an elbow at the edge, everybody inside and things need no words")
    func fine() {
        let elbow = person(from: 0, to: 0.4, face: 0.16...0.28)
        #expect(Subject(people: [elbow, person(from: 0.5, to: 0.8, face: 0.6...0.7)]).callOut == nil)
        #expect(Subject(object: .full).callOut == nil)
        // Selfies: shoulders at the edge and every face whole.
        let pair = [person(from: 0, to: 0.5, face: 0.12...0.42), person(from: 0.4, to: 1, face: 0.55...0.85)]
        #expect(Subject(people: pair).callOut == nil)
        #expect(Subject(people: [person(from: 0, to: 1, face: 0.27...0.73)]).callOut == nil)
    }

    @Test("a wide group hears it too, although the phone should be turned first")
    func wideGroup() {
        var engine = GuidanceEngine()
        let people = [0.0, 0.3, 0.55, 0.8].map { person(from: $0, to: $0 + 0.18, face: nil) }
        var scene = SceneReading(time: 0, hold: .portrait)
        scene.bodies = people.map { FrameRect(x: $0.box.x, y: 0.4, width: 0.18, height: 0.35) }
        let state = engine.update(scene)
        #expect(state.advice?.move == .turnSideways)
        #expect(state.callOut == .closerTogether)
    }

    @Test("the settings follow each other in a circle")
    func settings() {
        #expect(TimerSetting.off.next == .short)
        #expect(TimerSetting.off.next.next.next == .off)
    }
}
