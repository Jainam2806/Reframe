import XCTest

/// What can be done with a photo after it was taken.
@MainActor
final class RollTests: AppTestCase {
    func testShowsWhereThePhotoStarted() {
        let app = launch("--scene=arriving")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        waitForCaption("Now", in: app)
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["last-shot"].tap()
        let before = app.buttons["before"]
        XCTAssertTrue(before.waitForExistence(timeout: 15))
        before.tap()
        XCTAssertTrue(before.wait(for: \.label, toEqual: "Where you started", timeout: 10))
        keepScreenshot(of: app, named: "before")
        before.tap()
        XCTAssertTrue(before.wait(for: \.label, toEqual: "Before", timeout: 10))
    }

    func testTheFirstGuidedPhotoOffersToShowTheDifference() {
        let app = launch("--scene=arriving", "--marks=stay")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        waitForCaption("Now", in: app)
        app.buttons["shutter"].tap()
        let offer = app.buttons["lesson"]
        XCTAssertTrue(offer.waitForExistence(timeout: 15))
        XCTAssertEqual(offer.label, "See the difference")
        keepScreenshot(of: app, named: "difference")
        offer.tap()
        // It begins with the picture from before, and turns into the photo by itself.
        let before = app.buttons["before"]
        XCTAssertTrue(before.waitForExistence(timeout: 15))
        XCTAssertTrue(before.wait(for: \.label, toEqual: "Where you started", timeout: 10))
        XCTAssertTrue(before.wait(for: \.label, toEqual: "Before", timeout: 30))
    }

    func testACrookedPhotoCanBeReframed() {
        let app = launch("--tilt=4", "--scene=empty")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["last-shot"].tap()
        let reframe = app.buttons["reframe"]
        XCTAssertTrue(reframe.waitForExistence(timeout: 15))
        reframe.tap()
        XCTAssertTrue(reframe.wait(for: \.label, toEqual: "Reframed", timeout: 10))
        let save = app.buttons["save-version"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(save.wait(for: \.label, toEqual: "Saved in Photos", timeout: 10))
        keepScreenshot(of: app, named: "reframed")
    }

    func testAPhotoGetsAnotherLook() {
        let app = launch("--scene=empty")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["last-shot"].tap()
        let looks = app.buttons["photo-look"]
        XCTAssertTrue(looks.waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["save-version"].exists)
        looks.tap()
        let second = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'look-'")).element(boundBy: 1)
        XCTAssertTrue(second.waitForExistence(timeout: 10))
        second.tap()
        XCTAssertTrue(second.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["save-version"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "relook")
        looks.tap()
        XCTAssertTrue(app.segmentedControls["shape"].waitForExistence(timeout: 5))
    }

    func testAnOlderPhotoCanBeEdited() {
        let app = launch("--edit=photo")
        XCTAssertTrue(app.buttons["photo-look"].waitForExistence(timeout: 30))
        XCTAssertFalse(app.buttons["save-version"].exists)
        app.buttons["border-film"].tap()
        let save = app.buttons["save-version"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        save.tap()
        XCTAssertTrue(save.wait(for: \.label, toEqual: "Saved in Photos", timeout: 10))
        keepScreenshot(of: app, named: "older")
    }

    func testAnOpenedPhotoWorksAtTheLargestTextSize() {
        let app = launch("--edit=photo", largestText: true)
        XCTAssertTrue(app.buttons["photo-look"].waitForExistence(timeout: 30))
        app.buttons["border-white"].tap()
        let save = app.buttons["save-version"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(isInReach(save))
        XCTAssertTrue(isInReach(app.buttons["share"]))
        keepScreenshot(of: app, named: "opened-largest-text")
        XCTAssertGreaterThan(app.images["photo"].firstMatch.frame.height, 200, "the photo is what people came for")
    }

    func testAPhotoTurnsWithThePhone() {
        let app = launch("--tilt=-90")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["last-shot"].tap()
        let photo = app.images["photo"].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["share"].waitForExistence(timeout: 10))
        keepScreenshot(of: app, named: "turned")
        // An upright photo lies across the portrait screen for whoever holds the phone sideways.
        XCTAssertGreaterThan(photo.frame.width, photo.frame.height)
    }

    func testASwipeGoesOnWhenThePhoneIsHeldSideways() {
        let app = launch("--tilt=-90")
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["shutter"].tap()
        // The second one needs a moment to be saved.
        sleep(2)
        app.buttons["last-shot"].tap()
        let (first, second) = (app.buttons["shot-1"], app.buttons["shot-2"])
        XCTAssertTrue(second.waitForExistence(timeout: 15))
        XCTAssertTrue(second.isSelected)
        // With the top of the phone to the left, down on the screen is to the right for the person: the one before.
        // It is also the swipe that closes an upright photo.
        swipe(in: app, from: 0.3, to: 0.5)
        let isOpen = app.buttons["share"].exists
        XCTAssertTrue(first.wait(for: \.isSelected, toEqual: true, timeout: 5), "still open: \(isOpen)")
        swipe(in: app, from: 0.5, to: 0.3)
        XCTAssertTrue(second.wait(for: \.isSelected, toEqual: true, timeout: 5))
        XCTAssertTrue(app.buttons["share"].exists)
    }

    /// Up or down in the middle of the screen, in shares of its height.
    private func swipe(in app: XCUIApplication, from start: Double, to end: Double) {
        let finger = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
        let goal = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end))
        finger.press(forDuration: 0.05, thenDragTo: goal, withVelocity: .fast, thenHoldForDuration: 0)
    }

    func testTheSamePhotoWithMe() {
        let app = launch()
        XCTAssertTrue(app.buttons["shutter"].waitForExistence(timeout: 30))
        app.buttons["shutter"].tap()
        XCTAssertTrue(app.buttons["last-shot"].waitForExistence(timeout: 10))
        app.buttons["last-shot"].tap()
        XCTAssertTrue(app.buttons["with-me"].waitForExistence(timeout: 10))
        app.buttons["with-me"].tap()
        XCTAssertTrue(app.buttons["copied-photo"].waitForExistence(timeout: 15))
        keepScreenshot(of: app, named: "with-me")
    }
}
