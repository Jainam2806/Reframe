import Observation
import ReframeCore

/// Waits a few seconds before the photo, and helps people get ready.
///
/// It always takes the photo in time. A camera that waits for everybody to stand right lets one restless person, or a
/// stranger, block the photo for good.
@MainActor
@Observable
public final class SelfTimer {
    /// What the timer asks of the rest of the camera.
    struct Job {
        /// What to tell the people now, if anything.
        var callOut: @MainActor () -> CallOut? = { nil }
        /// A sign that can be seen from the front.
        var signal: @MainActor () async -> Void = {}
        let fire: @MainActor () async -> Void
    }

    public var setting = TimerSetting.off
    public private(set) var secondsLeft: Int?
    /// Said once in each countdown at most. More would be a stream of orders.
    private(set) var said: CallOut?

    private let voice: (any CountdownVoice)?
    private let second: Duration
    @ObservationIgnored private(set) var work: Task<Void, Never>?

    /// The words come early enough to do something about it, and are over before the count.
    private static let timeForWords = 5...8
    private static let countedAloud = 3

    /// - Parameter second: Shorter in tests.
    public init(voice: (any CountdownVoice)? = nil, second: Duration = .seconds(1)) {
        self.voice = voice
        self.second = second
    }

    public var isRunning: Bool { secondsLeft != nil }

    /// The shutter was pressed. A second press stops the countdown.
    func press(_ job: Job) {
        if isRunning { return cancel() }
        guard setting != .off else {
            work = Task { await job.fire() }
            return
        }
        said = nil
        secondsLeft = setting.rawValue
        work = Task { await count(from: setting.rawValue, job) }
    }

    /// Call when nobody can see the picture any more, or when the camera is turned around.
    public func cancel() {
        guard isRunning else { return }
        work?.cancel()
        voice?.hush()
        secondsLeft = nil
        said = nil
    }

    /// A timer from yesterday would only surprise people.
    func startFresh() {
        cancel()
        setting = .off
    }

    private func count(from seconds: Int, _ job: Job) async {
        let start = ContinuousClock.now
        var before: CallOut?
        for left in stride(from: seconds, to: 0, by: -1) {
            // It can be stopped before it has begun.
            guard !Task.isCancelled else { return }
            secondsLeft = left
            let callOut = Self.timeForWords.contains(left) ? job.callOut() : nil
            if left <= Self.countedAloud {
                voice?.say("\(left)")
            } else if said == nil, let callOut, callOut == before {
                // Seen twice, a second apart. People who are still walking into the picture need no advice.
                said = callOut
                voice?.say(callOut.words)
            }
            before = callOut
            // The last light goes out well before the photo, so the camera can get used to the real one.
            if left > 1 { Task { await job.signal() } }
            // Counted from the start, so that small delays do not add up.
            try? await Task.sleep(until: start + second * (seconds - left + 1), tolerance: .zero)
        }
        guard !Task.isCancelled else { return }
        secondsLeft = nil
        said = nil
        await job.fire()
    }
}

extension ShootingModel {
    private func shoot(for guide: GuideModel) async {
        let isGroup = guide.guidance.readableFaces > 1 && guide.watchesEyes
        if guide.preferences.takesThree, isGroup { return await shootThree(as: guide.finish()) }
        await shoot(as: guide.finish(), watchesEyes: guide.watchesEyes)
    }

    /// The shutter, the volume buttons, the Camera Control and VoiceOver all end here.
    func press(_ timer: SelfTimer, guide: GuideModel) {
        guard timer.setting != .off || timer.isRunning else {
            Task { await shoot(for: guide) }
            return
        }
        timer.press(
            SelfTimer.Job {
                guide.guidance.callOut
            } signal: { [self] in
                // Whoever switched the flash off has a reason, such as a temple or a sleeping child.
                if abilities.hasFlash, flash != .off { await camera.signal() }
            } fire: { [self] in
                // Photos from just before may still be on their way. They take a few seconds at most.
                for _ in 0..<300 where !canShoot { try? await Task.sleep(for: .milliseconds(50)) }
                await shoot(for: guide)
            }
        )
    }
}
