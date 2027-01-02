import XCTest

/// Everything a finger does on the way to a photo.
@MainActor
final class ShootingTests: AppTestCase {
    func testTakesAPhotoAndShowsIt() {
        let app = launch("--scene=empty")

        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["last-shot"].exists)
        XCTAssertTrue(app.buttons["open-photos"].exists, "The way to older photos")
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "after-a-shot")
        app.buttons["last-shot"].tap()
        XCTAssertTrue(app.images["photo"].waitForExistence(timeout: 10))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.images["photo"].waitForNonExistence(timeout: 10))
    }

    func testLooksThroughThePhotos() {
        let app = launch("--scene=empty")
        let shutter = app.buttons["shutter"]
        XCTAssertTrue(shutter.waitForExistence(timeout: 30))
        shutter.tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        shutter.tap()
        // The second one needs a moment to be saved.
        sleep(2)
        app.buttons["last-shot"].tap()
        let second = app.buttons["shot-2"]
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        XCTAssertTrue(second.wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.buttons["shot-1"].tap()
        XCTAssertTrue(app.buttons["shot-1"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        app.buttons["border-film"].tap()
        XCTAssertTrue(app.buttons["border-film"].wait(for: \.isSelected, toEqual: true, timeout: 5))
        keepScreenshot(of: app, named: "roll")
        app.buttons["shot-2"].tap()
        XCTAssertTrue(
            app.buttons["border-none"].wait(for: \.isSelected, toEqual: true, timeout: 5),
            "each photo keeps its own"
        )
    }

    func testABlinkInThePhotoIsMentioned() {
        let app = launch("--scene=empty", "--eyes=closed")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        waitForCaption("Someone blinked", in: app)
    }

    func testAPhotoThatCannotBeSavedSaysItIsSafe() {
        let app = launch("--photos=denied")

        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.alerts["Your photo is waiting"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.alerts.buttons["Open Settings"].exists)
    }

    func testPhotosLeftFromBeforeAreNotForgotten() {
        let app = launch("--photos=denied", "--waiting=3")

        let corner = app.buttons["open-photos"]
        XCTAssertTrue(corner.waitForExistence(timeout: 30))
        let isMarked = NSPredicate(format: "value == 'Some photos are not in Photos yet'")
        wait(for: [expectation(for: isMarked, evaluatedWith: corner)], timeout: 10)
        corner.tap()
        XCTAssertTrue(app.alerts["3 photos are waiting"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.alerts.buttons["Open Settings"].exists)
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

    func testADragAfterATapOrAHoldChangesTheLight() {
        let app = launch("--scene=empty", "--marks=stay")

        let picture = viewfinder(in: app)
        XCTAssertTrue(picture.waitForExistence(timeout: 30))
        let middle = picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let above = picture.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25))
        middle.tap()
        middle.press(forDuration: 0.05, thenDragTo: above)
        wait(
            for: [expectation(for: NSPredicate(format: "value BEGINSWITH 'Brightness +'"), evaluatedWith: picture)],
            timeout: 10
        )
        keepScreenshot(of: app, named: "brighter")
        middle.press(forDuration: 1, thenDragTo: above)
        wait(
            for: [expectation(for: NSPredicate(format: "value BEGINSWITH 'Focus locked, b'"), evaluatedWith: picture)],
            timeout: 5
        )
    }

    func testTheZoomDoesWhatTheWordsSay() {
        let app = launch("--scene=close")
        let zoom = app.buttons["zoom-for-me"]
        XCTAssertTrue(zoom.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["zoom-1"].isSelected)
        zoom.tap()
        XCTAssertTrue(app.buttons["zoom-.5"].wait(for: \.isSelected, toEqual: true, timeout: 10))
    }

    func testTheWordsSayWhy() {
        let app = launch()
        let words = app.buttons["caption"]
        XCTAssertTrue(words.waitForExistence(timeout: 30))
        let advice = words.label
        words.tap()
        wait(
            for: [expectation(for: NSPredicate(format: "label != %@", advice), evaluatedWith: words)],
            timeout: 10
        )
        keepScreenshot(of: app, named: "why")
        waitForCaption(advice, in: app)
    }

    func testHoldingTheWordsBringsQuietAndATapEndsIt() {
        let app = launch()
        let words = app.buttons["caption"]
        XCTAssertTrue(words.waitForExistence(timeout: 30))
        words.press(forDuration: 1)
        let quiet = app.buttons["quiet"]
        XCTAssertTrue(quiet.waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "quiet")
        quiet.tap()
        XCTAssertTrue(quiet.waitForNonExistence(timeout: 5))
        XCTAssertTrue(caption(in: app).waitForExistence(timeout: 10))
    }

    func testTwoTapsPickWhomToFollow() {
        let app = launch("--marks=stay")
        let picture = viewfinder(in: app)
        XCTAssertTrue(picture.waitForExistence(timeout: 30))
        // Where the person stands.
        picture.coordinate(withNormalizedOffset: CGVector(dx: 0.48, dy: 0.6)).doubleTap()
        let button = app.buttons["let-go"]
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "following")
        button.tap()
        XCTAssertTrue(button.waitForNonExistence(timeout: 10))
    }

    func testTwoQuickTapsFollowAnything() {
        let app = launch("--scene=empty")
        let picture = viewfinder(in: app)
        XCTAssertTrue(picture.waitForExistence(timeout: 30))
        let place = picture.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.3))
        place.tap()
        XCTAssertFalse(app.buttons["let-go"].waitForExistence(timeout: 2), "one tap is about the light")
        place.doubleTap()
        XCTAssertTrue(app.buttons["let-go"].waitForExistence(timeout: 10))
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
        XCTAssertTrue(app.buttons["Square"].waitForExistence(timeout: 10))
        app.buttons["Square"].tap()
        XCTAssertTrue(app.buttons["share"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "share")
        // A choice stays with the photo.
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["share"].waitForNonExistence(timeout: 10))
        XCTAssertTrue(isInReach(app.buttons["last-shot"]))
        app.buttons["last-shot"].tap()
        XCTAssertTrue(app.buttons["Square"].wait(for: \.isSelected, toEqual: true, timeout: 10))
        XCTAssertTrue(app.buttons["save-version"].exists)
        app.buttons["Close"].tap()

        // Leave the simulator the way it was.
        app.buttons["look-natural"].tap()
    }

    func testASwipeChangesTheLook() {
        let app = launch("--scene=empty")
        let picture = viewfinder(in: app)
        XCTAssertTrue(picture.waitForExistence(timeout: 30))
        let looks = app.buttons["looks"]
        XCTAssertEqual(looks.value as? String, "Natural")
        picture.swipeLeft()
        waitForValue("Highland", of: looks)
        keepScreenshot(of: app, named: "swiped-look")
        picture.swipeRight()
        waitForValue("Natural", of: looks)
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

    func testTheTimerCountsDownAndCanBeStopped() {
        let app = launch("--scene=lined-up")
        let timer = app.buttons["timer"]
        XCTAssertTrue(timer.waitForExistence(timeout: 30))
        timer.tap()
        timer.tap()
        waitForValue("Timer 10 seconds", of: timer)
        let shutter = app.buttons["shutter"]
        shutter.tap()
        XCTAssertTrue(shutter.wait(for: \.label, toEqual: "Stop the timer", timeout: 5))
        shutter.tap()
        XCTAssertTrue(shutter.wait(for: \.label, toEqual: "Take photo", timeout: 5))
        XCTAssertFalse(app.buttons["last-shot"].exists)
        shutter.tap()
        keepScreenshot(of: app, named: "timer")
        XCTAssertTrue(
            app.buttons["last-shot"].waitForExistence(timeout: 40),
            "it takes the photo in any case, but shows \(app.buttons.allElementsBoundByIndex.map(\.label))"
        )
    }

    func testFramesLikeAPhoto() {
        let app = launch("--copy=photo")

        XCTAssertTrue(app.buttons["copied-photo"].waitForExistence(timeout: 30))
        let words = app.buttons["caption"]
        XCTAssertTrue(words.waitForExistence(timeout: 10))
        app.buttons["copied-photo"].tap()
        keepScreenshot(of: app, named: "copied")
        app.buttons["stop-copying"].tap()
        XCTAssertTrue(app.buttons["copied-photo"].waitForNonExistence(timeout: 10))
        app.buttons["looks"].tap()
        XCTAssertTrue(app.buttons["copy-photo"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["edit-photo"].exists)
    }

    func testAShortcutOpensTheFrontCamera() {
        let app = launch("--open=selfie")

        let button = app.buttons["switch"]
        XCTAssertTrue(button.waitForExistence(timeout: 30))
        waitForValue("Front camera", of: button)
        XCTAssertFalse(app.buttons["flash"].exists)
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
}
