import Foundation
import Testing

@testable import ReframeCore

@Suite("Blinks")
struct BlinkTests {
    /// The outline of an eye, turned by an angle.
    private func outline(width: Double, height: Double, angle: Double = 0) -> [FramePoint] {
        (0..<8).map { index in
            let turn = Double(index) / 8 * 2 * .pi
            let (x, y) = (cos(turn) * width / 2, sin(turn) * height / 2)
            return FramePoint(x: x * cos(angle) - y * sin(angle), y: x * sin(angle) + y * cos(angle))
        }
    }

    private func person(_ openness: Double, x: Double = 0.4, size: Double = 0.1) -> EyeReading {
        EyeReading(face: FrameRect(x: x, y: 0.3, width: size, height: size), openness: openness)
    }

    @Test("openness is height next to width, however the head is tilted", arguments: [0, 0.4, 1.2])
    func openness(angle: Double) throws {
        let open = try #require(EyeReading.openness(of: outline(width: 0.04, height: 0.012, angle: angle)))
        #expect(abs(open - 0.3) < 0.01)
        let closed = try #require(EyeReading.openness(of: outline(width: 0.04, height: 0.002, angle: angle)))
        #expect(closed < 0.06)
        #expect(EyeReading.openness(of: []) == nil)
        #expect(EyeReading.openness(of: Array(repeating: FramePoint(x: 0, y: 0), count: 6)) == nil)
    }

    @Test("a wink is not a blink")
    func wink() throws {
        let face = FrameRect(x: 0.4, y: 0.3, width: 0.1, height: 0.1)
        let eyes = [outline(width: 0.04, height: 0.002), outline(width: 0.04, height: 0.012)]
        #expect(try #require(EyeReading(face: face, eyes: eyes)).openness > 0.25)
    }

    @Test("everyone is compared with themselves, so narrow eyes are not closed eyes")
    func ownMeasure() {
        let looks = Array(repeating: [person(0.16), person(0.4, x: 0.7)], count: 5)
        #expect(BlinkCheck.count(in: [person(0.15), person(0.33, x: 0.7)], after: looks) == 0)
        // Exactly as open as the first person's open eyes, and closed for the second.
        #expect(BlinkCheck.count(in: [person(0.15), person(0.15, x: 0.7)], after: looks) == 1)
        #expect(BlinkCheck.count(in: [person(0.03), person(0.04, x: 0.7)], after: looks) == 2)
    }

    @Test("blinking afterwards, sunglasses, strangers and too few looks say nothing")
    func doubts() {
        let blinkedLater = [0.3, 0.05, 0.04, 0.3, 0.3, 0.3].map { [person($0)] }
        #expect(BlinkCheck.count(in: [person(0.29)], after: blinkedLater) == 0)
        #expect(BlinkCheck.count(in: [person(0.04)], after: blinkedLater) == 1)
        #expect(BlinkCheck.count(in: [person(0.03)], after: Array(repeating: [person(0.08)], count: 5)) == 0)
        #expect(BlinkCheck.count(in: [person(0.03, x: 0.1)], after: Array(repeating: [person(0.3)], count: 5)) == 0)
        #expect(BlinkCheck.count(in: [person(0.03)], after: [[person(0.3)], [person(0.3)]]) == 0)
        #expect(BlinkCheck.count(in: [], after: []) == 0)
    }

    @Test("cheek to cheek, nobody is measured with somebody else's eyes")
    func cheekToCheek() {
        let photo = [person(0.15), person(0.36, x: 0.49)]
        // The first one turns away right after the shot.
        #expect(BlinkCheck.count(in: photo, after: Array(repeating: [person(0.36, x: 0.49)], count: 6)) == 0)
    }

    @Test("a slow blink that goes on after the shot is still found, a face in the distance is not judged")
    func slowAndSmall() {
        let looks = [0.04, 0.04, 0.05, 0.05, 0.3, 0.3].map { [person($0)] }
        #expect(BlinkCheck.count(in: [person(0.03)], after: looks) == 1)
        let stranger = Array(repeating: [person(0.3, size: 0.02)], count: 6)
        #expect(BlinkCheck.count(in: [person(0.03, size: 0.02)], after: stranger) == 0)
    }

    @Test("a selfie is saved the other way round")
    func mirrored() {
        let reading = person(0.3, x: 0.1).mirrored
        #expect(abs(reading.face.x - 0.8) < 1e-9)
        #expect(abs(reading.mirrored.face.x - 0.1) < 1e-9)
    }
}
