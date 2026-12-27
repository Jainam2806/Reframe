import XCTest

/// Opens the app in a known state. The screen tests share this.
@MainActor
class AppTestCase: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Ends the app here, because starting it while an old one is still drawing goes wrong on a busy Mac.
    override func tearDown() async throws { quit(XCUIApplication()) }

    /// An app that is still drawing cannot always be ended in time. One in the background can.
    func quit(_ app: XCUIApplication) {
        guard app.state != .notRunning else { return }
        XCUIDevice.shared.press(.home)
        _ = app.wait(for: .runningBackground, timeout: 10)
        app.terminate()
        _ = app.wait(for: .notRunning, timeout: 30)
    }

    func viewfinder(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["viewfinder"]
    }

    /// The words next to the shutter. They are a button while there is a reason to show.
    func caption(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["caption"]
    }

    func waitForCaption(_ line: String, in app: XCUIApplication) {
        let words = caption(in: app)
        wait(for: [expectation(for: NSPredicate(format: "label == %@", line), evaluatedWith: words)], timeout: 15)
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
        let before = row.value as? String ?? ""
        let isChanged = NSPredicate(format: "value != %@", before)
        // A tap while the sheet still slides in misses the switch, and on a busy Mac that takes a while.
        for _ in 0..<4 where !isChanged.evaluate(with: row) {
            // The row is wide, and only the switch at its end reacts.
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: isChanged, object: row)], timeout: 5)
        }
        XCTAssertTrue(isChanged.evaluate(with: row))
        let isOn = row.value as? String == "1"
        app.buttons["Done"].tap()
        XCTAssertTrue(row.waitForNonExistence(timeout: 10))
        return isOn
    }

    /// Whether a finger can get at it. A screen that is still fading in says no for a moment.
    func isInReach(_ element: XCUIElement) -> Bool {
        element.wait(for: \.isHittable, toEqual: true, timeout: 10)
    }

    func waitForValue(_ value: String, of element: XCUIElement) {
        wait(for: [expectation(for: NSPredicate(format: "value == %@", value), evaluatedWith: element)], timeout: 10)
    }

    func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
