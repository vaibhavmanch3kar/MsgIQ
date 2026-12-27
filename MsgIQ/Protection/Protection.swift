import SwiftUI
import SwiftData
import MsgIQCore

struct ProtectionHome: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Query private var risky: [MessageRecord]
    @State private var checkText = ""
    @State private var checkSender = ""
    @State private var verdict: Analysis?
    @State private var linkText = ""
    @State private var linkFinding: URLFinding?

    init() {
        var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.risk >= 2 }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 50
        _risky = Query(d)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: risky.isEmpty ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(risky.isEmpty ? Theme.mint : Theme.danger)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(risky.isEmpty ? "Nothing suspicious found" : "\(risky.count) suspicious message\(risky.count == 1 ? "" : "s")")
                                .font(.headline)
                            Text("Fraud Shield looks for warning signs in the messages you have added to MsgIQ.")
                                .font(.footnote)
                                .foregroundStyle(Theme.subtle)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("protection-status")
                } footer: {
                    Text("Fraud Shield gives warnings, not guarantees. It can miss a scam and it can flag a genuine message. Never share an OTP, PIN, CVV or password with anyone.").foregroundStyle(Theme.subtle)
                }

                Section {
                    TextField("Sender (optional)", text: $checkSender)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                    TextEditor(text: $checkText)
                        .frame(minHeight: 90)
                        .accessibilityLabel("Message to check")
                        .accessibilityIdentifier("check-text")
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in checkText = strings.joined(separator: "\n") }
                    }
                    Button("Check this message") {
                        guard !checkText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
                        let sender = checkSender.trimmingCharacters(in: .whitespaces)
                        verdict = MessageAnalyzer(context: settings.analysisContext)
                            .analyze(IncomingMessage(sender: sender.isEmpty ? "Unknown" : sender, body: checkText, date: Date(), direction: .incoming))
                        Haptics.tap()
                    }
                    .accessibilityIdentifier("check-button")
                    if let v = verdict { VerdictView(analysis: v) }
                } header: {
                    Text("Check a message").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("Checked on this iPhone. The text is not saved and not sent anywhere.").foregroundStyle(Theme.subtle)
                }

                Section {
                    TextField("Paste a link", text: $linkText)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .accessibilityIdentifier("link-text")
                    Button("Check this link") {
                        guard !linkText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
                        linkFinding = FraudShield.inspect(url: linkText.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                    if let f = linkFinding {
                        VStack(alignment: .leading, spacing: 5) {
                            LabeledContent("Website", value: f.registeredDomain.isEmpty ? f.host : f.registeredDomain)
                            if f.isOfficial {
                                Label("Matches a known official address", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.mint)
                            }
                            if f.issues.isEmpty {
                                Text(f.isOfficial ? "No warning signs in the address." : "No warning signs in the address itself. That alone does not make the site safe.")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.subtle)
                            }
                            ForEach(f.issues, id: \.self) { Label($0, systemImage: "exclamationmark.triangle.fill").font(.subheadline).foregroundStyle(Theme.amber) }
                        }
                    }
                } header: {
                    Text("Check a link").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("MsgIQ reads the address only. It does not open the link or look the site up online.").foregroundStyle(Theme.subtle)
                }

                if !risky.isEmpty {
                    Section(header: SectionHeaderText("Suspicious messages")) {
                        ForEach(risky) { m in
                            NavigationLink { ThreadView(threadKey: m.threadKey) } label: { MessageRow(message: m) }
                        }
                    }
                }

                Section {
                    NavigationLink { FilterSetupView() } label: { Label("SMS filter in Apple's Messages", systemImage: "line.3.horizontal.decrease.circle") }
                    NavigationLink { BlockedSendersView() } label: {
                        Label("Blocked senders", systemImage: "hand.raised")
                            .badge(settings.blockedSenders.count)
                    }
                } header: {
                    Text("Controls").foregroundStyle(Theme.subtle)
                }

                Section {
                    ForEach([OfficialDestinations.reportCyberFraud, OfficialDestinations.cyberHelpline, OfficialDestinations.reportSpamTelecom]) { d in
                        Button { openDestination(d.url) } label: { Label(d.title, systemImage: d.url.hasPrefix("tel:") ? "phone.fill" : "arrow.up.right.square") }
                    }
                } header: {
                    Text("Report a scam (India)").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("These open the Government of India's own services. If money has left your account, call 1930 and your bank straight away.").foregroundStyle(Theme.subtle)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle(L("Protection"))
        }
    }
}

