import Testing

@testable import ReframeCore

@Suite("Finding people")
struct PeopleFinderTests {
    private let face = FrameRect(x: 0.4, y: 0.2, width: 0.1, height: 0.12)

    @Test("a face and the body under it are one person")
    func joinsFaceAndBody() throws {
        let body = FrameRect(x: 0.33, y: 0.18, width: 0.25, height: 0.6)
        let people = PeopleFinder.people(faces: [face], bodies: [body])
        #expect(people.count == 1)
        #expect(people[0].face == face)
        #expect(people[0].box.maxY == body.maxY)
        #expect(people[0].box.y < face.y, "the box includes the hair")
    }

    @Test("a tourist in front of a friend's back does not take the friend's body")
    func farFace() {
        let friend = FrameRect(x: 0.3, y: 0.2, width: 0.3, height: 0.72)
        let tourist = FrameRect(x: 0.42, y: 0.35, width: 0.03, height: 0.035)
        let people = PeopleFinder.people(faces: [tourist], bodies: [friend])
        #expect(people.count == 2)
        #expect(people.contains { $0.face == nil && $0.box == friend })
    }

    @Test("tiny figures are not people to frame")
    func tiny() {
        #expect(PeopleFinder.people(faces: [], bodies: [FrameRect(x: 0.5, y: 0.8, width: 0.03, height: 0.08)]).isEmpty)
        #expect(PeopleFinder.people(faces: [FrameRect(x: 0.5, y: 0.8, width: 0.01, height: 0.012)], bodies: []).isEmpty)
    }

    @Test("a face says how tall the whole person would be")
    func stature() {
        let closeUp = Person(
            box: FrameRect(x: 0.2, y: 0.1, width: 0.6, height: 0.9),
            face: FrameRect(x: 0.4, y: 0.2, width: 0.2, height: 0.25)
        )
        #expect(closeUp.stature > 1.5)
        #expect(Person(box: FrameRect(x: 0, y: 0, width: 0.2, height: 0.7)).stature == 0.7)
    }
}

@Suite("Composing")
struct ComposerTests {
    /// Where a point of the current picture lands in the suggested one.
    private func landing(_ point: FramePoint, in suggestion: FrameSuggestion) -> FramePoint {
        FramePoint(
            x: (point.x - suggestion.frame.x) / suggestion.scale,
            y: (point.y - suggestion.frame.y) / suggestion.scale
        )
    }

    private func person(x: Double, top: Double, height: Double) -> Subject {
        let face = FrameRect(x: x - height * 0.05, y: top + height * 0.03, width: height * 0.1, height: height * 0.1)
        let box = FrameRect(x: x - height * 0.16, y: top, width: height * 0.32, height: height)
        return Subject(people: [Person(box: box, face: face)])
    }

    @Test("a standing person goes to the nearest third with whole feet and room above")
    func standingPerson() {
        let subject = person(x: 0.6, top: 0.3, height: 0.5)
        let suggestion = Composer.suggest(for: subject)

        #expect(suggestion.column == .right)
        #expect(abs(landing(suggestion.anchor, in: suggestion).x - 2.0 / 3) < 0.01)
        #expect(landing(FramePoint(x: 0.6, y: subject.box.y), in: suggestion).y >= 0.059)
        #expect(landing(FramePoint(x: 0.6, y: subject.box.maxY), in: suggestion).y <= 0.951)
    }

    @Test("a close portrait has the eyes near the upper third and the whole head", arguments: [0.12, 0.2, 0.3, 0.5])
    func portrait(faceHeight: Double) {
        let face = FrameRect(x: 0.35, y: 0.4, width: faceHeight * 0.8, height: faceHeight)
        let subject = Subject(people: [Person(box: PeopleFinder.headBox(of: face), face: face)])
        let suggestion = Composer.suggest(for: subject)
        #expect(landing(FramePoint(x: 0.5, y: subject.box.y), in: suggestion).y >= 0.05)
        #expect((0.3...0.45).contains(landing(suggestion.anchor, in: suggestion).y))
    }

    @Test("a cramped person asks for room")
    func size() {
        let cramped = Composer.suggest(for: person(x: 0.5, top: 0.02, height: 0.94))
        #expect(cramped.scale > 1)
        #expect(cramped.needsRoom)
    }

    @Test("someone small in a view stays small, and the view stays", arguments: [0.15, 0.25, 0.35])
    func personInALandscape(height: Double) {
        let suggestion = Composer.suggest(for: person(x: 1.0 / 3, top: 0.92 - height, height: height))
        #expect(suggestion.scale == 1)
        #expect(abs(suggestion.frame.y) < 0.02, "no tilting away from the mountain")
        #expect(abs(suggestion.frame.x) < 0.01, "already on a third")
    }

    @Test("a half-length portrait is not told to step back for the missing legs")
    func halfLength() {
        let face = FrameRect(x: 0.42, y: 0.25, width: 0.16, height: 0.2)
        let subject = Subject(people: [Person(box: FrameRect(x: 0.2, y: 0.18, width: 0.6, height: 0.82), face: face)])
        #expect(!Composer.suggest(for: subject).needsRoom)
    }

