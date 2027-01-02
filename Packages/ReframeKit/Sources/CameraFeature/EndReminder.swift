import Foundation
import Observation
import ReframeCore

/// Puts a message on the phone at a time when the app is closed.
public protocol ReminderGiver: Sendable {
    /// Keeps one message at most. Without a time, none.
    func plan(_ reminder: Reminder?) async
    func loudness() async -> ReminderLoudness
    func askToBeSeen() async
}

public enum ReminderLoudness: Sendable {
    /// It waits in Notification Center. A question can still change that.
    case quiet
    case seen
    /// Somebody said no, and only Settings can change that.
    case off
}

public struct Reminder: Equatable, Sendable {
    public let date: Date
    public let title: String
    public let detail: String
}

/// Reminds people who have not opened Reframe for days that it is about to stop opening.
@MainActor
@Observable
public final class EndReminder {
    private let version: AppVersion
    private let giver: (any ReminderGiver)?
    /// Nil when there is nothing to remind of any more.
    public private(set) var loudness: ReminderLoudness?

    public init(version: AppVersion, giver: (any ReminderGiver)? = nil) {
        self.version = version
        self.giver = giver
    }

    /// Call each time the app opens. It may have been renewed meanwhile, and then the old day is wrong.
    public func plan(at now: Date = .now, calendar: Calendar = .current) async {
        guard let giver else { return }
        // It may be renewed without anybody opening it, and then this still comes.
        let evening = version.eveningBefore(after: now, calendar: calendar)
        await giver.plan(
            evening.map {
                Reminder(
                    date: $0,
                    title: "Reframe may stop opening tomorrow",
                    detail: "Install it again from the computer. If that is done already, open Reframe once."
                )
            }
        )
        loudness = evening == nil ? nil : await giver.loudness()
    }

    func ask() async {
        await giver?.askToBeSeen()
        loudness = await giver?.loudness()
    }
}
