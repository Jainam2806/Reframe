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
        XCTAssertTrue(save.wait(for: \.label, toEqual: "Saved next to the first one", timeout: 10))
        keepScreenshot(of: app, named: "reframed")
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
