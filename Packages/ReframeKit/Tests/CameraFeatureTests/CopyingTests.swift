import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Copying a photo")
struct CopyingTests {
    private func guide() throws -> GuideModel {
        GuideModel(
            gravity: SimulatedGravity(),
            scene: SimulatedSceneSource(),
            store: PreferencesStore(defaults: try #require(UserDefaults(suiteName: "copy-\(UUID().uuidString)"))),
            reader: SimulatedPhotoReader()
        )
    }

    @Test("guides to the framing of the photo until it is stopped", .timeLimit(.minutes(1)))
    func guides() async throws {
        let guide = try guide()
        let watching = Task { await guide.followScene() }
        while guide.guidance.advice == nil { await Task.yield() }
        #expect(guide.guidance.reason != .likeThePhoto)

        #expect(await guide.copyFraming { SimulatedPhotoReader.photo })
        #expect(guide.caption == "Framing like your photo")
        while guide.guidance.reason != .likeThePhoto { await Task.yield() }

        // Products have a frame of their own.
        guide.preferences.isShootingProducts = true
        while guide.guidance.reason == .likeThePhoto { await Task.yield() }
        guide.preferences.isShootingProducts = false
        while guide.guidance.reason != .likeThePhoto { await Task.yield() }

        guide.stopCopying()
        while guide.guidance.reason == .likeThePhoto || guide.guidance.advice == nil { await Task.yield() }
        watching.cancel()
        await watching.value
    }

    /// Finds a thing in every photo, as in a view without people.
    private struct EmptyPlace: PhotoReader {
        func framing(of photo: Data) async -> PhotoFraming? {
            let statue = Subject(object: FrameRect(x: 0.3, y: 0.3, width: 0.3, height: 0.4))
            return FramingTarget(photo: SceneReading(time: 0, objects: [statue]), ratio: 0.75)
                .map { PhotoFraming(target: $0, picture: photo) }
        }

        func facts(of photo: Data) async -> PhotoFacts? { nil }
    }

    @Test("the photo that was just taken is what the next person is guided to, when somebody is in it")
    func handOver() async throws {
        let camera = SimulatedCamera()
        try await camera.start()
        let shooting = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        await shooting.shoot()
        let shot = try #require(shooting.lastShot)
        #expect(shot.side == .back)
        let guide = try guide()
        guide.preferences.showsGuidance = false
        #expect(await guide.handOver(shot))
        #expect(guide.copied?.picture == shot.quickData)
        #expect(guide.caption == "Now hand over the phone")
        #expect(guide.preferences.showsGuidance)
        guide.endHandOver()
        #expect(guide.target == nil)
        // A photo that was picked stays when somebody looks at the photos.
        #expect(await guide.copyFraming { SimulatedPhotoReader.photo })
        guide.endHandOver()
        #expect(guide.target != nil)

        let alone = GuideModel(gravity: SimulatedGravity(), scene: SimulatedSceneSource(), reader: EmptyPlace())
        #expect(await alone.handOver(shot) == false)
        #expect(alone.target == nil)
    }

    @Test("while somebody else has the phone, taps and swipes change nothing", .timeLimit(.minutes(1)))
    func strangersHands() async throws {
        let camera = SimulatedCamera()
        try await camera.start()
        let shooting = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        await shooting.shoot()
        let guide = try guide()
        #expect(await guide.handOver(try #require(shooting.lastShot)))
        let watching = Task { await guide.followScene() }
        while guide.guidance.subject == nil { await Task.yield() }
        let look = guide.preferences.currentLook
        guide.swipeLook(isForward: true)
        #expect(guide.preferences.currentLook == look)
        guide.choose(at: FramePoint(x: 0.2, y: 0.2), isAnything: true)
        for _ in 0..<20 {
            try await Task.sleep(for: .milliseconds(20))
            #expect(!guide.guidance.isChosen)
        }

        // The photo is taken, and the phone goes back a moment later.
        guide.countHandOver(patience: .milliseconds(30))
        #expect(guide.isHandedOver)
        await guide.handOverEnd?.value
        #expect(guide.target == nil)
        guide.swipeLook(isForward: true)
        #expect(guide.preferences.currentLook != look)
        watching.cancel()
        await watching.value
    }

    @Test("a crooked photo can be made straight, also a view without anybody, and a product keeps its own cut")
    func recut() async throws {
        let camera = SimulatedCamera()
        try await camera.start()
        let shooting = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        var finish = PhotoFinish()
        finish.tilt = 4
        await shooting.shoot(as: finish)
        let shot = try #require(shooting.lastShot)
        let guide = try guide()
        #expect(await guide.recut(of: shot)?.turn == 4)
        let alone = GuideModel(gravity: SimulatedGravity(), scene: SimulatedSceneSource(), reader: nil)
        #expect(await alone.recut(of: shot) == Recut(turn: 4))
        await shooting.switchSide()
        await shooting.shoot(as: finish)
        let selfie = try #require(shooting.lastShot)
        #expect(await alone.recut(of: selfie) == Recut(turn: -4), "it looks the other way")
        finish.savesTheMirror = true
        await shooting.shoot(as: finish)
        #expect(await alone.recut(of: try #require(shooting.lastShot)) == Recut(turn: 4), "a mirror turns it back")
        await shooting.shoot()
        #expect(await alone.recut(of: try #require(shooting.lastShot)) == nil)
        finish.product = ProductStyle()
        await shooting.shoot(as: finish)
        #expect(await guide.recut(of: try #require(shooting.lastShot)) == nil)
    }

    @Test("a photo that says nothing leaves everything as it was")
    func unclear() async throws {
        let guide = try guide()
        #expect(await guide.copyFraming { Data() } == false)
        #expect(guide.caption == "Can't copy this one")
        #expect(guide.target == nil)
        #expect(await guide.copyFraming { nil } == false)

        #expect(await guide.copyFraming { SimulatedPhotoReader.photo })
        #expect(await guide.copyFraming { Data() } == false)
        #expect(guide.target != nil, "the one before stays")
    }

    @Test("the last pick counts, however slow the first one is, and stopping stops it too", .timeLimit(.minutes(1)))
    func twoPicks() async throws {
        let guide = try guide()
        let (gate, open) = AsyncStream<Void>.makeStream()
        let slow = Task {
            await guide.copyFraming {
                for await _ in gate { break }
                return Data()
            }
        }
        while guide.copyNumber == 0 { await Task.yield() }
        #expect(await guide.copyFraming { SimulatedPhotoReader.photo })
        let words = guide.caption
        open.yield()
        #expect(await slow.value == false)
        #expect(guide.target != nil)
        #expect(guide.caption == words, "an old failure says nothing")

        let (late, finish) = AsyncStream<Void>.makeStream()
        let next = Task {
            await guide.copyFraming {
                for await _ in late { break }
                return SimulatedPhotoReader.photo
            }
        }
        let number = guide.copyNumber
        while guide.copyNumber == number { await Task.yield() }
        guide.stopCopying()
        finish.yield()
        #expect(await next.value == false)
        #expect(guide.target == nil)
    }

    @Test("switches on what it needs, and is forgotten after a long pause")
    func switches() async throws {
        let guide = try guide()
        guide.preferences.showsGuidance = false
        guide.preferences.isShootingProducts = true
        #expect(await guide.copyFraming { SimulatedPhotoReader.photo })
        #expect(guide.preferences.showsGuidance)
        #expect(!guide.preferences.isShootingProducts)
        // The last picture was looked at long before.
        guide.forgetOldCopy(at: .now + .seconds(60))
        #expect(guide.target != nil)
        guide.forgetOldCopy(at: .now + .seconds(1_000))
        #expect(guide.target == nil)
    }
}
