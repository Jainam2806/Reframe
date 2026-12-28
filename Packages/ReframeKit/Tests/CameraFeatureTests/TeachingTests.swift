import Foundation
import ReframeCore
import Testing

@testable import CameraFeature

@MainActor
@Suite("Teaching", .timeLimit(.minutes(1)))
struct TeachingTests {
    private func guide() throws -> GuideModel {
        let store = PreferencesStore(
            defaults: try #require(UserDefaults(suiteName: "teach-\(UUID().uuidString)"))
        )
        let guide = GuideModel(gravity: SimulatedGravity(), scene: SimulatedSceneSource(), store: store)
        guide.lessonTime = .seconds(60)
        return guide
    }

    private func shot(people: Int? = 2, before: Data? = nil) -> TakenPhoto {
        var shot = TakenPhoto(
            photo: CapturedPhoto(file: PhotoFile(data: Data([1]))),
            finish: PhotoFinish(),
            number: 1
        )
        (shot.people, shot.before) = (people, before)
        return shot
    }

    private func teach(_ guide: GuideModel, _ shot: TakenPhoto, canShow: Bool = true) async throws {
        guide.teach(after: shot, pause: .zero) { canShow }
        try await Task.sleep(for: .milliseconds(60))
    }

    @Test("the first guided photo offers to show the difference, unless nobody would see it")
    func difference() async throws {
        let guide = try guide()
        let shot = shot(before: Data([2]))
        try await teach(guide, shot, canShow: false)
        #expect(guide.lesson == nil)
        guide.tell("Someone blinked", for: .seconds(60))
        try await teach(guide, shot)
        #expect(guide.lesson == nil)
        guide.notice = nil
        try await teach(guide, shot)
        #expect(guide.lesson == .difference)
        #expect(guide.caption == nil, "the words next to the shutter are for the next photo")
        guide.endLesson()
        #expect(guide.lesson == nil)
    }

    @Test("says one thing each time the app is used")
    func once() async throws {
        let guide = try guide()
        for _ in 0..<3 { try await teach(guide, shot(people: 4)) }
        #expect(guide.lesson == .groupTimer)
        for _ in 0..<20 { guide.teach(after: shot(people: 4), pause: .zero) }
        try await Task.sleep(for: .milliseconds(60))
        #expect(guide.lesson == nil)
        // The next day.
        guide.startFresh()
        try await teach(guide, shot(people: 4))
        #expect(guide.lesson == .twoTaps)
    }

    @Test("a swipe and two taps teach themselves")
    func byDoing() async throws {
        let guide = try guide()
        guide.swipeLook(isForward: true)
        guide.choose(at: .centre, isAnything: true)
        var expected = Lessons()
        for lesson in [Lesson.swipe, .twoTaps] { expected.learn(lesson) }
        #expect(guide.preferences.lessons == expected)
        // One tap is about the light.
        let other = try self.guide()
        other.choose(at: .centre)
        #expect(other.preferences.lessons == Lessons())
    }

    @Test("advice that stands for a while mentions the reasons twice, and then only that it is fine to shoot")
    func besideTheAdvice() throws {
        let guide = try guide()
        var said: [String?] = []
        for _ in 0..<3 {
            guide.noteStuck(true)
            said.append(guide.besideAdvice)
            guide.noteStuck(false)
            #expect(guide.besideAdvice == nil)
        }
        #expect(said == [Lesson.why.words, Lesson.why.words, GuidanceWords.anyway])
    }
}
