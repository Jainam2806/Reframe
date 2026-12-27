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
        guide.forgetOldCopy(after: .seconds(60))
        #expect(guide.target != nil)
        guide.forgetOldCopy(after: .seconds(1_000))
        #expect(guide.target == nil)
    }
}
