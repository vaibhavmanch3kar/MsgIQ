import XCTest

/// Apple's automated accessibility audit, run on the main screens. This is a
/// report, not a gate: every remark is printed as an `A11Y|` line for the
/// build summary and the test passes as long as the audits ran. Read the list
/// after any change to a screen.
final class AccessibilityAuditTests: XCTestCase {
    private var app: XCUIApplication!
    private var issues: [String] = []
    private var screensAudited = 0

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-uiTest", "-uiTestSeed", "300"]
        app.launch()
    }

    private func typeName(_ type: XCUIAccessibilityAuditType) -> String {
        let names: [(XCUIAccessibilityAuditType, String)] = [
            (.contrast, "contrast"),
            (.elementDetection, "element detection"),
            (.hitRegion, "hit region"),
            (.sufficientElementDescription, "description"),
            (.dynamicType, "dynamic type"),
            (.textClipped, "text clipped"),
            (.trait, "trait"),
        ]
        return names.first { type.contains($0.0) }?.1 ?? "other"
    }

    private func audit(_ screen: String) {
        do {
            try app.performAccessibilityAudit { issue in
                let element = issue.element?.description ?? "no element"
                let line = "A11Y|\(screen)|\(self.typeName(issue.auditType))|\(issue.compactDescription)|\(element)"
                print(line)
                self.issues.append(line)
                return true
            }
            screensAudited += 1
        } catch {
            let line = "A11Y|\(screen)|audit did not run|\(error.localizedDescription)|"
            print(line)
            issues.append(line)
        }
    }

    /// A tap sent straight after an audit can be lost, so it is sent again if
    /// the tab did not change.
    private func openTab(_ name: String, shows element: XCUIElement) {
        let button = app.tabBars.buttons[name]
        XCTAssertTrue(button.waitForExistence(timeout: 15), "Tab \(name)")
        button.tap()
        if !element.waitForExistence(timeout: 8) { button.tap() }
        XCTAssertTrue(element.waitForExistence(timeout: 20), "\(name) opened")
    }

    func testAuditReportForTheMainScreens() {
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 30))
        let transactions = app.buttons["chip-Transactions"]
        XCTAssertTrue(transactions.waitForExistence(timeout: 20))
        transactions.tap()
        XCTAssertTrue(app.collectionViews["thread-list"].waitForExistence(timeout: 60))
        audit("messages")

        openTab("Reminders", shows: app.segmentedControls["reminder-segments"])
        audit("reminders")
        openTab("Finance", shows: app.collectionViews["finance-list"])
        audit("finance")
        openTab("Protection", shows: app.navigationBars["Protection"])
        audit("protection")
        openTab("Settings", shows: app.navigationBars["Settings"])
        audit("settings")

        let summary = "A11YSUMMARY|screens audited=\(screensAudited)|remarks=\(issues.count)"
        print(summary)
        let attachment = XCTAttachment(string: ([summary] + issues).joined(separator: "\n"))
        attachment.name = "accessibility-audit"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTAssertEqual(screensAudited, 5, "The audit ran on every main screen")
    }
}
