import Testing

@testable import ReframeCore

/// Paints small grey pictures of a person in front of something.
private struct Painter {
    static let width = 96
    static let height = 128
    var dots = [UInt8](repeating: 190, count: width * height)
    let person: Person

    /// - Parameter x: The middle of the person, in shares of the picture.
    init(x: Double = 0.4, top: Double = 0.3, headHeight: Double = 0.09, seed: UInt64 = 1) {
        let face = FrameRect(
            x: x - headHeight * 0.45,
            y: top + headHeight * 0.26,
            width: headHeight * 0.9,
            height: headHeight * 0.74
        )
        person = Person(
            box: FrameRect(x: x - headHeight, y: top, width: headHeight * 2, height: min(0.98 - top, headHeight * 7.5)),
            face: face
        )
        var random = SeededRandom(seed: seed)
        for index in dots.indices { dots[index] = UInt8(clamping: 190 + Int.random(in: -5...5, using: &random)) }
    }

    /// Paints everywhere where this is true, by share of the picture.
    mutating func paint(_ colour: UInt8, where isInside: (Double, Double) -> Bool) {
        for row in 0..<Self.height {
            for column in 0..<Self.width
            where isInside((Double(column) + 0.5) / Double(Self.width), (Double(row) + 0.5) / Double(Self.height)) {
                dots[row * Self.width + column] = colour
            }
        }
    }

    /// The person goes in front of everything.
    func look(with others: [Person] = []) -> Merger? { find(with: others).first?.merger }

    func find(with others: [Person] = []) -> [Merger.Finding] {
        var painter = self
        for someone in others + [person] {
            painter.paint(90) { someone.box.contains(FramePoint(x: $0, y: $1)) && $1 > someone.head.maxY }
            painter.paint(120) { someone.head.contains(FramePoint(x: $0, y: $1)) }
        }
        return Merger.find(
            brightness: painter.dots,
            width: Self.width,
            height: Self.height,
            people: [person] + others
        )
    }
}

@Suite("What is behind a head")
struct MergerTests {
    @Test("a pole or a trunk right above the head, and which way to step", arguments: [-0.02, 0.02], [50, 250])
    func pole(offset: Double, colour: UInt8) {
        for width in [0.015, 0.03] {
            var painter = Painter()
            painter.paint(colour) { x, y in abs(x - 0.4 - offset) < width / 2 && y < 0.7 }
            #expect(painter.look() == .standing(isRight: offset > 0), "\(width) wide")
        }
    }

    @Test("a thin wire next to a thick pole is no second pole")
    func wire() {
        var painter = Painter()
        painter.paint(75) { x, y in abs(x - 0.39) < 0.015 && y < 0.7 }
        painter.paint(165) { x, y in abs(x - 0.29 - y * 0.05) < 0.008 && y < 0.7 }
        #expect(painter.look() == .standing(isRight: false))
    }

    @Test("a leaning pole counts too")
    func leaning() {
        var painter = Painter()
        painter.paint(50) { x, y in abs(x - 0.4 - (0.3 - y) * 0.08) < 0.012 && y < 0.7 }
        #expect(painter.look() != nil)
    }

    @Test("a peak like a pointed hat")
    func peak() {
        var painter = Painter()
        painter.paint(110) { x, y in y > 0.2 + abs(x - 0.41) * 0.9 }
        #expect(painter.look() == .standing(isRight: true))
    }

    @Test("a horizon through the head, and none through the shoulders or above the hair")
    func horizon() {
        for (line, isBad) in [(0.35, true), (0.37, true), (0.45, false), (0.25, false)] {
            var painter = Painter()
            painter.paint(80) { _, y in y > line }
            #expect((painter.look() == .horizon) == isBad, "at \(line)")
        }
    }

