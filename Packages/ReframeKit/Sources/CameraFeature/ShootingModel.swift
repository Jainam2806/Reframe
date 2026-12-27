import Foundation
import Observation
import ReframeCore

/// The controls around the picture, and what happens when the shutter is pressed.
@MainActor
@Observable
public final class ShootingModel {
    public enum Problem: Equatable, Sendable {
        /// The shot is safe on the phone, but Photos has to be allowed before it shows up there.
        case photosNotAllowed
        case notSaved
        /// The photo is in Photos, but its look or border could not be made.
        case savedPlain
        /// Neither the phone nor Photos could take it.
        case lost
        case notTaken
    }

    public private(set) var abilities = CameraAbilities()
    /// The device zoom factor in use.
    public private(set) var factor = 1.0
    public private(set) var isSwitching = false
    /// True while the Camera Control has the person's attention.
    public private(set) var isDialOpen = false
    /// True while a sheet hides the picture, so the volume buttons take no blind photos.
    public var isCovered = false {
        didSet {
            // Nor should the Camera Control change what nobody sees.
            let isOn = !isCovered
            if isCovered != oldValue { Task { await camera.enableDial(isOn) } }
        }
    }
    public var flash: FlashSetting = .auto
    /// Goes up when a button or Siri opened the camera, so sheets make way for it.
    var quickOpens = 0
    /// Goes up with every press of the shutter, so the picture can blink.
    public private(set) var shotCount = 0
    /// The newest photos since the app was opened, the last one at the end.
    public private(set) var roll: [TakenPhoto] = []
    /// Goes up each time somebody had their eyes closed in the last photo.
    public private(set) var blinks = 0
    public var problem: Problem?
    /// How long the mark of a tap stays. Longer in screen tests, where a slow Mac needs a moment between two touches.
    @ObservationIgnored public var markTime = Duration.seconds(2)
    /// Photos are kept on this phone until Reframe may add them.
    public private(set) var waitsForPhotos = false
    /// Where the person tapped to focus, on the portrait screen.
    public private(set) var focus: FocusMark?
    /// Stops above or below what the camera would choose. Every new focus starts at 0.
    public private(set) var brightness = 0.0

    public struct FocusMark: Equatable, Sendable {
        public let point: FramePoint
        public let isLocked: Bool
        /// Tells two taps on the same place apart.
        let number: Int
    }

    private let camera: any PhotoCamera
    private let saver: any PhotoSaver
    let finisher: (any PhotoFinishing)?
    private let eyes: (any EyeReader)?
    private let beginWork: @MainActor () -> @MainActor () -> Void
    private var inFlight = 0
    private var focusCount = 0
    private var pinchStart: Double?
    private var brightnessStart: Double?
    private var zoomWork: Task<Void, Never>?
    /// Owned here and not by a view, because cancelling a listener would end the camera's news for good.
    @ObservationIgnored var dialListener: Task<Void, Never>?
    @ObservationIgnored private var pickLook: (@MainActor (FilmLook) -> Void)?
    /// Where the Camera Control stands, if it moved last.
    @ObservationIgnored private var dialLook: Int?
    let places: PlaceModel
    private(set) var blinkWork: Task<Void, Never>?
    /// What the camera was told last: whether it has to deliver whole photos.
    @ObservationIgnored private var needsWholePhotos = false
    @ObservationIgnored private(set) var settling: Task<Void, Never>?
    @ObservationIgnored private var hasSaved = false

    /// More shots than this at once would fill the memory faster than they can be saved.
    private static let mostInFlight = 4
    /// They are kept in memory as they were taken, and the others are in Photos.
    private static let longestRoll = 12
    private static let eyePatience = Duration.seconds(2)
    /// A swipe through the looks passes some that nobody wants.
    private static let settleTime = Duration.milliseconds(700)

