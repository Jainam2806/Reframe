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
}
