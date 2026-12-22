import XCTest

/// Run only these with:
///   TEST_RUNNER_STREAMER_API_KEY=AIza… xcodebuild test … -only-testing:StreamerUITests
/// The real-Drive test is skipped when no key is provided.
final class StreamerUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    /// Demo data, no network: Library → playlist → play → Now Playing.
    func testDemoLibraryPlaysAndOpensNowPlaying() {
        let app = XCUIApplication()
        app.launchArguments += ["-resetState", "YES", "-demoLibrary", "YES"]
        app.launch()

        XCTAssertTrue(app.staticTexts["Morning Drive"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "library")

        app.staticTexts["Morning Drive"].tap()
        let play = app.buttons["Play"]
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        attachScreenshot(app, name: "playlist")

        play.tap()
        // The system bottom accessory reports the mini player as a container.
        let mini = app.descendants(matching: .any)["Now Playing"].firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 5))
        mini.tap()
        XCTAssertTrue(app.buttons["Up Next"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Pause"].exists)
        attachScreenshot(app, name: "now-playing")
    }

    /// Real onboarding against the user's shared folder.
    func testOnboardingWithRealFolder() throws {
        let key = ProcessInfo.processInfo.environment["STREAMER_API_KEY"] ?? ""
        try XCTSkipIf(key.isEmpty, "Set TEST_RUNNER_STREAMER_API_KEY to run against Google Drive.")

        let app = XCUIApplication()
        app.launchArguments += ["-resetState", "YES"]
        app.launch()

        app.buttons["Continue"].tap()
        let keyField = app.secureTextFields.firstMatch
        XCTAssertTrue(keyField.waitForExistence(timeout: 5))
        keyField.tap()
        keyField.typeText(key)
        app.buttons["Next"].tap()

        let linkField = app.textFields.firstMatch
        XCTAssertTrue(linkField.waitForExistence(timeout: 5))
        linkField.tap()
        linkField.typeText("https://drive.google.com/drive/folders/1WK_SNOwZZfY_LCYw3v3cPd5Yhd5u5kzw")
        app.buttons["Connect"].tap()

        XCTAssertTrue(app.navigationBars["Library"].waitForExistence(timeout: 20))
        attachScreenshot(app, name: "library-real")
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