    @Test("nothing to say about a plain sky, a pole or a peak beside the head, a wall, or the edge of a house")
    func calm() {
        var pictures: [String: Painter] = ["sky": Painter()]
        var pole = Painter()
        pole.paint(50) { x, y in abs(x - 0.55) < 0.015 && y < 0.7 }
        pictures["pole beside"] = pole
        var peak = Painter()
        peak.paint(110) { x, y in y > 0.15 + abs(x - 0.75) * 0.6 }
        pictures["peak beside"] = peak
        var house = Painter()
        house.paint(70) { x, _ in x > 0.41 }
        pictures["house edge"] = house
        var wall = Painter()
        wall.paint(60) { _, _ in true }
        pictures["dark wall"] = wall
        var fence = Painter()
        fence.paint(60) { x, y in Int(x * 24) % 2 == 0 && y > 0.5 }
        pictures["fence below"] = fence
        for (name, painter) in pictures { #expect(painter.look() == nil, "\(name)") }
    }

    @Test("a lamp post that leans and ends soon")
    func lampPost() {
        for lean in [-0.12, 0, 0.12] {
            var painter = Painter(headHeight: 0.2)
            painter.paint(80) { x, y in abs(x - 0.4 - (0.3 - y) * lean) < 0.018 && y > 0.17 }
            painter.paint(90) { x, y in abs(x - 0.4 - 0.13 * lean) < 0.07 && y > 0.15 && y < 0.17 }
            #expect(painter.look() != nil, "leans by \(lean)")
        }
    }

    @Test("a curtain, a cloth that ends at the ear, and letters on a sign are no poles and no peaks")
    func cloth() {
        var curtain = Painter(headHeight: 0.13)
        curtain.paint(110) { _, _ in true }
        // One fold is deeper than the others.
        curtain.paint(92) { x, _ in Int(x * 32) % 2 == 0 }
        curtain.paint(80) { x, _ in abs(x - 0.4) < 0.015 }
        #expect(curtain.look() == nil)
        var cloth = Painter(headHeight: 0.14)
        cloth.paint(20) { _, _ in true }
        cloth.paint(230) { x, _ in x > 0.45 && x < 0.49 }
        #expect(cloth.look() == nil)
        var sign = Painter(top: 0.4, headHeight: 0.14)
        sign.paint(60) { _, _ in true }
        sign.paint(200) { x, y in
            let letter = Int(x * 24)
            return y > (letter % 2 == 0 ? 0.36 : 0.2 + abs(x - 0.4) * 0.5) && y < 0.38
        }
        #expect(sign.look() == nil)
    }

    @Test("bricks and tiles are no horizon", arguments: [0.05, 0.08, 0.12])
    func bricks(height: Double) {
        var wall = Painter(headHeight: 0.18)
        wall.paint(150) { _, _ in true }
        wall.paint(90) { _, y in y.truncatingRemainder(dividingBy: height) < 0.02 }
        #expect(wall.look() == nil)
    }

    @Test("leaves and rocks of every kind are no pole", arguments: 1...20)
    func texture(seed: Int) {
        var random = SeededRandom(seed: UInt64(seed))
        var painter = Painter(seed: UInt64(seed))
        for index in painter.dots.indices { painter.dots[index] = UInt8.random(in: 60...200, using: &random) }
        #expect(painter.look() == nil)
    }

    @Test("a friend next to the head is no background, and far away heads are too small to tell")
    func friends() {
        let friend = Person(box: FrameRect(x: 0.34, y: 0.1, width: 0.1, height: 0.8))
        #expect(Painter().look(with: [friend]) == nil)
        var far = Painter(headHeight: 0.03)
        far.paint(50) { x, y in abs(x - 0.4) < 0.012 && y < 0.7 }
        #expect(far.look() == nil)
    }

    @Test("hair, hats and raised arms above a plain sky are no peak", arguments: [0.0, 0.01, 0.02, 0.04])
    func hats(height: Double) {
        for width in [0.03, 0.06, 0.16] {
            var painter = Painter()
            painter.paint(60) { x, y in
                y > 0.3 - height && y < 0.36 && abs(x - 0.4) < width / 2 * (1 - (0.3 - y) * 8)
            }
            #expect(painter.look() == nil, "\(width) wide")
        }
    }

    @Test("one trunk among many is no reason to step aside")
    func forest() {
        var painter = Painter()
        painter.paint(60) { x, y in abs((x - 0.4).remainder(dividingBy: 0.11)) < 0.015 && y < 0.7 }
        #expect(painter.look() == nil)
    }

    @Test("the rim of an umbrella is no horizon")
    func umbrella() {
        var painter = Painter()
        painter.paint(60) { x, y in abs(x - 0.4) < 0.25 && y > 0.1 && y < 0.35 }
        #expect(painter.look() == nil)
    }

    @Test("close portraits are looked at too, as far as the picture goes", arguments: [0.12, 0.16])
    func close(headHeight: Double) {
        var sea = Painter(x: 1.0 / 3, headHeight: headHeight)
        sea.paint(80) { _, y in y > 0.3 + headHeight * 0.6 }
        #expect(sea.look() == .horizon)
        var peak = Painter(x: 0.45, headHeight: headHeight)
        peak.paint(110) { x, y in y > 0.3 - headHeight * 0.8 + abs(x - 0.46) * 0.8 }
        #expect(peak.look() == .standing(isRight: true))
    }

    @Test("heads that leave the picture or fill it do no harm")
    func edges() {
        let dots = [UInt8](repeating: 100, count: 96 * 128)
        for x in stride(from: -0.5, through: 1.2, by: 0.09) {
            for y in stride(from: -0.5, through: 1.2, by: 0.13) {
                for size in [0.03, 0.12, 0.4, 0.82, 1.5] {
                    let face = FrameRect(x: x, y: y, width: size, height: size)
                    let people = [Person(box: face, face: face)]
                    for (width, height) in [(96, 128), (128, 96)] {
                        #expect(Merger.find(brightness: dots, width: width, height: height, people: people).isEmpty)
                    }
                }
            }
        }
    }

    @Test("a pole behind a stranger belongs to the stranger")
    func stranger() {
        let stranger = Painter(x: 0.8, headHeight: 0.08).person
        var painter = Painter(x: 0.3)
        painter.paint(50) { x, y in abs(x - 0.81) < 0.015 && y < 0.7 }
        #expect(painter.find(with: [stranger]) == [Merger.Finding(.standing(isRight: true), at: stranger.head)])
    }

    /// What is said over time, each time with its first moment.
    private func story(
        seconds: Double,
        x: (Double) -> Double = { _ in 1.0 / 3 },
        isSeen: (Double) -> Bool = { _ in true },
        behind merger: (Double) -> Merger?
    ) -> [String] {
        var engine = GuidanceEngine()
        var said: [String] = []
        for index in 0..<Int(seconds * 12) {
            let time = Double(index) / 12
            let friend = Figure(x: x(time), top: 0.303, height: 0.6)
            var scene = SceneReading(time: time)
            if isSeen(time) {
                scene.faces = [friend.face]
                scene.bodies = [friend.body]
                if index % 6 == 0 { scene.mergers = merger(time).map { [Merger.Finding($0, at: friend.face)] } ?? [] }
            }
            let state = engine.update(scene)
            let words = GuidanceWords.beside(state) ?? GuidanceWords.caption(for: state, isCrooked: false) ?? ""
            if said.last != words { said.append(words) }
        }
        return said
    }

    private static let right = "Something behind the head: step right"

    @Test("a pole that was there all along is said once the aim is right")
    func afterAiming() {
        let said = story(
            seconds: 20,
            x: { $0 < 6 ? 0.55 - 0.02 * $0 : 1.0 / 3 },
            behind: { _ in .standing(isRight: true) }
        )
        #expect(said.contains(Self.right), "\(said)")
        #expect(said.last == "Now")
    }

    @Test("a missed look does not make the words flicker, and coming back is no news")
    func steady() {
        for every in [2, 3] {
            let said = story(seconds: 12) { Int($0 * 2) % every == 1 ? nil : .standing(isRight: true) }
            #expect(said.filter { $0 == Self.right }.count == 1, "\(said)")
        }
        let said = story(
            seconds: 30,
            isSeen: { $0.truncatingRemainder(dividingBy: 9) < 7 },
            behind: { _ in .standing(isRight: true) }
        )
        #expect(said.filter { $0 == Self.right }.count == 1, "\(said)")
    }

    @Test("the words follow when the side changes")
    func changes() {
        let said = story(seconds: 8) { .standing(isRight: $0 < 2) }
        #expect(said.suffix(3) == [Self.right, "Something behind the head: step left", "Now"], "\(said)")
    }

    @Test("a pole behind somebody else is not said")
    func someoneElse() {
        let friend = Figure(x: 1.0 / 3, top: 0.303, height: 0.6)
        var engine = GuidanceEngine()
        for index in 0..<60 {
            var scene = SceneReading(time: Double(index) / 12, faces: [friend.face], bodies: [friend.body])
            let elsewhere = FrameRect(x: 0.8, y: 0.3, width: 0.05, height: 0.05)
            scene.mergers = [Merger.Finding(.standing(isRight: true), at: elsewhere)]
            #expect(engine.update(scene).hint == nil)
        }
    }

    @Test("it is said after two looks, once everything else is right, for a while, and never holds the light back")
    func words() {
        let friend = Figure(x: 1.0 / 3, top: 0.303, height: 0.6)
        var engine = GuidanceEngine()
        let states = (0..<(12 * 12)).map { index in
            let time = Double(index) / 12
            var scene = SceneReading(time: time, faces: [friend.face], bodies: [friend.body])
            if index % 6 == 0 { scene.mergers = [Merger.Finding(.standing(isRight: true), at: friend.face)] }
            return engine.update(scene)
        }
        #expect(states[3].hint == nil)
        #expect(states[24].isAligned)
        #expect(GuidanceWords.caption(for: states[24], isCrooked: false) == "Now", "the light and the words agree")
        #expect(GuidanceWords.beside(states[24]) == "Something behind the head: step right")
        #expect(states.last?.isAligned == true)
        #expect(states.last?.hint == nil, "said once is enough")
        #expect(states.dropFirst(5).allSatisfy { $0.isAligned })
    }
}

@Suite("The view next to somebody")
struct ViewBesideTests {
    private func column(personAt x: Double, view: FrameRect?) -> FrameSuggestion.Column {
        let friend = Figure(x: x, top: 0.3, height: 0.6)
        var subject = Subject(people: [Person(box: friend.body, face: friend.face)])
        subject.view = view
        return Composer.suggest(for: subject).column
    }

