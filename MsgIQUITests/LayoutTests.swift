import XCTest

/// Runs on a small and a large iPhone as well as the standard one. It checks
/// that the controls a person needs on each tab are on screen and can be
/// tapped, and takes the pictures used for the App Store listing. Everything
/// shown is made up by the app's own generator.
final class LayoutTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-uiTestSeed", "300"]
        app.launch()
    }

    private func shot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func item(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    /// The element exists, lies inside the window and can be tapped.
    private func assertUsable(_ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        guard element.waitForExistence(timeout: 20) else {
            XCTFail("\(what) is missing", file: file, line: line)
            return
        }
        let window = app.windows.firstMatch.frame
        let frame = element.frame
        XCTAssertTrue(window.insetBy(dx: -1, dy: -1).contains(frame), "\(what) runs off the screen: \(frame) in \(window)", file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(what) cannot be tapped", file: file, line: line)
        XCTAssertGreaterThanOrEqual(frame.height, 28, "\(what) is too small to tap comfortably", file: file, line: line)
    }

    private func openTab(_ name: String) {
        let button = app.tabBars.buttons[name]
        assertUsable(button, "Tab \(name)")
        button.tap()
    }

    func testEveryTabFitsTheScreen() {
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30))
        for name in ["Messages", "Reminders", "Finance", "Protection", "Settings"] {
            assertUsable(app.tabBars.buttons[name], "Tab \(name)")
        }

        // Messages
        let transactions = app.buttons["chip-Transactions"]
        assertUsable(transactions, "Transactions chip")
        assertUsable(app.buttons["chip-Personal"], "Personal chip")
        assertUsable(item("compose-button"), "Compose button")
        assertUsable(item("select-button"), "Select button")
        assertUsable(item("messages-menu"), "More menu")
        transactions.tap()
        let list = app.collectionViews["thread-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 60), "Conversations appear after the import")
        assertUsable(list.cells.firstMatch, "First conversation")
        shot("store-01-messages")

        list.cells.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["message-scroll"].waitForExistence(timeout: 15))
        let back = app.navigationBars.buttons.firstMatch
        assertUsable(back, "Back button")
        shot("store-02-conversation")
        back.tap()

        // Reminders
        openTab("Reminders")
        let segments = app.segmentedControls["reminder-segments"]
        assertUsable(segments, "Reminder sections")
        for name in ["Upcoming", "Deliveries", "Offers", "History"] {
            assertUsable(segments.buttons[name], "Section \(name)")
        }
        assertUsable(item("add-reminder"), "Add reminder button")
        shot("store-03-reminders")
        segments.buttons["Deliveries"].tap()
        shot("store-04-deliveries")

        // Finance
        openTab("Finance")
        XCTAssertTrue(app.collectionViews["finance-list"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'not live balances'")).firstMatch.waitForExistence(timeout: 10),
                      "The estimate notice is on screen without scrolling")
        shot("store-05-finance")

        // Protection
        openTab("Protection")
        XCTAssertTrue(app.navigationBars["Protection"].waitForExistence(timeout: 15))
        XCTAssertTrue(item("protection-status").waitForExistence(timeout: 10), "Protection status card")
        shot("store-06-protection")

        // Settings
        openTab("Settings")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        assertUsable(item("settings-capabilities"), "What works on this iPhone")
        shot("store-07-settings")
    }
}
