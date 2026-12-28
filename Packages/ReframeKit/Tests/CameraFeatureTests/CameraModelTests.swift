import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Camera model")
struct CameraModelTests {
    @Test("opens straight into the live camera when allowed")
    func opensLive() async {
        let camera = SimulatedCamera(permission: .granted)
        let model = CameraModel(camera: camera)
        #expect(model.phase == .checking)

        await model.activate()

        #expect(model.phase == .live)
        #expect(await camera.isRunning)
    }

    @Test("explains itself before the system prompt appears")
    func explainsFirst() async {
        let camera = SimulatedCamera(permission: .notAsked, answer: .granted)
        let model = CameraModel(camera: camera)

        await model.activate()
        #expect(model.phase == .explainingPermission)
        #expect(await camera.isRunning == false)

        await model.continueToPermission()
        #expect(model.phase == .live)
    }

    @Test("a no to the prompt leads to Settings, and allowing it there brings the camera back")
    func recoversFromDenial() async {
        let camera = SimulatedCamera(permission: .notAsked, answer: .denied)
        let model = CameraModel(camera: camera)
        await model.activate()
        await model.continueToPermission()
        #expect(model.phase == .blocked(.denied))

        await model.deactivate()
        await camera.change(permission: .granted)
        await model.activate()
        #expect(model.phase == .live)
    }

    @Test("the camera is off while the app is in the background")
    func stopsInBackground() async {
        let camera = SimulatedCamera()
        let model = CameraModel(camera: camera)
        await model.activate()
        await model.deactivate()
        #expect(await camera.isRunning == false)
    }

    @Test("after a break the camera only counts as on once it is", .timeLimit(.minutes(1)))
    func comesBack() async throws {
        let camera = SimulatedCamera()
        let model = CameraModel(camera: camera)
        await model.activate()
        await model.deactivate()
        #expect(model.phase == .paused)
        // The system stops the camera of an app that was left, and says so.
        camera.send.yield(.interrupted(.usedByAnotherApp))
        try await Task.sleep(for: .milliseconds(30))
        #expect(model.phase == .paused)

        await model.activate()
        #expect(model.phase == .live)
        #expect(await camera.isRunning)
    }

    @Test("leaving and coming back while it starts ends with the camera on")
    func overtaken() async {
        let camera = SimulatedCamera()
        let model = CameraModel(camera: camera)
        async let first: Void = model.activate()
        await model.deactivate()
        await model.activate()
        await first
        #expect(model.phase == .live)
        #expect(await camera.isRunning)
    }

    @Test("an interruption in the background is over when somebody comes back")
    func forgetsTheInterruption() async {
        let camera = SimulatedCamera()
        let model = CameraModel(camera: camera)
        await model.activate()
        camera.send.yield(.interrupted(.usedByAnotherApp))
        while model.phase == .live { await Task.yield() }
        await model.deactivate()
        await model.activate()
        #expect(model.phase == .live)
    }

    @Test("a failed start offers another try")
    func reportsFailure() async {
        let model = CameraModel(camera: SimulatedCamera(startError: .cannotConfigure))
        await model.activate()
        #expect(model.phase == .failed(.cannotConfigure))
        #expect(PhaseMessage(model.phase)?.button?.action == .tryAgain)
    }

    @Test("shows an interruption and its end", .timeLimit(.minutes(1)))
    func followsInterruptions() async {
        let camera = SimulatedCamera()
        let model = CameraModel(camera: camera)
        await model.activate()

        camera.send.yield(.interrupted(.usedByAnotherApp))
        while model.phase != .interrupted(.usedByAnotherApp) { await Task.yield() }

        camera.send.yield(.resumed)
        while model.phase != .live { await Task.yield() }
    }

    @Test("a hazy lens is mentioned once and not each time the app opens", .timeLimit(.minutes(1)))
    func lens() async {
        let camera = SimulatedCamera()
        let model = CameraModel(camera: camera)
        await model.activate()
        camera.send.yield(.lensIsSmudged)
        camera.send.yield(.interrupted(.tooHot))
        while model.phase != .interrupted(.tooHot) { await Task.yield() }
        #expect(model.needsLensWarning)
        model.lensWarningIsShown()
        camera.send.yield(.lensIsSmudged)
        camera.send.yield(.resumed)
        while model.phase != .live { await Task.yield() }
        #expect(!model.needsLensWarning)
    }
}

@Suite("Phase messages")
struct PhaseMessageTests {
    @Test("only a working camera goes without words", arguments: [CameraPhase.checking, .starting, .live])
    func silentPhases(phase: CameraPhase) {
        #expect(PhaseMessage(phase) == nil)
    }

    @Test(
        "every problem says what happened and what to do",
        arguments: [
            CameraPhase.explainingPermission, .blocked(.denied), .blocked(.restricted),
            .interrupted(.usedByAnotherApp), .interrupted(.sharingTheScreen), .interrupted(.tooHot),
            .interrupted(.other), .failed(.noCamera), .failed(.cannotConfigure), .failed(.stoppedUnexpectedly),
        ]
    )
    func explainedPhases(phase: CameraPhase) throws {
        let message = try #require(PhaseMessage(phase))
        #expect(!message.title.isEmpty)
        #expect(!message.detail.isEmpty)
    }
}
