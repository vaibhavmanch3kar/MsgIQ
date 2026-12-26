import XCTest

/// Walks the real app on a simulator. Every message on screen comes from the
/// app's own generator of invented messages, so the screenshots hold no
/// personal data.
final class MsgIQUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-uiTest"] + extra
        app.launch()
        return app
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func openTab(_ app: XCUIApplication, _ name: String) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "Tab \(name)")
        button.tap()
    }

    func testFiveTabsWithSeededMessages() {
        let app = launch(["-uiTestSeed", "300"])
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30))

        // Messages: the seeded import must produce conversations.
        let transactions = app.buttons["chip-Transactions"]
        XCTAssertTrue(transactions.waitForExistence(timeout: 20))
        transactions.tap()
        let list = app.collectionViews["thread-list"]
        XCTAssertTrue(list.waitForExistence(timeout: 60), "Conversations appear after the import")
        XCTAssertGreaterThan(list.cells.count, 0)
        shot(app, "01-messages-transactions")

        app.buttons["chip-Personal"].tap()
        shot(app, "02-messages-personal")
        app.buttons["chip-OTP"].tap()
        shot(app, "03-messages-otp")

        // Open one conversation and come back.
        transactions.tap()
        XCTAssertTrue(list.waitForExistence(timeout: 20))
        list.cells.firstMatch.tap()
        XCTAssertTrue(app.scrollViews["message-scroll"].waitForExistence(timeout: 15))
        shot(app, "04-conversation")
        app.navigationBars.buttons.firstMatch.tap()

        openTab(app, "Reminders")
        XCTAssertTrue(app.segmentedControls["reminder-segments"].waitForExistence(timeout: 15))
        shot(app, "05-reminders")
        app.segmentedControls["reminder-segments"].buttons["Deliveries"].tap()
        shot(app, "06-deliveries")
        app.segmentedControls["reminder-segments"].buttons["Offers"].tap()
        shot(app, "07-offers")

        openTab(app, "Finance")
        XCTAssertTrue(app.collectionViews["finance-list"].waitForExistence(timeout: 30), "Finance shows payments from the seeded messages")
        XCTAssertTrue(app.staticTexts["finance-disclaimer"].exists || app.otherElements["finance-disclaimer"].exists || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'not live balances'")).count > 0,
                      "The estimate notice is visible")
        shot(app, "08-finance")

        openTab(app, "Protection")
        XCTAssertTrue(app.navigationBars["Protection"].waitForExistence(timeout: 15))
        shot(app, "09-protection")

        openTab(app, "Settings")
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 15))
        shot(app, "10-settings")
        app.buttons["settings-capabilities"].tap()
        XCTAssertTrue(app.navigationBars["What works here"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Smart Assistant")).firstMatch.waitForExistence(timeout: 10),
                      "A simulator has no carrier entitlement, so the app must report Smart Assistant mode")
        shot(app, "11-what-works-here")
    }

    func testOnboardingEndsInTheApp() {
        let app = launch(["-uiTestOnboarding"])
        let next = app.buttons["onboarding-continue"]
        XCTAssertTrue(next.waitForExistence(timeout: 30))
        shot(app, "20-onboarding-welcome")
        for step in 1...6 {
            next.tap()
            if step == 3 {
                XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Smart Assistant")).firstMatch.waitForExistence(timeout: 10))
                shot(app, "21-onboarding-how-it-works")
            }
            if step == 4 { shot(app, "22-onboarding-filter") }
        }
        let sample = app.buttons["onboarding-sample"]
        XCTAssertTrue(sample.waitForExistence(timeout: 10))
        shot(app, "23-onboarding-bring-messages")
        sample.tap()
        XCTAssertTrue(app.staticTexts["ready-title"].waitForExistence(timeout: 90), "The made-up messages are sorted and the last page appears")
        shot(app, "24-onboarding-ready")
        next.tap()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 20))
    }

    func testMarathiMenus() {
        let app = launch(["-uiTestLanguage", "mr"])
        XCTAssertTrue(app.tabBars.buttons["संदेश"].waitForExistence(timeout: 30), "The Messages tab is labelled in Marathi")
        XCTAssertTrue(app.tabBars.buttons["स्मरणपत्रे"].exists)
        shot(app, "30-marathi")
    }

    func testAddingAReminderByHand() {
        let app = launch([])
        openTab(app, "Reminders")
        app.buttons["add-reminder"].firstMatch.tap()
        let title = app.textFields["reminder-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 15))
        title.tap()
        title.typeText("Pay society maintenance")
        app.buttons["reminder-save"].tap()
        // iOS may ask to allow notifications here; either answer is fine for this test.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let deny = springboard.buttons["Don’t Allow"]
        if deny.waitForExistence(timeout: 5) { deny.tap() }
        XCTAssertTrue(app.staticTexts["Pay society maintenance"].waitForExistence(timeout: 15))
        shot(app, "40-manual-reminder")
    }
}
