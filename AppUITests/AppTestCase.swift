import XCTest

/// Opens the app in a known state. The screen tests share this.
@MainActor
class AppTestCase: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Ends the app here, because starting it while an old one is still drawing goes wrong on a busy Mac.
    override func tearDown() {
        let app = XCUIApplication()
        XCUIDevice.shared.press(.home)
        app.terminate()
        _ = app.wait(for: .notRunning, timeout: 30)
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

    /// Switches the guidance on or off in Settings, and returns whether it is on now.
    @discardableResult
    func toggleGuidance(in app: XCUIApplication) -> Bool {
        app.buttons["settings"].tap()
        let row = app.switches["guidance"]
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        // The row is wide, and only the switch at its end reacts.
        let before = row.value as? String ?? ""
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        wait(for: [expectation(for: NSPredicate(format: "value != %@", before), evaluatedWith: row)], timeout: 10)
        let isOn = row.value as? String == "1"
        app.buttons["Done"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
        return isOn
    }

    func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
