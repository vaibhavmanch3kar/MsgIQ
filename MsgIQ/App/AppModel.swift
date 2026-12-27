import Foundation
import SwiftUI
import SwiftData
import WidgetKit
import UserNotifications
import MsgIQCore

enum AppTab: String, Hashable {
    case messages, reminders, finance, protection, settings
}

struct ComposeSeed: Identifiable, Equatable {
    let id = UUID()
    var recipients = ""
    var body = ""
    var draftID: String?
}

enum ImportOutcome {
    case imported(IngestSummary, skipped: Int)
    case needsPassphrase(Data)
    case nothingFound
    case failed(String)
}

/// The one object the screens share: the database, the settings and the few
/// actions that touch more than one of them.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    let isUITest: Bool
    let container: ModelContainer
    let store: Store
    let settings: AppSettings

    @Published var mode: MessagingMode = .smartAssistant
    @Published var tab: AppTab = .messages
    @Published var importFraction: Double?
    @Published var lastImport: IngestSummary?
    @Published var compose: ComposeSeed?
    @Published var toast: String?
    /// Goes up whenever background work changed totals the screens show.
    @Published var dataVersion = 0

    private var importActive = false
    private var carrierTask: Task<Void, Never>?
    private let notificationDelegate = NotificationDelegate()

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        isUITest = arguments.contains("-uiTest")
        let underUnitTests = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
        container = Persistence.makeContainer(inMemory: isUITest || underUnitTests)
        store = Store(modelContainer: container)
        if isUITest || underUnitTests {
            let suite = "com.nirvaish.msgiq.testing"
            UserDefaults().removePersistentDomain(forName: suite)
            settings = AppSettings(defaults: UserDefaults(suiteName: suite) ?? .standard, mirrorsToFilter: false)
            settings.financeLock = false
            settings.onboardingDone = !arguments.contains("-uiTestOnboarding")
            if let i = arguments.firstIndex(of: "-uiTestLanguage"), i + 1 < arguments.count { settings.language = arguments[i + 1] }
        } else {
            settings = AppSettings()
        }
        UNUserNotificationCenter.current().delegate = notificationDelegate
        Notifier.registerCategories()
        refreshMode()
        if isUITest, let i = arguments.firstIndex(of: "-uiTestSeed"), i + 1 < arguments.count, let count = Int(arguments[i + 1]) {
            Task { await self.addSampleData(count: count) }
        }
    }

    // MARK: Mode

    func refreshMode() {
        mode = CarrierBridge.isConfigured ? .fullCarrier : .smartAssistant
        guard mode == .fullCarrier, carrierTask == nil else { return }
        carrierTask = Task.detached { [weak self] in
            await CarrierBridge.listenForSMS { message in
                await self?.receive(message)
            }
        }
    }

    private func receive(_ message: IncomingMessage) async {
        var options = settings.ingestOptions(source: "carrier")
        options.unreadWindowDays = 3650
        _ = try? await store.ingest([IngestItem(message, isRead: false)], options: options)
        await refreshDerived()
    }

    // MARK: Import

    @discardableResult
    func importMessages(_ messages: [IncomingMessage], source: String, isRead: Bool? = nil) async -> IngestSummary? {
        guard !messages.isEmpty else { return nil }
        importActive = true
        importFraction = 0
        let options = settings.ingestOptions(source: source)
        let items = messages.map { IngestItem($0, isRead: isRead) }
        let summary = try? await store.ingest(items, options: options) { done, total in
            Task { @MainActor in
                let model = AppModel.shared
                if model.importActive { model.importFraction = Double(done) / Double(max(1, total)) }
            }
        }
        importActive = false
        importFraction = nil
        lastImport = summary
        // Widgets, notifications and search catch up on their own. The caller
        // must not wait for them: a slow system service would otherwise leave
        // the import screen stuck after the messages are already saved.
        dataVersion += 1
        Task { await refreshDerived() }
        return summary
    }

    func importText(_ text: String, defaultSender: String, source: String = "import") async -> ImportOutcome {
        let now = Date()
        let parsed = await Task.detached(priority: .userInitiated) { MessageImporter.parse(text: text, defaultSender: defaultSender, now: now) }.value
        guard !parsed.messages.isEmpty else { return .nothingFound }
        guard let summary = await importMessages(parsed.messages, source: source) else { return .failed("The messages could not be saved.") }
        return .imported(summary, skipped: parsed.skipped)
    }

    func importFile(_ url: URL) async -> ImportOutcome {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let loaded = await Task.detached(priority: .userInitiated) { try? Data(contentsOf: url, options: .mappedIfSafe) }.value
        guard let data = loaded else { return .failed("That file could not be opened.") }
        if data.count > 400_000_000 { return .failed("That file is larger than 400 MB.") }
        if data.prefix(BackupCrypto.magic.count) == BackupCrypto.magic { return .needsPassphrase(data) }
        let text = String(decoding: data, as: UTF8.self)
        return await importText(text, defaultSender: "")
    }

    func addSampleData(count: Int) async {
        let now = Date()
        let data = await Task.detached(priority: .userInitiated) { SyntheticDataset.generate(count: count, seed: 2026, now: now).map(\.message) }.value
        await importMessages(data, source: "sample")
    }

    func removeSampleData() async {
        try? await store.removeSampleData()
        await refreshDerived()
    }

    func eraseEverything() async {
        try? await store.eraseEverything()
        Spotlight.clear()
        await refreshDerived()
    }

    // MARK: Derived data

    /// Brings widgets, notifications and iPhone search in line with the database.
    func refreshDerived() async {
        let now = Date()
        if let snapshot = try? await store.widgetSnapshot(now: now, calendar: .current, hideAmounts: settings.financeLock) {
            snapshot.save()
            WidgetCenter.shared.reloadAllTimelines()
        }
        if let upcoming = try? await store.upcomingReminders(now: now, limit: 60) {
            dataVersion += 1
            if !isUITest { Spotlight.index(upcoming) }
            await Notifier.reschedule(upcoming, leadMinutes: settings.reminderLeadMinutes, enabled: settings.notifyReminders, now: now)
        } else {
            dataVersion += 1
        }
    }

    func runHousekeeping() async {
        guard settings.retention != RetentionPolicy() else { return }
        _ = try? await store.applyRetention(settings.retention, now: Date())
    }

    // MARK: Senders

    func setBlocked(senderKey: String, blocked: Bool) {
        if blocked { settings.blockedSenders.insert(senderKey) } else { settings.blockedSenders.remove(senderKey) }
        DB.setBlocked(senderKey: senderKey, blocked: blocked, in: container.mainContext)
    }

    /// Remembers that this sender's messages belong under `category` from now on.
    func learn(senderKey: String, category: MessageCategory) {
        settings.learnedSenders[senderKey] = category
    }

    // MARK: Reminders

    func setDone(_ reminder: ReminderRecord, _ done: Bool) {
        reminder.isDone = done
        reminder.doneAt = done ? Date() : nil
        try? container.mainContext.save()
        Task { await refreshDerived() }
    }

    func snooze(_ reminder: ReminderRecord, until date: Date) {
        reminder.due = date
        reminder.hasTime = true
        reminder.isDone = false
        try? container.mainContext.save()
        Task { await refreshDerived() }
    }

    fileprivate func handleNotification(reminderID: String?, draftID: String?, action: String) {
        let ctx = container.mainContext
        if let id = reminderID {
            var d = FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.id == id })
            d.fetchLimit = 1
            if let reminder = try? ctx.fetch(d).first {
                if action == Notifier.doneAction {
                    setDone(reminder, true)
                    return
                }
                if action == Notifier.snoozeAction {
                    snooze(reminder, until: Date().addingTimeInterval(3600))
                    return
                }
            }
            tab = .reminders
        } else if let id = draftID {
            var d = FetchDescriptor<DraftRecord>(predicate: #Predicate { $0.id == id })
            d.fetchLimit = 1
            if let draft = try? ctx.fetch(d).first {
                tab = .messages
                compose = ComposeSeed(recipients: draft.recipients, body: draft.body, draftID: draft.id)
            }
        }
    }

    // MARK: Backup

    func makeBackupFile(passphrase: String) async throws -> URL {
        let file = try await store.makeBackup(settings: settings.exportPortable())
        let sealed = try await Task.detached(priority: .userInitiated) {
            try BackupCrypto.seal(try JSONEncoder().encode(file), passphrase: passphrase)
        }.value
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmm"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MsgIQ-Backup-\(f.string(from: Date())).msgiqbackup")
        try sealed.write(to: url, options: [.atomic, .completeFileProtection])
        settings.lastBackup = Date()
        return url
    }

    func restoreBackup(_ data: Data, passphrase: String) async throws -> IngestSummary {
        let file = try await Task.detached(priority: .userInitiated) {
            try JSONDecoder().decode(BackupFile.self, from: try BackupCrypto.open(data, passphrase: passphrase))
        }.value
        settings.importPortable(file.settings)
        importActive = true
        importFraction = 0
        defer {
            importActive = false
            importFraction = nil
        }
        let summary = try await store.restore(file, options: settings.ingestOptions(source: "import")) { done, total in
            Task { @MainActor in
                let model = AppModel.shared
                if model.importActive { model.importFraction = Double(done) / Double(max(1, total)) }
            }
        }
        lastImport = summary
        // Widgets, notifications and search catch up on their own. The caller
        // must not wait for them: a slow system service would otherwise leave
        // the import screen stuck after the messages are already saved.
        dataVersion += 1
        Task { await refreshDerived() }
        return summary
    }

    func say(_ message: String) {
        toast = message
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if self.toast == message { self.toast = nil }
        }
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let reminderID = info["reminder"] as? String
        let draftID = info["draft"] as? String
        let action = response.actionIdentifier
        await MainActor.run {
            AppModel.shared.handleNotification(reminderID: reminderID, draftID: draftID, action: action)
        }
    }
}