    @Test("a friend goes to the side that keeps the peak in the picture")
    func peak() {
        let peak = FrameRect(x: 0.82, y: 0.1, width: 0.18, height: 0.25)
        #expect(column(personAt: 0.54, view: nil) == .right)
        #expect(column(personAt: 0.54, view: peak) == .left)
        #expect(column(personAt: 0.46, view: FrameRect(x: 0, y: 0.1, width: 0.18, height: 0.25)) == .right)
    }

    @Test("a view that stays in the picture either way changes nothing")
    func inBoth() {
        let peak = FrameRect(x: 0.4, y: 0.05, width: 0.2, height: 0.15)
        for x in [0.3, 0.42, 0.6, 0.7] {
            #expect(column(personAt: x, view: peak) == column(personAt: x, view: nil), "at \(x)")
        }
    }

    @Test("the person themselves and small things are no view")
    func noView() {
        let friend = Figure(x: 0.4, top: 0.3, height: 0.6)
        let person = Person(box: friend.body, face: friend.face)
        let scene = SceneReading(
            time: 0,
            objects: [
                Subject(object: friend.body, confidence: 0.9),
                Subject(object: FrameRect(x: 0.8, y: 0.8, width: 0.05, height: 0.05), confidence: 0.9),
                Subject(object: FrameRect(x: 0.7, y: 0.1, width: 0.2, height: 0.2), confidence: 0.2),
            ]
        )
        #expect(scene.views(beside: [person]).isEmpty)
    }

