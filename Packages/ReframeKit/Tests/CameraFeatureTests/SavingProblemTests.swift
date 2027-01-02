import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("When a photo does not get to Photos")
struct SavingProblemTests {
    private let camera = SimulatedCamera()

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

    @Test("photos that are left from before get a mark, and a tap on it says why", arguments: [true, false])
    func leftover(isAllowed: Bool) async throws {
        try await camera.start()
        var waiting = WaitingShots()
        (waiting.left, waiting.isNotAllowed) = (3, !isAllowed)
        let model = ShootingModel(camera: camera, saver: SimulatedPhotoSaver(waiting: waiting))
        #expect(!model.holdsPhotosBack)
        await model.cameraStarted()
        #expect(model.holdsPhotosBack && model.problem == nil, "nobody is stopped from taking a photo")
        #expect(await !model.bringLeftover())
        #expect(model.problem == .waiting(3, isAllowed: isAllowed))
        #expect(model.problem?.needsSettings == !isAllowed)
        // The next time they are gone.
        model.note(WaitingShots())
        #expect(!model.holdsPhotosBack)
    }

    @Test("a new photo that has to wait is explained, also when others wait already")
    func refusedAgain() async throws {
        try await camera.start()
        var waiting = WaitingShots()
        (waiting.left, waiting.isNotAllowed) = (1, true)
        let model = ShootingModel(camera: camera, saver: SimulatedPhotoSaver(error: .notAllowed, waiting: waiting))
        await model.cameraStarted()
        await model.shoot()
        #expect(model.problem == .photosNotAllowed)
    }

    @Test("once Photos takes a new photo, it gets the ones from before too, and the mark goes")
    func allowedAtLast() async throws {
        try await camera.start()
        var waiting = WaitingShots()
        (waiting.left, waiting.isNotAllowed) = (1, true)
        let model = ShootingModel(camera: camera, saver: SimulatedPhotoSaver(waiting: waiting))
        model.note(waiting)
        await model.shoot()
        #expect(model.holdsPhotosBack, "this saver never lets them go")
        let open = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        open.note(waiting)
        #expect(open.holdsPhotosBack)
        await open.shoot()
        #expect(!open.holdsPhotosBack)
    }
}