    @Test("feet cut off at the ankles ask for room")
    func cutFeet() {
        let face = FrameRect(x: 0.45, y: 0.14, width: 0.1, height: 0.13)
        let subject = Subject(people: [Person(box: FrameRect(x: 0.35, y: 0.1, width: 0.3, height: 0.9), face: face)])
        let suggestion = Composer.suggest(for: subject)
        #expect(suggestion.needsRoom)
        let feet = 0.1 + 0.13 * 7.9
        #expect(landing(FramePoint(x: 0.5, y: feet), in: suggestion).y <= 0.96)
    }

    @Test("a group at different heights is not one tall face")
    func parentAndChild() {
        let parent = Person(
            box: FrameRect(x: 0.3, y: 0.4, width: 0.25, height: 0.6),
            face: FrameRect(x: 0.38, y: 0.44, width: 0.11, height: 0.14)
        )
        let child = Person(
            box: FrameRect(x: 0.55, y: 0.64, width: 0.2, height: 0.36),
            face: FrameRect(x: 0.6, y: 0.68, width: 0.1, height: 0.12)
        )
        #expect(Composer.suggest(for: Subject(people: [parent, child])).scale == 1)
    }

    @Test("selfies get no advice about distance and prefer the middle")
    func selfie() {
        let face = FrameRect(x: 0.36, y: 0.28, width: 0.3, height: 0.4)
        let subject = Subject(people: [Person(box: PeopleFinder.headBox(of: face), face: face)])
        let suggestion = Composer.suggest(for: subject, side: .front)
        #expect(suggestion.scale == 1)
        #expect(suggestion.column == .centre)
    }

    @Test("a wide group stays inside the frame")
    func wideGroup() {
        let people = [0.02, 0.35, 0.68].map { left in
            Person(
                box: FrameRect(x: left, y: 0.3, width: 0.28, height: 0.6),
                face: FrameRect(x: left + 0.1, y: 0.32, width: 0.07, height: 0.08)
            )
        }
        let subject = Subject(people: people)
        let suggestion = Composer.suggest(for: subject)
        #expect(landing(FramePoint(x: subject.box.x, y: 0.5), in: suggestion).x >= 0.049)
        #expect(landing(FramePoint(x: subject.box.maxX, y: 0.5), in: suggestion).x <= 0.951)
        #expect(suggestion.column == .centre)
    }

    @Test("objects land on a third or in the middle, wherever they start", arguments: [0.1, 0.35, 0.5, 0.65, 0.9])
    func objects(position: Double) {
        let box = FrameRect(centre: FramePoint(x: position, y: position), width: 0.3, height: 0.3)
        let suggestion = Composer.suggest(for: Subject(object: box))
        let place = landing(box.centre, in: suggestion)
        let lines = [1.0 / 3, 0.5, 2.0 / 3]
        #expect(lines.contains { abs($0 - place.x) < 0.01 })
        #expect(lines.contains { abs($0 - place.y) < 0.01 })
    }

    @Test("the column on screen wins a close call")
    func staysLoyal() {
        let middle = person(x: 0.5, top: 0.3, height: 0.45)
        for column in [FrameSuggestion.Column.left, .right] {
            let shown = Composer.framing(middle, in: column, side: .back, tuning: Composer.Tuning())
            #expect(Composer.suggest(for: middle, keeping: shown).column == column)
        }
    }

    @Test("what was decided stays decided at the limit")
    func staysDecided() {
        // Just past halfway between the upper line and the middle.
        func thing(_ middle: Double) -> Subject {
            Subject(object: FrameRect(centre: FramePoint(x: 0.35, y: middle), width: 0.3, height: 0.3))
        }
        let upper = Composer.suggest(for: thing(0.40))
        #expect(upper.choices.row == 1.0 / 3)
        #expect(Composer.suggest(for: thing(0.43)).choices.row == 0.5)
        #expect(Composer.suggest(for: thing(0.43), keeping: upper).choices.row == 1.0 / 3)
        #expect(Composer.suggest(for: thing(0.46), keeping: upper).choices.row == 0.5)

        func cutOff(_ bottom: Double) -> Subject { person(x: 0.4, top: 0.2, height: bottom - 0.2) }
        let cut = Composer.suggest(for: cutOff(0.975))
        #expect(cut.choices.isCutOff)
        #expect(!Composer.suggest(for: cutOff(0.96)).choices.isCutOff)
        #expect(Composer.suggest(for: cutOff(0.96), keeping: cut).choices.isCutOff)
        #expect(!Composer.suggest(for: cutOff(0.94), keeping: cut).choices.isCutOff)
    }

    @Test("every suggestion is usable", arguments: 0..<200)
    func alwaysSane(seed: Int) {
        var random = SeededRandom(seed: UInt64(seed))
        let width = Double.random(in: 0.05...0.9, using: &random)
        let height = Double.random(in: 0.05...0.9, using: &random)
        let box = FrameRect(
            x: Double.random(in: 0...(1 - width), using: &random),
            y: Double.random(in: 0...(1 - height), using: &random),
            width: width,
            height: height
        )
        let suggestion = Composer.suggest(
            for: seed.isMultiple(of: 2) ? Subject(people: [Person(box: box)]) : Subject(object: box)
        )
        #expect((0.35...1.6).contains(suggestion.scale))
        #expect((0...1).contains(suggestion.score))
        #expect(suggestion.frame.x.isFinite && suggestion.frame.y.isFinite)
    }
}

/// The same "random" numbers on every run, so a failure can be repeated.
struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E37_79B9_7F4A_7C15 &+ 1 }

    mutating func next() -> UInt64 {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return state
    }
}
