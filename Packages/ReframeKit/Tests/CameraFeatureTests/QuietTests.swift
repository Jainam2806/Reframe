import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Quiet until next time", .timeLimit(.minutes(1)))
struct QuietTests {
    private func guide() throws -> GuideModel {
        GuideModel(
            gravity: SimulatedGravity(),
            scene: SimulatedSceneSource(),
            store: PreferencesStore(defaults: try #require(UserDefaults(suiteName: "quiet-\(UUID().uuidString)")))
        )
    }

    @Test("no words and no marks, but closed eyes are still noticed, and a tap brings the advice back")
    func quiet() async throws {
        let guide = try guide()
        let watching = Task { await guide.followScene() }
        while guide.shownGuidance == .nothing { await Task.yield() }
        guide.beQuiet()
        guide.notice = nil
        #expect(guide.caption == nil && guide.spokenLine == nil && guide.shownGuidance == .nothing)
        #expect(guide.sizeFix == nil && guide.reason == nil && guide.smallHint == nil)
        #expect(guide.watchesEyes)
        guide.speakAgain()
        #expect(guide.shownGuidance != .nothing)
        watching.cancel()
        await watching.value
    }

    @Test("a stranger with the phone cannot end the help they need")
    func stranger() async throws {
        let guide = GuideModel(
            gravity: SimulatedGravity(),
            scene: SimulatedSceneSource(),
            store: PreferencesStore(defaults: try #require(UserDefaults(suiteName: "quiet-\(UUID().uuidString)"))),
            reader: SimulatedPhotoReader()
        )
        let photo = CapturedPhoto(file: PhotoFile(data: SimulatedPhoto.data(number: 1)))
        guide.beQuiet()
        #expect(await guide.handOver(TakenPhoto(photo: photo, finish: PhotoFinish(), number: 1)))
        #expect(!guide.isQuiet)
        guide.beQuiet()
        #expect(!guide.isQuiet)
    }

    @Test("it is never for good: a fresh start, product mode, a copied photo and the switch in Settings end it")
    func ends() throws {
        let guide = try guide()
        guide.beQuiet()
        guide.startFresh()
        #expect(!guide.isQuiet)
        guide.beQuiet()
        guide.preferences.isShootingProducts = true
        #expect(!guide.isQuiet)
        guide.beQuiet()
        #expect(!guide.isQuiet, "every product needs its marks")
        guide.preferences.isShootingProducts = false
        #expect(guide.canBeQuiet)
        guide.beQuiet()
        guide.preferences.showsGuidance = false
        guide.preferences.showsGuidance = true
        #expect(!guide.isQuiet)
    }
}
