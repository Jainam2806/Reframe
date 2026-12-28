import Foundation
import Testing

@testable import ReframeCore

/// Places without people: mountains, the sea, a wall.
@Suite("Views")
struct ViewTests {
    // MARK: - Skyline

    private func skyline(_ brightness: (_ x: Double, _ y: Double) -> Double) -> Skyline? {
        let (width, height) = (96, 128)
        var random = SeededRandom(seed: 7)
        let pixels = (0..<height * width).map { index -> UInt8 in
            let value = brightness(Double(index % width) / 96, Double(index / width) / 128)
            return UInt8(min(255, max(0, value + Double.random(in: -3...3, using: &random))))
        }
        return Skyline.find(brightness: pixels, width: width, height: height)
    }

    /// Peaks, by how far down they start.
    private func ridge(_ x: Double) -> Double { 0.42 - 0.16 * sin(x * 5) - 0.05 * sin(x * 17) }

    @Test("finds where mountains begin under a blue sky, also dark ones and ones with snow")
    func mountains() throws {
        for (sky, rock) in [(150.0, 90.0), (200, 120), (110, 200)] {
            let found = try #require(
                skyline { x, y in y < self.ridge(x) ? sky + 40 * y : rock + 25 * sin(x * 60) * sin(y * 70) }
            )
            let rows = (0..<96).map { self.ridge(Double($0) / 96) }.sorted()
            #expect(abs(found.row - rows[48]) < 0.03, "\(found)")
            #expect(abs(found.top - rows[0]) < 0.03, "\(found)")
        }
    }

    @Test("a mast is not the top, and a peak above the picture is")
    func tops() throws {
        let mast = try #require(
            skyline { x, y in y > self.ridge(x) || abs(x - 0.8) < 0.008 ? 80 : 180 }
        )
        #expect(mast.top > 0.15)
        let cut = try #require(skyline { x, y in y > self.ridge(x) - 0.24 ? 80 : 180 })
        #expect(cut.top == 0)
    }

    @Test("walls at the sides are no cut peak, and steep slopes are one line")
    func sides() throws {
        let street = try #require(skyline { x, y in x < 0.2 || x > 0.85 || y > 0.6 ? 90 : 190 })
        #expect(street.top > 0.5)
        let valley = try #require(skyline { x, y in y > 0.75 - abs(x - 0.5) * 1.8 ? 90 : 190 })
        #expect(valley.top < 0.1)
    }

    @Test("knows when the light is behind the land")
    func backlight() throws {
        let noon = try #require(skyline { x, y in y > self.ridge(x) + 0.2 ? 120 + 20 * sin(x * 60) : 140 + 60 * y })
        #expect(!noon.isBacklit)
        let dusk = try #require(skyline { x, y in y > self.ridge(x) + 0.2 ? 20 : 90 + 60 * y })
        #expect(dusk.isBacklit)
        let glow = try #require(skyline { x, y in y > self.ridge(x) + 0.2 ? 110 : 90 + 160 * y })
        #expect(glow.isBacklit)
    }

    @Test("clouds, leaves, a plain wall and a dark room have no skyline")
    func none() {
        #expect(skyline { x, y in 170 + 50 * sin(x * 14 + y * 9) * sin(y * 21) } == nil)
        #expect(skyline { x, y in 120 + 70 * sin(x * 150) * sin(y * 130) } == nil)
        #expect(skyline { _, _ in 180 } == nil)
        #expect(skyline { _, y in 30 + 20 * y } == nil)
        #expect(Skyline.find(brightness: [], width: 96, height: 128) == nil)
    }

    @Test("knows a blue sky from a white one")
    func skyColour() {
        func isBlue(_ sky: [UInt8], ground: [UInt8] = [90, 80, 60], above end: Double = 0.5) -> Bool {
            let half = 16 * 24
            let colours = Array(repeating: sky + [255], count: half) + Array(repeating: ground + [255], count: half)
            return Skyline.isBlue(colours: Array(colours.joined()), width: 24, above: end)
        }
        #expect(isBlue([110, 160, 220]))
        #expect(isBlue([170, 195, 225]), "pale")
        #expect(!isBlue([222, 226, 230]), "a white day, with snow or without")
        #expect(!isBlue([150, 152, 158]), "grey clouds")
        #expect(!isBlue([230, 170, 120]), "evening")
        #expect(!isBlue([222, 226, 230], ground: [40, 90, 200]), "the sea is not the sky")
        #expect(isBlue([110, 160, 220], above: 0), "one row is enough")
        #expect(!Skyline.isBlue(colours: [], width: 24, above: 0.5))
    }

    // MARK: - Guidance

    /// Somebody who stands still, holds the phone and does what it says.
    private struct Visitor {
        var engine = GuidanceEngine()
        var elevation: Double
        var time = 0.0
        /// Degrees above the horizon of the highest peak, and of half the skyline.
        var peak = 9.0
        var ridge = 3.0
        var isObedient = true

        mutating func watch(
            seconds: Double,
            isStraight: Bool = true,
            see: (Visitor, inout SceneReading) -> Void
        ) -> [GuidanceState] {
            (0..<Int(seconds * 12)).map { index in
                var scene = SceneReading(time: time)
                if index.isMultiple(of: 6) {
                    scene.horizons = []
                    scene.isOutdoors = true
                    see(self, &scene)
                }
                let state = engine.update(scene, isStraight: isStraight, elevation: elevation)
                time += 1.0 / 12
                if isObedient {
                    if state.advice?.move == .tiltUp { elevation += 0.7 }
                    if state.advice?.move == .tiltDown { elevation -= 0.7 }
                }
                return state
            }
        }

        func row(_ degrees: Double) -> Double {
            HorizonLine.row(elevation: elevation - degrees, zoom: 1, pictureRatio: 0.75)
        }

        var skyline: Skyline { Skyline(row: row(ridge), top: max(0, row(peak))) }
    }

    @Test("a cut peak gets into the picture, and then the light comes on and stays on")
    func cutPeak() {
        var visitor = Visitor(elevation: 0, peak: 38, ridge: 18)
        let states = visitor.watch(seconds: 6) { $1.skyline = $0.skyline }
        let advice = states.compactMap(\.advice)
        #expect(!advice.isEmpty && advice.allSatisfy { $0.move == .tiltUp })
        #expect(states.first { $0.advice != nil }?.reason == .topIsCutOff)
        #expect(states.last?.isAligned == true)
        #expect(visitor.row(38) > 0.05)
        // It goes one way: nothing, up, hold, now.
        let changes = zip(states, states.dropFirst()).filter { $0.isAligned != $1.isAligned }
        #expect(changes.count == 1)
    }

    @Test("a picture full of empty sky aims lower, but never cuts the peak")
    func emptySky() {
        var visitor = Visitor(elevation: 22, peak: 6, ridge: 2)
        let states = visitor.watch(seconds: 6) { $1.skyline = $0.skyline }
        #expect(states.contains { $0.reason == .muchSky && $0.advice?.move == .tiltDown })
        let asked = states.first { $0.advice != nil }
        #expect(asked.flatMap { GuidanceWords.caption(for: $0, isCrooked: false) } == "Less sky: aim down")
        #expect(states.last?.isAligned == true)

        // One steep peak in the middle of flat land.
        var tower = Visitor(elevation: 22, peak: 43, ridge: 0)
        #expect(tower.watch(seconds: 4) { $1.skyline = $0.skyline }.allSatisfy { $0.advice == nil })
    }

    @Test("nobody loses a snowy summit to less sky: under a white sky it may be there unseen")
    func whiteDay() {
        for isBlue in [true, false] {
            var visitor = Visitor(elevation: 22, peak: 6, ridge: 2)
            let mountains = visitor.watch(seconds: 6) {
                $1.skyline = $0.skyline
                $1.skyline?.isBlue = isBlue
            }
            #expect(mountains.contains { $0.advice != nil } == isBlue)
            // A lake in front of the mountains.
            var walker = Visitor(elevation: 22)
            let lake = walker.watch(seconds: 4) { visitor, scene in
                let row = visitor.row(0)
                scene.horizons = [HorizonLine(row: row)]
                scene.skyline = Skyline(row: row, top: row - 0.02, isBlue: isBlue)
            }
            #expect(lake.contains { $0.advice != nil } == isBlue)
        }
    }

    @Test("a sunset over the sea in the middle asks for more sky once, and the light follows")
    func sunset() {
        var visitor = Visitor(elevation: 0)
        func sea(_ visitor: Visitor, _ scene: inout SceneReading) {
            let row = visitor.row(0)
            if (0.22...0.78).contains(row) { scene.horizons = [HorizonLine(row: row, richer: .sky)] }
        }
        let states = visitor.watch(seconds: 6, see: sea)
        let asked = states.first { $0.advice != nil }
        #expect(asked.flatMap { GuidanceWords.caption(for: $0, isCrooked: false) } == "More sky: aim up")
        #expect(states.last?.isAligned == true)
        #expect(visitor.row(0) > 0.6)
        // The ring closes on the way.
        let amounts = states.compactMap(\.advice).map(\.amount)
        #expect(zip(amounts, amounts.dropFirst()).allSatisfy { $0 >= $1 })

        // Whoever likes it in the middle gets the light too.
        var stubborn = Visitor(elevation: 0, isObedient: false)
        let ignored = stubborn.watch(seconds: 14, see: sea)
        #expect(ignored.last?.isAligned == true && ignored.last?.advice == nil)
        let later = stubborn.watch(seconds: 150, see: sea)
        #expect(later.allSatisfy { $0.isAligned }, "and is not asked again")
    }

    @Test("the light goes out at once when the phone swings to the ground")
    func swing() {
        var visitor = Visitor(elevation: 2)
        let sky = Skyline(row: 0.5, top: 0.3)
        #expect(visitor.watch(seconds: 2) { $1.skyline = sky }.last?.isAligned == true)
        visitor.elevation = -20
        #expect(visitor.watch(seconds: 1) { $1.isOutdoors = nil }.allSatisfy { !$0.isAligned })
    }

    @Test("a dark land under a glowing sky may keep all of it, and a plain blue one may not, also over the sea")
    func dusk() {
        for (isBacklit, isAsked) in [(true, false), (false, true)] {
            var visitor = Visitor(elevation: 20, isObedient: false)
            let states = visitor.watch(seconds: 3) { visitor, scene in
                let row = visitor.row(0)
                scene.horizons = row < 0.78 ? [HorizonLine(row: row)] : []
                scene.skyline = Skyline(row: row, top: row - 0.02, isBacklit: isBacklit)
            }
            #expect(states.contains { $0.reason == .muchSky } == isAsked)
        }
    }

    @Test("a tilted phone waits, and something at once wide and high needs no more than that")
    func straight() {
        let range = Subject(object: FrameRect(x: 0.02, y: 0.3, width: 0.95, height: 0.3), confidence: 0.9)
        var visitor = Visitor(elevation: 2)
        let tilted = visitor.watch(seconds: 3, isStraight: false) { $1.objects = [range] }
        #expect(tilted.allSatisfy { !$0.isAligned })
        #expect(visitor.watch(seconds: 2) { $1.objects = [range] }.last?.isAligned == true)
    }

    @Test("a wall, a street, a table and the sea behind a friend who just left get no light")
    func noView() {
        var room = Visitor(elevation: 2)
        let indoors = room.watch(seconds: 4) { visitor, scene in
            scene.isOutdoors = false
            scene.skyline = visitor.skyline
        }
        #expect(indoors.allSatisfy { $0 == .nothing })
        var shelf = Visitor(elevation: 0)
        let edges = shelf.watch(seconds: 4) { _, scene in
            scene.isOutdoors = false
            scene.horizons = [HorizonLine(row: 0.5, richer: .ground)]
        }
        #expect(edges.allSatisfy { $0 == .nothing })
        var bus = Visitor(elevation: 0)
        let hedge = Subject(object: FrameRect(x: 0, y: 0.5, width: 1, height: 0.5), confidence: 0.9)
        #expect(bus.watch(seconds: 4) { $1.objects = [hedge] }.allSatisfy { !$0.isAligned })
        var street = Visitor(elevation: 2)
        #expect(street.watch(seconds: 4) { _, _ in }.allSatisfy { $0 == .nothing })
        var table = Visitor(elevation: -60)
        #expect(table.watch(seconds: 4) { $1.skyline = $0.skyline }.allSatisfy { $0 == .nothing })

        var visitor = Visitor(elevation: 12)
        let friend = Figure(x: 0.35, top: 0.3, height: 0.6)
        for frame in 0..<24 {
            let scene = SceneReading(time: Double(frame) / 12, faces: [friend.face], bodies: [friend.body])
            _ = visitor.engine.update(scene, elevation: 12)
        }
        visitor.time = 2
        let left = visitor.watch(seconds: 5) { $1.horizons = [HorizonLine(row: $0.row(0))] }
        #expect(left.dropFirst(8).prefix(22).allSatisfy { !$0.isAligned })
        #expect(left.last?.isAligned == true)
    }

    @Test("nobody is asked to zoom in on the sun")
    func sun() {
        var visitor = Visitor(elevation: 9)
        let sun = Subject(object: FrameRect(x: 0.27, y: 0.45, width: 0.12, height: 0.09), confidence: 0.9)
        let states = visitor.watch(seconds: 5) { visitor, scene in
            scene.objects = [sun]
            scene.horizons = [HorizonLine(row: visitor.row(0), richer: .sky)]
        }
        #expect(states.dropFirst(12).allSatisfy { $0.advice?.move.isSizing != true })
    }
}
