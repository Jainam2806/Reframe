import AppIntents
import CameraFeature
import ReframeCore

// The Action button, Siri, Spotlight and the Shortcuts app can all open the camera with these. They live in the app
// itself, because an extension would need a signature of its own.

struct OpenCamera: AppIntent {
    static let title: LocalizedStringResource = "Open the camera"
    static let description = IntentDescription("Opens Reframe with the main camera, ready to frame your shot.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickOpen.shared.ask(for: .back)
        return .result()
    }
}

struct TakeSelfie: AppIntent {
    static let title: LocalizedStringResource = "Take a selfie"
    static let description = IntentDescription("Opens Reframe with the front camera.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickOpen.shared.ask(for: .front)
        return .result()
    }
}

struct ReframeShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenCamera(),
            phrases: [
                "Take a photo with \(.applicationName)",
                "Open the \(.applicationName) camera",
                "Frame a photo with \(.applicationName)",
            ],
            shortTitle: "Open the camera",
            systemImageName: "camera.viewfinder"
        )
        AppShortcut(
            intent: TakeSelfie(),
            phrases: [
                "Take a selfie with \(.applicationName)",
                "Take a \(.applicationName) selfie",
            ],
            shortTitle: "Take a selfie",
            systemImageName: "person.crop.square"
        )
    }
}

extension QuickOpen {
    /// The system makes the intents, so nobody can hand this to them. Apple's own way to do that crashes for some apps
    /// that are built as Swift 6.
    static let shared = QuickOpen()
}