    /// - Parameter beginWork: Asks for time to finish a photo after the app is left, and returns how to give it back.
    public init(
        camera: any PhotoCamera,
        saver: any PhotoSaver,
        finisher: (any PhotoFinishing)? = nil,
        eyes: (any EyeReader)? = nil,
        places: (any PlaceSource)? = nil,
        beginWork: @escaping @MainActor () -> @MainActor () -> Void = { {} }
    ) {
        self.beginWork = beginWork
        self.camera = camera
        self.saver = saver
        self.finisher = finisher
        self.eyes = eyes
        self.places = PlaceModel(source: places)
    }

    /// Call whenever the camera has started.
    public func cameraStarted(for quickOpen: QuickOpen? = nil) async {
        let abilities = await camera.abilities()
        if abilities != self.abilities {
            self.abilities = abilities
            factor = abilities.mainLensFactor
        }
        // The Camera Control cannot say goodbye when the camera stops under it.
        isDialOpen = false
        // A camera that was interrupted may have forgotten its zoom.
        await camera.zoom(toFactor: factor, smoothly: false)
        if let focus {
            await camera.focus(at: focus.point, locked: focus.isLocked)
            if brightness != 0 { await camera.brighten(by: brightness) }
        }
        // Photos that wait can take a while.
        if let quickOpen { await answer(quickOpen) }
        let waited = await saver.saveWaiting()
        if waited.saved > 0 { waitsForPhotos = false }
        if waited.withoutLook > 0 { problem = .savedPlain }
    }

    // MARK: - Shutter

    public var canShoot: Bool { inFlight < Self.mostInFlight && !isSwitching }

    /// Call when the look or the frame changes. It waits until that settles, because each change makes the camera
    /// rebuild its way to the photo.
    public func prepare(for finish: PhotoFinish) {
        // Before the camera has started it costs nothing.
        let isFirst = settling == nil
        settling?.cancel()
        settling = Task {
            if !isFirst { try? await Task.sleep(for: Self.settleTime) }
            let isNeeded = !finish.changesNothing
            guard !Task.isCancelled, needsWholePhotos != isNeeded else { return }
            needsWholePhotos = isNeeded
            await camera.prepareToFinishPhotos(isNeeded)
        }
    }

    /// - Parameters:
    ///   - finish: What to do with the photo besides keeping the original.
    ///   - watchesEyes: Whether to notice when somebody blinks.
    public func shoot(as finish: PhotoFinish = PhotoFinish(), watchesEyes: Bool = true) async {
        guard canShoot else { return }
        // Leaving the app right after the press must not cost the photo.
        let endWork = beginWork()
        defer { endWork() }
        inFlight += 1
        shotCount += 1
        let number = shotCount
        let looks = (watchesEyes ? eyes : nil).map { eyes in Task { await eyes.eyesInView() } }
        let photo: CapturedPhoto
        settling?.cancel()
        needsWholePhotos = !finish.changesNothing
        let (takenAt, side) = (places.here, abilities.side)
        do {
            photo = try await camera.takePhoto(flash: abilities.hasFlash ? flash : .off, whole: needsWholePhotos)
        } catch {
            inFlight -= 1
            looks?.cancel()
            problem = .notTaken
            return
        }
        inFlight -= 1
        let shot = TakenPhoto(photo: photo, finish: finish, number: number, side: side)
        // A press that came later can be finished first.
        roll.insert(shot, at: roll.firstIndex { $0.id > shot.id } ?? roll.endIndex)
        if roll.count > Self.longestRoll { roll.removeFirst() }
        if let looks { blinkWork = Task { await checkForBlinks(in: shot, looks: looks) } }
        var file = photo.file
        // The first photo after opening the app is often faster than the phone's idea of where it is.
        file.place = takenAt ?? places.here
        await save(file, as: finish.changesNothing && !finish.isForTheAlbum ? nil : finish)
    }

