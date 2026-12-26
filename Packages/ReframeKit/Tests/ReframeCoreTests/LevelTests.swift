import Foundation
import Testing

@testable import ReframeCore

@Suite("Level")
struct LevelTests {
    /// Gravity for a phone held up and turned clockwise by some degrees.
    private func upright(turned degrees: Double) -> Gravity {
        let radians = degrees * .pi / 180
        return Gravity(x: sin(radians), y: -cos(radians), z: 0)
    }

    private func tilt(_ reading: LevelReading) -> Double? {
        if case .horizon(let tilt) = reading { tilt } else { nil }
    }

    @Test("measures tilt from the way the phone is held", arguments: [0.0, 90, 180, -90])
    func tiltFromHold(resting: Double) throws {
        var level = LevelTracker()
        let measured = try #require(tilt(level.update(upright(turned: resting + 3))))
        #expect(abs(measured - 3) < 1e-6)
    }

    @Test("knows which way the phone is turned")
    func holds() {
        var level = LevelTracker()
        _ = level.update(upright(turned: 90))
        #expect(level.hold == .landscapeRight)
        _ = level.update(upright(turned: -90))
        #expect(level.hold == .landscapeLeft)
    }

    @Test("does not flip between holds near the halfway point")
    func holdHysteresis() {
        var level = LevelTracker()
        _ = level.update(upright(turned: 0))
        _ = level.update(upright(turned: 50))
        #expect(level.hold == .portrait)
        _ = level.update(upright(turned: 60))
        #expect(level.hold == .landscapeRight)
        _ = level.update(upright(turned: 40))
        #expect(level.hold == .landscapeRight)
    }

    @Test("calls it level within half a degree, and tilted from one degree")
    func levelHysteresis() {
        var level = LevelTracker()
        _ = level.update(upright(turned: 0.9))
        #expect(level.isLevel)
        _ = level.update(upright(turned: 1.2))
        #expect(!level.isLevel)
        _ = level.update(upright(turned: -0.8))
        #expect(!level.isLevel)
        _ = level.update(upright(turned: 0.4))
        #expect(level.isLevel)
    }

    /// How often the word "Straighten" comes or goes in a quarter of a minute with a trembling hand.
    private func flickers(around middle: Double) -> (changes: Int, isCrooked: Bool) {
        var level = LevelTracker()
        var random = SeededRandom(seed: 6)
        var changes = 0
        for _ in 0..<450 {
            let before = level.isCrooked
            _ = level.update(upright(turned: middle + Double.random(in: -0.45...0.45, using: &random)))
            if level.isCrooked != before { changes += 1 }
        }
        return (changes, level.isCrooked)
    }

    @Test("a slight tilt is a mistake, a strong one is a choice, and neither flickers")
    func crooked() {
        for middle in stride(from: 0.5, through: 20, by: 0.25) {
            #expect(flickers(around: middle).changes <= 1, "at \(middle) degrees")
        }
        #expect(!flickers(around: 1.5).isCrooked)
        #expect(flickers(around: 4).isCrooked)
        #expect(flickers(around: -4).isCrooked)
        #expect(!flickers(around: 20).isCrooked)
    }

    @Test("turning the phone on its side is not a crooked horizon")
    func quickTurn() {
        for seconds in [0.4, 0.8, 1.2, 1.6] {
            var level = LevelTracker()
            let readings = Int(seconds * 30)
            for reading in 0...readings {
                // A hand starts slowly and stops slowly.
                let turned = 45 * (1 - cos(.pi * Double(reading) / Double(readings)))
                _ = level.update(upright(turned: turned))
                #expect(!level.isCrooked, "in a turn of \(seconds) seconds")
            }
        }
    }

    @Test("switches to the flat guide when pointing down, and keeps the last hold")
    func flat() {
        var level = LevelTracker()
        _ = level.update(upright(turned: 90))
        #expect(level.update(Gravity(x: 0.1, y: -0.05, z: -0.99)) == .flat(offset: FramePoint(x: 0.1, y: 0.05)))
        #expect(level.hold == .landscapeRight)
        // Between the two limits the flat guide stays.
        _ = level.update(Gravity(x: 0.3, y: -0.28, z: -0.91))
        #expect(level.isFlat)
        _ = level.update(Gravity(x: 0.4, y: -0.4, z: -0.82))
        #expect(!level.isFlat)
    }
}
