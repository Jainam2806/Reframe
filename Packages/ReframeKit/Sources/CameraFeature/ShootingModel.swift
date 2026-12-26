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
        case notTaken
    }

    public private(set) var abilities = CameraAbilities()
    /// The device zoom factor in use.
    public private(set) var factor = 1.0
    public private(set) var isSwitching = false
    /// True while a sheet hides the picture, so the volume buttons take no blind photos.
    public var isCovered = false
    public var flash: FlashSetting = .auto
    /// Goes up with every press of the shutter, so the picture can blink.
    public private(set) var shotCount = 0
    public private(set) var lastShot: TakenPhoto?
    public var problem: Problem?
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
    private let beginWork: @MainActor () -> @MainActor () -> Void
    private var inFlight = 0
    private var focusCount = 0
    private var pinchStart: Double?
    private var brightnessStart: Double?
    private var zoomWork: Task<Void, Never>?

    /// More shots than this at once would fill the memory faster than they can be saved.
    private static let mostInFlight = 4

    /// - Parameter beginWork: Asks for time to finish a photo after the app is left, and returns how to give it back.
    public init(
        camera: any PhotoCamera,
        saver: any PhotoSaver,
        finisher: (any PhotoFinishing)? = nil,
        beginWork: @escaping @MainActor () -> @MainActor () -> Void = { {} }
    ) {
        self.beginWork = beginWork
        self.camera = camera
        self.saver = saver
        self.finisher = finisher
    }

    /// Call whenever the camera has started.
    public func cameraStarted() async {
        let abilities = await camera.abilities()
        if abilities != self.abilities {
            self.abilities = abilities
            factor = abilities.mainLensFactor
        }
        // A camera that was interrupted may have forgotten its zoom.
        await camera.zoom(toFactor: factor, smoothly: false)
        if let focus {
            await camera.focus(at: focus.point, locked: focus.isLocked)
            if brightness != 0 { await camera.brighten(by: brightness) }
        }
        await saver.saveWaiting()
    }

    // MARK: - Shutter

    public var canShoot: Bool { inFlight < Self.mostInFlight && !isSwitching }

    /// Call when the look or the frame changes, before the next photo.
    public func prepare(for finish: PhotoFinish) async {
        await camera.prepareToFinishPhotos(!finish.changesNothing)
    }

    /// - Parameter finish: What to do with the photo besides keeping the original.
    public func shoot(as finish: PhotoFinish = PhotoFinish()) async {
        guard canShoot else { return }
        // Leaving the app right after the press must not cost the photo.
        let endWork = beginWork()
        defer { endWork() }
        inFlight += 1
        shotCount += 1
        let photo: CapturedPhoto
        do {
            photo = try await camera.takePhoto(flash: abilities.hasFlash ? flash : .off)
        } catch {
            inFlight -= 1
            problem = .notTaken
            return
        }
        inFlight -= 1
        lastShot = TakenPhoto(photo: photo, finish: finish, number: shotCount)
        do {
            try await saver.save(photo.file, as: finish.changesNothing && !finish.isForTheAlbum ? nil : finish)
        } catch {
            problem = error == .notAllowed ? .photosNotAllowed : .notSaved
        }
    }

    /// Asks for the access that an album needs. Returns whether the person agreed.
    func allowAlbum() async -> Bool { await saver.allowAlbum() }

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
        focusCount += 1
        focus = FocusMark(point: point, isLocked: locked, number: focusCount)
        brightness = 0
        await camera.focus(at: point, locked: locked)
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
        // Connecting a camera can reset the zoom that was set just before.
        await camera.zoom(toFactor: factor, smoothly: false)
    }
}

/// The last photo, with what was asked for when it was taken.
public struct TakenPhoto: Equatable, Sendable, Identifiable {
    public let photo: CapturedPhoto
    public let finish: PhotoFinish
    let number: Int
    public var id: Int { number }

    /// The small version if there is one, because it can be shown at once.
    var quickData: Data { (photo.thumbnail ?? photo.file).data }
}
