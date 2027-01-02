import Foundation
import ReframeCore
import Synchronization
import Testing

@testable import CameraFeature

private final class Giver: ReminderGiver {
    let planned = Mutex<[Reminder?]>([])
    let state = Mutex(ReminderLoudness.quiet)
    let answer: ReminderLoudness

    init(answer: ReminderLoudness) { self.answer = answer }

    func plan(_ reminder: Reminder?) async { planned.withLock { $0.append(reminder) } }
    func loudness() async -> ReminderLoudness { state.withLock(\.self) }
    func askToBeSeen() async { state.withLock { $0 = answer } }
}

@MainActor
@Suite("The day the app stops opening")
struct EndReminderTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    @Test(
        "plans one reminder, and offers to make it seen until somebody has decided",
        arguments: [ReminderLoudness.seen, .off]
    )
    func plan(answer: ReminderLoudness) async throws {
        let giver = Giver(answer: answer)
        let version = AppVersion(number: "1", build: "1", opensUntil: now.addingTimeInterval(6 * 86_400))
        let reminder = EndReminder(version: version, giver: giver)
        await reminder.plan(at: now)
        let planned = try #require(giver.planned.withLock(\.last) ?? nil)
        #expect(planned.date > now && planned.date < now.addingTimeInterval(6 * 86_400))
        #expect(reminder.loudness == .quiet)
        await reminder.ask()
        #expect(reminder.loudness == answer)
        // On the last day there is nothing left to ask for.
        await reminder.plan(at: now.addingTimeInterval(6 * 86_400 - 60))
        #expect(reminder.loudness == nil)
    }

    @Test("an app that does not end takes an old reminder away and offers nothing")
    func endless() async {
        let giver = Giver(answer: .seen)
        let reminder = EndReminder(version: AppVersion(number: "1", build: "1"), giver: giver)
        await reminder.plan(at: now)
        #expect(giver.planned.withLock { $0 == [nil] })
        #expect(reminder.loudness == nil)
    }
}
