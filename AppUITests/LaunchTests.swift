import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAppOpens() {
        let app = XCUIApplication()
        app.launch()

        XCTAssertTrue(app.staticTexts["Reframe"].waitForExistence(timeout: 30))
        attachScreenshot(of: app, named: "start")
    }

    private func attachScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
