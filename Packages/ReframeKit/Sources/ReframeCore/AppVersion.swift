/// The version shown in the app, so a photo or a bug report can be traced to one build.
public struct AppVersion: Equatable, Sendable {
    public let number: String
    public let build: String

    public init(number: String, build: String) {
        self.number = number
        self.build = build
    }

    /// Reads the version from an app bundle's Info.plist values.
    /// Missing values become "?" because a wrong version is worse than an honest gap.
    public init(infoDictionary: [String: Any]?) {
        number = infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        build = infoDictionary?["CFBundleVersion"] as? String ?? "?"
    }

    public var label: String { "\(number) (\(build))" }
}