    private func save(_ photo: PhotoFile, as finish: PhotoFinish?) async {
        do {
            try await saver.save(photo, as: finish)
        } catch {
            guard error == .notAllowed else {
                problem =
                    switch error {
                    case .withoutLook: .savedPlain
                    case .lost: .lost
                    default: .notSaved
                    }
                return
            }
            // Explained once each time the app opens. After that a mark on the last photo is enough, or nobody could
            // shoot a series.
            if !waitsForPhotos { problem = .photosNotAllowed }
            waitsForPhotos = true
            return
        }
        waitsForPhotos = false
        guard !hasSaved else { return }
        hasSaved = true
        // Photos may have been allowed just now, and then it can finish the next ones at full size.
        await camera.prepareToFinishPhotos(needsWholePhotos)
    }

    /// Goes on beside the saving, because a photo is safe before anyone looks at it.
    private func checkForBlinks(in shot: TakenPhoto, looks: Task<[[EyeReading]], Never>) async {
        let isSelfie = abilities.side == .front
        // No more pictures come when the app is left. Whatever comes afterwards shows something else.
        let limit = Task {
            try? await Task.sleep(for: Self.eyePatience)
            looks.cancel()
        }
        let later = await looks.value
        let isLate = looks.isCancelled
        limit.cancel()
        // Reading a whole photo is work, and in a quick series the next one is on its way already.
        guard let eyes, !isLate, !later.isEmpty, shotCount == shot.number, !isSwitching else { return }
        let photo = await eyes.eyes(in: shot.photo.file)
        // Whoever has already taken another one needs no advice to do so.
        guard shotCount == shot.number,
            BlinkCheck.count(in: isSelfie ? photo.map(\.mirrored) : photo, after: later) > 0
        else { return }
        blinks += 1
    }

    // MARK: - Zoom

    /// The zoom as people say it: 1 for the main lens.
    public var zoom: Double { factor / abilities.mainLensFactor }

    /// The lens button that is on: the last stop at or below the current zoom.
    public var activeStop: LensStop? {
        abilities.stops.last { $0.deviceFactor <= factor * 1.01 } ?? abilities.stops.first
    }

    public func choose(_ stop: LensStop) async {
        factor = stop.deviceFactor
        await camera.zoom(toFactor: stop.deviceFactor, smoothly: true)
    }

    /// Takes in more or less of the view with the zoom, for people who cannot or would rather not walk.
    /// - Parameter zoom: The zoom at which the share was measured.
    public func takeIn(_ share: Double, from zoom: Double) async {
        factor = min(max(zoom * abilities.mainLensFactor / max(share, 0.01), 1), abilities.maximumFactor)
        await camera.zoom(toFactor: factor, smoothly: true)
    }

    /// False when the zoom is at its end already.
    func canTakeIn(_ share: Double) -> Bool {
        share > 1 ? factor > 1.01 : factor < abilities.maximumFactor * 0.99
    }

    /// - Parameter scale: Measured from the start of the pinch.
    @discardableResult
    public func pinch(by scale: Double) -> Task<Void, Never> {
        let start = pinchStart ?? factor
        pinchStart = start
        factor = min(max(start * scale, 1), abilities.maximumFactor)
        return sendZoom()
    }

    /// Fingers move faster than the camera answers, so only the newest zoom is sent.
    private func sendZoom() -> Task<Void, Never> {
        if let zoomWork { return zoomWork }
        let work = Task {
            var sent: Double
            repeat {
                sent = factor
                await camera.zoom(toFactor: sent, smoothly: false)
            } while sent != factor
            zoomWork = nil
        }
        zoomWork = work
        return work
    }

    public func endPinch() { pinchStart = nil }

    // MARK: - Focus and side

    public func focus(at point: FramePoint, locked: Bool = false) async {
        mark(point, isLocked: locked)
        brightness = 0
        await camera.focus(at: point, locked: locked)
    }

    private func mark(_ point: FramePoint, isLocked: Bool = false) {
        focusCount += 1
        focus = FocusMark(point: point, isLocked: isLocked, number: focusCount)
    }

