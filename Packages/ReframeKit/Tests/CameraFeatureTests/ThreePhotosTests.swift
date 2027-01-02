import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Three quick photos", .timeLimit(.minutes(1)))
struct ThreePhotosTests {
    /// Two friends. One of them blinks in every photo but this one.
    private struct Friends: EyeReader {
        let goodPhoto: Int

        private func readings(_ second: Double) -> [EyeReading] {
            [(0.3, 0.3), (0.6, second)].map { place, openness in
                EyeReading(face: FrameRect(x: place, y: 0.3, width: 0.1, height: 0.1), openness: openness)
            }
        }

        func eyesInView() async -> [[EyeReading]] { [readings(0.3), readings(0.3), readings(0.3)] }

        func eyes(in photo: PhotoFile) async -> [EyeReading] {
            readings(photo.data == SimulatedPhoto.data(number: goodPhoto) ? 0.3 : 0.01)
        }
    }

    private let camera = SimulatedCamera()
    private let saver = SimulatedPhotoSaver()

    private func model(goodPhoto: Int) async throws -> ShootingModel {
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: saver, eyes: Friends(goodPhoto: goodPhoto))
        await model.cameraStarted()
        return model
    }

    @Test("saves the best one alone and keeps the others within reach", arguments: [1, 2, 3])
    func best(number: Int) async throws {
        let model = try await model(goodPhoto: number)
        await model.shootThree(as: PhotoFinish(), pause: .milliseconds(5))
        #expect(model.roll.count == 3)
        #expect(model.roll.map(\.isSpare) == [1, 2, 3].map { $0 != number })
        #expect(model.lastShot?.id == number)
        #expect(await saver.saved.map(\.data) == [SimulatedPhoto.data(number: number)])
        #expect(model.blinks == 0)
        #expect(model.canShoot)
        #expect(model.problem == nil)

        let spare = try #require(model.roll.first { $0.isSpare })
        await model.keep(spare)
        await model.keep(spare)
        #expect(await saver.saved.count == 2, "kept once")
        #expect(model.roll.filter(\.isSpare).count == 1)
    }

    @Test("says when somebody blinked in all three")
    func blinks() async throws {
        let model = try await model(goodPhoto: 9)
        var verdicts: [ShotVerdict] = []
        await model.shootThree(as: PhotoFinish(), pause: .milliseconds(5)) { verdicts.append($0) }
        #expect(model.blinks == 1)
        #expect(verdicts == [.blinked])
        await camera.stop()
        await model.shootThree(as: PhotoFinish(), pause: .milliseconds(5)) { verdicts.append($0) }
        #expect(verdicts == [.blinked, .failed])
        model.problem = nil
        try await camera.start()
        #expect(await saver.saved.count == 1)
    }

    /// Decides when the test says so, and may have no room.
    private actor SlowSaver: PhotoSaver {
        let isFull: Bool
        private(set) var saved = 0
        private var isOpen = false

        init(isFull: Bool) { self.isFull = isFull }

        func open() { isOpen = true }

        func save(_ photo: PhotoFile, as finish: PhotoFinish?) async throws(PhotoSaveError) { saved += 1 }

        func save(oneOf photos: AsyncStream<PhotoFile>, as finish: PhotoFinish?, best: @Sendable () async -> Int)
            async -> SavedSeries
        {
            var count = 0
            for await _ in photos { count += 1 }
            _ = await best()
            while !isOpen { await Task.yield() }
            saved += isFull ? count : 1
            return SavedSeries(isWhole: isFull)
        }

        func saveWaiting(asking: Bool) -> WaitingShots { WaitingShots() }
        func allowAlbum() -> Bool { true }
    }

    @Test("one is offered to be kept only when it is certain that it is not saved", arguments: [true, false])
    func undecided(isFull: Bool) async throws {
        let slow = SlowSaver(isFull: isFull)
        try await camera.start()
        let model = ShootingModel(camera: camera, saver: slow, eyes: Friends(goodPhoto: 2))
        await model.cameraStarted()
        let series = Task { await model.shootThree(as: PhotoFinish(), pause: .milliseconds(5)) }
        while model.roll.count < 3 { try await Task.sleep(for: .milliseconds(5)) }
        #expect(model.spares.isEmpty)
        await model.keep(model.roll[1])
        await slow.open()
        await series.value
        #expect(await slow.saved == (isFull ? 3 : 1))
        #expect(model.spares == (isFull ? [] : [1, 3]))
        #expect(model.arrivals == 1)
    }

    @Test("a camera that takes nothing says so once, and nothing is saved")
    func fails() async throws {
        let model = try await model(goodPhoto: 1)
        await camera.failShots()
        await model.shootThree(as: PhotoFinish(), pause: .milliseconds(5))
        #expect(model.problem == .notTaken)
        #expect(model.roll.isEmpty)
        #expect(await saver.saved.isEmpty)
        #expect(model.canShoot)
    }

    @Test("only when it is switched on and there is a group", arguments: [true, false])
    func choice(isOn: Bool) async throws {
        let model = try await model(goodPhoto: 1)
        let store = PreferencesStore(defaults: try #require(UserDefaults(suiteName: "three-\(UUID().uuidString)")))
        let faces = [0.3, 0.55].map { FrameRect(x: $0, y: 0.3, width: 0.1, height: 0.08) }
        let bodies = [0.25, 0.5].map { FrameRect(x: $0, y: 0.27, width: 0.2, height: 0.6) }
        let scene = SimulatedSceneSource(faces: faces, bodies: bodies)
        let guide = GuideModel(gravity: SimulatedGravity(), scene: scene, store: store)
        guide.preferences.takesThree = isOn
        let watching = Task { await guide.followScene() }
        while guide.guidance.readableFaces < 2 { await Task.yield() }
        model.press(SelfTimer(), guide: guide)
        while model.roll.count < (isOn ? 3 : 1) { try await Task.sleep(for: .milliseconds(5)) }
        try await Task.sleep(for: .milliseconds(50))
        #expect(model.shotCount == (isOn ? 3 : 1))
        watching.cancel()
        await watching.value
    }
}
