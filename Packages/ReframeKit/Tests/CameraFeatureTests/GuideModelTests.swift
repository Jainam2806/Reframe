import Foundation
import Observation
import ReframeCore
import Synchronization
import Testing

@testable import CameraFeature

@MainActor
@Suite("Guide")
struct GuideModelTests {
    private func store() throws -> PreferencesStore {
        PreferencesStore(defaults: try #require(UserDefaults(suiteName: "guide-\(UUID().uuidString)")))
    }

    /// Plays a fixed list and ends.
    private struct Playlist: SceneSource, GravitySource {
        var scenes: [SceneReading] = []
        var gravity: [Gravity] = []

        func setHold(_ hold: DeviceHold) {}

        func lookForProducts(_ shape: PhotoShape?) {}
        func follow(_ order: TrackingOrder) {}

        func readings() -> AsyncStream<SceneReading> {
            AsyncStream { continuation in
                for scene in scenes { continuation.yield(scene) }
                continuation.finish()
            }
        }

        func readings() -> AsyncStream<Gravity> {
            AsyncStream { continuation in
                for reading in gravity { continuation.yield(reading) }
                continuation.finish()
            }
        }
    }

    @Test("follows the way the phone is held")
    func gravity() async throws {
        let source = Playlist(gravity: [Gravity(x: 0, y: -1, z: 0), Gravity(x: -1, y: 0, z: 0)])
        let model = GuideModel(gravity: source, scene: source, store: try store())
        await model.followGravity()
        #expect(model.hold == .landscapeLeft)
        #expect(model.level == .horizon(tilt: 0))
        #expect(model.isLevel)
    }

    @Test("a tap shows the reason in the place of the advice, and a second one takes it away", .timeLimit(.minutes(1)))
    func explains() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource(), store: try store())
        #expect(model.explain() == nil, "there is no advice yet")
        let watching = Task { await model.followScene() }
        while model.guidance.advice == nil { await Task.yield() }
        let advice = model.caption
        let reason = try #require(model.explain(for: .seconds(60)))
        #expect(model.caption == reason)
        #expect(reason != advice)
        model.explain()
        #expect(model.caption == advice)

