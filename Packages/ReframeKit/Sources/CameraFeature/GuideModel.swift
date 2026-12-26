import Observation
import ReframeCore

/// Everything drawn over the picture: the grid, the level and the way to a better frame.
@MainActor
@Observable
public final class GuideModel {
    public var preferences: CameraPreferences {
        didSet { store.save(preferences) }
    }
    public private(set) var level: LevelReading?
    public private(set) var isLevel = true
    private var isCrooked = false
    public private(set) var hold: DeviceHold = .portrait

    public private(set) var guidance = GuidanceState.nothing

    /// How the zoom can fix a size that is wrong, so that a tap on the words is enough.
    struct SizeFix: Equatable {
        /// How much more of the view the better frame takes in. Under 1 means less.
        var share: Double
        /// The zoom that this was measured at. A second tap on the same advice then changes nothing.
        var zoom: Double
    }

    var sizeFix: SizeFix? {
        guard preferences.showsGuidance, notice == nil, guidance.advice?.move.isSizing == true,
            let share = guidance.frame?.width
        else { return nil }
        return SizeFix(share: share, zoom: zoom)
    }

    private var zoom = 1.0

    /// The level to draw, or nil when the person switched it off.
    var shownLevel: LevelReading? { preferences.showsLevel ? level : nil }

    /// The one line of words to show now.
    var caption: String? {
        notice ?? (preferences.showsGuidance ? GuidanceWords.caption(for: guidance, isCrooked: asksToStraighten) : nil)
    }

    /// The same for VoiceOver, which reads button changes by itself.
    var spokenLine: String? {
        preferences.showsGuidance ? GuidanceWords.spoken(for: guidance, isCrooked: asksToStraighten) : nil
    }

    /// True while straightening the phone is the thing to do.
    private var isStraightening: Bool { preferences.showsGuidance && guidance.advice == nil && asksToStraighten }

    /// Which way to turn the phone to straighten it, or nil when there is nothing to straighten.
    var straightening: Straightening? {
        guard isStraightening, case .horizon(let tilt) = level else { return nil }
        return tilt > 0 ? .turnLeft : .turnRight
    }

    enum Straightening { case turnLeft, turnRight }

    private var asksToStraighten: Bool { isCrooked && preferences.showsLevel }

    /// Goes up when a shot lines up, at most once in a while, so a hand at the limit does not make the phone buzz.
    public private(set) var lineUps = 0

    /// What a button just did, in the place where people already look for words.
    public private(set) var notice: String?

    let telemetry: Telemetry
    private let store: PreferencesStore
    private let scene: any SceneSource
    private var engine = GuidanceEngine()
    private let gravity: any GravitySource
    private var tracker = LevelTracker()
    private var lastReading = ContinuousClock.now
    private var lastLineUp: ContinuousClock.Instant?
    @ObservationIgnored private var noticeEnd: Task<Void, Never>?

    /// Advice about a picture older than this could be wrong.
    private static let longestSilence = Duration.seconds(1)

    public init(
        gravity: any GravitySource,
        scene: any SceneSource,
        store: PreferencesStore = PreferencesStore(),
        telemetry: Telemetry = Telemetry()
    ) {
        self.gravity = gravity
        self.scene = scene
        self.store = store
        self.telemetry = telemetry
        preferences = store.load()
    }

    /// Follows the way the phone is held until the calling task is cancelled.
    public func followGravity() async {
        for await reading in gravity.readings() {
            let next = Self.steadied(tracker.update(reading))
            // Views only redraw for a change that can be seen.
            if next != level { level = next }
            if tracker.isLevel != isLevel { isLevel = tracker.isLevel }
            if tracker.isCrooked != isCrooked { isCrooked = tracker.isCrooked }
            if tracker.hold != hold { await turn(to: tracker.hold) }
        }
    }

    /// Follows what the camera sees until the calling task is cancelled, then clears the guidance.
    public func followScene() async {
        await scene.setHold(hold)
        startOver()
        let watch = Task { await clearAfterSilence() }
        defer { watch.cancel() }
        for await reading in scene.readings() {
            lastReading = .now
            if zoom != reading.zoom { zoom = reading.zoom }
            let next = engine.update(reading, isStraight: !asksToStraighten)
            guard next != guidance else { continue }
            record(next)
            if next.isAligned, !guidance.isAligned { countLineUp() }
            guidance = next
        }
        startOver()
    }

    /// The camera can stop sending pictures, for example when the phone is too hot to analyse them.
    private func clearAfterSilence() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.longestSilence / 2)
            if !Task.isCancelled, guidance != .nothing, lastReading.duration(to: .now) > Self.longestSilence {
                startOver()
            }
        }
    }

    private func countLineUp() {
        guard lastLineUp.map({ $0.duration(to: .now) > .seconds(1.5) }) ?? true else { return }
        lastLineUp = .now
        lineUps += 1
    }

    /// Shows for a moment what a button did.
    func tell(_ words: String) {
        notice = words
        noticeEnd?.cancel()
        noticeEnd = Task {
            try? await Task.sleep(for: .seconds(1.2))
            if !Task.isCancelled { notice = nil }
        }
    }

    /// Writes down changes of advice, which is what it takes to understand bad guidance later.
    private func record(_ next: GuidanceState) {
        if next.isAligned != guidance.isAligned {
            telemetry.log(next.isAligned ? "lined up" : "no longer lined up")
        }
        if next.advice?.move != guidance.advice?.move {
            telemetry.log("advice: \(next.advice.map { "\($0.move)" } ?? "none")")
        }
    }

    /// Forget the subject, for example after switching cameras.
    public func startOver() {
        engine.reset()
        guidance = .nothing
    }

    private func turn(to hold: DeviceHold) async {
        self.hold = hold
        // Everything the engine remembers is about the picture the other way up.
        startOver()
        await scene.setHold(hold)
    }

    private static func steadied(_ reading: LevelReading) -> LevelReading {
        func rounded(_ value: Double, to steps: Double) -> Double { (value * steps).rounded() / steps }
        switch reading {
        case .horizon(let tilt): return .horizon(tilt: rounded(tilt, to: 5))
        case .flat(let offset):
            return .flat(offset: FramePoint(x: rounded(offset.x, to: 200), y: rounded(offset.y, to: 200)))
        }
    }
}
