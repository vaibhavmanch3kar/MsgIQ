import SwiftUI
import SwiftData
import MsgIQCore
#if canImport(ActivityKit)
import ActivityKit
#endif

struct ReminderDraft: Identifiable {
    let id = UUID()
    var record: ReminderRecord?
    var kind: ReminderKind = .custom
    var title = ""
    var due = Date().addingTimeInterval(86_400)
    var hasTime = true
    var amount = ""
    var notes = ""
    var sourceFingerprint: String?

    init() {}

    init(record: ReminderRecord) {
        self.record = record
        kind = record.kindValue
        title = record.title
        due = record.due
        hasTime = record.hasTime
        amount = record.amount.map { String(format: "%.2f", Double($0) / 100) } ?? ""
        notes = record.notes
    }

    /// Starts from whatever date MsgIQ can find in the message.
    init(message: MessageRecord) {
        sourceFingerprint = message.fingerprint
        let a = MessageAnalyzer().analyze(message.incoming)
        if let r = a.reminder {
            kind = r.kind
            title = r.title
            due = r.due
            hasTime = r.hasTime
            amount = r.amount.map { String(format: "%.2f", Double($0) / 100) } ?? ""
        } else {
            title = a.sender.displayName
        }
        notes = String(message.body.prefix(300))
    }
}

enum ReminderSegment: String, CaseIterable, Identifiable {
    case upcoming, deliveries, offers, history
    var id: String { rawValue }
    var title: String {
        switch self {
        case .upcoming: return L("Upcoming")
        case .deliveries: return L("Deliveries")
        case .offers: return L("Offers")
        case .history: return L("History")
        }
    }
}

struct RemindersHome: View {
    @State private var segment: ReminderSegment = .upcoming
    @State private var editing: ReminderDraft?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("View", selection: $segment) {
                    ForEach(ReminderSegment.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .accessibilityIdentifier("reminder-segments")
                switch segment {
                case .upcoming: ReminderList(history: false) { editing = ReminderDraft() }
                case .history: ReminderList(history: true) { editing = ReminderDraft() }
                case .deliveries: DeliveryList()
                case .offers: OfferList()
                }
            }
            .navigationTitle(L("Reminders"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { editing = ReminderDraft() } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                        .accessibilityLabel(L("Add reminder"))
                        .accessibilityIdentifier("add-reminder")
                }
            }
            .sheet(item: $editing) { ReminderEditor(draft: $0) }
        }
    }
}

