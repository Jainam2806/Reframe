import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Timer", .timeLimit(.minutes(1)))
struct SelfTimerTests {
    @MainActor
    private final class Log: CountdownVoice {
        var words: [String] = []
        var photos = 0
        var signals = 0
        var isReady = true
        nonisolated init() {}
        func say(_ words: String) { self.words.append(words) }
        func hush() {}
    }

    private let log = Log()

    private func timer(_ setting: TimerSetting) -> SelfTimer {
        let timer = SelfTimer(voice: log, second: .milliseconds(20))
        timer.setting = setting
        return timer
    }

    private func job(
        verdicts: [ShotVerdict] = [],
        _ callOut: @escaping @MainActor () -> CallOut? = { nil }
    ) -> SelfTimer.Job {
        SelfTimer.Job(
            callOut: callOut,
            signal: { log.signals += 1 },
            fire: {
                log.photos += 1
                return verdicts.indices.contains(log.photos - 1) ? verdicts[log.photos - 1] : .good
            }
        )
    }

    @Test("people far away hear how it went, and get one more try after a blink")
    func verdicts() async {
        let ends: [(verdicts: [ShotVerdict], words: [String])] = [
            ([.good], ["Got it"]),
            ([.failed], ["That didn't work"]),
            ([.blinked, .good], ["Someone blinked. One more", "3", "2", "1", "Got it"]),
            ([.blinked, .blinked], ["Someone blinked. One more", "3", "2", "1", "Done"]),
        ]
        for end in ends {
            (log.words, log.photos) = ([], 0)
            let timer = timer(.long)
            timer.press(job(verdicts: end.verdicts))
            await timer.work?.value
            #expect(log.words == ["3", "2", "1"] + end.words)
            #expect(log.photos == end.verdicts.count)
            #expect(!timer.isRunning)
        }
    }

    @Test("whoever is back at the phone before the verdict is not told to pose again")
    func backAtThePhone() async {
        let timer = timer(.long)
        let (gate, open) = AsyncStream<Void>.makeStream()
        timer.press(
            SelfTimer.Job {
                log.photos += 1
                for await _ in gate { break }
                return .blinked
            }
        )
        while log.photos == 0 { await Task.yield() }
        let work = timer.work
        timer.cancel()
        open.yield()
        await work?.value
        #expect(log.words == ["3", "2", "1"])
        #expect(!timer.isRunning && log.photos == 1)
    }

    @Test("counts the last three seconds aloud and takes one photo")
    func counts() async {
        for (setting, signals) in [(TimerSetting.short, 2), (.long, 9)] {
            log.words = []
            log.photos = 0
            log.signals = 0
            let timer = timer(setting)
            timer.press(job())
            #expect(timer.secondsLeft == setting.rawValue)
            await timer.work?.value
            #expect(log.words == ["3", "2", "1"] + (setting == .long ? ["Got it"] : []))
            #expect(log.photos == 1)
            #expect(log.signals == signals)
            #expect(!timer.isRunning)
        }
    }

    @Test("while it waits for a busy camera, a press stops it", arguments: [TimerSetting.short, .long])
    func busyCamera(setting: TimerSetting) async throws {
        let timer = timer(setting)
        log.isReady = false
        var waiting = job()
        waiting.isReady = { log.isReady }
        timer.press(waiting)
        while timer.secondsLeft != nil { await Task.yield() }
        try await Task.sleep(for: .milliseconds(20))
        #expect(timer.isRunning && log.photos == 0)
        let work = timer.work
        timer.press(waiting)
        #expect(!timer.isRunning)
        log.isReady = true
        await work?.value
        #expect(log.photos == 0)

        log.isReady = false
        timer.press(waiting)
        while timer.secondsLeft != nil { await Task.yield() }
        log.isReady = true
        await timer.work?.value
        #expect(log.photos == 1 && !timer.isRunning)
    }

    @Test("without a timer the photo is taken at once")
    func off() async {
        let timer = timer(.off)
        timer.press(job())
        #expect(!timer.isRunning)
        await timer.work?.value
        #expect(log.photos == 1)
        #expect(log.words.isEmpty)
    }

    @Test("a second press stops it, and the next one starts from the top")
    func stops() async {
        let timer = timer(.long)
        timer.press(job())
        let work = timer.work
        timer.press(job())
        #expect(!timer.isRunning)
        await work?.value
        #expect(log.photos == 0)
        timer.press(job())
        #expect(timer.secondsLeft == 10)
        timer.cancel()
    }

    @Test("says one thing once, and takes the photo although nobody listens")
    func words() async {
        let timer = timer(.long)
        timer.press(job { .closerTogether })
        await timer.work?.value
        #expect(log.words == ["Closer together", "3", "2", "1", "Got it"])
        #expect(log.photos == 1)
    }

    @Test("people who are only passing the edge hear nothing, and three seconds are too short for advice")
    func quiet() async {
        var looks = 0
        let timer = timer(.long)
        timer.press(
            job {
                looks += 1
                return looks.isMultiple(of: 2) ? .closerTogether : nil
            }
        )
        await timer.work?.value
        #expect(log.words == ["3", "2", "1", "Got it"])
        let short = self.timer(.short)
        log.words = []
        short.press(job { .closerTogether })
        await short.work?.value
        #expect(log.words == ["3", "2", "1"])
    }

    @Test(
        "the camera takes the photo in the end, and blinks its light unless the flash is off",
        arguments: [true, false]
    )
    func camera(isFlashOff: Bool) async throws {
        let camera = SimulatedCamera()
        try await camera.start()
        let shooting = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        await shooting.cameraStarted()
        if isFlashOff { shooting.flash = .off }
        let guide = GuideModel(gravity: SimulatedGravity(), scene: SimulatedSceneSource())
        let timer = timer(.short)
        shooting.press(timer, guide: guide)
        #expect(shooting.shotCount == 0)
        await timer.work?.value
        #expect(shooting.shotCount == 1)
        #expect(await camera.signals == (isFlashOff ? 0 : 2))
    }
}
