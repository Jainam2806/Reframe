import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

/// A reader that knows the size and the place, and finds nobody.
private struct Library: PhotoReader {
    var facts: PhotoFacts?

    func framing(of photo: Data) async -> PhotoFraming? { nil }
    func facts(of photo: Data) async -> PhotoFacts? { facts }
}

@MainActor
@Suite("A photo from another day")
struct OlderPhotoTests {
    private func guide(_ reader: any PhotoReader) throws -> GuideModel {
        GuideModel(
            gravity: SimulatedGravity(),
            scene: SimulatedSceneSource(),
            store: PreferencesStore(defaults: try #require(UserDefaults(suiteName: "older-\(UUID().uuidString)"))),
            reader: reader
        )
    }

    @Test("opens as it is, with its place, whatever look the camera has on")
    func opens() async throws {
        let place = PhotoPlace(latitude: 10, longitude: 20, accuracy: 5)
        var facts = PhotoFacts(width: 4_000, height: 3_000)
        (facts.place, facts.side) = (place, .front)
        let guide = try guide(Library(facts: facts))
        guide.preferences.currentLook = FilmLook.all[2]
        #expect(await guide.openOlder { Data([1]) })
        let shot = try #require(guide.olderShot)
        #expect(shot.finish.changesNothing && shot.place == place && shot.isOlder && shot.side == .front)
        #expect(!shot.canBeTakenAgain && shot.id < 0)
        #expect(ShotEdits().version(of: shot) == nil)
        await guide.openOlder { Data([1]) }
        #expect(guide.olderShot?.id != shot.id, "changes to one never show on the other")
    }

    @Test("a cut goes around the person")
    func people() async throws {
        let guide = try guide(SimulatedPhotoReader())
        #expect(await guide.openOlder { SimulatedPhotoReader.photo })
        #expect(guide.olderShot?.finish.subject?.centre.x ?? 0 > 0.5)
        #expect(guide.olderShot?.canBeTakenAgain == true)
    }

    @Test("says so when it is no photo or far too large")
    func refuses() async throws {
        #expect(await !(try guide(Library()).openOlder { Data([1]) }))
        #expect(await !(try guide(SimulatedPhotoReader()).openOlder { nil }))
        let wide = try guide(Library(facts: PhotoFacts(width: 16_000, height: 4_000)))
        #expect(await !wide.openOlder { Data([1]) })
        #expect(wide.olderShot == nil && wide.notice == "This one is too large")
        #expect(!PhotoFacts(width: 8_064, height: 6_048).isTooLarge)
    }

    @Test("whoever asks for the camera meanwhile gets the camera")
    func forgets() async throws {
        let guide = try guide(SimulatedPhotoReader())
        let isOpen = await guide.openOlder {
            guide.startFresh()
            return Data([1])
        }
        #expect(!isOpen && guide.olderShot == nil && guide.notice == nil)
        await guide.openOlder { Data([1]) }
        guide.startFresh()
        #expect(guide.olderShot == nil)
    }

    @Test("the last pick counts")
    func lastPick() async throws {
        let guide = try guide(SimulatedPhotoReader())
        let isFirst = await guide.openOlder {
            await guide.openOlder { Data([2]) }
            return Data([1])
        }
        #expect(!isFirst)
        #expect(guide.olderShot?.photo.file.data == Data([2]))
    }
}