        // It goes away by itself, and never stays behind when the advice is gone.
        model.explain(for: .milliseconds(20))
        while model.caption != advice { try await Task.sleep(for: .milliseconds(5)) }
        model.explain(for: .seconds(60))
        watching.cancel()
        await watching.value
        #expect(model.caption != reason)
        #expect(model.reason == nil)
    }

    @Test("gives advice while it watches and clears it afterwards", .timeLimit(.minutes(1)))
    func scene() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource(), store: try store())
        let watching = Task { await model.followScene() }
        while model.guidance.advice == nil { await Task.yield() }
        #expect(model.guidance.subject != nil)

        watching.cancel()
        await watching.value
        #expect(model.guidance == .nothing)
    }

    @Test("lights up when the subject is in the right place", .timeLimit(.minutes(1)))
    func linedUp() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource.linedUp, store: try store())
        let watching = Task { await model.followScene() }
        while !model.guidance.isAligned { await Task.yield() }
        watching.cancel()
        await watching.value
    }

    @Test("clears advice when the pictures stop coming", .timeLimit(.minutes(1)))
    func silence() async throws {
        let model = GuideModel(gravity: Playlist(), scene: OneLook(), store: try store())
        let watching = Task { await model.followScene() }
        while model.guidance.advice == nil { await Task.yield() }
        while model.guidance != .nothing { try await Task.sleep(for: .seconds(0.05)) }
        watching.cancel()
        await watching.value
    }

    @Test("a crooked phone is not the moment, and guidance off means no words", .timeLimit(.minutes(1)))
    func crooked() async throws {
        let tilted = Playlist(gravity: Array(repeating: Gravity(x: sin(0.08), y: -cos(0.08), z: 0), count: 20))
        let model = GuideModel(gravity: tilted, scene: SimulatedSceneSource.linedUp, store: try store())
        await model.followGravity()
        let watching = Task { await model.followScene() }
        while model.guidance.subject == nil { await Task.yield() }
        try await Task.sleep(for: .seconds(0.8))
        #expect(!model.guidance.isAligned)
        #expect(model.caption == GuidanceWords.straighten)
        model.preferences.showsGuidance = false
        #expect(model.caption == nil)
        watching.cancel()
        await watching.value
    }

    @Test("product mode looks for products, and back again for people", .timeLimit(.minutes(1)))
    func products() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource.product, store: try store())
        let watching = Task { await model.followScene() }
        while model.guidance.subject == nil { await Task.yield() }
        #expect(model.keptPart == nil && !model.guidance.isBackdropBusy)
        #expect(model.finish().changesNothing)

        model.preferences.isShootingProducts = true
        model.preferences.usesTheAlbum = true
        while !model.guidance.isAligned { await Task.yield() }
        #expect(model.showsBackdropHint)
        #expect((model.keptPart?.height ?? 1) < 0.75, "closes in on the product")
        let finish = model.finish()
        #expect(finish.shape == .square && finish.isForTheAlbum && finish.product == ProductStyle())
        #expect(finish.layout(width: 3_000, height: 4_000).cut.width < 3_000, "cut to the exact room")

        model.preferences.showsGuidance = false
        #expect(model.shownGuidance == .nothing && model.finish().subject != nil, "the cut still works")
        model.preferences.showsGuidance = true

        model.preferences.isShootingProducts = false
        while model.guidance.isBackdropBusy { await Task.yield() }
        #expect(!model.finish().isForTheAlbum)
        watching.cancel()
        await watching.value
    }

    /// Sees one thing and then nothing more, like a phone that got too hot.
    private struct OneLook: SceneSource {
        func setHold(_ hold: DeviceHold) {}

        func lookForProducts(_ shape: PhotoShape?) {}
        func follow(_ order: TrackingOrder) {}

        func readings() -> AsyncStream<SceneReading> {
            AsyncStream { continuation in
                let person = FrameRect(x: 0.1, y: 0.2, width: 0.25, height: 0.7)
                continuation.yield(SceneReading(time: 0, bodies: [person]))
            }
        }
    }

    @Test("a tap picks the subject, and letting go frees it", .timeLimit(.minutes(1)))
    func choosing() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource(), store: try store())
        let watching = Task { await model.followScene() }
        while model.guidance.subject == nil { await Task.yield() }
        #expect(!model.guidance.isChosen)

        // The sky, where nobody stands.
        model.choose(at: FramePoint(x: 0.2, y: 0.2), isAnything: true)
        while !model.guidance.isChosen { await Task.yield() }
        #expect(abs(try #require(model.guidance.subject).centre.x - 0.2) < 0.02)

        model.letGo()
        while model.guidance.isChosen { await Task.yield() }
        watching.cancel()
        await watching.value
    }

    @Test("in the dark it says that, and not to point at somebody who stands there", .timeLimit(.minutes(1)))
    func dark() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource.empty, store: try store())
        let watching = Task { await model.followScene() }
        while model.caption == nil { await Task.yield() }
        for hasLinedUp in [false, true] {
            model.preferences.hasLinedUp = hasLinedUp
            model.note(light: 0.1, side: .back)
            #expect(model.caption == GuidanceWords.tooDark)
            // A flickering lamp, and frames where nobody looked.
            model.note(light: 0.18, side: .back)
            model.note(light: nil, side: .back)
            #expect(model.caption == GuidanceWords.tooDark)
            model.note(light: 0.3, side: .back)
            #expect(model.caption != GuidanceWords.tooDark)
        }
        model.note(light: 0.1, side: .back)
        model.note(light: nil, side: .front)
        #expect(!model.isDark)
        watching.cancel()
        await watching.value

        // It comes with what the camera sees.
        var night = SceneReading(time: 0)
        night.light = 0.05
        let walker = GuideModel(gravity: Playlist(), scene: Playlist(scenes: [night]), store: try store())
        await walker.followScene()
        #expect(walker.isDark)
    }

    @Test("says what to point at when nothing is found, until the first shot lined up", .timeLimit(.minutes(1)))
    func hint() async throws {
        let model = GuideModel(gravity: Playlist(), scene: SimulatedSceneSource.empty, store: try store())
        let watching = Task { await model.followScene() }
        while model.caption == nil { await Task.yield() }
        #expect(model.caption == "Point at a person or a view")
        model.preferences.hasLinedUp = true
        #expect(model.caption == GuidanceWords.nothingToSay)
        // A comfort, and not a sign that stays.
        while model.caption != nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.isSearching)
        watching.cancel()
        await watching.value
    }

    @Test("a swipe goes through the looks and round again, and mentions itself until then")
    func swipes() throws {
        let store = try store()
        let model = GuideModel(gravity: Playlist(), scene: Playlist(), store: store)
        model.looksClosed()
        #expect(model.notice == nil)
        model.pickLook(FilmLook.all[1])
        #expect(model.notice == FilmLook.all[1].name)
        model.looksClosed()
        #expect(model.notice == "Swipe the picture to change it")
        model.swipeLook(isForward: false)
        #expect(model.notice == nil)
        #expect(model.preferences.currentLook == .natural)
        model.swipeLook(isForward: false)
        #expect(model.preferences.currentLook == FilmLook.all.last)
        let before = model.lookSwipe
        model.swipeLook(isForward: true)
        #expect(model.preferences.currentLook == .natural)
        #expect(model.lookSwipe != before)
        model.pickLook(FilmLook.all[1])
        model.looksClosed()
        #expect(model.notice == FilmLook.all[1].name)
        model.tell("Someone blinked")
        model.swipeLook(isForward: true)
        #expect(model.notice == "Someone blinked")
        #expect(GuideModel(gravity: Playlist(), scene: Playlist(), store: store).preferences.hasSwipedLooks)
    }

    @Test("a hand that trembles does not redraw the screen")
    func calmWhileTheLevelMoves() async throws {
        let model = GuideModel(gravity: SimulatedGravity(), scene: Playlist(), store: try store())
        let isStale = Mutex(false)
        withObservationTracking {
            _ = model.changesNothing
        } onChange: {
            isStale.withLock { $0 = true }
        }
        let work = Task { await model.followGravity() }
        while model.level == nil { await Task.yield() }
        work.cancel()
        #expect(!isStale.withLock { $0 })
        model.preferences.border = .white
        #expect(isStale.withLock { $0 })
    }

    @Test("remembers choices")
    func preferences() throws {
        let store = try store()
        let model = GuideModel(gravity: Playlist(), scene: Playlist(), store: store)
        model.preferences.grid = .centre
        model.preferences.showsGuidance = false
        model.preferences.showsLevel = false
        let next = GuideModel(gravity: Playlist(), scene: Playlist(), store: store)
        #expect(next.preferences.grid == .centre)
        #expect(!next.preferences.showsGuidance)
        #expect(!next.preferences.showsLevel)
    }
}