struct ReminderList: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Query private var reminders: [ReminderRecord]
    @State private var opened: ReminderRecord?
    @State private var snoozing: ReminderRecord?
    let history: Bool
    let onAdd: () -> Void

    init(history: Bool, onAdd: @escaping () -> Void) {
        self.history = history
        self.onAdd = onAdd
        let start = Calendar.current.startOfDay(for: Date())
        var d: FetchDescriptor<ReminderRecord>
        if history {
            d = FetchDescriptor(predicate: #Predicate { $0.isDone || $0.due < start }, sortBy: [SortDescriptor(\.due, order: .reverse)])
        } else {
            d = FetchDescriptor(predicate: #Predicate { $0.isDone == false && $0.due >= start }, sortBy: [SortDescriptor(\.due)])
        }
        d.fetchLimit = 400
        _reminders = Query(d)
    }

    private var groups: [(String, [ReminderRecord])] {
        guard !history else { return [("", reminders)] }
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var buckets: [(String, [ReminderRecord])] = [(L("Today"), []), ("Tomorrow", []), ("Next 7 days", []), ("Later", [])]
        for r in reminders {
            let days = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: r.due)).day ?? 0
            buckets[days <= 0 ? 0 : days == 1 ? 1 : days <= 7 ? 2 : 3].1.append(r)
        }
        return buckets.filter { !$0.1.isEmpty }
    }

    var body: some View {
        if reminders.isEmpty {
            ScrollView {
                EmptyState(symbol: history ? "clock.arrow.circlepath" : "bell.fill",
                           title: history ? "No history yet" : L("No reminders"),
                           message: history ? "Finished and past reminders are kept here." : "MsgIQ adds bills, tickets and appointments it finds in your messages. You can add your own too.",
                           actionTitle: history ? nil : L("Add reminder"), action: history ? nil : onAdd)
                    .padding(.top, 40)
            }
        } else {
            List {
                ForEach(groups, id: \.0) { group in
                    Section(header: SectionHeaderText(group.0)) {
                        ForEach(group.1) { r in
                            Button { opened = r } label: { ReminderRow(reminder: r) }
                                .foregroundStyle(.primary)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button { model.setDone(r, !r.isDone) } label: { Label(r.isDone ? "Not done" : L("Done"), systemImage: "checkmark") }.tint(Theme.mint)
                                    Button(role: .destructive) {
                                        ctx.delete(r)
                                        try? ctx.save()
                                        Task { await model.refreshDerived() }
                                    } label: { Label(L("Delete"), systemImage: "trash") }
                                }
                                .swipeActions(edge: .leading) {
                                    Button { snoozing = r } label: { Label("Snooze", systemImage: "clock.arrow.2.circlepath") }.tint(Theme.amber)
                                }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .accessibilityIdentifier("reminder-list")
            .sheet(item: $opened) { ReminderDetail(reminder: $0) }
            .confirmationDialog("Snooze until", isPresented: Binding(get: { snoozing != nil }, set: { if !$0 { snoozing = nil } }), titleVisibility: .visible) {
                Button("In 1 hour") { snooze(3600) }
                Button("Tomorrow at 9 am") { snoozeTo(days: 1) }
                Button("In a week") { snoozeTo(days: 7) }
            }
        }
    }

    private func snooze(_ seconds: Double) {
        if let r = snoozing { model.snooze(r, until: Date().addingTimeInterval(seconds)) }
        snoozing = nil
    }

    private func snoozeTo(days: Int) {
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: days, to: Date()) ?? Date()
        if let r = snoozing { model.snooze(r, until: cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day) }
        snoozing = nil
    }
}

struct ReminderRow: View {
    @EnvironmentObject private var settings: AppSettings
    let reminder: ReminderRecord

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: reminder.kindValue.symbol)
                .font(.title3)
                .foregroundStyle(reminder.isDone ? Theme.subtle : Theme.accent)
                .frame(width: 40, height: 40)
                .background((reminder.isDone ? Theme.subtle : Theme.accent).opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(reminder.title).font(.body.weight(.medium)).strikethrough(reminder.isDone).fixedSize(horizontal: false, vertical: true)
                if let s = reminder.subtitle, !s.isEmpty { Text(s).font(.footnote).foregroundStyle(Theme.subtle).fixedSize(horizontal: false, vertical: true) }
                Text(settings.fullDate(reminder.due, withTime: reminder.hasTime)).font(.footnote).foregroundStyle(reminder.due < Date() && !reminder.isDone ? Theme.danger : Theme.subtle)
            }
            Spacer(minLength: 4)
            if let amount = reminder.amount { Text(Amounts.format(amount, showPaise: false)).font(.subheadline.weight(.semibold)).monospacedDigit() }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

struct ReminderDetail: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    let reminder: ReminderRecord
    @State private var editing: ReminderDraft?
    @State private var source: String?

    private var liveEligible: Bool {
        let wait = reminder.due.timeIntervalSinceNow
        return !reminder.isDone && reminder.hasTime && wait > 60 && wait < 8 * 3600 && LiveReminder.supported
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    LabeledContent("What", value: reminder.kindValue.displayName)
                    LabeledContent("When", value: settings.fullDate(reminder.due, withTime: reminder.hasTime))
                    if let amount = reminder.amount { LabeledContent("Amount", value: Amounts.format(amount)) }
                    if let ref = reminder.reference { LabeledContent("Reference", value: ref) }
                    if let s = reminder.subtitle, !s.isEmpty { Text(s) }
                    if !reminder.notes.isEmpty { Text(reminder.notes).font(.subheadline).foregroundStyle(Theme.subtle) }
                }
                Section {
                    Button { model.setDone(reminder, !reminder.isDone); dismiss() } label: {
                        Label(reminder.isDone ? "Mark as not done" : "Mark as done", systemImage: "checkmark.circle")
                    }
                    Button { editing = ReminderDraft(record: reminder) } label: { Label("Edit", systemImage: "pencil") }
                    if liveEligible {
                        Button {
                            let ok = LiveReminder.start(title: reminder.title, symbol: reminder.kindValue.symbol, due: reminder.due, note: reminder.subtitle ?? "")
                            model.say(ok ? "Showing on your Lock Screen" : "Live Activities are switched off for MsgIQ")
                        } label: { Label("Show a countdown on the Lock Screen", systemImage: "lock.iphone") }
                    }
                }
                let links = OfficialDestinations.actions(for: reminder.kindValue)
                if !links.isEmpty {
                    Section {
                        ForEach(links) { link in
                            Button { openDestination(link.url) } label: { Label(link.title, systemImage: "arrow.up.right.square") }
                        }
                    } footer: {
                        Text("These open the organisation's own website in your browser. MsgIQ does not fetch live status itself.").foregroundStyle(Theme.subtle)
                    }
                }
                if let source {
                    Section(header: SectionHeaderText("From this message")) { Text(source).font(.subheadline).textSelection(.enabled) }
                }
                Section {
                    Button(role: .destructive) {
                        ctx.delete(reminder)
                        try? ctx.save()
                        Task { await model.refreshDerived() }
                        dismiss()
                    } label: { Label(L("Delete"), systemImage: "trash") }
                }
            }
            .navigationTitle(reminder.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
            .sheet(item: $editing) { ReminderEditor(draft: $0) }
            .task {
                guard let fp = reminder.sourceFingerprint else { return }
                var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.fingerprint == fp })
                d.fetchLimit = 1
                source = try? ctx.fetch(d).first?.body
            }
        }
    }
}

