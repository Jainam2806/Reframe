import Foundation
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

    /// What to draw of it. Product photos are watched for their cut even when nobody wants advice.
    var shownGuidance: GuidanceState { preferences.showsGuidance ? guidance : .nothing }

    /// True while there is a reason to look at the picture.
    var isWatching: Bool { preferences.showsGuidance || preferences.isShootingProducts }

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
    /// Where the chosen subject was last seen on the portrait screen.
    private var chosenPlace: FramePoint?
    /// True while something is picked up again after a turn of the phone. That is nothing to talk about.
    @ObservationIgnored private var isResuming = false

    /// The level to draw, or nil when the person switched it off.
    var shownLevel: LevelReading? { preferences.showsLevel ? level : nil }

    /// The one line of words to show now.
    var caption: String? {
        guard preferences.showsGuidance else { return notice }
        if isTooHot { return notice ?? "Too warm for advice" }
        return notice ?? shownReason ?? GuidanceWords.caption(for: guidance, isCrooked: asksToStraighten) ?? hint
    }

    /// The same for VoiceOver, which reads button changes by itself.
    var spokenLine: String? {
        guard preferences.showsGuidance else { return nil }
        if isTooHot { return "The phone is too warm for advice. Photos still work." }
        return GuidanceWords.spoken(for: guidance, isCrooked: asksToStraighten) ?? hint
    }

    var explanation: Explanation?
    @ObservationIgnored var explanationEnd: Task<Void, Never>?

    /// What to do when nothing is found, for people who have not seen the guidance work yet.
    var hint: String? {
        guard isSearching else { return nil }
        if let copyHint, !preferences.isShootingProducts { return copyHint }
        if preferences.isShootingProducts { return preferences.hasLinedUp ? nil : "Point at a product" }
        return preferences.hasLinedUp ? GuidanceWords.nothingToSay : "Point at a person or a view"
    }

    /// True after a while with nothing to guide.
    private(set) var isSearching = false
    @ObservationIgnored private var nothingSince: ContinuousClock.Instant?

    /// True while straightening the phone is the thing to do.
    var isStraightening: Bool { preferences.showsGuidance && guidance.advice == nil && asksToStraighten }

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
    public internal(set) var notice: String?

    /// Another photo to frame like. Product mode does not listen to it.
    var copied: CopiedPhoto?
    @ObservationIgnored var copyNumber = 0
    @ObservationIgnored var handOverEnd: Task<Void, Never>?
    @ObservationIgnored var teaching: Task<Void, Never>?
    @ObservationIgnored var hasTaught = false
    /// What is offered under the picture for a few seconds.
    var lesson: Lesson?
    var besideAdvice: String?
    /// Longer in screen tests, where a slow Mac needs a moment.
    @ObservationIgnored public var lessonTime = Duration.seconds(5)
    /// The last words that VoiceOver has to say as well, because no button says them.
    var spokenNotice: SpokenNotice?

    struct SpokenNotice: Equatable {
        let words: String
        let number: Int
    }
    let reader: (any PhotoReader)?

    let telemetry: Telemetry
    private let store: PreferencesStore
    private let scene: any SceneSource
    let beginning: StartKeeper
    private var engine = RecordedEngine()
    private var hasSaidWhatToLookFor = false
    @ObservationIgnored private var elevation: Double?
    private let gravity: any GravitySource
    private var tracker = LevelTracker()
    @ObservationIgnored private(set) var lastReading = ContinuousClock.now
    /// When the phone moved last. In a hand it always does.
    @ObservationIgnored private(set) var lastMove = ContinuousClock.now
    /// The phone is too hot to look at the picture.
    private var isTooHot = false
    private var lastLineUp: ContinuousClock.Instant?
    @ObservationIgnored private var noticeEnd: Task<Void, Never>?
    /// The last words about a look since the app was opened.
    @ObservationIgnored var lookNotice: String?

    /// Advice about a picture older than this could be wrong.
    private static let longestSilence = Duration.seconds(1)
    /// Seconds with nothing found before saying what to point at.
    /// A view without people needs a few seconds to be understood, and only newcomers need words before that.
    private var searchTime: Duration { preferences.hasLinedUp ? .seconds(5) : .seconds(2) }

    public init(
        gravity: any GravitySource,
        scene: any SceneSource,
        store: PreferencesStore = PreferencesStore(),
        reader: (any PhotoReader)? = nil,
        telemetry: Telemetry = Telemetry()
    ) {
        self.gravity = gravity
        self.scene = scene
        beginning = StartKeeper(scene: scene)
        self.store = store
        self.reader = reader
        self.telemetry = telemetry
        preferences = store.load()
    }

    /// Says what to do about a restless background, once the framing itself is right.
    var showsBackdropHint: Bool {
        preferences.showsGuidance && guidance.isBackdropBusy && guidance.advice == nil && notice == nil
    }

    /// Follows the way the phone is held until the calling task is cancelled.
    public func followGravity() async {
        var wasStill = false
        for await reading in gravity.readings() {
            let before = wasStill
            wasStill = lastMove.duration(to: .now) > .seconds(5)
            if wasStill != before { await scene.setStill(wasStill) }
            let next = Self.steadied(tracker.update(reading))
            elevation = tracker.isFlat ? nil : reading.elevation
            // Views only redraw for a change that can be seen.
            if next != level { (level, lastMove) = (next, .now) }
            if tracker.isLevel != isLevel { isLevel = tracker.isLevel }
            if tracker.isCrooked != isCrooked { isCrooked = tracker.isCrooked }
            if tracker.hold != hold { await turn(to: tracker.hold) }
        }
    }

    /// Follows what the camera sees until the calling task is cancelled, then clears the guidance.
    public func followScene() async {
        forgetOldCopy()
        await scene.setHold(hold)
        await scene.follow(.stop)
        await changeWhatToLookFor()
        startOver(isPause: true)
        let watch = Task { await clearAfterSilence() }
        defer { watch.cancel() }
        for await reading in scene.readings() {
            lastReading = .now
            if isTooHot { isTooHot = false }
            // A picture from before the phone was turned would put everything in the wrong place.
            if let seen = reading.hold, seen != hold { continue }
            if zoom != reading.zoom { zoom = reading.zoom }
            if await changeWhatToLookFor() { continue }
            engine.diary = preferences.showsDebug ? telemetry.diary : nil
            let next = engine.update(reading, isStraight: !asksToStraighten, elevation: elevation)
            if let order = engine.takeOrder() { await scene.follow(order) }
            noteWhetherSomethingIsThere(next)
            guard next != guidance else { continue }
            record(next)
            if preferences.showsGuidance { beginning.note(next) }
            if next.isAligned, !guidance.isAligned, preferences.showsGuidance { countLineUp() }
            noteChoice(in: next)
            if next.isStuck != guidance.isStuck { noteStuck(next.isStuck) }
            guidance = next
        }
        startOver(isPause: true)
    }

    /// Products and people follow different rules, so changing between them starts over.
    @discardableResult
    private func changeWhatToLookFor() async -> Bool {
        let product = preferences.isShootingProducts ? preferences.product : nil
        let next = product == nil ? target : nil
        guard product != engine.product || next != engine.target || !hasSaidWhatToLookFor else { return false }
        hasSaidWhatToLookFor = true
        // Whoever was followed is not followed any more, but the new photo is what the words are about.
        let words = next != engine.target ? notice : nil
        engine.start(product: product, target: next)
        startOver()
        if let words { notice = words }
        await scene.follow(.stop)
        await scene.lookForProducts(product?.shape)
        return true
    }

    /// The camera can stop sending pictures, for example when the phone is too hot to analyse them.
    private func clearAfterSilence() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: Self.longestSilence / 2)
            guard !Task.isCancelled, lastReading.duration(to: .now) > Self.longestSilence else { continue }
            if scene.isTooHot != isTooHot { isTooHot = scene.isTooHot }
            if guidance != .nothing {
                startOver(isPause: true)
                await scene.follow(.stop)
            }
        }
    }

    private func noteWhetherSomethingIsThere(_ state: GuidanceState) {
        guard state.subject == nil, state.advice == nil, !state.isAligned, !state.isHolding else {
            nothingSince = nil
            if isSearching { isSearching = false }
            return
        }
        let since = nothingSince ?? .now
        nothingSince = since
        guard !isSearching, since.duration(to: .now) > searchTime else { return }
        isSearching = true
        beginning.forget()
    }

    private func countLineUp() {
        guard lastLineUp.map({ $0.duration(to: .now) > .seconds(1.5) }) ?? true else { return }
        lastLineUp = .now
        lineUps += 1
        if !preferences.hasLinedUp { preferences.hasLinedUp = true }
    }

    /// Whether to say when somebody blinked. Without guidance nobody wants words, and products have no eyes.
    var watchesEyes: Bool { preferences.showsGuidance && !preferences.isShootingProducts }

    /// The last swipe to another look.
    public internal(set) var lookSwipe: LookSwipe?

    /// Shows something for a moment, for example what a button did.
    func tell(_ words: String, for time: Duration = .seconds(1.2)) {
        notice = words
        noticeEnd?.cancel()
        noticeEnd = Task {
            try? await Task.sleep(for: time)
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
        if next.hint != guidance.hint, let hint = next.hint { telemetry.log("hint: \(hint)") }
    }

    /// Forget the subject, for example after switching cameras.
    /// - Parameter isPause: The picture is only covered for a while.
    public func startOver(isPause: Bool = false) {
        if isPause { engine.pause() } else { engine.reset() }
        beginning.forget()
        if guidance.isChosen, !isResuming { tell("Following ended") }
        chosenPlace = nil
        guidance = .nothing
        nothingSince = nil
        if isSearching { isSearching = false }
    }

    /// Makes whoever or whatever is at this place on the portrait screen the subject.
    /// - Parameter isAnything: Also follows something Reframe does not know, or one friend out of a group. Without it,
    ///   a tap on the sky or on somebody in the photo is about the light and nothing else.
    public func choose(at place: FramePoint, isAnything: Bool = false) {
        // Whoever was handed the phone taps faces for the light. The photo is about where everybody stands.
        guard preferences.showsGuidance, !isHandedOver else { return }
        if isAnything { learn(.twoTaps) }
        engine.choose(at: hold.fromScreen(place), isAnything: isAnything)
    }

    func photoTaken() { engine.photoTaken() }

    /// Lets Reframe pick the subject again.
    public func letGo() { engine.letGo() }

    private func turn(to hold: DeviceHold) async {
        let chosen = chosenPlace
        self.hold = hold
        // Everything the engine remembers is about the picture the other way up.
        isResuming = chosen != nil
        startOver(isPause: true)
        await scene.follow(.stop)
        await scene.setHold(hold)
        // Except for what the person picked, which is still in the same place on the screen.
        if let chosen, preferences.showsGuidance { engine.choose(at: hold.fromScreen(chosen), isAnything: true) }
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

// MARK: - The photo

extension GuideModel {
    /// True when the original can be used as it is. It does not depend on what is in view.
    /// The screen asks for this each time it is drawn, so it must not read anything that trembles, like the level.
    var changesNothing: Bool { recipe(for: .now, around: nil).changesNothing }

    /// What to do with a photo that is taken now.
    func finish(at date: Date = .now) -> PhotoFinish {
        var finish = recipe(for: date, around: subjectInThePhoto)
        // Pointing far down, a little turn of the hand reads as a lot.
        if case .horizon(let tilt) = level, abs(elevation ?? 0) < 45 { finish.tilt = tilt }
        return finish
    }

    private func recipe(for date: Date, around subject: FrameRect?) -> PhotoFinish {
        let product = preferences.isShootingProducts ? preferences.product : nil
        var finish = PhotoFinish(
            look: preferences.currentLook,
            shape: product?.shape ?? .original,
            border: preferences.border,
            // Nobody buys a lamp with a date on it.
            stamp: product == nil ? DateStamp.text(for: date, style: preferences.stamp) : nil,
            subject: subject,
            product: product
        )
        finish.isForTheAlbum = product != nil && preferences.usesTheAlbum
        return finish
    }

    /// The part of the picture that a product photo keeps, as the person sees it.
    var keptPart: FrameRect? {
        guard preferences.isShootingProducts else { return nil }
        let ratio = hold.isLandscape ? 4.0 / 3 : 3.0 / 4
        // Lined up, it closes in on the product, which is exactly what the photo will show.
        let exact =
            guidance.isAligned
            ? guidance.subject.flatMap { preferences.product.cut(ofRatio: ratio, around: $0) } : nil
        return exact ?? preferences.product.shape.crop(ofRatio: ratio)
    }

    /// The front camera shows a mirror picture and saves the real one.
    private var subjectInThePhoto: FrameRect? {
        guard let subject = guidance.subject, guidance.side == .front else { return guidance.subject }
        return FrameRect(x: 1 - subject.maxX, y: subject.y, width: subject.width, height: subject.height)
    }
}

// MARK: - What the person picked

extension GuideModel {
    private func noteChoice(in next: GuidanceState) {
        if next.isChosen != guidance.isChosen, preferences.showsGuidance {
            if !next.isChosen || !isResuming { tell(next.isChosen ? "Following" : "Following ended") }
            isResuming = false
        }
        if !next.isChosen {
            chosenPlace = nil
        } else if let place = next.subject?.centre {
            chosenPlace = hold.toScreen(place)
        }
    }
}
