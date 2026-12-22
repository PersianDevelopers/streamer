import XCTest

/// Run only on a separate simulator: launching with -resetState wipes the
/// app's sign-in and library.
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

    /// A fresh install asks for Google sign-in, with no API key anywhere.
    func testOnboardingAsksForGoogleSignIn() {
        let app = XCUIApplication()
        app.launchArguments += ["-resetState", "YES"]
        app.launch()

        XCTAssertTrue(app.buttons["Continue"].waitForExistence(timeout: 20))
        app.buttons["Continue"].tap()
        XCTAssertTrue(app.buttons["Sign In with Google"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Use an API Key Instead"].exists)
        attachScreenshot(app, name: "sign-in")
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
