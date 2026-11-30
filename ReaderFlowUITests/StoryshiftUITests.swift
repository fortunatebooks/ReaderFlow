import XCTest

final class StoryshiftUITests: XCTestCase {
    @MainActor
    func testOpenBundledStoryFromDiscoverAndRead() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "YES"]
        app.launch()
        let browse = app.buttons["Browse"]
        XCTAssertTrue(browse.waitForExistence(timeout: 12))
        browse.tap()
        let story = app.buttons["catalog-story-last-light-en"]
        XCTAssertTrue(story.waitForExistence(timeout: 8))
        story.tap()
        let read = app.buttons.matching(NSPredicate(format: "label IN %@", ["Read Ebook", "Resume Reading"])).firstMatch
        XCTAssertTrue(read.waitForExistence(timeout: 8))
        read.tap()
        XCTAssertTrue(app.navigationBars["The Last Light"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 8))
    }

    @MainActor
    func testVideoAudioTakesFocusAndLeavesAudiobookPaused() {
        let app = XCUIApplication()
        app.launchArguments += ["-hasCompletedWelcome", "YES"]
        app.launch()

        let browse = app.buttons["Browse"]
        guard browse.waitForExistence(timeout: 20) else { return XCTFail("Discover did not load") }
        browse.tap()
        let story = app.buttons["catalog-story-last-light-en"]
        guard story.waitForExistence(timeout: 15) else { return XCTFail("Demo story not found") }
        story.tap()
        let listen = app.buttons.matching(NSPredicate(format: "label IN %@", ["Play Audiobook", "Resume Listening"])).firstMatch
        guard listen.waitForExistence(timeout: 15) else { return XCTFail("Audiobook action not found") }
        listen.tap()
        let player = app.navigationBars["Now Playing"]
        XCTAssertTrue(player.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Pause Audiobook"].firstMatch.waitForExistence(timeout: 10))
        player.buttons["Close"].tap()

        let unmute = app.buttons["Unmute Video"].firstMatch
        XCTAssertTrue(unmute.waitForExistence(timeout: 8))
        unmute.tap()
        let mute = app.buttons["Mute Video"].firstMatch
        XCTAssertTrue(mute.waitForExistence(timeout: 8))
        mute.tap()
        XCTAssertTrue(app.buttons["Resume Audiobook"].waitForExistence(timeout: 8))
    }
}
