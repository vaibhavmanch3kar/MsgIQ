import SwiftUI
import UniformTypeIdentifiers
import MsgIQCore

struct SettingsHome: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var showImport = false
    @State private var confirmErase = false
    @State private var counts = StoreCounts()

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink { CapabilityView() } label: {
                        HStack(spacing: 12) {
                            BrandMark(size: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(model.mode.title).font(.headline)
                                Text("What works on this iPhone").font(.footnote).foregroundStyle(Theme.subtle)
                            }
                        }
                    }
                    .accessibilityIdentifier("settings-capabilities")
                }
                Section {
                    NavigationLink { GeneralSettings() } label: { Label("General", systemImage: "gearshape") }
                    NavigationLink { LanguageSettings() } label: { Label(L("Language"), systemImage: "globe") }
                    Picker(selection: $settings.theme) {
                        ForEach(ThemeChoice.allCases) { Text($0.title).tag($0) }
                    } label: { Label("Theme", systemImage: "circle.lefthalf.filled") }
                    NavigationLink { SwipeSettings() } label: { Label("Swipe actions", systemImage: "hand.draw") }
                    NavigationLink { NotificationSettings() } label: { Label(L("Notifications"), systemImage: "bell.badge") }
                }
                Section {
                    NavigationLink { RuleSettings() } label: { Label("Message rules", systemImage: "list.bullet.rectangle") }
                    NavigationLink { BlockedSendersView() } label: { Label("Blocked senders", systemImage: "hand.raised") }
                    NavigationLink { FilterSetupView() } label: { Label("SMS filter", systemImage: "line.3.horizontal.decrease.circle") }
                }
                Section {
                    Button { openDefaultAppsSettings() } label: { Label("Default messaging app", systemImage: "message.badge") }
                        .accessibilityIdentifier("default-app-row")
                } footer: {
                    Text("Opens the Default Apps page in the Settings app. Choosing MsgIQ under Messaging makes \"send a message\" links open a new message here. Incoming texts still arrive in Apple's Messages: Apple passes them to another app only for people with an EU account on a device in the EU.")
                }
                Section {
                    NavigationLink { PrivacySettings() } label: { Label("Privacy and security", systemImage: "lock.shield") }
                    NavigationLink { BackupSettings() } label: { Label("Backup and restore", systemImage: "externaldrive") }
                    Button { showImport = true } label: { Label(L("Import messages"), systemImage: "square.and.arrow.down") }
                }
                Section {
                    LabeledContent("Messages in MsgIQ", value: "\(counts.messages)")
                    Button { Task { await model.addSampleData(count: 300); await load() } } label: { Label("Add 300 made-up messages", systemImage: "sparkles") }
                        .disabled(model.importFraction != nil)
                        .accessibilityIdentifier("settings-add-sample")
                    Button { Task { await model.removeSampleData(); await load() } } label: { Label("Remove made-up messages", systemImage: "sparkles.slash") }
                    Button(role: .destructive) { confirmErase = true } label: { Label("Erase everything in MsgIQ", systemImage: "trash") }
                } header: {
                    Text("Data").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("Made-up messages are invented by the app so you can try it. They contain no real person's details.").foregroundStyle(Theme.subtle)
                }
                Section {
                    NavigationLink { AboutView() } label: { Label("About MsgIQ", systemImage: "info.circle") }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(L("Settings"))
            .sheet(isPresented: $showImport, onDismiss: { Task { await load() } }) { ImportView() }
            .confirmationDialog("Erase everything?", isPresented: $confirmErase, titleVisibility: .visible) {
                Button("Erase all messages, reminders and finance data", role: .destructive) {
                    Task {
                        await model.eraseEverything()
                        await load()
                        model.say("Everything was erased")
                    }
                }
            } message: {
                Text("This removes every message, reminder, payment and draft from MsgIQ on this iPhone. It cannot be undone. Your texts in Apple's Messages app are not touched.")
            }
            .task(id: model.dataVersion) { await load() }
        }
    }

    private func load() async {
        if let c = try? await model.store.counts() { counts = c }
    }
}

// MARK: - Capability matrix

struct CapabilityView: View {
    @EnvironmentObject private var model: AppModel

