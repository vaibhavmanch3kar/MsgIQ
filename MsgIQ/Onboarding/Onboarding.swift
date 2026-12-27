import SwiftUI
import UniformTypeIdentifiers
import MsgIQCore

struct OnboardingView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var page = 0
    @State private var showImport = false
    @State private var counts = StoreCounts()
    @State private var notificationsAsked = false

    private let lastPage = 7

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if page > 0 && page < lastPage {
                    Button { withAnimation { page -= 1 } } label: { Image(systemName: "chevron.left").font(.headline) }
                        .accessibilityLabel("Back")
                }
                Spacer()
                ProgressDots(count: lastPage + 1, index: page)
                Spacer()
                if page < lastPage - 1 {
                    Button("Skip") { withAnimation { page = lastPage - 1 } }.font(.subheadline)
                }
            }
            .padding(.horizontal, 20)
            .frame(height: 44)

            ScrollView {
                Group {
                    switch page {
                    case 0: welcome
                    case 1: language
                    case 2: privacy
                    case 3: howItWorks
                    case 4: filterSetup
                    case 5: notifications
                    case 6: bringMessages
                    default: ready
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 12)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: 10) {
                if let fraction = model.importFraction {
                    ProgressView(value: fraction) { Text("Sorting your messages…").font(.footnote) }
                        .accessibilityIdentifier("import-progress")
                }
                Button(page == lastPage ? "Start using MsgIQ" : L("Continue")) { advance() }
                    .buttonStyle(PrimaryButtonStyle())
                    .disabled(model.importFraction != nil)
                    .accessibilityIdentifier("onboarding-continue")
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .sheet(isPresented: $showImport, onDismiss: { Task { await loadCounts() } }) { ImportView() }
    }

    private func advance() {
        if page == lastPage {
            Haptics.success()
            settings.onboardingDone = true
            return
        }
        withAnimation { page += 1 }
        if page == lastPage { Task { await loadCounts() } }
    }

    private func loadCounts() async {
        if let c = try? await model.store.counts() { counts = c }
    }

    // MARK: Pages

    private var welcome: some View {
        VStack(spacing: 18) {
            BrandMark(size: 112).padding(.top, 24)
            Text(L("Welcome to MsgIQ")).font(.largeTitle.weight(.bold)).multilineTextAlignment(.center)
            Text(L("Smart Messages. Simplified Life.")).font(.title3).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            VStack(spacing: 12) {
                Bullet(symbol: "tray.2.fill", tint: Theme.accent, title: "A tidy inbox", text: "Personal, Transactions, Promotions and OTPs each get their own place.")
                Bullet(symbol: "bell.badge.fill", tint: Theme.amber, title: "Nothing missed", text: "Bills, tickets and appointments become reminders.")
                Bullet(symbol: "chart.pie.fill", tint: Theme.mint, title: "Money at a glance", text: "Spending and account activity, worked out from bank messages.")
                Bullet(symbol: "checkmark.shield.fill", tint: Theme.danger, title: "Scam warnings you can read", text: "MsgIQ explains why a message looks risky.")
            }
            .padding(.top, 8)
        }
    }

    private var language: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(symbol: "globe", title: L("Language"), text: "Choose the language for MsgIQ's menus. Messages are understood in English, Marathi, Hindi, Gujarati, Tamil and Telugu whichever you pick.")
            VStack(spacing: 0) {
                languageRow(code: "system", name: "Same as iPhone")
                ForEach(Strings.supported, id: \.code) { item in
                    Divider().padding(.leading, 16)
                    languageRow(code: item.code, name: item.name)
                }
            }
            .solidCard()
        }
    }

    private func languageRow(code: String, name: String) -> some View {
        Button { settings.language = code } label: {
            HStack {
                Text(name).foregroundStyle(.primary)
                Spacer()
                if settings.language == code { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(settings.language == code ? .isSelected : [])
    }

    private var privacy: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(symbol: "lock.shield.fill", title: L("Your messages stay on this iPhone"), text: "MsgIQ reads and sorts messages on the device itself.")
            Bullet(symbol: "iphone", tint: Theme.accent, title: "No MsgIQ server", text: "The app has no account, no sign-in and makes no network calls with your messages.")
            Bullet(symbol: "chart.bar.xaxis", tint: Theme.violet, title: "No ads, no tracking", text: "There is no advertising or analytics code in MsgIQ.")
            Bullet(symbol: "faceid", tint: Theme.mint, title: "Locked where it matters", text: "Finance and private conversations can sit behind Face ID.")
            Bullet(symbol: "externaldrive.fill.badge.checkmark", tint: Theme.amber, title: "Backups only you can open", text: "A backup is encrypted with a passphrase you choose before it leaves the app.")
        }
    }

    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(symbol: "iphone.gen3", title: "How MsgIQ works on this iPhone", text: "Apple decides what a messaging app may do, and it differs by region.")
            VStack(alignment: .leading, spacing: 8) {
                Label(model.mode.title, systemImage: model.mode == .fullCarrier ? "antenna.radiowaves.left.and.right" : "wand.and.stars")
                    .font(.headline)
                    .foregroundStyle(Theme.accent)
                Text(model.mode == .fullCarrier
                     ? "This iPhone has MsgIQ set as its carrier messaging app, so SMS, MMS and RCS can arrive here."
                     : "On this iPhone, texts stay in Apple's Messages app. iOS does not let any other app read them or the Messages history.")
                    .font(.subheadline)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .solidCard()
            .accessibilityIdentifier("mode-card")

            Text("What MsgIQ does here").font(.headline).padding(.top, 4)
            Bullet(symbol: "line.3.horizontal.decrease.circle.fill", tint: Theme.accent, title: "Sorts unknown senders in Messages", text: "Its SMS filter files texts from senders outside your contacts into Transactions, Promotions and Junk inside Apple's Messages app.")
            Bullet(symbol: "square.and.arrow.down.fill", tint: Theme.mint, title: "Organises what you bring in", text: "Copy a text in Messages and paste it here, or import a file. MsgIQ then sorts it, finds bills and payments, and checks it for scams.")
            Bullet(symbol: "paperplane.fill", tint: Theme.violet, title: "Sends with your approval", text: "Writing a message opens Apple's send sheet. You press Send.")
            if CarrierBridge.frameworkPresent && model.mode != .fullCarrier {
                Text("Apple allows a full replacement messaging app only for Apple accounts and devices in the European Union, and only for apps Apple has approved for it. MsgIQ switches to that mode by itself if this iPhone ever offers it.")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtle)
            }
        }
    }

    private var filterSetup: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(symbol: "line.3.horizontal.decrease.circle.fill", title: "Turn on the SMS filter", text: "This is the part of MsgIQ that works on new texts as they arrive in Apple's Messages app.")
            FilterSteps()
            Button("Open Settings") { openDestination(UIApplication.openSettingsURLString) }
                .buttonStyle(SecondaryButtonStyle())
            Text("The filter sees a text only for the moment it takes to sort it. It keeps nothing and sends nothing anywhere, including to MsgIQ itself. Texts from your contacts and iMessages never reach it.")
                .font(.footnote)
                .foregroundStyle(Theme.subtle)
        }
    }

    private var notifications: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(symbol: "bell.badge.fill", title: L("Notifications"), text: "MsgIQ can remind you before a bill is due, a train leaves or an appointment starts.")
            Button(notificationsAsked ? "Asked" : "Allow reminders") {
                Task {
                    _ = await Notifier.requestPermission()
                    notificationsAsked = true
                }
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(notificationsAsked)
            Text("You can change this at any time in Settings. MsgIQ never sends marketing notifications.")
                .font(.footnote)
                .foregroundStyle(Theme.subtle)
        }
    }

    private var bringMessages: some View {
        VStack(alignment: .leading, spacing: 14) {
            PageTitle(symbol: "square.and.arrow.down.fill", title: "Bring in your messages", text: "MsgIQ starts empty. Add messages now or later from the Messages tab.")
            Button {
                showImport = true
            } label: {
                Label("Paste, choose a file or restore a backup", systemImage: "tray.and.arrow.down.fill")
            }
            .buttonStyle(PrimaryButtonStyle())
            .accessibilityIdentifier("onboarding-import")
            Button {
                Task {
                    await model.addSampleData(count: 300)
                    await loadCounts()
                    withAnimation { page = lastPage }
                }
            } label: {
                Label("Try it with 300 made-up messages", systemImage: "sparkles")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(model.importFraction != nil)
            .accessibilityIdentifier("onboarding-sample")
            Text("Moving from SMS Organizer on Android? Back up there, export the messages as a file (CSV, JSON or the XML made by SMS Backup & Restore), put the file in the Files app on this iPhone and choose it here. Sample messages are invented and can be removed in Settings.")
                .font(.footnote)
                .foregroundStyle(Theme.subtle)
        }
    }

    private var ready: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle().fill(Theme.mint.opacity(0.15)).frame(width: 130, height: 130)
                Image(systemName: "checkmark.seal.fill").font(.system(size: 64)).foregroundStyle(Theme.mint)
            }
            .padding(.top, 20)
            .accessibilityHidden(true)
            Text(L("You're ready!")).font(.largeTitle.weight(.bold)).accessibilityIdentifier("ready-title")
            if counts.messages > 0 {
                Text("MsgIQ sorted \(counts.messages) messages.").foregroundStyle(Theme.subtle)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    CountTile(value: counts.personal, label: L("Personal"), symbol: Theme.symbol(for: .personal), tint: Theme.color(for: .personal))
                    CountTile(value: counts.transactions, label: L("Transactions"), symbol: Theme.symbol(for: .transaction), tint: Theme.color(for: .transaction))
                    CountTile(value: counts.promotions, label: L("Promotions"), symbol: Theme.symbol(for: .promotion), tint: Theme.color(for: .promotion))
                    CountTile(value: counts.otps, label: L("OTP"), symbol: Theme.symbol(for: .otp), tint: Theme.color(for: .otp))
                    CountTile(value: counts.reminders, label: L("Reminders"), symbol: "bell.fill", tint: Theme.amber)
                    CountTile(value: counts.suspicious, label: L("Suspicious"), symbol: "exclamationmark.shield.fill", tint: Theme.danger)
                }
            } else {
                Text("Your inbox is empty for now. Add messages from the Messages tab whenever you like.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.subtle)
            }
        }
    }
}

