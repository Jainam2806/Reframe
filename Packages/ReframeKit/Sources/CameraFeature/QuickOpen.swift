import Observation
import ReframeCore

/// What the Action button, Siri or a shortcut asked for. It waits here until the camera can show it.
@MainActor
@Observable
public final class QuickOpen {
    /// Goes up with every ask, so asking for the same camera twice counts twice.
    public private(set) var asks = 0
    @ObservationIgnored private var side: CameraSide?
    @ObservationIgnored private var askedAt = ContinuousClock.now

    /// Long enough to allow the camera first. After that nobody remembers what they pressed.
    private static let patience = Duration.seconds(30)

    public init() {}

    public func ask(for side: CameraSide) {
        self.side = side
        askedAt = .now
        asks += 1
    }

    func wish(at time: ContinuousClock.Instant = .now) -> CameraSide? {
        askedAt.duration(to: time) < Self.patience ? side : nil
    }

    /// An ask is answered once. Whoever turns the camera around afterwards keeps it that way.
    func fulfil() { side = nil }
}

/// The time between leaving the app and the camera being on again.
struct AppPause {
    var since: ContinuousClock.Instant?
    var isAsleep = false
    /// The shutter was pressed before the camera was on.
    var press: (() -> Void)?
}

extension ShootingModel {
    /// After this long, nobody remembers how they left the camera.
    private static let memory = Duration.seconds(600)

    /// Call when the app leaves the screen.
    func leave(at time: ContinuousClock.Instant = .now) {
        // Somebody may leave again before the camera was on, and that break is as long as both.
        pause.since = pause.since ?? time
        pause.isAsleep = true
        pause.press = nil
        waitingPress = nil
    }

    /// Call when the camera is on and set. A press that came before gets its photo now.
    func wakeUp(for quickOpen: QuickOpen?) async {
        if let quickOpen { await answer(quickOpen) }
        pause.isAsleep = false
        pause.press?()
        pause.press = nil
    }

    /// Call when the app is back, before the camera is told anything.
    ///
    /// Whoever asks for the camera with a button, or comes back after a while, gets the plain one: people, the main
    /// camera, no timer, nothing locked and no flash that was meant for one moment.
    func comeBack(
        to guide: GuideModel,
        timer: SelfTimer,
        for quickOpen: QuickOpen,
        at time: ContinuousClock.Instant = .now
    ) {
        let away = pause.since?.duration(to: time)
        let isLongAgo = away.map { $0 > Self.memory } ?? false
        pause.since = nil
        // Last, because a fresh start takes the phone back from whoever was handed it.
        defer { guide.comeBack(after: away) }
        guard isLongAgo || quickOpen.wish(at: time) != nil else { return }
        guide.startFresh()
        timer.startFresh()
        forgetSettings()
        restoreFlash(from: guide)
        // A button says which camera it means.
        needsMainCamera = isLongAgo && quickOpen.wish(at: time) == nil
    }

    /// Shows the live picture of the camera that was asked for. Call while the camera runs.
    func answer(_ quickOpen: QuickOpen) async {
        guard quickOpen.wish() != nil else { return }
        // Open photos and settings close at once.
        quickOpens += 1
        while isSwitching {
            try? await Task.sleep(for: .milliseconds(20))
            guard !Task.isCancelled else { return }
        }
        // Somebody may have asked for something else meanwhile, or it is done already.
        guard let side = quickOpen.wish() else { return }
        if abilities.side != side { await switchSide() } else { await sendSettings() }
        // When the camera could not turn around, the next start tries again.
        if abilities.side == side { quickOpen.fulfil() }
    }
}

extension GuideModel {
    /// Back to people, and to whoever is in view.
    func startFresh() {
        if preferences.isShootingProducts { preferences.isShootingProducts = false }
        isQuiet = false
        forgetOlder()
        startOver()
        endHandOver()
        endLesson()
        hasTaught = false
    }

    /// People frame without touching the screen, so it has to stay on while the phone is in a hand. On a table it may
    /// go dark after a while, and so it may in a pocket and in a moving car, where nothing is found for minutes.
    func isInHand(at time: ContinuousClock.Instant = .now) -> Bool {
        // Without the guidance nobody looks for anything, and somebody may wait for a sunset.
        let isUsed = !isWatching || isQuiet || isTooHot || lastUse.duration(to: time) < .seconds(180)
        return isUsed && lastMove.duration(to: time) < .seconds(120)
    }
}