    private func tint(_ s: FeatureStatus) -> Color {
        switch s {
        case .supportedTested: return Theme.mint
        case .pendingDevice: return Theme.amber
        case .userAssisted: return Theme.accent
        case .regionRestricted, .entitlementRestricted: return Theme.violet
        case .unsupportedByApple, .notImplemented: return .secondary
        }
    }

    var body: some View {
        List {
            Section {
                LabeledContent("Mode on this iPhone", value: model.mode.title)
                Text(model.mode == .fullCarrier
                     ? "MsgIQ is this iPhone's carrier messaging app."
                     : "Texts stay in Apple's Messages app. MsgIQ organises what you bring in, sorts unknown senders through its SMS filter, and sends through Apple's message sheet.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.subtle)
            } footer: {
                Text("\"Supported and tested\" means covered by MsgIQ's automated tests. \"Pending physical-device testing\" means built, but not yet checked on a real iPhone. Full Carrier Messaging has never been run: it needs an entitlement from Apple and an EU account and device.").foregroundStyle(Theme.subtle)
            }
            Section(header: SectionHeaderText("Features")) {
                ForEach(CapabilityMatrix.rows) { row in
                    let status = model.mode == .fullCarrier ? row.fullCarrier : row.smartAssistant
                    VStack(alignment: .leading, spacing: 4) {
                        Text(row.name).font(.subheadline.weight(.medium))
                        Text(status.rawValue).font(.caption.weight(.semibold)).foregroundStyle(tint(status))
                        if !row.note.isEmpty { Text(row.note).font(.caption).foregroundStyle(Theme.subtle) }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .navigationTitle("What works here")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - General

struct GeneralSettings: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var newReply = ""

    var body: some View {
        Form {
            Section {
                TextField("Signature", text: $settings.signature, axis: .vertical).lineLimit(1...3)
            } header: {
                Text("Signature").foregroundStyle(Theme.subtle)
            } footer: {
                Text("Added to the end of messages you write, if you leave the switch on while writing.").foregroundStyle(Theme.subtle)
            }
            Section {
                Picker("Default folder", selection: $settings.defaultFolder) {
                    ForEach(MessageCategory.allCases, id: \.self) { Text(Theme.title(for: $0)).tag($0) }
                }
                Picker("Text size", selection: $settings.fontStep) {
                    Text("Small").tag(0)
                    Text("Same as iPhone").tag(1)
                    Text("Large").tag(2)
                    Text("Extra large").tag(3)
                }
                Toggle("24-hour time", isOn: $settings.use24Hour)
            }
            Section {
                Toggle("Show quick replies", isOn: $settings.showQuickReplies)
                ForEach(settings.quickReplies, id: \.self) { Text($0) }
                    .onDelete { settings.quickReplies.remove(atOffsets: $0) }
                    .onMove { settings.quickReplies.move(fromOffsets: $0, toOffset: $1) }
                HStack {
                    TextField("New quick reply", text: $newReply)
                    Button("Add") {
                        let r = newReply.trimmingCharacters(in: .whitespaces)
                        if !r.isEmpty && !settings.quickReplies.contains(r) { settings.quickReplies.append(r) }
                        newReply = ""
                    }
                    .disabled(newReply.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                Button("Restore the standard replies") { settings.quickReplies = QuickReplies.defaults }
            } header: {
                Text("Quick replies").foregroundStyle(Theme.subtle)
            }
            Section {
                Toggle("Use Apple Intelligence for summaries", isOn: $settings.useAppleIntelligence)
                    .disabled(!Summarizer.appleIntelligenceAvailable)
            } footer: {
                Text(Summarizer.appleIntelligenceAvailable
                     ? "Summaries are written by Apple's on-device model. Nothing leaves this iPhone. With the switch off, MsgIQ uses its own built-in rules."
                     : "Apple Intelligence is not available on this iPhone, so MsgIQ uses its own built-in rules for summaries.")
            }
        }
        .navigationTitle("General")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
    }
}

struct LanguageSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        List {
            Section {
                row("system", "Same as iPhone")
                ForEach(Strings.supported, id: \.code) { row($0.code, $0.name) }
            } footer: {
                Text("This changes MsgIQ's main menus and labels. Some detailed screens stay in English for now. The Gujarati, Tamil and Telugu wording has not yet been reviewed by a native speaker. To translate a message, touch and hold it and choose Translate: that uses Apple's on-device translation.").foregroundStyle(Theme.subtle)
            }
        }
        .navigationTitle(L("Language"))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ code: String, _ name: String) -> some View {
        Button { settings.language = code } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if settings.language == code { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
        }
        .accessibilityIdentifier("language-\(code)")
    }
}

struct SwipeSettings: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        Form {
            Section {
                Picker("Swipe left", selection: $settings.leftSwipe) {
                    ForEach(SwipeAction.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                Picker("Swipe right", selection: $settings.rightSwipe) {
                    ForEach(SwipeAction.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
            } footer: {
                Text("Applies to conversations in the Messages tab.").foregroundStyle(Theme.subtle)
            }
        }
        .navigationTitle("Swipe actions")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NotificationSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var allowed: Bool?

    var body: some View {
        Form {
            if allowed == false {
                Section {
                    Label("Notifications are switched off for MsgIQ in the Settings app.", systemImage: "bell.slash").foregroundStyle(Theme.amber)
                    Button("Allow notifications") {
                        Task {
                            if await Notifier.requestPermission() { allowed = true } else { openDestination(UIApplication.openSettingsURLString) }
                        }
                    }
                }
            }
            Section {
                Toggle("Reminders", isOn: $settings.notifyReminders)
                Picker("Remind me", selection: $settings.reminderLeadMinutes) {
                    Text("At the time").tag(0)
                    Text("30 minutes before").tag(30)
                    Text("2 hours before").tag(120)
                    Text("1 day before").tag(1440)
                }
                Toggle("Messages to send later", isOn: $settings.notifyScheduled)
            } footer: {
                Text("MsgIQ cannot notify you about new texts in Smart Assistant mode, because iOS delivers those to Apple's Messages app. Its notifications are for reminders it has found and messages you asked to be reminded to send.").foregroundStyle(Theme.subtle)
            }
        }
        .navigationTitle(L("Notifications"))
        .navigationBarTitleDisplayMode(.inline)
        .task { allowed = await Notifier.isAuthorized() }
        .onChange(of: settings.notifyReminders) { _, _ in Task { await model.refreshDerived() } }
        .onChange(of: settings.reminderLeadMinutes) { _, _ in Task { await model.refreshDerived() } }
    }
}

// MARK: - Rules

struct RuleSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var editing: UserRule?

    private func label(_ days: Int?) -> String {
        guard let days else { return "Never" }
        return days == 1 ? "After 1 day" : "After \(days) days"
    }

    private func retentionPicker(_ title: String, _ value: Binding<Int?>) -> some View {
        Picker(title, selection: value) {
            ForEach(RetentionPolicy.choices, id: \.self) { Text(label($0)).tag($0) }
        }
    }

    private func describe(_ r: UserRule) -> String {
        let field = r.field == .sender ? "Sender" : "Message"
        let match: String
        switch r.match {
        case .contains: match = "contains"
        case .equals: match = "is exactly"
        case .startsWith: match = "starts with"
        case .regex: match = "matches pattern"
        }
        return "\(field) \(match) \"\(r.pattern)\""
    }

    private func actionTitle(_ a: UserRule.Action) -> String {
        switch a {
        case .personal: return "File under Personal"
        case .transaction: return "File under Transactions"
        case .promotion: return "File under Promotions"
        case .otp: return "File under OTP"
        case .block: return "Block"
        }
    }

    var body: some View {
        List {
            Section {
                retentionPicker("Delete older OTPs", $settings.retention.otpDays)
                retentionPicker("Delete older promotions", $settings.retention.promotionDays)
                retentionPicker("Delete older blocked messages", $settings.retention.blockedDays)
            } header: {
                Text("Clean-up").foregroundStyle(Theme.subtle)
            } footer: {
                Text("Clean-up runs when you open MsgIQ. Starred messages are never deleted by it.").foregroundStyle(Theme.subtle)
            }
            Section {
                ForEach(settings.rules) { rule in
                    Button { editing = rule } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(describe(rule)).foregroundStyle(.primary)
                            Text(actionTitle(rule.action) + (rule.isEnabled ? "" : " (off)")).font(.footnote).foregroundStyle(Theme.subtle)
                        }
                    }
                }
                .onDelete { settings.rules.remove(atOffsets: $0) }
                .onMove { settings.rules.move(fromOffsets: $0, toOffset: $1) }
                Button { editing = UserRule(field: .sender, match: .contains, pattern: "", action: .promotion) } label: { Label("Add a rule", systemImage: "plus") }
                    .accessibilityIdentifier("add-rule")
            } header: {
                Text("Your rules").foregroundStyle(Theme.subtle)
            } footer: {
                Text("Rules are checked from the top, before MsgIQ's own sorting. They apply to new messages you add, and the SMS filter follows them too.").foregroundStyle(Theme.subtle)
            }
            if !settings.learnedSenders.isEmpty {
                Section {
                    ForEach(settings.learnedSenders.keys.sorted(), id: \.self) { key in
                        LabeledContent(key, value: Theme.title(for: settings.learnedSenders[key] ?? .personal))
                    }
                    .onDelete { offsets in
                        let keys = settings.learnedSenders.keys.sorted()
                        for i in offsets { settings.learnedSenders[keys[i]] = nil }
                    }
                } header: {
                    Text("Senders you have re-filed").foregroundStyle(Theme.subtle)
                }
            }
        }
        .navigationTitle("Message rules")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { EditButton() }
        .sheet(item: $editing) { rule in
            RuleEditor(rule: rule) { saved in
                if let i = settings.rules.firstIndex(where: { $0.id == saved.id }) { settings.rules[i] = saved } else { settings.rules.append(saved) }
            }
        }
    }
}

struct RuleEditor: View {
    @Environment(\.dismiss) private var dismiss
    @State var rule: UserRule
    let save: (UserRule) -> Void

    private var patternProblem: String? {
        guard rule.match == .regex, !rule.pattern.isEmpty else { return nil }
        return (try? NSRegularExpression(pattern: rule.pattern)) == nil ? "That pattern is not valid." : nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(header: SectionHeaderText("When")) {
                    Picker("Look at", selection: $rule.field) {
                        Text("Sender").tag(UserRule.Field.sender)
                        Text("Message text").tag(UserRule.Field.body)
                    }
                    Picker("That", selection: $rule.match) {
                        Text("Contains").tag(UserRule.Match.contains)
                        Text("Is exactly").tag(UserRule.Match.equals)
                        Text("Starts with").tag(UserRule.Match.startsWith)
                        Text("Matches a pattern (regex)").tag(UserRule.Match.regex)
                    }
                    TextField("Text to look for", text: $rule.pattern)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("rule-pattern")
                    if let patternProblem { Text(patternProblem).font(.footnote).foregroundStyle(Theme.danger) }
                }
                Section(header: SectionHeaderText("Then")) {
                    Picker("Do this", selection: $rule.action) {
                        Text("File under Personal").tag(UserRule.Action.personal)
                        Text("File under Transactions").tag(UserRule.Action.transaction)
                        Text("File under Promotions").tag(UserRule.Action.promotion)
                        Text("File under OTP").tag(UserRule.Action.otp)
                        Text("Block").tag(UserRule.Action.block)
                    }
                    Toggle("Rule is on", isOn: $rule.isEnabled)
                }
            }
            .navigationTitle("Rule")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Save")) {
                        save(rule)
                        dismiss()
                    }
                    .disabled(rule.pattern.trimmingCharacters(in: .whitespaces).isEmpty || patternProblem != nil)
                    .accessibilityIdentifier("rule-save")
                }
            }
        }
    }
}

// MARK: - Privacy, backup, about

struct PrivacySettings: View {
    @EnvironmentObject private var settings: AppSettings
    @State private var problem = false

