import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Shooting")
struct ShootingModelTests {
    private let camera = SimulatedCamera()
    private let saver = SimulatedPhotoSaver()

    private func startedModel() async throws -> ShootingModel {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: saver)
        await model.cameraStarted()
        return model
    }

    @Test("starts at 1x with a button for every lens")
    func start() async throws {
        let model = try await startedModel()
        #expect(model.zoom == 1)
        #expect(model.activeStop?.label == "1")
        #expect(model.abilities.stops.map(\.label) == [".5", "1", "2", "4"])
    }

    @Test("a press takes one photo and saves it")
    func shoot() async throws {
        let model = try await startedModel()
        await model.shoot()
        #expect(model.shotCount == 1)
        #expect(await saver.saved.count == 1)
        #expect(model.lastShot != nil)
        #expect(model.problem == nil)
        #expect(model.canShoot)
    }

    @Test("keeps the newest photos to look through, and no more than fit in memory")
    func roll() async throws {
        let model = try await startedModel()
        for _ in 0..<14 { await model.shoot() }
        #expect(model.roll.map(\.id) == Array(3...14))
        #expect(model.lastShot?.id == 14)
    }

    @Test("a blink in the photo is noticed, open eyes are not", arguments: [true, false])
    func blink(isClosed: Bool) async throws {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: saver, eyes: SimulatedEyeReader(blinks: isClosed))
        await model.shoot()
        await model.blinkWork?.value
        #expect(model.blinks == (isClosed ? 1 : 0))
        #expect(await saver.saved.count == 1)
    }

    @Test("without a live picture after the shot nothing is said, and the wait ends", .timeLimit(.minutes(1)))
    func leftTheApp() async throws {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: saver, eyes: SimulatedEyeReader(blinks: true, isStuck: true))
        await model.shoot()
        await model.blinkWork?.value
        #expect(model.blinks == 0)
        await model.shoot(watchesEyes: false)
        #expect(model.lastShot != nil)
    }

    @Test("the screen follows the Camera Control, and the Camera Control follows the screen")
    func dial() async throws {
        let model = try await startedModel()
        var picked: [FilmLook] = []
        for change: DialChange in [
            .isOpen(true), .zoom(factor: 8), .brightness(stops: 1), .look(index: 2), .look(index: 99),
        ] { camera.turn.yield(change) }
        camera.turn.finish()
        model.followDial { picked.append($0) }
        await model.dialListener?.value
        #expect(model.isDialOpen)
        #expect(model.zoom == 4)
        #expect(model.brightness == 1)
        #expect(model.focus != nil, "a mark that shows it and lets a finger take it back")
        #expect(picked == [FilmLook.all[2]])
        await model.offerLooks(selected: FilmLook.all[2])
        #expect(await camera.offeredLook == nil, "its own choice does not come back to it")
        await model.offerLooks(selected: FilmLook.all[3])
        #expect(await camera.offeredLook == 3)
        await model.stepBrightness(isUp: true)
        #expect(model.brightness == 1.5)
        await model.cameraStarted()
        #expect(!model.isDialOpen)
        #expect(await camera.brightness == 1.5)
        await model.switchSide()
        #expect(model.brightness == 0)
        #expect(model.focus == nil)
    }

    /// Puts a mark on a photo instead of a look.
    private struct Marker: PhotoFinishing {
        func version(of original: Data, as finish: PhotoFinish, longestSide: Double?) async -> Data? {
            Data(finish.look.id.utf8)
        }
    }

    @Test("a photo with a look is saved together with its original")
    func look() async throws {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: saver, finisher: Marker())
        let finish = PhotoFinish(look: FilmLook.all[1])
        model.prepare(for: finish)
        await model.settling?.value
        #expect(await camera.finishesPhotos)
        await model.shoot(as: finish)
        #expect(await saver.saved.count == 1)
        #expect(await saver.finishes.map(\.look.id) == ["highland"])

        await model.shoot()
        #expect(await saver.finishes.count == 1, "without a look nothing is made")
    }

    @Test("swiping through the looks changes the camera once, and a press does not wait for it")
    func settling() async throws {
        let model = try await startedModel()
        model.prepare(for: PhotoFinish())
        await model.settling?.value
        for look in FilmLook.all + FilmLook.all.reversed() { model.prepare(for: PhotoFinish(look: look)) }
        await model.settling?.value
        #expect(await camera.preparations == 0, "back at the start, so nothing has to change")

        let finish = PhotoFinish(look: FilmLook.all[1])
        model.prepare(for: finish)
        await model.shoot(as: finish)
        #expect(await camera.finishesPhotos, "told before the photo")
        #expect(await camera.preparations == 1, "only because Photos may be allowed now")
        await model.settling?.value
        await model.shoot(as: finish)
        #expect(await camera.preparations == 1)
    }

    @Test("the look from last time is known before the camera starts")
    func firstLook() async {
        let model = ShootingModel(camera: camera, saver: saver)
        model.prepare(for: PhotoFinish(look: FilmLook.all[1]))
        let clock = ContinuousClock()
        let start = clock.now
        await model.settling?.value
        #expect(await camera.finishesPhotos)
        #expect(clock.now - start < .milliseconds(500))
    }

    @Test("a look that could not be made is said, and the photo counts as saved")
    func withoutLook() async throws {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: SimulatedPhotoSaver(error: .withoutLook))
        await model.shoot(as: PhotoFinish(look: FilmLook.all[1]))
        #expect(model.problem == .savedPlain)
        #expect(!model.waitsForPhotos)
    }

    @Test("a photo that cannot be saved is still shown, with the reason")
    func notAllowed() async throws {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: SimulatedPhotoSaver(error: .notAllowed))
        await model.shoot()
        #expect(model.problem == .photosNotAllowed)
        #expect(model.waitsForPhotos)
        model.problem = nil
        await model.shoot()
        #expect(model.problem == nil, "said once, so a series can go on")
        #expect(model.lastShot != nil)
    }

    @Test("a failed shot says so and the shutter works again")
    func failure() async throws {
        let model = try await startedModel()
        await camera.failShots()
        await model.shoot()
        #expect(model.problem == .notTaken)
        #expect(model.lastShot == nil)
        #expect(model.canShoot)
    }

    @Test("pinching zooms from where it started and stays within limits")
    func pinch() async throws {
        let model = try await startedModel()
        model.pinch(by: 1.5)
        await model.pinch(by: 2).value
        #expect(model.zoom == 2, "measured from the start of the pinch, not added up")
        #expect(model.activeStop?.label == "2")
        await model.pinch(by: 100).value
        #expect(await camera.factor == 30)
        model.endPinch()
        await model.pinch(by: 0.001).value
        #expect(model.zoom == 0.5)
    }

    @Test("a tap on the words lets the zoom do the walking")
    func takeIn() async throws {
        let model = try await startedModel()
        await model.takeIn(0.5, from: 1)
        #expect(model.zoom == 2)
        await model.takeIn(0.5, from: 1)
        #expect(model.zoom == 2, "tapped twice in a hurry")
        await model.takeIn(1.25, from: 2)
        #expect(model.zoom == 1.6)
        await model.takeIn(100, from: 1.6)
        #expect(!model.canTakeIn(1.2) && model.canTakeIn(0.8))
        #expect(model.zoom == 0.5, "as wide as the camera goes")
    }

    @Test("zoom survives a pause, and the camera hears it again")
    func zoomAfterPause() async throws {
        let model = try await startedModel()
        await model.pinch(by: 1.3).value
        await camera.zoom(toFactor: 1, smoothly: false)
        await model.cameraStarted()
        #expect(model.zoom == 1.3)
        #expect(await camera.factor == 2.6)
    }

    @Test("the other camera brings its own lenses and starts at 1x")
    func switching() async throws {
        let model = try await startedModel()
        await model.focus(at: FramePoint(x: 0.2, y: 0.2), locked: true)
        await model.switchSide()
        #expect(model.abilities.side == .front)
        #expect(!model.abilities.hasFlash)
        #expect(model.zoom == 1)
        #expect(model.focus == nil)
        #expect(!model.isSwitching)
    }

    @Test("a focus mark fades, a lock stays")
    func focusMarks() async throws {
        let model = try await startedModel()
        await model.focus(at: FramePoint(x: 0.3, y: 0.4))
        let first = try #require(model.focus)
        await model.focus(at: FramePoint(x: 0.3, y: 0.4))
        model.fadeFocus(first)
        #expect(model.focus != nil, "an old mark must not take the new one away")
        model.fadeFocus(try #require(model.focus))
        #expect(model.focus == nil)

        await model.focus(at: .centre, locked: true)
        model.fadeFocus(try #require(model.focus))
        #expect(model.focus?.isLocked == true)
        #expect(await camera.focus == .centre)
    }

    @Test("a drag after a tap changes the light, and the next tap starts over")
    func brightness() async {
        let model = ShootingModel(camera: camera, saver: saver)
        await model.dragBrightness(movedDown: -0.2)?.value
        #expect(model.brightness == 0, "without a focus mark a drag means nothing")
        await model.focus(at: .centre)
        await model.dragBrightness(movedDown: -0.09)?.value
        await model.dragBrightness(movedDown: -0.18)?.value
        #expect(abs(model.brightness - 1) < 0.001, "measured from the start of the drag")
        model.endBrightnessDrag()
        await model.dragBrightness(movedDown: -1)?.value
        #expect(model.brightness == 2)
        #expect(await camera.brightness == 2)
        model.endBrightnessDrag()
        await model.dragBrightness(movedDown: 0.35)?.value
        #expect(model.brightness == 0, "the middle is easy to find again")
        model.endBrightnessDrag()
        await model.stepBrightness(isUp: false)
        #expect(model.brightness == -0.5)
        if let mark = model.focus { model.fadeFocus(mark) }
        #expect(model.focus != nil, "the mark stays while the light is changed")
        await model.cameraStarted()
        #expect(await camera.brightness == -0.5, "a pause does not forget it")
        await model.focus(at: .centre)
        #expect(model.brightness == 0)
        #expect(await camera.brightness == 0)
    }
}