struct FilterSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Step(number: 1, text: "Open the Settings app, then Apps, then Messages.")
            Step(number: 2, text: "Tap Unknown & Spam.")
            Step(number: 3, text: "Under SMS Filtering, choose MsgIQ.")
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
    }
}

private struct Step: View {
    let number: Int
    let text: String
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)").font(.subheadline.weight(.bold)).frame(width: 26, height: 26).foregroundStyle(Theme.onTint).background(Theme.accent, in: Circle())
            Text(text).font(.subheadline)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct ProgressDots: View {
    let count: Int
    let index: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule().fill(i == index ? Theme.accent : Color(.systemFill)).frame(width: i == index ? 18 : 6, height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Step \(index + 1) of \(count)")
    }
}

private struct PageTitle: View {
    let symbol: String
    let title: String
    let text: String
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(Theme.brand).accessibilityHidden(true)
            Text(title).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
            Text(text).font(.body).foregroundStyle(Theme.subtle)
        }
        .padding(.top, 8)
    }
}

struct Bullet: View {
    let symbol: String
    let tint: Color
    let title: String
    let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(tint).frame(width: 34).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(Theme.subtle)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct CountTile: View {
    let value: Int
    let label: String
    let symbol: String
    let tint: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Image(systemName: symbol).foregroundStyle(tint)
            Text("\(value)").font(.title2.weight(.bold)).monospacedDigit()
            Text(label).font(.footnote).foregroundStyle(Theme.subtle)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .solidCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
    }
}

