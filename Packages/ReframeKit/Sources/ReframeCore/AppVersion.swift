import Foundation

/// The version shown in the app, so a photo or a bug report can be traced to one build.
public struct AppVersion: Equatable, Sendable {
    public let number: String
    public let build: String
    /// An app that is installed from a computer with a free Apple ID opens for seven days. Nil when nothing ends.
    public let opensUntil: Date?

    public init(number: String, build: String, opensUntil: Date? = nil) {
        self.number = number
        self.build = build
        self.opensUntil = opensUntil
    }

    /// Reads the version from an app bundle's Info.plist values.
    /// Missing values become "?" because a wrong version is worse than an honest gap.
    /// - Parameter profile: What Apple allowed when the app was signed, from `embedded.mobileprovision`.
    public init(infoDictionary: [String: Any]?, profile: Data? = nil) {
        number = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
        opensUntil = profile.flatMap(Self.end)
    }

    public var label: String { "\(number) (\(build))" }

    /// Nil as well once the day has passed. The app is open, so somebody has renewed it without changing this file.
    public func end(after now: Date) -> Date? { opensUntil.flatMap { $0 > now ? $0 : nil } }

    /// What to say in the last days, for people who are far from the computer and those who forget. Nil before that.
    public func reminder(at now: Date, calendar: Calendar = .current) -> String? {
        guard let opensUntil = end(after: now), opensUntil < now.addingTimeInterval(2 * 86_400) else { return nil }
        // It may end in the night, so the day before is the last one that is safe.
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now) ?? now
        if opensUntil < calendar.startOfDay(for: tomorrow).addingTimeInterval(86_400) {
            return "Install Reframe again today"
        }
        // The app speaks English, whatever the phone does.
        var english = calendar
        english.locale = Locale(identifier: "en_US_POSIX")
        let day = english.weekdaySymbols[calendar.component(.weekday, from: opensUntil) - 1]
        return "Install Reframe again before \(day)"
    }

    /// When to remind people who do not open the app: the evening before the last day. Nil once that has passed,
    /// because the app is open then and says it itself.
    public func eveningBefore(after now: Date, calendar: Calendar = .current) -> Date? {
        guard let end = end(after: now),
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: end),
            let evening = calendar.date(bySettingHour: 18, minute: 0, second: 0, of: dayBefore)
        else { return nil }
        return evening > now ? evening : nil
    }

    /// The profile is signed, and the list of values stands in the middle of it as plain text.
    private static func end(in profile: Data) -> Date? {
        guard let start = profile.range(of: Data("<?xml".utf8)),
            let end = profile.range(of: Data("</plist>".utf8), in: start.lowerBound..<profile.endIndex),
            let list = try? PropertyListSerialization.propertyList(
                from: profile[start.lowerBound..<end.upperBound],
                format: nil
            )
        else { return nil }
        return (list as? [String: Any])?["ExpirationDate"] as? Date
    }
}
