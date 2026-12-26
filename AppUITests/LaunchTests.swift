import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testOpensOnTheLiveCamera() {
        let app = launch()

        XCTAssertTrue(app.descendants(matching: .any)["viewfinder"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["version"].exists)
        keepScreenshot(of: app, named: "live")
    }

    func testExplainsBeforeAskingForTheCamera() {
        let app = launch("--camera=not-asked")

        let button = app.buttons["Continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "explain")

        button.tap()
        XCTAssertTrue(app.descendants(matching: .any)["viewfinder"].waitForExistence(timeout: 10))
    }

    func testDeniedCameraPointsToSettings() {
        let app = launch("--camera=denied")

        XCTAssertTrue(app.buttons["Open Settings"].waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "denied")
    }

    func testMessagesFitAtTheLargestTextSize() {
        let app = launch(
            "--camera=broken",
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL"
        )

        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["The camera didn't start"].isHittable, "The title has to be in view first")
        keepScreenshot(of: app, named: "largest-text")
    }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }

    private func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