    @Test("a view on each side does not swing the arrow", arguments: [0.44, 0.5, 0.56])
    func twoViews(x: Double) {
        let states = Play.watch(seconds: 20, seed: 3) { time, random in
            let friend = Figure(x: x, top: 0.3, height: 0.6)
            var scene = SceneReading(time: time, faces: [friend.face], bodies: [friend.body])
            scene.objects = [0.0, 0.8].map { left in
                Subject(
                    object: FrameRect(x: left, y: 0.1, width: 0.2, height: 0.25),
                    confidence: .random(in: 0.6...0.8, using: &random)
                )
            }
            return scene
        }
        #expect(Play.story(states).count <= 2, "\(Play.story(states))")
    }

    @Test("the advice stays calm when the view is seen only now and then")
    func calm() {
        for seed in 1...5 {
            let states = Play.watch(seconds: 15, seed: UInt64(seed)) { time, random in
                let friend = Figure(x: 0.52, top: 0.3, height: 0.6)
                var scene = SceneReading(
                    time: time,
                    faces: [Play.shaken(friend.face, by: 0.003, &random)],
                    bodies: [Play.shaken(friend.body, by: 0.005, &random)]
                )
                if Double.random(in: 0...1, using: &random) < 0.15 {
                    let peak = FrameRect(x: 0.8, y: 0.1, width: 0.2, height: 0.25)
                    scene.objects = [Subject(object: Play.shaken(peak, by: 0.01, &random), confidence: 0.7)]
                }
                return scene
            }
            #expect(Play.story(states).count <= 3, "\(Play.story(states))")
        }
    }
}
