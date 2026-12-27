import Foundation
import Testing

@testable import ReframeCore

@Suite("The horizon in a view")
struct HorizonTests {
    private static let (width, height) = (96, 128)

    /// Draws a place from its brightness at every point.
    private func draw(_ brightness: (Double, Double) -> Double) -> [UInt8] {
        (0..<Self.height).flatMap { row in
            (0..<Self.width).map { column in
                let value = brightness(Double(column) / Double(Self.width), Double(row) / Double(Self.height))
                return UInt8(min(255, max(0, value)))
            }
        }
    }

    private func lines(_ brightness: (Double, Double) -> Double) -> [HorizonLine] {
        HorizonLine.find(brightness: draw(brightness), width: Self.width, height: Self.height)
    }

    private func clouds(_ x: Double, _ y: Double) -> Double { 30 * sin(x * 17 + y * 9) * cos(y * 23 - x * 5) }
    private func waves(_ x: Double, _ y: Double) -> Double { 2 * sin(x * 60) * cos(y * 90) }

    @Test("sea under clouds has more to see above, and a beach under an empty sky below")
    func sides() throws {
        let sea = lines { x, y in y < 0.5 ? 200 + clouds(x, y) : 90 + waves(x, y) }
        #expect(sea.count == 1)
        #expect(abs(try #require(sea.first).row - 0.5) < 0.02)
        #expect(sea.first?.richer == .sky)
        let beach = lines { x, y in y < 0.46 ? 210 - y * 40 : 110 + clouds(x * 2, y * 2) }
        #expect(beach.first?.richer == .ground)
        #expect(lines { _, y in y < 0.5 ? 200 : 90 }.first?.richer == nil, "both are empty")
        #expect(lines { x, y in y < 0.5 ? 190 + x * 24 : 90 }.first?.richer == nil, "light from one side")
        let glow = lines { x, y in
            y < 0.5 ? 170 + 60 * exp(-(pow(x - 0.6, 2) + pow(y - 0.45, 2)) * 12) : 60 + waves(x, y)
        }
        #expect(glow.first?.richer != .sky, "the glow of the sun is no reason for more sky")
    }