// MARK: - Import

struct ImportView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var sender = ""
    @State private var showFiles = false
    @State private var resultLines: [String] = []
    @State private var problem: String?
    @State private var pendingBackup: Data?
    @State private var passphrase = ""
    @State private var busy = false

    var body: some View {
        NavigationStack {
            Form {
                if !resultLines.isEmpty {
                    Section(header: SectionHeaderText("Done")) {
                        ForEach(resultLines, id: \.self) { Text($0) }
                    }
                    .accessibilityIdentifier("import-result")
                }
                if let problem {
                    Section { Label(problem, systemImage: "exclamationmark.triangle.fill").foregroundStyle(Theme.danger) }
                }
                if let fraction = model.importFraction {
                    Section { ProgressView(value: fraction) { Text("Sorting your messages…") } }
                }
                if pendingBackup != nil {
                    Section(header: SectionHeaderText("This is a MsgIQ backup")) {
                        SecureField("Backup passphrase", text: $passphrase).textContentType(.password)
                        Button("Restore") { restore() }.disabled(passphrase.count < 8 || busy)
                    }
                }
                Section {
                    TextField("Sender, for example VM-HDFCBK (optional)", text: $sender)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("import-sender")
                    TextEditor(text: $text)
                        .frame(minHeight: 130)
                        .accessibilityLabel("Message text")
                        .accessibilityIdentifier("import-text")
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in text = strings.joined(separator: "\n\n") }
                    }
                    Button("Add to MsgIQ") { importPasted() }
                        .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || busy)
                        .accessibilityIdentifier("import-add")
                } header: {
                    Text("Paste one or more messages").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("To paste several, leave a blank line between them. A line starting with \"From:\" names the sender of the message below it.").foregroundStyle(Theme.subtle)
                }
                Section {
                    Button { showFiles = true } label: { Label("Choose a file", systemImage: "doc.badge.plus") }
                        .disabled(busy)
                } header: {
                    Text("From a file").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("CSV, JSON, the XML made by SMS Backup & Restore, plain text, or a MsgIQ backup. The file is read on this iPhone and is not uploaded anywhere.").foregroundStyle(Theme.subtle)
                }
                Section(header: SectionHeaderText("Other ways")) {
                    Label("In Apple's Messages, touch and hold a text, tap Copy, then paste it here.", systemImage: "doc.on.clipboard")
                    Label("Ask Siri or Shortcuts: \"Add a message to MsgIQ\".", systemImage: "mic.fill")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.subtle)
            }
            .navigationTitle(L("Import messages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() }.accessibilityIdentifier("import-done") }
            }
            .fileImporter(isPresented: $showFiles, allowedContentTypes: [.commaSeparatedText, .json, .xml, .plainText, .text, .data]) { result in
                if case .success(let url) = result { importFile(url) }
            }
        }
    }

    private func show(_ outcome: ImportOutcome) {
        busy = false
        problem = nil
        switch outcome {
        case .imported(let s, let skipped):
            var lines = ["Added \(s.added) message\(s.added == 1 ? "" : "s")."]
            if s.duplicates > 0 { lines.append("\(s.duplicates) were already in MsgIQ.") }
            if skipped > 0 { lines.append("\(skipped) rows could not be read.") }
            lines.append("\(s.personal) personal, \(s.transactions) transactions, \(s.promotions) promotions, \(s.otps) OTPs.")
            if s.reminders > 0 { lines.append("\(s.reminders) reminders found.") }
            if s.suspicious > 0 { lines.append("\(s.suspicious) look suspicious. See the Protection tab.") }
            resultLines = lines
            text = ""
            Haptics.success()
        case .needsPassphrase(let data):
            pendingBackup = data
        case .nothingFound:
            problem = "No messages were found in that."
        case .failed(let why):
            problem = why
        }
    }

    private func importPasted() {
        busy = true
        let body = text
        let from = sender.trimmingCharacters(in: .whitespaces)
        Task { show(await model.importText(body, defaultSender: from, source: "manual")) }
    }

    private func importFile(_ url: URL) {
        busy = true
        Task { show(await model.importFile(url)) }
    }

    private func restore() {
        guard let data = pendingBackup else { return }
        busy = true
        let phrase = passphrase
        Task {
            do {
                let summary = try await model.restoreBackup(data, passphrase: phrase)
                pendingBackup = nil
                passphrase = ""
                show(.imported(summary, skipped: 0))
            } catch {
                busy = false
                problem = error.localizedDescription
            }
        }
    }
}