struct ReminderEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @State var draft: ReminderDraft

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Title", text: $draft.title).accessibilityIdentifier("reminder-title")
                    Picker("Type", selection: $draft.kind) {
                        ForEach(ReminderKind.allCases, id: \.self) { Label($0.displayName, systemImage: $0.symbol).tag($0) }
                    }
                }
                Section {
                    Toggle("Set a time", isOn: $draft.hasTime)
                    DatePicker("When", selection: $draft.due, displayedComponents: draft.hasTime ? [.date, .hourAndMinute] : [.date])
                }
                Section {
                    TextField("Amount in rupees (optional)", text: $draft.amount).keyboardType(.decimalPad)
                    TextField("Notes", text: $draft.notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .navigationTitle(draft.record == nil ? L("Add reminder") : "Edit reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Save")) { save() }
                        .disabled(draft.title.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("reminder-save")
                }
            }
        }
    }

    private func save() {
        let amount = Amounts.parse(draft.amount.trimmingCharacters(in: .whitespaces))
        let title = draft.title.trimmingCharacters(in: .whitespaces)
        if let r = draft.record {
            r.title = title
            r.kind = draft.kind.rawValue
            r.due = draft.due
            r.hasTime = draft.hasTime
            r.amount = amount
            r.notes = draft.notes
        } else {
            ctx.insert(ReminderRecord(kind: draft.kind.rawValue, title: title, subtitle: nil, due: draft.due, hasTime: draft.hasTime, amount: amount,
                                      reference: nil, notes: draft.notes, isManual: true, sourceFingerprint: draft.sourceFingerprint, mergeKey: nil))
        }
        try? ctx.save()
        Haptics.success()
        Task {
            _ = await Notifier.requestPermission()
            await model.refreshDerived()
        }
        dismiss()
    }
}