    @Test("a boat in front of it, a slight slope and a soft edge are still a horizon")
    func rough() {
        #expect(
            lines { x, y in (0.4..<0.48).contains(x) && (0.42..<0.55).contains(y) ? 30 : y < 0.5 ? 200 : 90 }.count == 1
        )
        #expect(lines { x, y in y < 0.5 + 0.006 * x ? 200 : 90 }.count == 1)
        #expect(lines { _, y in 145 - 55 * tanh((y - 0.5) * 120) }.count == 1)
    }

    @Test("mountains, houses, blinds and fog have none")
    func none() {
        #expect(lines { x, y in y < 0.5 + 0.1 * sin(x * 9) ? 200 : 90 }.isEmpty)
        let roofs = [0.42, 0.55, 0.38, 0.5, 0.61, 0.45, 0.52, 0.36]
        #expect(lines { x, y in y < roofs[Int(x * 7.99)] ? 200 : 90 }.isEmpty)
        #expect(lines { _, y in Int(y * 32).isMultiple(of: 2) ? 200 : 90 }.isEmpty)
        #expect(lines { _, y in 200 - y * 110 }.isEmpty)
    }

    @Test("a lake that shows the mountains is told from one that does not")
    func mirrors() {
        func range(_ x: Double) -> Double { 0.16 + 0.1 * sin(x * 13) }
        func place(_ x: Double, _ above: Double) -> Double { above < range(x) ? 110 + clouds(x, above) : 220 }
        let mirror = lines { x, y in y < 0.5 ? place(x, 0.5 - y) : place(x, y - 0.5) * 0.75 - 20 }
        #expect(mirror.contains { $0.isMirrored })
        let sea = lines { x, y in y < 0.5 ? 200 + clouds(x, y) : 90 + waves(x, y) }
        #expect(sea.allSatisfy { !$0.isMirrored })
    }

    @Test("the horizon is in the middle when the phone is upright, and lower when it points up")
    func rows() {
        #expect(HorizonLine.row(elevation: 0, zoom: 1, pictureRatio: 0.75) == 0.5)
        #expect(abs(HorizonLine.row(elevation: 10, zoom: 1, pictureRatio: 0.75) - 0.622) < 0.01)
        #expect(HorizonLine.row(elevation: 10, zoom: 2, pictureRatio: 0.75) > 0.7)
        #expect(HorizonLine.row(elevation: -10, zoom: 1, pictureRatio: 4.0 / 3) < 0.35)
        #expect(Gravity(x: 0, y: -1, z: 0).elevation == 0)
        #expect(abs(Gravity(x: 0, y: -0.866, z: 0.5).elevation - 30) < 0.1)
    }

    private func hints(
        _ line: HorizonLine?,
        elevation: Double? = 0,
        seconds: Double = 3,
        change: (inout SceneReading) -> Void = { _ in }
    ) -> [Reason?] {
        var engine = GuidanceEngine()
        return (0..<Int(seconds * 12)).map { frame in
            var scene = SceneReading(time: Double(frame) / 12)
            if frame.isMultiple(of: 6) { scene.horizons = line.map { [$0] } ?? [] }
            change(&scene)
            return engine.update(scene, elevation: elevation).reason
        }
    }

    @Test("says once where there is more to see, and then lets it be")
    func says() {
        let sky = hints(HorizonLine(row: 0.5, richer: .sky), seconds: 12)
        #expect(sky.contains(.moreInTheSky))
        #expect(sky.last == .some(nil))
        #expect(hints(HorizonLine(row: 0.52, richer: .ground)).last == .moreOnTheGround)
    }

    @Test("stays silent when it is no horizon, not in the middle, a mirror, or a matter of taste")
    func silent() {
        let quiet: [(HorizonLine, Double?)] = [
            // A table edge while the phone points down.
            (HorizonLine(row: 0.5, richer: .ground), -25),
            (HorizonLine(row: 0.5, richer: .sky), nil),
            (HorizonLine(row: 0.36, richer: .sky), -11),
            (HorizonLine(row: 0.5, richer: .sky, isMirrored: true), 0),
            (HorizonLine(row: 0.5), 0),
            // The top of a wall, half a metre below the lens and ten metres away.
            (HorizonLine(row: 0.5 + 0.05 * 24 / 34.6, richer: .ground), 0),
            // A window sill.
            (HorizonLine(row: 0.5, richer: .sky), 3),
        ]
        for (line, elevation) in quiet {
            #expect(hints(line, elevation: elevation).allSatisfy { $0 == nil }, "\(line)")
        }
        // A cup on a table that is as high as the lens.
        let cup = hints(HorizonLine(row: 0.5, richer: .ground)) { scene in
            scene.objects = [Subject(object: FrameRect(x: 0.35, y: 0.3, width: 0.3, height: 0.4))]
        }
        #expect(cup.allSatisfy { $0 != .moreOnTheGround })
        // With somebody in the picture the frame is about them.
        let people = hints(HorizonLine(row: 0.5, richer: .sky)) { scene in
            scene.bodies = [FrameRect(x: 0.27, y: 0.3, width: 0.14, height: 0.5)]
        }
        #expect(people.allSatisfy { $0 != .moreInTheSky })
    }

    @Test("never holds the light back")
    func light() {
        var engine = GuidanceEngine()
        let boat = Subject(object: FrameRect(x: 0.19, y: 0.18, width: 0.3, height: 0.3))
        let states = (0..<24).map { frame in
            var scene = SceneReading(time: Double(frame) / 12, objects: [boat])
            scene.horizons = [HorizonLine(row: 0.5, richer: .sky)]
            return engine.update(scene, elevation: 0)
        }
        #expect(states.last?.isAligned == true)
        #expect(states.last?.hint == .halved(richer: .sky))
    }
}
