import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("What was changed on a photo")
struct EditsTests {
    private func shot(side: CameraSide = .back, people: Int?) -> TakenPhoto {
        var shot = TakenPhoto(
            photo: CapturedPhoto(file: PhotoFile(data: Data([1]))),
            finish: PhotoFinish(border: .white),
            number: 7,
            side: side
        )
        shot.people = people
        return shot
    }

    @Test("only a version that is not in Photos yet can be saved")
    func versions() {
        let shot = shot(people: 1)
        var edits = ShotEdits()
        #expect(edits.version(of: shot) == nil)
        edits.finishes[7] = PhotoFinish(shape: .square, border: .white)
        #expect(edits.version(of: shot)?.shape == .square)
        edits.finishes[7] = shot.finish
        #expect(edits.version(of: shot) == nil, "back to how it was taken")

        let square = PhotoFinish(shape: .square, border: .white)
        let story = PhotoFinish(shape: .story, border: .white)
        edits.note(square, isSavedFor: shot)
        edits.note(story, isSavedFor: shot)
        #expect(edits.isSaved(square, of: shot) && edits.isSaved(story, of: shot), "none is saved twice")
        #expect(!edits.isSaved(PhotoFinish(shape: .portrait), of: shot))

        // A spare that was kept as a square. How it was taken is what Photos does not have then.
        edits.keep(square, of: shot)
        #expect(edits.version(of: shot) == shot.finish)
        edits.finishes[7] = square
        #expect(edits.version(of: shot) == nil)
    }

    @Test("an upright photo as a post is the photo that Photos has already, unless it has a border")
    func uprightPost() {
        let shot = TakenPhoto(photo: shot(people: 1).photo, finish: PhotoFinish(), number: 7)
        var edits = ShotEdits()
        edits.finishes[7] = PhotoFinish(shape: .post)
        #expect(edits.version(of: shot, isUpright: true) == nil)
        #expect(edits.version(of: shot, isUpright: false)?.shape == .post)
        edits.finishes[7] = PhotoFinish(shape: .post, border: .film)
        #expect(edits.version(of: shot, isUpright: true)?.shape == .post)

        edits.finishes[7] = PhotoFinish(shape: .post)
        edits.keep(PhotoFinish(shape: .post), of: shot)
        #expect(edits.version(of: shot, isUpright: true) == nil, "a spare that was kept as a post")
    }

    @Test("a mountain and a selfie cannot be taken again with me")
    func takenAgain() {
        #expect(shot(people: 1).canBeTakenAgain && shot(people: nil).canBeTakenAgain)
        #expect(!shot(people: 0).canBeTakenAgain && !shot(side: .front, people: 1).canBeTakenAgain)
    }

    @Test("nobody in view is only certain after a look")
    func nobody() throws {
        let store = PreferencesStore(
            defaults: try #require(UserDefaults(suiteName: "edits-\(UUID().uuidString)"))
        )
        let guide = GuideModel(gravity: SimulatedGravity(), scene: SimulatedSceneSource(), store: store)
        #expect(guide.peopleInView == nil)
        guide.preferences.showsGuidance = false
        #expect(guide.peopleInView == nil)
    }
}
