import SwiftUI
import SwiftData
import Translation
import MsgIQCore

struct ThreadView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query private var found: [ThreadRecord]
    let threadKey: String
    @State private var limit = 120
    @State private var insight: MessageRecord?
    @State private var translating: String?
    @State private var showSummary = false
    @State private var reminderDraft: ReminderDraft?

    init(threadKey: String) {
        self.threadKey = threadKey
        _found = Query(filter: #Predicate<ThreadRecord> { $0.key == threadKey })
    }

    private var thread: ThreadRecord? { found.first }
    private var replyNumber: String? {
        guard let t = thread, t.senderKey.hasPrefix("tel:") else { return nil }
        return String(t.senderKey.dropFirst(4))
    }

    var body: some View {
        MessageScroll(threadKey: threadKey, limit: limit, onMore: { limit += 200 }, onInsight: { insight = $0 },
                      onTranslate: { translating = $0 }, onReminder: { reminderDraft = ReminderDraft(message: $0) })
            .navigationTitle(thread?.title ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { menu } }
            .safeAreaInset(edge: .bottom) { replyBar }
            .sheet(item: $insight) { MessageInsightView(message: $0) }
            .sheet(isPresented: $showSummary) { SummaryView(threadKey: threadKey) }
            .sheet(item: $reminderDraft) { ReminderEditor(draft: $0) }
            .translationPresentation(isPresented: Binding(get: { translating != nil }, set: { if !$0 { translating = nil } }), text: translating ?? "")
            .onAppear { if let t = thread { DB.markRead(t, in: ctx) } }
            .onChange(of: found.isEmpty) { _, gone in if gone { dismiss() } }
    }

    private var menu: some View {
        Menu {
            if let t = thread {
                Button { showSummary = true } label: { Label("Summarise", systemImage: "sparkles") }
                Button {
                    t.pinRank = t.pinRank == 1 ? 0 : 1
                    try? ctx.save()
                } label: { Label(t.pinRank == 1 ? "Unpin" : L("Pin"), systemImage: "pin") }
                Button {
                    t.isArchived.toggle()
                    try? ctx.save()
                } label: { Label(t.isArchived ? "Unarchive" : L("Archive"), systemImage: "archivebox") }
                Button {
                    t.isPrivate.toggle()
                    try? ctx.save()
                } label: { Label(t.isPrivate ? "Remove from Private" : "Make private", systemImage: "lock") }
                Menu {
                    ForEach(MessageCategory.allCases, id: \.self) { c in
                        Button(Theme.title(for: c)) {
                            model.learn(senderKey: t.senderKey, category: c)
                            DB.move(t, to: c, in: ctx)
                            dismiss()
                        }
                    }
                } label: { Label("Always file this sender under", systemImage: "folder") }
                Button { model.setBlocked(senderKey: t.senderKey, blocked: !t.isBlocked) } label: {
                    Label(t.isBlocked ? "Unblock sender" : "Block sender", systemImage: "hand.raised")
                }
                Divider()
                Button(role: .destructive) {
                    DB.delete(t, in: ctx)
                    dismiss()
                } label: { Label("Delete conversation", systemImage: "trash") }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .accessibilityLabel("Conversation options")
    }

    @ViewBuilder
    private var replyBar: some View {
        if let number = replyNumber {
            VStack(spacing: 8) {
                if settings.showQuickReplies {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(QuickReplies.suggestions(for: thread?.lastBody, saved: settings.quickReplies), id: \.self) { reply in
                                Button(reply) { model.compose = ComposeSeed(recipients: number, body: reply) }
                                    .font(.subheadline)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 7)
                                    .background(Theme.accent.opacity(0.12), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                Button {
                    model.compose = ComposeSeed(recipients: number)
                } label: {
                    Label("Reply", systemImage: "arrowshape.turn.up.left.fill").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal, 16)
                .accessibilityIdentifier("reply-button")
            }
            .padding(.vertical, 8)
            .background(.bar)
        } else {
            Text("This sender does not accept replies.")
                .font(.footnote)
                .foregroundStyle(Theme.subtle)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(.bar)
        }
    }
}

private struct MessageScroll: View {
    @Query private var messages: [MessageRecord]
    let limit: Int
    let onMore: () -> Void
    let onInsight: (MessageRecord) -> Void
    let onTranslate: (String) -> Void
    let onReminder: (MessageRecord) -> Void

    init(threadKey: String, limit: Int, onMore: @escaping () -> Void, onInsight: @escaping (MessageRecord) -> Void,
         onTranslate: @escaping (String) -> Void, onReminder: @escaping (MessageRecord) -> Void) {
        self.limit = limit
        self.onMore = onMore
        self.onInsight = onInsight
        self.onTranslate = onTranslate
        self.onReminder = onReminder
        var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == threadKey }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = limit
        _messages = Query(d)
    }

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                if messages.count >= limit {
                    Button("Show earlier messages", action: onMore).font(.footnote).padding(.top, 8)
                }
                ForEach(messages.reversed()) { m in
                    MessageBubble(message: m, onInsight: onInsight, onTranslate: onTranslate, onReminder: onReminder)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .defaultScrollAnchor(.bottom)
        .background(Color(.systemGroupedBackground))
        .accessibilityIdentifier("message-scroll")
    }
}

struct MessageBubble: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    let message: MessageRecord
    let onInsight: (MessageRecord) -> Void
    let onTranslate: (String) -> Void
    let onReminder: (MessageRecord) -> Void

    var body: some View {
        HStack {
            if message.outgoing { Spacer(minLength: 40) }
            VStack(alignment: .leading, spacing: 8) {
                if message.risk >= 2 {
                    Button { onInsight(message) } label: {
                        Label(message.risk == 3 ? "Likely scam. Tap to see why." : "Be careful. Tap to see why.", systemImage: "exclamationmark.shield.fill")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.onTint)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Theme.color(for: message.risk), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                Text(message.body)
                    .font(.body)
                    .foregroundStyle(message.outgoing ? Theme.onTint : Color.primary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let code = message.otp {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("One-time code").font(.caption).foregroundStyle(Theme.subtle)
                            Text(code).font(.title2.weight(.bold).monospaced()).accessibilityLabel(code.map { String($0) }.joined(separator: " "))
                        }
                        Spacer()
                        Button {
                            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: code]], options: [.expirationDate: Date().addingTimeInterval(120), .localOnly: true])
                            Haptics.success()
                            model.say("Code copied. It clears from the clipboard in 2 minutes.")
                        } label: {
                            Label(L("Copy code"), systemImage: "doc.on.doc.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.amber)
                        .accessibilityIdentifier("copy-otp")
                    }
                    .padding(10)
                    .background(Theme.amber.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                if let amount = message.amount {
                    HStack(spacing: 6) {
                        Image(systemName: message.isCredit ? "arrow.down.left.circle.fill" : "arrow.up.right.circle.fill")
                            .foregroundStyle(message.isCredit ? Theme.mint : Theme.danger)
                        Text((message.isCredit ? "+" : "−") + Amounts.format(amount)).font(.headline).monospacedDigit()
                        Spacer()
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("\(message.isCredit ? "Received" : "Paid") \(Amounts.format(amount))")
                }
                HStack(spacing: 6) {
                    Text(settings.fullDate(message.date)).font(.caption2)
                    if message.isStarred { Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.amber).accessibilityLabel("Starred") }
                    if message.confidence < Classifier.reviewThreshold && !message.outgoing && !message.userFiled {
                        Text("Check the tab").font(.caption2.weight(.semibold)).foregroundStyle(Theme.amber)
                    }
                    Spacer()
                }
                .foregroundStyle(message.outgoing ? Theme.onTint.opacity(0.9) : Theme.subtle)
            }
            .padding(12)
            .background(message.outgoing ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color(.secondarySystemGroupedBackground)),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .contextMenu { menu }
            .onTapGesture { onInsight(message) }
            .accessibilityAction(named: "Details") { onInsight(message) }
            if !message.outgoing { Spacer(minLength: 40) }
        }
    }

    @ViewBuilder
    private var menu: some View {
        Button {
            UIPasteboard.general.string = message.body
            model.say("Copied")
        } label: { Label(L("Copy"), systemImage: "doc.on.doc") }
        Button {
            message.isStarred.toggle()
            try? ctx.save()
        } label: { Label(message.isStarred ? "Remove star" : "Star", systemImage: "star") }
        Button { model.compose = ComposeSeed(body: message.body) } label: { Label(L("Forward"), systemImage: "arrowshape.turn.up.right") }
        ShareLink(item: message.body) { Label(L("Share"), systemImage: "square.and.arrow.up") }
        Button { onTranslate(message.body) } label: { Label(L("Translate"), systemImage: "translate") }
        Button { onReminder(message) } label: { Label(L("Add reminder"), systemImage: "bell.badge") }
        Menu {
            ForEach(MessageCategory.allCases, id: \.self) { c in
                Button(Theme.title(for: c)) { DB.move(message, to: c, in: ctx) }
            }
        } label: { Label(L("Move to"), systemImage: "folder") }
        Button { onInsight(message) } label: { Label("Why is this here?", systemImage: "questionmark.circle") }
        Divider()
        Button(role: .destructive) { DB.delete(message, in: ctx) } label: { Label(L("Delete"), systemImage: "trash") }
    }
}

// MARK: - Insight

/// Explains, in plain words, what MsgIQ made of one message and why.
struct MessageInsightView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    let message: MessageRecord

    private var analysis: Analysis { MessageAnalyzer(context: settings.analysisContext).analyze(message.incoming) }

    var body: some View {
        let a = analysis
        NavigationStack {
            List {
                Section(header: SectionHeaderText("Message")) {
                    Text(message.body).textSelection(.enabled)
                    LabeledContent("From", value: message.sender)
                    LabeledContent("Sender type", value: senderKind(a.sender))
                    LabeledContent("Language", value: a.language.displayName)
                }
                Section {
                    LabeledContent("Filed under", value: Theme.title(for: message.categoryValue))
                    if !message.userFiled {
                        LabeledContent("How sure", value: "\(Int((a.confidence * 100).rounded()))%")
                        ForEach(a.reasons, id: \.self) { Label($0, systemImage: "info.circle").font(.subheadline) }
                    } else {
                        Label("You filed this message yourself.", systemImage: "hand.point.up.left").font(.subheadline)
                    }
                    Menu {
                        ForEach(MessageCategory.allCases, id: \.self) { c in
                            Button(Theme.title(for: c)) {
                                DB.move(message, to: c, in: ctx)
                                dismiss()
                            }
                        }
                    } label: { Label("File it somewhere else", systemImage: "folder") }
                } header: {
                    Text("Why it is here").foregroundStyle(Theme.subtle)
                } footer: {
                    if a.needsReview && !message.userFiled { Text("MsgIQ was not sure about this one. Moving it teaches nothing about other senders unless you choose \"Always file this sender under\" in the conversation menu.") }
                }
                fraudSection(a)
                if let t = a.transaction {
                    Section {
                        LabeledContent(t.kind == .debit ? "Paid" : "Received", value: Amounts.format(t.amount))
                        LabeledContent("Through", value: t.institution + (t.accountMask.map { " ••\($0)" } ?? ""))
                        if let p = t.counterparty { LabeledContent(t.kind == .debit ? "To" : "From", value: p) }
                        if let r = t.reference { LabeledContent("Reference", value: r) }
                        if let b = t.balance { LabeledContent("Balance reported", value: Amounts.format(b)) }
                        LabeledContent("Category", value: t.category.displayName)
                    } header: {
                        Text("Payment").foregroundStyle(Theme.subtle)
                    } footer: {
                        Text("Read from this message. It is not a figure from your bank's systems.").foregroundStyle(Theme.subtle)
                    }
                }
                if let r = a.reminder {
                    Section(header: SectionHeaderText("Date found")) {
                        LabeledContent(r.kind.displayName, value: settings.fullDate(r.due, withTime: r.hasTime))
                        Text(r.title).font(.subheadline)
                    }
                }
                if let d = a.delivery {
                    Section(header: SectionHeaderText("Delivery")) {
                        LabeledContent("Status", value: d.status.displayName)
                        if let id = d.trackingID { LabeledContent("Tracking number", value: id) }
                    }
                }
                if let o = a.offer, let code = o.code {
                    Section(header: SectionHeaderText("Offer")) { LabeledContent("Code", value: code) }
                }
            }
            .navigationTitle("About this message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
        }
    }

    private func senderKind(_ s: SenderInfo) -> String {
        switch s.kind {
        case .phoneNumber: return "Mobile number"
        case .header: return "Registered business sender" + (s.brand.map { " (\($0))" } ?? "")
        case .shortCode: return "Short code"
        case .rcsAgent: return "RCS business"
        case .email: return "Email address"
        case .unknown: return "Unknown"
        }
    }

    @ViewBuilder
    private func fraudSection(_ a: Analysis) -> some View {
        if a.fraud.level.rawValue > 0 {
            Section {
                HStack {
                    Image(systemName: "exclamationmark.shield.fill").foregroundStyle(Theme.color(for: a.fraud.level.rawValue))
                    Text(a.fraud.level.displayName).font(.headline)
                    Spacer()
                    Text("\(a.fraud.score) / 100").font(.subheadline).foregroundStyle(Theme.subtle).monospacedDigit()
                }
                ForEach(a.fraud.reasons, id: \.code) { reason in
                    Label(reason.explanation, systemImage: "exclamationmark.circle").font(.subheadline)
                }
                ForEach(a.fraud.urls, id: \.url) { u in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(u.host).font(.subheadline.weight(.semibold))
                        if u.isOfficial {
                            Label("Matches a known official address", systemImage: "checkmark.seal").font(.caption).foregroundStyle(Theme.mint)
                        }
                        ForEach(u.issues, id: \.self) { Text($0).font(.caption).foregroundStyle(Theme.subtle) }
                    }
                }
                if a.isSuspicious {
                    Button { openDestination(OfficialDestinations.reportCyberFraud.url) } label: { Label(OfficialDestinations.reportCyberFraud.title, systemImage: "arrow.up.right.square") }
                    Button { openDestination(OfficialDestinations.reportSpamTelecom.url) } label: { Label(OfficialDestinations.reportSpamTelecom.title, systemImage: "arrow.up.right.square") }
                    Button { model.setBlocked(senderKey: message.senderKey, blocked: true); dismiss() } label: { Label("Block this sender", systemImage: "hand.raised") }
                }
            } header: {
                Text(L("Fraud Shield")).foregroundStyle(Theme.subtle)
            } footer: {
                Text("These are warning signs, not proof. MsgIQ can miss a scam or flag a genuine message. Do not share OTPs, PINs or card details, and do not open links you were not expecting.").foregroundStyle(Theme.subtle)
            }
        }
    }
}