struct VerdictView: View {
    let analysis: Analysis

    var body: some View {
        let f = analysis.fraud
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: f.level.rawValue >= 2 ? "exclamationmark.shield.fill" : "shield.lefthalf.filled")
                    .foregroundStyle(Theme.color(for: f.level.rawValue))
                Text(f.level.rawValue == 0 ? "No warning signs found" : f.level.displayName).font(.headline)
                Spacer()
                Text("\(f.score) / 100").font(.subheadline).monospacedDigit().foregroundStyle(Theme.subtle)
            }
            ForEach(f.reasons, id: \.code) { r in
                Label(r.explanation, systemImage: "exclamationmark.circle").font(.subheadline)
            }
            ForEach(f.urls, id: \.url) { u in
                ForEach(u.issues, id: \.self) { issue in
                    Label("\(u.host): \(issue)", systemImage: "link").font(.footnote).foregroundStyle(Theme.subtle)
                }
            }
            Text("MsgIQ would file this under \(Theme.title(for: analysis.category)).").font(.footnote).foregroundStyle(Theme.subtle)
            if f.level.rawValue == 0 {
                Text("This does not prove the message is genuine. If it asks for money, a code or personal details, check with the organisation using a number you already trust.")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtle)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("verdict")
    }
}

struct FilterSetupView: View {
    @EnvironmentObject private var settings: AppSettings

    var body: some View {
        List {
            Section {
                Text("MsgIQ includes an SMS filter. Once you switch it on, texts from senders who are not in your contacts are sorted into Transactions, Promotions and Junk inside Apple's Messages app.")
            }
            Section(header: SectionHeaderText("Turn it on")) {
                FilterSteps().listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                Button("Open Settings") { openDestination(UIApplication.openSettingsURLString) }
            }
            Section(header: SectionHeaderText("What the filter can and cannot do")) {
                Label("It sees a text only while sorting it, and keeps nothing.", systemImage: "eye.slash")
                Label("It cannot pass the text to MsgIQ or to any server. Apple blocks that, and MsgIQ does not try.", systemImage: "lock")
                Label("It never sees iMessages or texts from your contacts.", systemImage: "person.crop.circle.badge.checkmark")
                Label("It follows your blocked senders, your rules and the senders you have re-filed (\(settings.blockedSenders.count) blocked, \(settings.rules.count) rules, \(settings.learnedSenders.count) learned).", systemImage: "slider.horizontal.3")
            }
            .font(.subheadline)
            Section {
                Text("Has this been checked? The filter's sorting logic is the same engine tested in MsgIQ's automated tests. Whether iOS calls it correctly can only be confirmed on a real iPhone with a SIM, and that check has not been done yet for this build.")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtle)
            }
        }
        .navigationTitle("SMS filter")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BlockedSendersView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @State private var adding = ""

    private func label(_ key: String) -> String {
        if let i = key.firstIndex(of: ":") { return String(key[key.index(after: i)...]).uppercased() }
        return key
    }

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Number or sender name", text: $adding)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                    Button("Block") {
                        let key = SenderAnalyzer.analyze(adding).key
                        model.setBlocked(senderKey: key, blocked: true)
                        adding = ""
                    }
                    .disabled(adding.trimmingCharacters(in: .whitespaces).count < 3)
                }
            } footer: {
                Text("Blocked senders are kept out of your MsgIQ inbox, and the SMS filter marks their texts as junk in Apple's Messages app. To stop calls and texts completely, also block the number in the Phone or Messages app.").foregroundStyle(Theme.subtle)
            }
            Section {
                if settings.blockedSenders.isEmpty {
                    Text("No blocked senders").foregroundStyle(Theme.subtle)
                }
                ForEach(settings.blockedSenders.sorted(), id: \.self) { key in
                    HStack {
                        Text(label(key))
                        Spacer()
                        Button("Unblock") { model.setBlocked(senderKey: key, blocked: false) }.buttonStyle(.borderless)
                    }
                }
            }
        }
        .navigationTitle(L("Blocked"))
        .navigationBarTitleDisplayMode(.inline)
    }
}
