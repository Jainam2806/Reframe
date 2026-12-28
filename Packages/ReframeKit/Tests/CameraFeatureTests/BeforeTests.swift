import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Before and after", .timeLimit(.minutes(1)))
struct BeforeTests {
    private let advice = GuidanceState(advice: .init(move: .turnLeft, amount: 0.5))

    @Test("shows where the advice began, once for each photo that it led to")
    func start() async {
        let keeper = StartKeeper(scene: SimulatedSceneSource())
        #expect(keeper.take(isAligned: true) == nil, "nothing was said")
        keeper.note(advice)
        #expect(keeper.take(isAligned: false) == nil, "the photo is not what the advice was about")
        let first = keeper.take(isAligned: true, at: .now + .seconds(5))
        #expect(await first?.value != nil)
        #expect(keeper.take(isAligned: true, at: .now + .seconds(6)) == nil, "the second photo started at the first")

        keeper.note(advice)
        #expect(keeper.take(isAligned: true, at: .now + .seconds(95)) == nil, "that was another idea")
        keeper.note(advice)
        #expect(keeper.take(isAligned: true) == nil, "too short to look different")
        keeper.note(advice)
        keeper.forget()
        #expect(keeper.take(isAligned: true, at: .now + .seconds(5)) == nil)
    }

    @Test("the photo carries the picture from before")
    func shot() async throws {
        let camera = SimulatedCamera()
        try await camera.start()
        let shooting = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        await shooting.cameraStarted()
        await shooting.shoot(moment: ShotMoment(before: Task { Data([1]) }))
        await shooting.shoot()
        await shooting.shootThree(
            as: PhotoFinish(),
            pause: .milliseconds(5),
            moment: ShotMoment(before: Task { Data([2]) })
        )
        #expect(shooting.roll.map(\.before) == [Data([1]), nil] + [Data?](repeating: Data([2]), count: 3))
    }
}
