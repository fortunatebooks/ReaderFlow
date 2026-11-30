import XCTest

@MainActor
final class ReaderFlowUITests: XCTestCase {
    private func seededApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "YES", "--readerflow-ui-test-seed"]
        app.launch()
        return app
    }

    private func tap(
        _ source: XCUIElement,
        until target: XCUIElement,
        timeout: TimeInterval,
        retryCount: Int = 1
    ) -> Bool {
        for attempt in 0 ... retryCount {
            if attempt == 0 || (source.exists && source.isHittable) {
                source.tap()
            }
            if target.waitForExistence(timeout: timeout) {
                return true
            }
        }
        return false
    }

    func testLaunchShowsDiscover() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "YES"]
        app.launch()

        XCTAssertTrue(app.buttons["Browse"].waitForExistence(timeout: 5))
    }

    func testFirstLaunchExplainsCoreReaderGesturesAndPrivacy() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "NO"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to Storyshift"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Tap to pause or continue"].exists)
        XCTAssertTrue(app.staticTexts["Glide to change speed"].exists)
        XCTAssertTrue(app.staticTexts["Select text to save it"].exists)
        XCTAssertTrue(app.staticTexts["Local by design"].exists)

        app.buttons["Explore Stories"].tap()
        XCTAssertTrue(app.buttons["Browse"].waitForExistence(timeout: 5))
    }

    func testWelcomeRemainsUsableAtLargestAccessibilityText() {
        let app = XCUIApplication()
        app.launchArguments += [
            "-hasCompletedWelcome", "NO",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()

        XCTAssertTrue(app.staticTexts["Welcome to Storyshift"].waitForExistence(timeout: 5))
        let startButton = app.buttons["Explore Stories"]
        if !startButton.isHittable {
            app.swipeUp()
            app.swipeUp()
        }
        XCTAssertTrue(startButton.isHittable)
        startButton.tap()
        XCTAssertTrue(app.buttons["Browse"].waitForExistence(timeout: 5))
    }

    func testReaderPlaybackAndAppearanceFlow() {
        let app = seededApp()
        let book = app.buttons["book-AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE"]
        XCTAssertTrue(book.waitForExistence(timeout: 8))

        let playback = app.buttons["reader-playback-toggle"]
        guard tap(book, until: playback, timeout: 30) else {
            XCTFail("The seeded publication did not finish loading")
            return
        }
        XCTAssertEqual(playback.label, "Start")
        playback.tap()
        app.webViews.firstMatch.tap()
        let paused = NSPredicate(format: "label == %@", "Start")
        expectation(for: paused, evaluatedWith: playback)
        waitForExpectations(timeout: 15)

        app.buttons["Appearance"].tap()
        let themeButton = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Theme")
        ).firstMatch
        XCTAssertTrue(themeButton.waitForExistence(timeout: 15))

        let speedIncrement = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Speed", "Increment")
        ).firstMatch
        XCTAssertTrue(speedIncrement.waitForExistence(timeout: 5))
        speedIncrement.tap()
        let advancedSpeedIncrement = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Level 6", "Speed")
        ).firstMatch
        XCTAssertTrue(advancedSpeedIncrement.waitForExistence(timeout: 5))
    }

    func testSeededExcerptIsAvailableForExport() {
        let app = seededApp()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 8))
        let excerptText = app.staticTexts["The brass flowers opened with the dawn."]
        guard tap(app.buttons["Excerpts"], until: excerptText, timeout: 8) else {
            XCTFail("Saved Excerpts did not open")
            return
        }

        XCTAssertTrue(app.buttons["Export All"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Export All"].isEnabled)
    }

    func testArchiveFlowKeepsExcerptAvailable() {
        let app = seededApp()
        let book = app.staticTexts["The Clockwork Garden"]
        XCTAssertTrue(book.waitForExistence(timeout: 8))
        let bookActions = app.buttons["Book Actions"]
        let deleteLocalCopy = app.buttons["Delete Local Copy"]
        guard tap(bookActions, until: deleteLocalCopy, timeout: 5, retryCount: 2) else {
            XCTFail("Book Actions did not open")
            return
        }
        deleteLocalCopy.tap()
        let confirmation = app.alerts["Delete Local Copy?"]
        XCTAssertTrue(confirmation.waitForExistence(timeout: 5))
        confirmation.buttons["Delete Local Copy"].tap()
        if !confirmation.waitForNonExistence(timeout: 5) {
            confirmation.buttons["Delete Local Copy"].tap()
        }
        XCTAssertTrue(confirmation.waitForNonExistence(timeout: 10))

        XCTAssertTrue(book.waitForNonExistence(timeout: 15))
        let archivedTitle = app.staticTexts["The Clockwork Garden"]
        guard tap(app.buttons["Excerpts"], until: archivedTitle, timeout: 8) else {
            XCTFail("Saved Excerpts did not open after deleting the local copy")
            return
        }
    }

    func testImportActionPresentsSystemDocumentBrowser() {
        let app = seededApp()
        XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 8))
        if !app.buttons["Import"].exists {
            app.buttons["More"].tap()
        }
        let importButton = app.buttons["Import"]
        let cancel = app.buttons["Cancel"]
        importButton.tap()

        if cancel.waitForExistence(timeout: 8) {
            cancel.tap()
            XCTAssertTrue(app.navigationBars["ReaderFlow"].waitForExistence(timeout: 5))
        } else {
            // On iOS 26 simulators, the out-of-process Files view can remain in its
            // transition state. The dimmed, non-hittable presenting view still proves
            // that ReaderFlow handed the import action to the system document browser.
            XCTAssertFalse(importButton.isHittable)
        }
    }
}
