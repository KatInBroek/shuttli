import XCTest

/// App Store screenshots. Runs only when tools/mobile/ios_store_screenshots.sh enables it,
/// so ordinary CI skips it. Captures the full device screen (including the status bar,
/// which the script overrides to a neutral state) in English.
final class StoreScreenshotTests: XCTestCase {
    func testStoreScreenshots() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["SHUTTLI_STORE_SCREENSHOTS"] == "1",
                          "Enabled only by the store screenshot script")
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-ui-language", "en"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Send clipboard"].waitForExistence(timeout: 20))
        capture("01-history")
        tab(app, "Devices")
        XCTAssertFalse(app.staticTexts["Send clipboard"].exists, "Still on the history screen")
        capture("02-devices")
        tab(app, "Settings")
        XCTAssertTrue(app.staticTexts["identity-fingerprint"].waitForExistence(timeout: 10))
        capture("03-settings")
    }

    /// iPhone shows a bottom tab bar; recent iPadOS shows the tabs at the top as plain buttons.
    private func tab(_ app: XCUIApplication, _ name: String) {
        let barButton = app.tabBars.buttons[name]
        if barButton.waitForExistence(timeout: 3) {
            barButton.tap()
        } else {
            app.buttons[name].firstMatch.tap()
        }
        // Let the navigation transition finish before capturing.
        Thread.sleep(forTimeInterval: 1.5)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