    var body: some View {
        Form {
            Section {
                Toggle("Lock Finance with \(Biometrics.kindName)", isOn: Binding(get: { settings.financeLock }, set: { wanted in
                    if wanted {
                        settings.financeLock = true
                    } else {
                        // Turning the lock off needs the same unlock it protects.
                        Task {
                            let outcome = await Biometrics.unlock(reason: "Turn off the Finance lock")
                            if outcome == .failed { problem = true } else { settings.financeLock = false }
                        }
                    }
                }))
                Toggle("Show balances", isOn: $settings.showBalance)
            } header: {
                Text("Finance").foregroundStyle(Theme.subtle)
            } footer: {
                Text("Private conversations always need \(Biometrics.kindName). When Finance is locked, the spending widget hides amounts.").foregroundStyle(Theme.subtle)
            }
            Section(header: SectionHeaderText("How MsgIQ handles your data")) {
                Label("Messages are stored only in MsgIQ's private space on this iPhone, protected by iOS file encryption while the phone is locked.", systemImage: "iphone")
                Label("MsgIQ has no server and no account. It does not upload messages, and it contains no advertising or analytics code.", systemImage: "icloud.slash")
                Label("Sorting, scam checks, summaries and translation all run on the device.", systemImage: "cpu")
                Label("Only filter rules and a small widget summary are shared with MsgIQ's own filter and widgets. Message text is never placed there.", systemImage: "square.stack.3d.up")
                Label("An OTP you copy is cleared from the clipboard after 2 minutes and is not shared with your other devices.", systemImage: "doc.on.clipboard")
            }
            .font(.subheadline)
        }
        .navigationTitle("Privacy and security")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Could not confirm it is you", isPresented: $problem) { Button("OK") {} }
    }
}

struct BackupSettings: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var passphrase = ""
    @State private var again = ""
    @State private var remember = false
    @State private var working = false
    @State private var file: ShareFile?
    @State private var problem: String?
    @State private var showRestore = false

