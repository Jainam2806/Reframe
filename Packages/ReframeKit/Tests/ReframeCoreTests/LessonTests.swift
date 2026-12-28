import Foundation
import Testing

@testable import ReframeCore

@Suite("Lessons")
struct LessonTests {
    /// Takes photos and shows every lesson that comes up.
    private func said(
        _ lessons: inout Lessons,
        photos: Int,
        people: Int,
        side: CameraSide = .back,
        hasBefore: Bool = false
    ) -> [Lesson] {
        (0..<photos).compactMap { _ in
            let moment = Lessons.Moment(side: side, people: people, hasBefore: hasBefore)
            guard let lesson = lessons.photoTaken(moment) else { return nil }
            lessons.say(lesson)
            return lesson
        }
    }

    @Test("the first photo that the advice led to shows the difference, once")
    func difference() {
        var lessons = Lessons()
        #expect(said(&lessons, photos: 1, people: 0).isEmpty)
        #expect(said(&lessons, photos: 5, people: 1, hasBefore: true) == [.difference])
    }

    @Test("one at a time, with a long rest, and never more than twice")
    func pace() {
        var lessons = Lessons()
        #expect(said(&lessons, photos: 2, people: 1).isEmpty, "the first photos are for the photos")
        #expect(said(&lessons, photos: 7, people: 1) == [.withMe])
        #expect(said(&lessons, photos: 200, people: 1) == [.swipe, .withMe, .swipe])
    }

    @Test("what fits the photo comes first, and what somebody found alone is not taught")
    func fits() {
        var lessons = Lessons()
        #expect(said(&lessons, photos: 3, people: 4) == [.groupTimer])
        lessons.learn(.swipe)
        #expect(said(&lessons, photos: 100, people: 0).isEmpty)
        #expect(said(&lessons, photos: 50, people: 1, side: .front).isEmpty)
        #expect(said(&lessons, photos: 100, people: 4) == [.twoTaps, .groupTimer, .twoTaps])
    }

    @Test("is remembered between launches")
    func remembered() throws {
        let store = PreferencesStore(
            defaults: try #require(UserDefaults(suiteName: "lessons-\(UUID().uuidString)"))
        )
        var preferences = store.load()
        _ = said(&preferences.lessons, photos: 5, people: 1)
        preferences.lessons.learn(.twoTaps)
        store.save(preferences)
        #expect(store.load() == preferences)
    }

    @Test("the words fit on one line")
    func words() {
        #expect(Lesson.allCases.allSatisfy { $0.words.count <= 30 })
        #expect(Set(Lesson.allCases.map(\.words)).count == Lesson.allCases.count)
    }
}
