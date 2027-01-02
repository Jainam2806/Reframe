import XCTest

/// Starting the app, its messages and its settings.
@MainActor
final class LaunchTests: AppTestCase {
    func testOpensOnTheLiveCameraWithAdvice() {
        let app = launch()

        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 30))
        XCTAssertTrue(caption(in: app).waitForExistence(timeout: 10))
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

    func testGuidanceCanBeSwitchedOff() {
        let app = launch()

        XCTAssertTrue(caption(in: app).waitForExistence(timeout: 30))
        XCTAssertFalse(toggleGuidance(in: app))
        XCTAssertTrue(caption(in: app).waitForNonExistence(timeout: 10))
        XCTAssertTrue(toggleGuidance(in: app))
        XCTAssertTrue(caption(in: app).waitForExistence(timeout: 10))
    }

    func testExplainsBeforeAskingForTheCamera() {
        let app = launch("--camera=not-asked")

        let button = app.buttons["Continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "explain")

        button.tap()
        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 10))
    }

    func testTheFirstScreenWorksAtTheLargestTextSize() {
        let app = launch("--camera=not-asked", largestText: true)

        let button = app.buttons["Continue"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        XCTAssertTrue(isInReach(button))
        keepScreenshot(of: app, named: "explain-largest-text")
    }

    func testDeniedCameraPointsToSettings() {
        let app = launch("--camera=denied")

        XCTAssertTrue(app.buttons["Open Settings"].waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "denied")
    }

    func testMessagesFitAtTheLargestTextSize() {
        let app = launch("--camera=broken", largestText: true)

        XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 30))
        XCTAssertTrue(isInReach(app.staticTexts["The camera didn't start"]), "The title has to be in view first")
        keepScreenshot(of: app, named: "message-largest-text")
    }

    func testCameraWorksAtTheLargestTextSize() {
        let app = launch(largestText: true)

        let shutter = app.buttons["shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        XCTAssertTrue(isInReach(shutter))
        XCTAssertTrue(isInReach(app.buttons["zoom-1"]))
        keepScreenshot(of: app, named: "camera-largest-text")
    }

    func testAChoiceSurvivesARestart() {
        var app = launch()
        XCTAssertTrue(caption(in: app).waitForExistence(timeout: 30))
        XCTAssertFalse(toggleGuidance(in: app))

        quit(app)
        app = launch(keepsChoices: true)
        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 30))
        XCTAssertFalse(caption(in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(toggleGuidance(in: app), "it was off")
    }

    func testSaysWhatToPointAt() {
        let app = launch("--scene=empty")
        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 30))
        waitForCaption("Point at a person or a view", in: app)
        keepScreenshot(of: app, named: "nothing-found")
    }

    func testTiltAsksToStraighten() {
        let app = launch("--tilt=5", "--scene=empty")
        XCTAssertTrue(viewfinder(in: app).waitForExistence(timeout: 30))
        waitForCaption("Straighten", in: app)
        keepScreenshot(of: app, named: "tilted")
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
        XCTAssertTrue(caption(in: app).waitForExistence(timeout: 30))
        keepScreenshot(of: app, named: "sideways")
    }

    func testMeasurementsHideBehindTheVersion() {
        let app = launch("--scene=empty", "--ends=soon")

        XCTAssertTrue(app.buttons["settings"].waitForExistence(timeout: 30))
        app.buttons["settings"].tap()
        XCTAssertTrue(app.collectionViews.firstMatch.waitForExistence(timeout: 10))
        let version = app.descendants(matching: .any)["version"]
        // Rows further down only exist once they are on the screen. A swipe while the sheet still slides in is lost.
        for _ in 0..<4 where !version.exists {
            app.collectionViews.firstMatch.swipeUp()
            _ = version.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(version.exists)
        let end = app.descendants(matching: .any)["opens-until"]
        if !end.exists { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(end.waitForExistence(timeout: 5))
        let remind = app.buttons["remind"]
        if !remind.waitForExistence(timeout: 3) { app.collectionViews.firstMatch.swipeUp() }
        XCTAssertTrue(remind.waitForExistence(timeout: 5))
        if !app.buttons["share-log"].exists { version.press(forDuration: 1.2) }
        app.collectionViews.firstMatch.swipeUp()
        XCTAssertTrue(app.buttons["share-log"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "settings")
        version.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["share-log"].waitForNonExistence(timeout: 10))
    }
}
