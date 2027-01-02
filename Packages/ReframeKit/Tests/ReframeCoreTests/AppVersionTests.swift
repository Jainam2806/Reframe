import Foundation
import Testing

@testable import ReframeCore

@Suite("App version")
struct AppVersionTests {
    @Test("reads both numbers from the bundle")
    func readsBundleValues() {
        let version = AppVersion(infoDictionary: [
            "CFBundleShortVersionString": "0.1.0",
            "CFBundleVersion": "42",
        ])

        #expect(version == AppVersion(number: "0.1.0", build: "42"))
        #expect(version.label == "0.1.0 (42)")
    }

    @Test("shows a gap instead of inventing a version")
    func handlesMissingValues() {
        #expect(AppVersion(infoDictionary: nil).label == "? (?)")
        #expect(AppVersion(infoDictionary: ["CFBundleVersion": 42]).label == "? (?)")
    }

    /// The way Apple writes it: signed bytes around a list of values.
    private func profile(_ values: String) -> Data {
        let list = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0"><dict><key>TeamName</key><string>Somebody</string>\(values)</dict></plist>
            """
        return Data([0x30, 0x82, 0xFF, 0x00, 0x80]) + Data(list.utf8) + Data([0xA0, 0x82, 0x00, 0xFE])
    }

    @Test("finds the day after which the app does not open any more")
    func opensUntil() throws {
        let date = "<key>ExpirationDate</key><date>2027-01-11T09:30:00Z</date>"
        let version = AppVersion(infoDictionary: nil, profile: profile(date))
        #expect(try version.opensUntil == Date("2027-01-11T09:30:00Z", strategy: .iso8601))
        #expect(AppVersion(infoDictionary: nil, profile: profile("")).opensUntil == nil)
        #expect(AppVersion(infoDictionary: nil, profile: Data("no list".utf8)).opensUntil == nil)
        #expect(AppVersion(infoDictionary: nil).opensUntil == nil)
    }

    @Test("reminds in the last two days, and never before or after")
    func reminder() throws {
        let end = try Date("2027-01-11T09:30:00Z", strategy: .iso8601)
        let version = AppVersion(number: "1", build: "1", opensUntil: end)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        calendar.locale = Locale(identifier: "hi_IN")
        func reminder(_ hoursLeft: Double) -> String? {
            version.reminder(at: end.addingTimeInterval(-hoursLeft * 3_600), calendar: calendar)
        }
        #expect(reminder(50) == nil)
        // It ends on Monday at three in the afternoon there.
        #expect(reminder(47) == "Install Reframe again before Monday")
        #expect(reminder(40) == "Install Reframe again before Monday")
        #expect(reminder(38) == "Install Reframe again today")
        #expect(reminder(1) == "Install Reframe again today")
        #expect(reminder(0) == nil)
        #expect(version.end(after: end.addingTimeInterval(-1)) == end)
        #expect(version.end(after: end) == nil)
        #expect(AppVersion(number: "1", build: "1").reminder(at: end) == nil)
    }

    @Test("people who do not open the app are reminded the evening before")
    func evening() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Kolkata"))
        func date(_ text: String) throws -> Date { try Date(text, strategy: .iso8601) }
        // Two in the night on Monday there.
        let version = AppVersion(number: "1", build: "1", opensUntil: try date("2027-01-10T20:30:00Z"))
        let evening = try date("2027-01-10T12:30:00Z")
        #expect(version.eveningBefore(after: try date("2027-01-04T08:00:00Z"), calendar: calendar) == evening)
        #expect(version.eveningBefore(after: evening, calendar: calendar) == nil)
        #expect(AppVersion(number: "1", build: "1").eveningBefore(after: evening, calendar: calendar) == nil)
    }
}
