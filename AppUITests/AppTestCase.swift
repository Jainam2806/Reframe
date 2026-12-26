import XCTest

/// Opens the app in a known state. The screen tests share this.
@MainActor
class AppTestCase: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// The next test has to end this app first, and on a busy Mac that can take too long while it still draws.
    override func tearDown() {
        XCUIDevice.shared.press(.home)
    }

    func viewfinder(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["viewfinder"]
    }

    func waitForCaption(_ words: String, in app: XCUIApplication) {
        let caption = app.staticTexts["caption"]
        wait(for: [expectation(for: NSPredicate(format: "label == %@", words), evaluatedWith: caption)], timeout: 15)
    }

    /// Every test starts with fresh settings, so one that fails halfway cannot break the next.
    func launch(
        _ arguments: String...,
        largestText: Bool = false,
        keepsChoices: Bool = false
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        if !keepsChoices { app.launchArguments.append("--fresh") }
        if largestText {
            app.launchArguments += [
                "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            ]
        }
        app.launch()
        return app
    }

    func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
