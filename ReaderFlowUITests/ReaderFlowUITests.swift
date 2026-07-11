import XCTest

@MainActor
final class ReaderFlowUITests: XCTestCase {
    private func seededApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "YES", "--readerflow-ui-test-seed"]
        app.launch()
        return app
    }

    func testLaunchShowsLibrary() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "YES"]
        app.launch()

        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 5))
    }

    func testFirstLaunchExplainsCoreReaderGesturesAndPrivacy() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "NO"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to ReaderFlow"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tap to pause or continue"].exists)
        XCTAssertTrue(app.staticTexts["Swipe at the right edge for speed"].exists)
        XCTAssertTrue(app.staticTexts["Select text to save it"].exists)
        XCTAssertTrue(app.staticTexts["Local by design"].exists)

        app.buttons["Start Reading"].tap()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 5))
    }

    func testWelcomeRemainsUsableAtLargestAccessibilityText() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedWelcome", "NO",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to ReaderFlow"].waitForExistence(timeout: 5))
        let startButton = app.buttons["Start Reading"]
        if !startButton.isHittable {
            app.swipeUp()
            app.swipeUp()
        }
        XCTAssertTrue(startButton.isHittable)
        startButton.tap()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 5))
    }

    func testReaderPlaybackAndAppearanceFlow() {
        let app = seededApp()
        let book = app.staticTexts["The Clockwork Garden"]
        XCTAssertTrue(book.waitForExistence(timeout: 8))
        book.tap()

        XCTAssertTrue(app.navigationBars["The Clockwork Garden"].waitForExistence(timeout: 8))
        let playback = app.buttons["reader-playback-toggle"]
        guard playback.waitForExistence(timeout: 30) else {
            XCTFail("The seeded publication did not finish loading")
            return
        }
        XCTAssertEqual(playback.label, "Start")
        playback.tap()
        app.webViews.firstMatch.tap()
        let paused = NSPredicate(format: "label == %@", "Start")
        expectation(for: paused, evaluatedWith: playback)
        waitForExpectations(timeout: 15)

        app.buttons["Reader Settings"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        app.buttons["Theme"].tap()
        XCTAssertTrue(app.navigationBars["Theme"].waitForExistence(timeout: 15))
        app.buttons["Sepia"].tap()
        XCTAssertTrue(app.navigationBars["Theme"].waitForExistence(timeout: 15))
    }

    func testSeededExcerptIsAvailableForExport() {
        let app = seededApp()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 8))
        app.buttons["Excerpts"].tap()

        XCTAssertTrue(app.navigationBars["Saved Excerpts"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["The brass flowers opened with the dawn."].exists)
        XCTAssertTrue(app.buttons["Export All"].isEnabled)
    }

    func testArchiveFlowKeepsExcerptAvailable() {
        let app = seededApp()
        let book = app.staticTexts["The Clockwork Garden"]
        XCTAssertTrue(book.waitForExistence(timeout: 8))
        book.press(forDuration: 1)
        let deleteLocalCopy = app.buttons["Delete Local Copy"]
        XCTAssertTrue(deleteLocalCopy.waitForExistence(timeout: 5))
        deleteLocalCopy.tap()
        let confirmation = app.alerts["Delete Local Copy?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Delete Local Copy"].tap()
        if !confirmation.waitForNonExistence(timeout: 5) {
            confirmation.buttons["Delete Local Copy"].tap()
        }
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 10))

        XCTAssertTrue(book.waitForNonExistence(timeout: 15))
        app.buttons["Archived"].tap()
        XCTAssertTrue(app.navigationBars["Archived"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["The Clockwork Garden"].exists)
    }

    func testImportActionPresentsSystemDocumentBrowser() {
        let app = seededApp()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 8))
        if !app.buttons["Import"].exists {
            app.buttons["More"].tap()
        }
        app.buttons["Import"].tap()

        let cancel = app.buttons["Cancel"]
        if !cancel.waitForExistence(timeout: 8) {
            // System document-browser presentation can drop the first synthetic tap while its
            // out-of-process view service is starting on a freshly booted simulator.
            app.buttons["Import"].tap()
        }
        guard cancel.waitForExistence(timeout: 8) else {
            XCTFail("The system document browser did not appear")
            return
        }
        cancel.tap()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 5))
    }
}
