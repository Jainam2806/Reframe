import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Selfies as on the screen")
struct MirrorTests {
    /// Sees a face near one side of the screen, and finds one with closed eyes near a side of the photo.
    private struct OneSided: EyeReader {
        let inThePhoto: Double

        func eyesInView() async -> [[EyeReading]] { Array(repeating: [reading(x: 0.1, openness: 0.3)], count: 4) }

        func eyes(in photo: PhotoFile) async -> [EyeReading] { [reading(x: inThePhoto, openness: 0.05)] }

        private func reading(x: Double, openness: Double) -> EyeReading {
            EyeReading(face: FrameRect(x: x, y: 0.3, width: 0.1, height: 0.1), openness: openness)
        }
    }

    @Test("closed eyes are found on the side of the photo where the person is", arguments: [true, false])
    func blink(mirrors: Bool) async throws {
        for (place, isThere) in [(0.1, mirrors), (0.8, !mirrors)] {
            let camera = SimulatedCamera()
            try await camera.start()
            let shooting = ShootingModel(
                camera: camera,
                saver: SimulatedPhotoSaver(),
                eyes: OneSided(inThePhoto: place)
            )
            await shooting.switchSide()
            await shooting.shoot(as: try guide(mirrors: mirrors).finish())
            await shooting.blinkWork?.value
            #expect(shooting.blinks == (isThere ? 1 : 0))
        }
    }

    @Test("a product is never saved as in a mirror")
    func products() throws {
        let guide = try guide(mirrors: true)
        #expect(guide.finish().savesTheMirror)
        guide.preferences.isShootingProducts = true
        #expect(!guide.finish().savesTheMirror)
    }

    private func guide(mirrors: Bool) throws -> GuideModel {
        let guide = GuideModel(
            gravity: SimulatedGravity(),
            scene: SimulatedSceneSource(),
            store: PreferencesStore(defaults: try #require(UserDefaults(suiteName: "mirror-\(UUID().uuidString)"))),
            reader: SimulatedPhotoReader()
        )
        guide.preferences.mirrorsSelfies = mirrors
        return guide
    }

    @Test("the camera is told for one photo and for three", arguments: [true, false])
    func tells(mirrors: Bool) async throws {
        let camera = SimulatedCamera()
        try await camera.start()
        let shooting = ShootingModel(camera: camera, saver: SimulatedPhotoSaver())
        let finish = try guide(mirrors: mirrors).finish()
        #expect(finish.changesNothing, "the file says it itself, so the photo stays as the camera made it")
        await shooting.shoot(as: finish)
        #expect(await camera.isMirrored == mirrors)
        await shooting.shoot()
        #expect(await camera.isMirrored == false)
        await shooting.shootThree(as: finish, pause: .zero)
        #expect(await camera.isMirrored == mirrors)
    }

    @Test("only a selfie is the other way round than the screen, and only without the setting")
    func sides() {
        func shot(_ side: CameraSide, mirrors: Bool) -> TakenPhoto {
            var finish = PhotoFinish()
            finish.savesTheMirror = mirrors
            return TakenPhoto(
                photo: CapturedPhoto(file: PhotoFile(data: Data([1]))),
                finish: finish,
                number: 1,
                side: side
            )
        }
        #expect(shot(.front, mirrors: false).isTurnedRound && !shot(.front, mirrors: true).isTurnedRound)
        #expect(!shot(.back, mirrors: false).isTurnedRound && !shot(.back, mirrors: true).isTurnedRound)
        #expect(shot(.front, mirrors: true).isMirrored && !shot(.back, mirrors: true).isMirrored)
    }

    @Test("a photo that is copied follows the setting, also when it changes meanwhile")
    func copying() async throws {
        let guide = try guide(mirrors: true)
        #expect(await guide.copyFraming { SimulatedPhotoReader.photo })
        #expect(guide.target?.savesTheMirror == true)
        guide.preferences.mirrorsSelfies = false
        #expect(guide.target?.savesTheMirror == false)
    }
}
