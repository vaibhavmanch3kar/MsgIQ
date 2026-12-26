import AppIntents
import Foundation
import MsgIQCore

/// "Add a message to MsgIQ": the explicit, user-driven way to bring a text in
/// from Shortcuts, Siri or the share sheet. Nothing is read without the user
/// handing the text over.
struct AddMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Add a message to MsgIQ"
    static var description = IntentDescription("Adds the text of a message to MsgIQ, which then sorts it and looks for bills, payments and scam signs.")
    static var openAppWhenRun = false

    @Parameter(title: "Message text", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @Parameter(title: "Sender")
    var sender: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let outcome = await AppModel.shared.importText(text, defaultSender: sender ?? "", source: "shortcut")
        switch outcome {
        case .imported(let summary, _):
            if summary.added == 0 { return .result(dialog: "That message is already in MsgIQ.") }
            var line = "Added \(summary.added) message\(summary.added == 1 ? "" : "s")."
            if summary.suspicious > 0 { line += " \(summary.suspicious) look\(summary.suspicious == 1 ? "s" : "") suspicious." }
            if summary.reminders > 0 { line += " \(summary.reminders) reminder\(summary.reminders == 1 ? "" : "s") found." }
            return .result(dialog: IntentDialog(stringLiteral: line))
        default:
            return .result(dialog: "No message was found in that text.")
        }
    }
}

/// "Check a message for scams": analyses the text and saves nothing.
struct CheckMessageIntent: AppIntent {
    static var title: LocalizedStringResource = "Check a message for scam signs"
    static var description = IntentDescription("Looks for scam warning signs in a message. The text is checked on this iPhone and is not saved.")
    static var openAppWhenRun = false

    @Parameter(title: "Message text", inputOptions: String.IntentInputOptions(multiline: true))
    var text: String

    @Parameter(title: "Sender")
    var sender: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let context = AppModel.shared.settings.analysisContext
        let analysis = MessageAnalyzer(context: context)
            .analyze(IncomingMessage(sender: sender ?? "Unknown", body: text, date: Date(), direction: .incoming))
        let fraud = analysis.fraud
        var line: String
        if fraud.level.rawValue == 0 {
            line = "No warning signs found. That does not prove the message is genuine."
        } else {
            line = "\(fraud.level.displayName). " + fraud.reasons.prefix(3).map(\.explanation).joined(separator: " ")
        }
        line += " MsgIQ gives warnings, not guarantees."
        return .result(value: fraud.level.displayName, dialog: IntentDialog(stringLiteral: line))
    }
}

struct UpcomingRemindersIntent: AppIntent {
    static var title: LocalizedStringResource = "Show upcoming reminders"
    static var description = IntentDescription("Reads out the next reminders MsgIQ found in your messages.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        let next = (try? await model.store.upcomingReminders(now: Date(), limit: 3)) ?? []
        guard !next.isEmpty else { return .result(dialog: "You have no upcoming reminders in MsgIQ.") }
        let parts = next.map { "\($0.title), \(model.settings.fullDate($0.due, withTime: $0.hasTime))" }
        return .result(dialog: IntentDialog(stringLiteral: "Coming up: " + parts.joined(separator: "; ") + "."))
    }
}

struct MonthSpendIntent: AppIntent {
    static var title: LocalizedStringResource = "Show this month's spending"
    static var description = IntentDescription("Gives this month's spending estimate from your bank messages.")
    static var openAppWhenRun = false
    static var authenticationPolicy: IntentAuthenticationPolicy = .requiresAuthentication

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        // The Finance lock also covers Siri and Shortcuts.
        if model.settings.financeLock {
            return .result(dialog: "Finance is locked. Open MsgIQ and unlock it to see your spending.")
        }
        let overview = try? await model.store.financeOverview(now: Date(), calendar: .current)
        let cal = Calendar.current
        let now = cal.dateComponents([.year, .month], from: Date())
        guard let month = overview?.months.last(where: { $0.year == now.year && $0.month == now.month }) else {
            return .result(dialog: "MsgIQ has no payment messages for this month yet.")
        }
        let line = "About \(Amounts.format(month.netSpent, showPaise: false)) spent this month across \(month.count) payment messages. This is an estimate from SMS, not a bank balance."
        return .result(dialog: IntentDialog(stringLiteral: line))
    }
}

struct MsgIQShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AddMessageIntent(),
                    phrases: ["Add a message to \(.applicationName)", "Import a message into \(.applicationName)"],
                    shortTitle: "Add a message", systemImageName: "square.and.arrow.down")
        AppShortcut(intent: CheckMessageIntent(),
                    phrases: ["Check a message with \(.applicationName)", "Is this a scam \(.applicationName)"],
                    shortTitle: "Check for scams", systemImageName: "checkmark.shield")
        AppShortcut(intent: UpcomingRemindersIntent(),
                    phrases: ["Show my \(.applicationName) reminders", "What is coming up in \(.applicationName)"],
                    shortTitle: "Upcoming reminders", systemImageName: "bell.badge")
        AppShortcut(intent: MonthSpendIntent(),
                    phrases: ["Show my spending in \(.applicationName)", "How much did I spend \(.applicationName)"],
                    shortTitle: "This month's spending", systemImageName: "chart.pie")
    }
}
