import XCTest

@MainActor
final class LaunchTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testOpensOnTheLiveCameraWithAdvice() {
        let app = launch()

        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["caption"].waitForExistence(timeout: 10))
        XCTAssertEqual(viewfinder(in: app).frame.width, app.frame.width, accuracy: 1, "The picture fills the width")
        keepScreenshot(of: app, named: "guiding")
    }

    func testShutterSaysWhenTheShotIsLinedUp() {
        let app = launch("--scene=lined-up")

        let shutter = app.buttons["shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        wait(
            for: [expectation(for: NSPredicate(format: "value BEGINSWITH 'Lined up'"), evaluatedWith: shutter)],
            timeout: 10
        )
        waitForCaption("Now", in: app)
        keepScreenshot(of: app, named: "lined-up")
    }

    func testTakesAPhotoAndShowsIt() {
        let app = launch("--scene=empty")

        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["last-shot"].exists)
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "after-a-shot")
        app.buttons["last-shot"].tap()
        XCTAssertTrue(app.images["photo"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.images["photo"].waitForNonExistence(timeout: 10))
    }

    func testAPhotoThatCannotBeSavedSaysItIsSafe() {
        let app = launch("--photos=denied")

        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.alerts["Your photo is waiting"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.alerts.buttons["Open Settings"].exists)
    }

    func testGuidanceCanBeSwitchedOff() {
        let app = launch()

        let guidance = app.buttons["guidance"]
        XCTAssertTrue(guidance.waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["caption"].waitForExistence(timeout: 10))
        guidance.tap()
        XCTAssertTrue(app.staticTexts["caption"].waitForNonExistence(timeout: 10))
        guidance.tap()
        XCTAssertTrue(app.staticTexts["caption"].waitForExistence(timeout: 10))
    }

    func testHoldLocksTheFocusAndATapFreesIt() {
        let app = launch("--scene=empty")

        let picture = viewfinder(in: app)
        XCTAssertTrue(picture.waitForExistence(timeout: 30))
        picture.press(forDuration: 1)
        wait(
            for: [expectation(for: NSPredicate(format: "value == 'Focus locked'"), evaluatedWith: picture)],
            timeout: 5
        )
        picture.tap()
        wait(
            for: [expectation(for: NSPredicate(format: "value != 'Focus locked'"), evaluatedWith: picture)],
            timeout: 5
        )
    }

    func testTheWordsCanBeTappedToZoom() {
        let app = launch("--scene=close")
        let words = app.buttons["caption"]
        XCTAssertTrue(words.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["zoom-1"].isSelected)
        words.tap()
        XCTAssertTrue(app.buttons["zoom-.5"].wait(for: \.isSelected, toEqual: true, timeout: 10))
    }

    func testATapPicksWhatToFollow() {
        let app = launch()
        let picture = viewfinder(in: app)
        XCTAssertTrue(picture.waitForExistence(timeout: 30))
        if app.buttons["guidance"].value as? String == "Off" { app.buttons["guidance"].tap() }
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.65, dy: 0.6)).tap()
        let button = app.buttons["let-go"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "following")
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 10))
    }

    func testPicksALookAndSharesInAShape() {
        let app = launch("--scene=empty")
        XCTAssertTrue(app.buttons["looks"].waitForExistence(timeout: 30))
        app.buttons["looks"].tap()
        let dusk = app.buttons["look-dusk"]
        XCTAssertTrue(dusk.waitForExistence(timeout: 10))
        dusk.tap()
        XCTAssertTrue(dusk.isSelected)
        keepScreenshot(of: app, named: "looks")

        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["last-shot"].tap()
        XCTAssertTrue(app.buttons["1:1"].waitForExistence(timeout: 10))
        app.buttons["1:1"].tap()
        XCTAssertTrue(app.buttons["share"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "share")
        app.buttons["Close"].tap()

        // Leave the simulator the way it was.
        app.buttons["look-natural"].tap()
    }

    func testZoomAndCameraSwitch() {
        let app = launch("--scene=empty")

        let wide = app.buttons["zoom-.5"]
        XCTAssertTrue(wide.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["zoom-1"].isSelected)
        wide.tap()
        XCTAssertTrue(wide.isSelected)

        app.buttons["switch"].tap()
        XCTAssertTrue(wide.waitForNonExistence(timeout: 10))
        XCTAssertFalse(app.buttons["flash"].exists)
    }

    func testExplainsBeforeAskingForTheCamera() {
        let app = launch("--camera=not-asked")

        let button = app.buttons["Continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "explain")

        button.tap()
        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 10))
    }

    func testDeniedCameraPointsToSettings() {
        let app = launch("--camera=denied")

        XCTAssertTrue(app.buttons["Open Settings"].waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "denied")
    }

    func testMessagesFitAtTheLargestTextSize() {
        let app = launch("--camera=broken", largestText: true)

        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["The camera didn't start"].isHittable, "The title has to be in view first")
        keepScreenshot(of: app, named: "message-largest-text")
    }

    func testCameraWorksAtTheLargestTextSize() {
        let app = launch(largestText: true)

        let shutter = app.buttons["shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        XCTAssertTrue(shutter.isHittable)
        XCTAssertTrue(app.buttons["zoom-1"].isHittable)
        keepScreenshot(of: app, named: "camera-largest-text")
    }

    func testAChoiceSurvivesARestart() {
        var app = launch()
        let guidance = app.buttons["guidance"]
        XCTAssertTrue(guidance.waitForExistence(timeout: 30))
        let before = guidance.value as? String
        guidance.tap()
        let after = guidance.value as? String
        XCTAssertNotEqual(before, after)

        app.terminate()
        app = launch(keepsChoices: true)
        XCTAssertTrue(app.buttons["guidance"].waitForExistence(timeout: 30))
        XCTAssertEqual(app.buttons["guidance"].value as? String, after)
    }

    func testTiltAsksToStraighten() {
        let app = launch("--tilt=5", "--scene=empty")
        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 30))
        waitForCaption("Straighten", in: app)
        keepScreenshot(of: app, named: "tilted")
    }

    func testProductMode() {
        let app = launch("--scene=product")

        XCTAssertTrue(app.buttons["looks"].waitForExistence(timeout: 30))
        app.buttons["looks"].tap()
        XCTAssertTrue(app.buttons["Products"].waitForExistence(timeout: 10))
        app.buttons["Products"].tap()
        app.buttons["looks"].tap()
        waitForCaption("Now", in: app)
        XCTAssertTrue(app.descendants(matching: .any)["busy-background"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "product")
        app.buttons["products"].tap()
        app.buttons["People and places"].tap()
        app.buttons["looks"].tap()
        XCTAssertFalse(app.buttons["products"].waitForExistence(timeout: 2))
    }

    func testGivesATip() {
        let app = launch("--scene=empty")

        XCTAssertTrue(app.buttons["tip-button"].waitForExistence(timeout: 30))
        app.buttons["tip-button"].tap()
        let tip = app.buttons["tip"]
        XCTAssertTrue(tip.waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "tip")
        tip.tap()
        XCTAssertTrue(tip.waitForNonExistence(timeout: 10))
    }

    func testNoTipsWithoutTheModel() {
        let app = launch("--tips=none")

        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["tip-button"].exists)
    }

    func testSidewaysHold() {
        let app = launch("--tilt=-90")
        XCTAssertTrue(app.staticTexts["caption"].waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "sideways")
    }

    func testMeasurementsHideBehindTheVersion() {
        let app = launch("--scene=empty")

        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 30))
        app.buttons["settings"].tap()
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 10))
        // Rows further down only exist once they are on the screen.
        app.collectionViews.firstMatch.swipeUp()
        let version = app.descendants(matching: .any)["version"]
        XCTAssertTrue(version.waitForExistence(timeout: 10))
        if !app.buttons["share-log"].exists { version.press(forDuration: 1.2) }
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(app.buttons["share-log"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "settings")
        version.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["share-log"].waitForNonExistence(timeout: 10))
    }

    // MARK: - Helpers

    private func viewfinder(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["viewfinder"]
    }

    private func waitForCaption(_ words: String, in app: XCUIApplication) {
        let caption = app.staticTexts["caption"]
        wait(for: [expectation(for: NSPredicate(format: "label == %@", words), evaluatedWith: caption)], timeout: 15)
    }

    /// Every test starts with fresh settings, so one that fails halfway cannot break the next.
    private func launch(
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

    private func keepScreenshot(of app: XCUIApplication, named name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
