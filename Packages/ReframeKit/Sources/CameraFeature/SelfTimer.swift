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
        /// False while the camera is still busy with the photos from just before.
        var isReady: @MainActor () -> Bool = { true }
        /// Takes the photo, and says how it turned out as soon as anybody knows.
        let fire: @MainActor () async -> ShotVerdict
    }

    public var setting = TimerSetting.off
    public private(set) var secondsLeft: Int?
    /// Where this count began.
    private var total = 1
    /// The share of the time that is left, for the ring.
    var shareLeft: Double? { secondsLeft.map { Double($0) / Double(max(total, 1)) } ?? (isHeld ? 0.02 : nil) }
    /// Said once in each countdown at most. More would be a stream of orders.
    private(set) var said: CallOut?
    /// The count is over, and the camera is not ready yet.
    private var isHeld = false
    /// The photo is taken, and nobody knows yet whether it has to be taken again.
    @ObservationIgnored private var isWaiting = false

    private let voice: (any CountdownVoice)?
    private let second: Duration
    @ObservationIgnored private(set) var work: Task<Void, Never>?

    /// The words come early enough to do something about it, and are over before the count.
    private static let timeForWords = 5...8
    private static let countedAloud = 3
    /// Seconds to the second try. The words about the first one need two of them.
    private static let again = 5

    /// - Parameter second: Shorter in tests.
    public init(voice: (any CountdownVoice)? = nil, second: Duration = .seconds(1)) {
        self.voice = voice
        self.second = second
    }

    /// Until the photo is taken, it can be stopped.
    public var isRunning: Bool { secondsLeft != nil || isHeld }

    /// The shutter was pressed. A second press stops the countdown.
    func press(_ job: Job) {
        if isRunning { return cancel() }
        cancel()
        guard setting != .off else {
            work = Task { _ = await job.fire() }
            return
        }
        (secondsLeft, total) = (setting.rawValue, setting.rawValue)
        // Whoever holds the phone sees how it went. The others can only hear it.
        work = Task { [isFar = setting == .long] in await isFar ? pose(for: job) : takeOne(job) }
    }

    /// Call when nobody can see the picture any more, or when the camera is turned around.
    public func cancel() {
        guard isRunning || isWaiting else { return }
        work?.cancel()
        voice?.hush()
        isWaiting = false
        isHeld = false
        secondsLeft = nil
        said = nil
    }

    /// A timer from yesterday would only surprise people.
    func startFresh() {
        cancel()
        setting = .off
    }

    private func takeOne(_ job: Job) async {
        guard await count(from: setting.rawValue, job) else { return }
        _ = await job.fire()
    }

    /// Takes the photo, and once more when somebody blinked, so that nobody has to walk to the phone and back.
    private func pose(for job: Job) async {
        for (isLast, seconds) in [(false, setting.rawValue), (true, Self.again)] {
            guard await count(from: seconds, job) else { return }
            isWaiting = true
            let verdict = await job.fire()
            guard !Task.isCancelled else { return }
            isWaiting = false
            voice?.say(verdict.words(isLast: isLast))
            guard verdict == .blinked, !isLast else { return }
        }
    }

    /// - Returns: False when it was stopped.
    private func count(from seconds: Int, _ job: Job) async -> Bool {
        said = nil
        total = seconds
        let start = ContinuousClock.now
        var before: CallOut?
        for left in stride(from: seconds, to: 0, by: -1) {
            // It can be stopped before it has begun.
            guard !Task.isCancelled else { return false }
            secondsLeft = left
            // Before the second try, everybody stands where they stood.
            let callOut = seconds > Self.again && Self.timeForWords.contains(left) ? job.callOut() : nil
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
        guard !Task.isCancelled else { return false }
        isHeld = !job.isReady()
        secondsLeft = nil
        said = nil
        // It takes a few seconds at most.
        for _ in 0..<300 where !job.isReady() && !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(50))
        }
        guard !Task.isCancelled else { return false }
        isHeld = false
        return true
    }
}

/// A press that gets its photo a little later. After two seconds the phone may point at the ground.
struct WaitingPress {
    var time = ContinuousClock.now
    let shoot: @MainActor () -> Void
}

extension ShootingModel {
    /// - Parameters:
    ///   - isPosed: Nobody waits for a certain moment, so three photos of a group are better than one.
    ///   - tell: Called once, before the photo is saved.
    private func shoot(
        for guide: GuideModel,
        isPosed: Bool = false,
        tell: @escaping @MainActor (ShotVerdict) -> Void = { _ in }
    ) async {
        let isGroup = guide.guidance.readableFaces > 1 && guide.watchesEyes
        let moment = ShotMoment(
            people: guide.peopleInView,
            before: guide.beginning.take(isAligned: guide.guidance.isAligned)
        )
        if canShoot { guide.photoTaken() }
        if isGroup, isPosed || guide.preferences.takesThree {
            return await shootThree(as: guide.finish(), moment: moment, tell: tell)
        }
        await shoot(as: guide.finish(), watchesEyes: guide.watchesEyes, moment: moment, tell: tell)
    }

    /// Whether a press gets a photo, now or as soon as one of those before it is done.
    var hearsPresses: Bool { canShoot || !isSwitching && waitingPress == nil }

    func takeWaitingPress() {
        guard let press = waitingPress, canShoot else { return }
        waitingPress = nil
        if press.time.duration(to: .now) < .seconds(2) { press.shoot() }
    }

    /// The shutter, the volume buttons, the Camera Control and VoiceOver all end here.
    func press(_ timer: SelfTimer, guide: GuideModel) {
        guide.lastUse = .now
        guard !pause.isAsleep else {
            pause.press = { [weak self] in self?.press(timer, guide: guide) }
            return
        }
        guard timer.setting != .off || timer.isRunning else {
            // Nobody presses for nothing. A photo that comes half a second late is better than none.
            guard canShoot || isSwitching else {
                // It stands for a photo and not for the button, which may start the timer by then.
                waitingPress = waitingPress ?? WaitingPress { [weak self] in Task { await self?.shoot(for: guide) } }
                return
            }
            Task { await shoot(for: guide) }
            return
        }
        waitingPress = nil
        if timer.setting == .long { guide.learn(.groupTimer) }
        timer.press(
            SelfTimer.Job {
                guide.shownGuidance.callOut
            } signal: { [self] in
                // Whoever switched the flash off has a reason, such as a temple or a sleeping child.
                if abilities.hasFlash, flash != .off { await camera.signal() }
            } isReady: { [self] in
                canShoot
            } fire: { [self] in
                await withCheckedContinuation { answer in
                    Task { await shoot(for: guide, isPosed: true) { answer.resume(returning: $0) } }
                }
            }
        )
    }
}