    private var saved: String? { Keychain.get(account: "passphrase") }
    private var ready: Bool { passphrase.count >= 8 && passphrase == again }

    var body: some View {
        Form {
            Section {
                if let last = settings.lastBackup {
                    LabeledContent("Last backup made", value: settings.fullDate(last))
                } else {
                    Text("No backup made yet").foregroundStyle(Theme.subtle)
                }
            }
            Section {
                SecureField("Passphrase (8 characters or more)", text: $passphrase).textContentType(.newPassword)
                SecureField("Type it again", text: $again).textContentType(.newPassword)
                Toggle("Remember it on this iPhone", isOn: $remember)
                if saved != nil {
                    Button("Use the remembered passphrase") {
                        passphrase = saved ?? ""
                        again = passphrase
                    }
                    Button("Forget the remembered passphrase", role: .destructive) {
                        Keychain.remove(account: "passphrase")
                        passphrase = ""
                        again = ""
                    }
                }
                Button {
                    make()
                } label: {
                    if working { ProgressView() } else { Label("Make a backup file", systemImage: "lock.doc") }
                }
                .disabled(!ready || working)
                .accessibilityIdentifier("backup-make")
            } header: {
                Text("Back up").foregroundStyle(Theme.subtle)
            } footer: {
                Text("The backup holds your messages, reminders and rules, encrypted with AES-256 using this passphrase. Save it to iCloud Drive or anywhere in Files. Without the passphrase nobody can open it, including you: MsgIQ cannot recover it.").foregroundStyle(Theme.subtle)
            }
            if let problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger) }
            }
            Section {
                Button { showRestore = true } label: { Label("Restore from a backup file", systemImage: "arrow.counterclockwise") }
            } footer: {
                Text("Restoring adds the backup's messages to what is already here. Nothing is removed, and duplicates are skipped.").foregroundStyle(Theme.subtle)
            }
        }
        .navigationTitle("Backup and restore")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $file) { ShareSheet(items: [$0.url]) }
        .sheet(isPresented: $showRestore) { ImportView() }
    }

    private func make() {
        working = true
        problem = nil
        let phrase = passphrase
        Task {
            do {
                let url = try await model.makeBackupFile(passphrase: phrase)
                if remember { Keychain.set(phrase, account: "passphrase") }
                file = ShareFile(url: url)
                Haptics.success()
            } catch {
                problem = error.localizedDescription
            }
            working = false
        }
    }
}

struct AboutView: View {
    private var version: String {
        let info = Bundle.main.infoDictionary
        return "\(info?["CFBundleShortVersionString"] as? String ?? "1.0") (\(info?["CFBundleVersion"] as? String ?? "1"))"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    BrandMark(size: 84)
                    Text("MsgIQ").font(.title2.weight(.bold))
                    Text(L("Smart Messages. Simplified Life.")).font(.subheadline).foregroundStyle(Theme.subtle)
                    Text("Version \(version)").font(.footnote).foregroundStyle(Theme.subtle)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
            }
            Section {
                Text("MsgIQ is an independent app. It is not made by, connected to or endorsed by Microsoft or Apple, and it is not a copy of any other messaging app.")
                Text("Scam warnings, reminders and finance figures are worked out from message text. They can be wrong. Check anything important with the bank or organisation itself.")
            }
            .font(.subheadline)
        }
        .navigationTitle("About MsgIQ")
        .navigationBarTitleDisplayMode(.inline)
    }
}
