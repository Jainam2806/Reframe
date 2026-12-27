import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Places on photos")
struct PlaceModelTests {
    @Test("a photo knows its place only while places are followed", .timeLimit(.minutes(1)))
    func places() async throws {
        let camera = SimulatedCamera()
        let saver = SimulatedPhotoSaver()
        try await camera.start()
        let here = PhotoPlace(latitude: 32.2, longitude: 78.1, altitude: 3_800, accuracy: 20)
        let model = ShootingModel(camera: camera, saver: saver, places: SimulatedPlaceSource([.here(here)]))
        await model.shoot()
        let following = Task { await model.places.follow() }
        while model.places.here == nil { await Task.yield() }
        await model.shoot()
        following.cancel()
        #expect(await following.value)
        await model.shoot()
        #expect(await saver.saved.map(\.place) == [nil, here, nil])
        #expect(model.roll.allSatisfy { $0.photo.file.place == nil }, "what can be shared never has it")

        let refused = ShootingModel(camera: camera, saver: saver, places: SimulatedPlaceSource([.refused]))
        #expect(await !refused.places.follow())
        #expect(refused.places.isRefused)
    }

    @Test("a place that was lost is not used any more", .timeLimit(.minutes(1)))
    func lost() async {
        let (news, tell) = AsyncStream<PlaceNews>.makeStream()
        struct Teller: PlaceSource {
            let news: AsyncStream<PlaceNews>
            func places() -> AsyncStream<PlaceNews> { news }
        }
        let model = PlaceModel(source: Teller(news: news))
        let following = Task { await model.follow() }
        tell.yield(.here(PhotoPlace(latitude: 1, longitude: 2, accuracy: 5)))
        while model.here == nil { await Task.yield() }
        tell.yield(.lost)
        while model.here != nil { await Task.yield() }
        tell.finish()
        #expect(await following.value)
        #expect(!model.isRefused)
    }
}
