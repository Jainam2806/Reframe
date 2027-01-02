import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Presses that come faster than photos", .timeLimit(.minutes(1)))
struct FastPressTests {
    private let camera = SimulatedCamera()
    private let timer = SelfTimer()

    /// With as many photos on their way as there may be.
    private func busyModel() async throws -> (ShootingModel, GuideModel) {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        await model.cameraStarted()
        let guide = GuideModel(
            gravity: SimulatedGravity(),
            scene: SimulatedSceneSource(),
            store: PreferencesStore(defaults: try #require(UserDefaults(suiteName: "press-\(UUID().uuidString)")))
        )
        model.inFlight = ShootingModel.mostInFlight
        return (model, guide)
    }

    @Test("one more press is kept, and gets its photo as soon as there is room")
    func keepsOne() async throws {
        let (model, guide) = try await busyModel()
        #expect(model.hearsPresses)
        model.press(timer, guide: guide)
        #expect(!model.hearsPresses, "the shutter shows that this is all")
        model.press(timer, guide: guide)
        try await Task.sleep(for: .milliseconds(20))
        #expect(model.shotCount == 0)
        model.inFlight -= 1
        while model.shotCount == 0 { await Task.yield() }
        model.inFlight -= 1
        try await Task.sleep(for: .milliseconds(20))
        #expect(model.shotCount == 1)
        #expect(model.hearsPresses)
    }

    @Test("it is for a photo right now: the timer does not start from it, and after two seconds it is over")
    func staysAPhoto() async throws {
        let (model, guide) = try await busyModel()
        model.press(timer, guide: guide)
        timer.setting = .short
        model.inFlight = 0
        while model.shotCount == 0 { await Task.yield() }
        #expect(!timer.isRunning)

        timer.setting = .off
        model.inFlight = ShootingModel.mostInFlight
        model.press(timer, guide: guide)
        model.waitingPress?.time = .now - .seconds(3)
        model.inFlight = 0
        try await Task.sleep(for: .milliseconds(20))
        #expect(model.shotCount == 1)
    }

    @Test("it is forgotten when the camera turns, the app is left or something covers the picture", arguments: 0..<3)
    func forgets(way: Int) async throws {
        let (model, guide) = try await busyModel()
        model.press(timer, guide: guide)
        switch way {
        case 0: await model.switchSide()
        case 1: model.leave()
        default: model.isCovered = true
        }
        #expect(model.waitingPress == nil)
        model.inFlight = 0
        try await Task.sleep(for: .milliseconds(20))
        #expect(model.shotCount == 0 && model.problem == nil)
    }
}