// MARK: - Deliveries and offers

struct DeliveryList: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Query private var deliveries: [DeliveryRecord]

    init() {
        var d = FetchDescriptor<DeliveryRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 200
        _deliveries = Query(d)
    }

    private func tint(_ s: DeliveryStatus) -> Color {
        switch s {
        case .delivered: return Theme.mint
        case .delayed, .attemptFailed, .returned: return Theme.danger
        case .outForDelivery: return Theme.amber
        default: return Theme.accent
        }
    }

    var body: some View {
        if deliveries.isEmpty {
            ScrollView { EmptyState(symbol: "shippingbox.fill", title: "No deliveries", message: "Order and courier messages show up here with their latest status.").padding(.top, 40) }
        } else {
            List(deliveries) { d in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(d.merchant).font(.body.weight(.medium))
                        Spacer()
                        Text(d.statusValue.displayName).font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                            .foregroundStyle(Theme.onTint).background(tint(d.statusValue), in: Capsule())
                    }
                    if let e = d.expected, d.statusValue != .delivered { Text("Expected \(settings.fullDate(e, withTime: false))").font(.footnote).foregroundStyle(Theme.subtle) }
                    Text("Updated \(settings.listDate(d.date))").font(.footnote).foregroundStyle(Theme.subtle)
                    if let id = d.trackingID {
                        Button {
                            UIPasteboard.general.string = id
                            model.say("Tracking number copied")
                        } label: { Label(id, systemImage: "doc.on.doc").font(.footnote.monospaced()) }
                            .buttonStyle(.borderless)
                    }
                }
                .padding(.vertical, 2)
            }
            .listStyle(.insetGrouped)
        }
    }
}

struct OfferList: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Query private var offers: [OfferRecord]

    init() {
        var d = FetchDescriptor<OfferRecord>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 300
        _offers = Query(d)
    }

    var body: some View {
        let today = Calendar.current.startOfDay(for: Date())
        let live = offers.filter { ($0.expires ?? .distantFuture) >= today }
        if live.isEmpty {
            ScrollView { EmptyState(symbol: "tag.fill", title: "No offers", message: "Coupons and sale messages that have not expired are collected here.").padding(.top, 40) }
        } else {
            List(live) { o in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(o.merchant).font(.body.weight(.medium))
                        Spacer()
                        if let discount = o.discount { Text(discount.trimmingCharacters(in: .whitespaces)).font(.caption.weight(.semibold)).foregroundStyle(Theme.violet) }
                    }
                    Text(o.body).font(.footnote).foregroundStyle(Theme.subtle).lineLimit(2)
                    HStack {
                        if let code = o.code {
                            Button {
                                UIPasteboard.general.string = code
                                model.say("Code copied")
                            } label: { Label(code, systemImage: "doc.on.doc").font(.footnote.monospaced().weight(.semibold)) }
                                .buttonStyle(.bordered)
                        }
                        Spacer()
                        if let e = o.expires { Text("Until \(settings.fullDate(e, withTime: false))").font(.caption).foregroundStyle(Theme.subtle) }
                    }
                }
                .padding(.vertical, 2)
            }
            .listStyle(.insetGrouped)
        }
    }
}

// MARK: - Live Activity

enum LiveReminder {
    static var supported: Bool {
        #if canImport(ActivityKit)
        return ActivityAuthorizationInfo().areActivitiesEnabled
        #else
        return false
        #endif
    }

    static func start(title: String, symbol: String, due: Date, note: String) -> Bool {
        #if canImport(ActivityKit)
        let attributes = ReminderActivityAttributes(title: title, symbol: symbol)
        let state = ReminderActivityAttributes.ContentState(due: due, note: note)
        do {
            _ = try Activity.request(attributes: attributes, content: ActivityContent(state: state, staleDate: due.addingTimeInterval(1800)), pushType: nil)
            return true
        } catch {
            return false
        }
        #else
        return false
        #endif
    }
}