    /// Changes the light with a drag, while the focus mark is there to show it.
    /// - Parameter share: How far the finger moved down since it touched, as a share of the picture's height.
    @discardableResult
    public func dragBrightness(movedDown share: Double) -> Task<Void, Never>? {
        guard focus != nil else { return nil }
        let start = brightnessStart ?? brightness
        brightnessStart = start
        return setBrightness(BrightnessDrag.stops(from: start, movedDown: share))
    }

    public func endBrightnessDrag() { brightnessStart = nil }

    /// One step brighter or darker, for people who do not drag.
    public func stepBrightness(isUp: Bool) async {
        if focus == nil { await focus(at: .centre) }
        let next = brightness + (isUp ? 0.5 : -0.5)
        await setBrightness(min(max(next, BrightnessDrag.limits.lowerBound), BrightnessDrag.limits.upperBound))?.value
    }

    private func setBrightness(_ stops: Double) -> Task<Void, Never>? {
        guard stops != brightness else { return nil }
        brightness = stops
        return Task { await camera.brighten(by: stops) }
    }

    /// Takes the mark off the screen. A lock or a changed brightness stays in force, and its mark with it.
    public func fadeFocus(_ mark: FocusMark) {
        if focus == mark, !mark.isLocked, brightness == 0 { focus = nil }
    }

    public func switchSide() async {
        guard !isSwitching else { return }
        isSwitching = true
        defer { isSwitching = false }
        focus = nil
        brightness = 0
        // Or an old lock would be back together with this camera.
        await camera.focus(at: nil, locked: false)
        guard let abilities = try? await camera.switchSide() else { return }
        self.abilities = abilities
        factor = abilities.mainLensFactor
        // The Camera Control may have moved the old camera while its last photo was finishing.
        focus = nil
        brightness = 0
        await camera.focus(at: nil, locked: false)
        // Connecting a camera can reset the zoom that was set just before.
        await camera.zoom(toFactor: factor, smoothly: false)
    }
}

extension ShootingModel {
    public var lastShot: TakenPhoto? { roll.last }
}

extension ShootingModel {
    /// Asks for the access that an album needs. Returns whether the person agreed.
    func allowAlbum() async -> Bool {
        let isAllowed = await saver.allowAlbum()
        await camera.prepareToFinishPhotos(needsWholePhotos)
        return isAllowed
    }
}

// MARK: - Camera Control

extension ShootingModel {
    /// Keeps the screen in step with the Camera Control for as long as the app runs.
    func followDial(pickLook: @escaping @MainActor (FilmLook) -> Void) {
        self.pickLook = pickLook
        guard dialListener == nil else { return }
        dialListener = Task { [weak self, dial = camera.dial] in
            for await change in dial { self?.follow(change) }
        }
    }

    private func follow(_ change: DialChange) {
        switch change {
        case .zoom(let next): if !isSwitching { factor = next }
        case .brightness(let stops): if !isSwitching { dialBrightness(to: stops) }
        case .look(let index):
            guard FilmLook.all.indices.contains(index) else { return }
            dialLook = index
            pickLook?(FilmLook.all[index])
        case .isOpen(let isOpen): isDialOpen = isOpen
        }
    }

    private func dialBrightness(to stops: Double) {
        brightness = stops
        // The mark says why the picture looks that way, and a finger can take it back.
        if focus == nil, stops != 0 { mark(.centre) }
        Task { await camera.waitWithFocus() }
    }

    /// Call at the start and whenever another look is in use.
    func offerLooks(selected: FilmLook) async {
        let index = FilmLook.all.firstIndex(of: selected) ?? 0
        // Sent back late, its own choice would turn the Camera Control back under the finger.
        guard index != dialLook else { return }
        dialLook = nil
        await camera.offerLooks(FilmLook.all.map(\.name), selected: index)
    }
}
