import Synchronization
import Testing

@testable import ReframeCore

@Suite("Telemetry")
struct TelemetryTests {
    private final class Clock: Sendable {
        let time = Mutex(100.0)
        func advance(_ seconds: Double) { time.withLock { $0 += seconds } }
        func now() -> Double { time.withLock { $0 } }
    }

    @Test("measures rates and analysis times over the last seconds")
    func rates() throws {
        let clock = Clock()
        let telemetry = Telemetry(clock: clock.now)
        clock.advance(0.8)
        telemetry.pictureAppeared()
        for step in 0..<150 {
            clock.advance(1.0 / 30)
            telemetry.frameArrived()
            if step.isMultiple(of: 3) { telemetry.analysisFinished(after: step == 147 ? 0.09 : 0.02) }
        }
        let snapshot = telemetry.snapshot()
        #expect(abs(snapshot.framesPerSecond - 30) < 1)
        #expect(abs(snapshot.analysesPerSecond - 10) < 1)
        #expect(abs(snapshot.analysisMedian - 20) < 0.001)
        #expect(snapshot.analysisSlow <= 90)
        #expect(abs(try #require(snapshot.firstPicture) - 800) < 2)

        clock.advance(10)
        #expect(telemetry.snapshot().framesPerSecond == 0)
    }

    @Test("measures the shutter from press to photo")
    func shutter() throws {
        let clock = Clock()
        let telemetry = Telemetry(clock: clock.now)
        telemetry.photoTaken()
        #expect(telemetry.snapshot().shutterLag == nil)
        telemetry.shutterPressed()
        clock.advance(0.12)
        telemetry.photoTaken()
        #expect(abs(try #require(telemetry.snapshot().shutterLag) - 120) < 1)
    }

    @Test("the log keeps the newest lines and starts with its header")
    func log() {
        let clock = Clock()
        let telemetry = Telemetry(clock: clock.now)
        for number in 0..<2_500 { telemetry.log("event \(number)") }
        let lines = telemetry.report(header: "Reframe 0.1.0 (1)").split(separator: "\n")
        #expect(lines.first == "Reframe 0.1.0 (1)")
        #expect(lines.count <= 2_001)
        #expect(lines.last?.hasSuffix("event 2499") == true)
    }
}
