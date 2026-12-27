import XCTest

/// How the tests find the five tabs. Up to iOS 26 they sit in a tab bar; a
/// newer system may present them differently, so the tests look for the tab
/// bar first and for a button with the tab's name otherwise.
extension XCUIApplication {
    func tabButton(_ name: String) -> XCUIElement {
        let inBar = tabBars.buttons[name]
        if inBar.exists { return inBar }
        let anywhere = buttons.matching(NSPredicate(format: "label == %@", name)).firstMatch
        return anywhere.exists ? anywhere : inBar
    }

    /// Waits until the tabs are on screen. When they never appear it prints
    /// what is on screen, so the log says why.
    func waitForTabs(timeout: TimeInterval) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if tabBars.firstMatch.exists { return true }
            if buttons.matching(NSPredicate(format: "label == %@", "Settings")).firstMatch.exists { return true }
            Thread.sleep(forTimeInterval: 0.5)
        }
        print("TREE|state=\(state.rawValue)")
        for line in debugDescription.split(separator: "\n").prefix(120) { print("TREE|\(line)") }
        return false
    }

    func waitForTabButton(_ name: String, timeout: TimeInterval) -> XCUIElement {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            let button = tabButton(name)
            if button.exists { return button }
            Thread.sleep(forTimeInterval: 0.5)
        }
        return tabButton(name)
    }
}
