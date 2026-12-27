import SwiftUI
import SwiftData
import MsgIQCore

enum InboxFilter: Hashable {
    case category(MessageCategory)
    case starred, archived, blocked, suspicious, privateBox

    var title: String {
        switch self {
        case .category(let c): return Theme.title(for: c)
        case .starred: return L("Starred")
        case .archived: return L("Archived")
        case .blocked: return L("Blocked")
        case .suspicious: return L("Suspicious")
        case .privateBox: return L("Private")
        }
    }
}

struct ThreadRoute: Hashable {
    let key: String
}

struct MessagesHome: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Query(filter: #Predicate<ThreadRecord> { $0.unread > 0 && $0.isArchived == false && $0.isBlocked == false && $0.isPrivate == false })
    private var unreadThreads: [ThreadRecord]

    @State private var filter: InboxFilter = .category(.personal)
    @State private var appeared = false
    @State private var unreadOnly = false
    @State private var search = ""
    @State private var showImport = false
    @State private var showDrafts = false
    @State private var showSummary = false
    @State private var editMode: EditMode = .inactive
    @State private var selection = Set<String>()
    @State private var privateUnlocked = false
    @State private var confirmDelete = false
    @State private var path = NavigationPath()

    private let chips: [InboxFilter] = [.category(.personal), .category(.transaction), .category(.promotion), .category(.otp), .starred]

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                if search.isEmpty { chipBar }
                content
            }
            .navigationTitle(L("Messages"))
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $search, prompt: L("Search"))
            .environment(\.editMode, $editMode)
            .toolbar { menuItems }
            .navigationDestination(for: ThreadRoute.self) { ThreadView(threadKey: $0.key) }
            .overlay(alignment: .bottomTrailing) {
                if editMode == .inactive && search.isEmpty { composeButton }
            }
            .safeAreaInset(edge: .bottom) {
                if editMode == .active { selectionBar }
            }
            .sheet(isPresented: $showImport) { ImportView() }
            .sheet(isPresented: $showDrafts) { DraftsView() }
            .sheet(isPresented: $showSummary) { SummaryView(threadKey: nil) }
            .confirmationDialog("Delete \(selection.count) conversation\(selection.count == 1 ? "" : "s")?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(L("Delete"), role: .destructive) { applyToSelection { DB.delete($0, in: ctx) } }
            } message: {
                Text("This removes them from MsgIQ. It cannot be undone.")
            }
            .onAppear {
                if !appeared {
                    appeared = true
                    filter = .category(settings.defaultFolder)
                }
            }
        }
    }

    // MARK: Pieces

    private func unreadCount(_ f: InboxFilter) -> Int {
        guard case .category(let c) = f else { return 0 }
        return unreadThreads.filter { $0.category == c.rawValue }.count
    }

    private func chipTint(_ f: InboxFilter) -> Color {
        if case .category(let c) = f { return Theme.color(for: c) }
        return Theme.amber
    }

    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(chips, id: \.self) { item in
                    Button {
                        Haptics.tap()
                        withAnimation(.snappy) { filter = item }
                        selection.removeAll()
                    } label: {
                        Chip(title: item.title, symbol: item == .starred ? "star.fill" : nil, count: unreadCount(item), selected: filter == item,
                             tint: chipTint(item))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("chip-\(item.title)")
                }
                if !chips.contains(filter) {
                    Button { withAnimation(.snappy) { filter = .category(settings.defaultFolder) } } label: {
                        Chip(title: filter.title, symbol: "xmark", selected: true, tint: Theme.subtle)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Closes this list")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
        }
    }

    @ViewBuilder
    private var content: some View {
        if !search.isEmpty {
            SearchResults(query: search)
        } else {
            switch filter {
            case .starred, .suspicious:
                MessageList(filter: filter) { showImport = true }
            case .privateBox where !privateUnlocked:
                LockedView(title: "Private conversations", message: "Unlock to see the conversations you have hidden.") {
                    let outcome = await Biometrics.unlock(reason: "Show your private conversations")
                    if outcome != .failed { privateUnlocked = true }
                }
            default:
                ThreadList(filter: filter, unreadOnly: unreadOnly, selection: $selection) { showImport = true }
            }
        }
    }

    private var composeButton: some View {
        Button {
            Haptics.tap()
            model.compose = ComposeSeed()
        } label: {
            Image(systemName: "square.and.pencil")
                .font(.title2.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(Theme.brand, in: Circle())
                .shadow(color: Theme.accent.opacity(0.35), radius: 10, y: 5)
        }
        .padding(.trailing, 20)
        .padding(.bottom, 18)
        .accessibilityLabel(L("New message"))
        .accessibilityIdentifier("compose-button")
    }

    @ToolbarContentBuilder
    private var menuItems: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            if case .category = filter, search.isEmpty {
                Button(editMode == .active ? L("Done") : "Select") {
                    withAnimation { editMode = editMode == .active ? .inactive : .active }
                    selection.removeAll()
                }
                .accessibilityIdentifier("select-button")
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu {
                Toggle(isOn: $unreadOnly) { Label(L("Unread only"), systemImage: "envelope.badge") }
                Button { Task { try? await model.store.markAllRead() } } label: { Label(L("Mark all as read"), systemImage: "envelope.open") }
                Button { showSummary = true } label: { Label("Catch me up", systemImage: "sparkles") }
                Divider()
                Button { showImport = true } label: { Label(L("Import messages"), systemImage: "square.and.arrow.down") }
                Button { showDrafts = true } label: { Label("Drafts and scheduled", systemImage: "doc.text") }
                Divider()
                Button { filter = .archived } label: { Label(L("Archived"), systemImage: "archivebox") }
                Button { filter = .blocked } label: { Label(L("Blocked"), systemImage: "hand.raised") }
                Button { filter = .suspicious } label: { Label(L("Suspicious"), systemImage: "exclamationmark.shield") }
                Button {
                    privateUnlocked = false
                    filter = .privateBox
                } label: { Label(L("Private"), systemImage: "lock") }
            } label: {
                Image(systemName: "ellipsis.circle")
            }
            .accessibilityLabel("More")
            .accessibilityIdentifier("messages-menu")
        }
    }

    private func applyToSelection(_ action: (ThreadRecord) -> Void) {
        let keys = Array(selection)
        let threads = (try? ctx.fetch(FetchDescriptor<ThreadRecord>(predicate: #Predicate { keys.contains($0.key) }))) ?? []
        for t in threads { action(t) }
        try? ctx.save()
        selection.removeAll()
        withAnimation { editMode = .inactive }
        Haptics.success()
    }

    private var selectionBar: some View {
        HStack {
            Button { applyToSelection { DB.markRead($0, in: ctx) } } label: { Label("Read", systemImage: "envelope.open") }
            Spacer()
            Button { applyToSelection { $0.isArchived = true } } label: { Label(L("Archive"), systemImage: "archivebox") }
            Spacer()
            Menu {
                ForEach(MessageCategory.allCases, id: \.self) { c in
                    Button(Theme.title(for: c)) { applyToSelection { DB.move($0, to: c, in: ctx) } }
                }
            } label: { Label("Move", systemImage: "folder") }
            Spacer()
            Button(role: .destructive) { confirmDelete = true } label: { Label(L("Delete"), systemImage: "trash") }
        }
        .labelStyle(.iconOnly)
        .font(.title3)
        .disabled(selection.isEmpty)
        .padding(.horizontal, 28)
        .padding(.vertical, 12)
        .glassCard(cornerRadius: 24)
        .padding(.horizontal, 16)
        .padding(.bottom, 6)
    }
}

// MARK: - Conversation list

struct ThreadList: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Query private var threads: [ThreadRecord]
    @Binding var selection: Set<String>
    @State private var moving: ThreadRecord?
    let filter: InboxFilter
    let onImport: () -> Void

    init(filter: InboxFilter, unreadOnly: Bool, selection: Binding<Set<String>>, onImport: @escaping () -> Void) {
        self.filter = filter
        self.onImport = onImport
        _selection = selection
        let minimumUnread = unreadOnly ? 1 : 0
        let predicate: Predicate<ThreadRecord>
        switch filter {
        case .category(let c):
            let raw = c.rawValue
            predicate = #Predicate<ThreadRecord> { $0.category == raw && $0.isArchived == false && $0.isBlocked == false && $0.isPrivate == false && $0.unread >= minimumUnread }
        case .archived:
            predicate = #Predicate<ThreadRecord> { $0.isArchived && $0.isBlocked == false && $0.isPrivate == false }
        case .blocked:
            predicate = #Predicate<ThreadRecord> { $0.isBlocked }
        case .privateBox:
            predicate = #Predicate<ThreadRecord> { $0.isPrivate }
        default:
            predicate = #Predicate<ThreadRecord> { $0.count < 0 }
        }
        _threads = Query(filter: predicate, sort: [SortDescriptor(\ThreadRecord.pinRank, order: .reverse), SortDescriptor(\ThreadRecord.lastDate, order: .reverse)])
    }

    var body: some View {
        if threads.isEmpty {
            ScrollView { empty.padding(.top, 40) }
        } else {
            List(threads, id: \.key, selection: $selection) { thread in
                NavigationLink(value: ThreadRoute(key: thread.key)) {
                    ThreadRow(thread: thread)
                }
                .swipeActions(edge: .leading, allowsFullSwipe: true) { swipeButton(settings.rightSwipe, thread) }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) { swipeButton(settings.leftSwipe, thread) }
                .contextMenu { menu(for: thread) }
            }
            .listStyle(.plain)
            .accessibilityIdentifier("thread-list")
            .confirmationDialog(L("Move to"), isPresented: Binding(get: { moving != nil }, set: { if !$0 { moving = nil } }), titleVisibility: .visible) {
                ForEach(MessageCategory.allCases, id: \.self) { c in
                    Button(Theme.title(for: c)) {
                        if let t = moving {
                            model.learn(senderKey: t.senderKey, category: c)
                            DB.move(t, to: c, in: ctx)
                            model.say("Moved. New messages from this sender will follow.")
                        }
                        moving = nil
                    }
                }
            } message: {
                Text("MsgIQ will also file this sender's future messages there.")
            }
        }
    }

    @ViewBuilder
    private var empty: some View {
        switch filter {
        case .archived:
            EmptyState(symbol: "archivebox.fill", title: "Nothing archived", message: "Archive a conversation to tuck it away without deleting it.")
        case .blocked:
            EmptyState(symbol: "hand.raised.fill", title: "No blocked senders", message: "Messages from senders you block are kept here, out of your inbox.")
        case .privateBox:
            EmptyState(symbol: "lock.fill", title: "No private conversations", message: "Touch and hold a conversation and choose Make private to keep it behind Face ID.")
        default:
            EmptyState(symbol: "tray.fill", title: L("No messages yet"),
                       message: "Paste a message, import a file or share one from Apple's Messages app.",
                       actionTitle: L("Import messages"), action: onImport)
        }
    }

    private func perform(_ action: SwipeAction, _ thread: ThreadRecord) {
        Haptics.tap()
        switch action {
        case .markRead:
            if thread.unread > 0 { DB.markRead(thread, in: ctx) } else { DB.markUnread(thread, in: ctx) }
        case .archive:
            thread.isArchived.toggle()
        case .delete:
            DB.delete(thread, in: ctx)
        case .pin:
            thread.pinRank = thread.pinRank == 1 ? 0 : 1
        case .moveTo:
            moving = thread
        case .block:
            model.setBlocked(senderKey: thread.senderKey, blocked: !thread.isBlocked)
        case .none:
            break
        }
        try? ctx.save()
    }

    @ViewBuilder
    private func swipeButton(_ action: SwipeAction, _ thread: ThreadRecord) -> some View {
        if action != .none {
            Button(role: action == .delete ? .destructive : nil) { perform(action, thread) } label: {
                Label(action.title, systemImage: action.symbol)
            }
            .tint(action == .delete ? Theme.danger : action == .archive ? Theme.violet : action == .block ? .gray : Theme.accent)
        }
    }

    @ViewBuilder
    private func menu(for thread: ThreadRecord) -> some View {
        Button { perform(.pin, thread) } label: { Label(thread.pinRank == 1 ? "Unpin" : L("Pin"), systemImage: thread.pinRank == 1 ? "pin.slash" : "pin") }
        Button { perform(.markRead, thread) } label: { Label(thread.unread > 0 ? "Mark as read" : "Mark as unread", systemImage: "envelope.open") }
        Button { perform(.archive, thread) } label: { Label(thread.isArchived ? "Unarchive" : L("Archive"), systemImage: "archivebox") }
        Button { perform(.moveTo, thread) } label: { Label(L("Move to"), systemImage: "folder") }
        Button {
            thread.isPrivate.toggle()
            try? ctx.save()
        } label: { Label(thread.isPrivate ? "Remove from Private" : "Make private", systemImage: "lock") }
        Button { perform(.block, thread) } label: { Label(thread.isBlocked ? "Unblock sender" : "Block sender", systemImage: "hand.raised") }
        Divider()
        Button(role: .destructive) { perform(.delete, thread) } label: { Label(L("Delete"), systemImage: "trash") }
    }
}

struct ThreadRow: View {
    @EnvironmentObject private var settings: AppSettings
    let thread: ThreadRecord

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Avatar(title: thread.title, senderKey: thread.senderKey, category: MessageCategory(rawValue: thread.category) ?? .personal)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if thread.pinRank == 1 { Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Theme.amber).accessibilityLabel("Pinned") }
                    Text(thread.title).font(.body.weight(thread.unread > 0 ? .bold : .medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(settings.listDate(thread.lastDate)).font(.caption).foregroundStyle(thread.unread > 0 ? Theme.accent : Theme.subtle)
                }
                HStack(alignment: .top, spacing: 6) {
                    Text(thread.lastBody).font(.subheadline).foregroundStyle(Theme.subtle).lineLimit(2)
                    Spacer(minLength: 4)
                    if thread.unread > 0 {
                        Text("\(thread.unread)").font(.caption2.weight(.bold)).monospacedDigit().padding(.horizontal, 7).padding(.vertical, 3)
                            .foregroundStyle(Theme.onTint).background(Theme.accent, in: Capsule())
                    }
                }
                if thread.maxRisk >= 2 { RiskBadge(risk: thread.maxRisk) }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(thread.title). \(thread.unread > 0 ? "\(thread.unread) unread. " : "")\(thread.lastBody)")
    }
}

// MARK: - Message lists (Starred, Suspicious, Search)

struct MessageList: View {
    @Query private var messages: [MessageRecord]
    let filter: InboxFilter
    let onImport: () -> Void

    init(filter: InboxFilter, onImport: @escaping () -> Void) {
        self.filter = filter
        self.onImport = onImport
        var d: FetchDescriptor<MessageRecord>
        if filter == .starred {
            d = FetchDescriptor(predicate: #Predicate { $0.isStarred }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        } else {
            d = FetchDescriptor(predicate: #Predicate { $0.risk >= 2 }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        }
        d.fetchLimit = 300
        _messages = Query(d)
    }

    var body: some View {
        if messages.isEmpty {
            ScrollView {
                if filter == .starred {
                    EmptyState(symbol: "star.fill", title: "No starred messages", message: "Star a message to keep it handy. Starred messages are never removed by clean-up rules.").padding(.top, 40)
                } else {
                    EmptyState(symbol: "checkmark.shield.fill", title: "Nothing suspicious", message: "Messages with scam warning signs will be listed here.").padding(.top, 40)
                }
            }
        } else {
            List(messages) { m in
                NavigationLink(value: ThreadRoute(key: m.threadKey)) { MessageRow(message: m) }
            }
            .listStyle(.plain)
        }
    }
}

struct MessageRow: View {
    @EnvironmentObject private var settings: AppSettings
    let message: MessageRecord

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(message.sender).font(.subheadline.weight(.semibold)).lineLimit(1)
                if message.isStarred { Image(systemName: "star.fill").font(.caption2).foregroundStyle(Theme.amber).accessibilityLabel("Starred") }
                Spacer()
                Text(settings.listDate(message.date)).font(.caption).foregroundStyle(Theme.subtle)
            }
            Text(message.body).font(.subheadline).foregroundStyle(Theme.subtle).lineLimit(3)
            RiskBadge(risk: message.risk)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

struct SearchResults: View {
    @Environment(\.modelContext) private var ctx
    let query: String
    @State private var results: [MessageRecord] = []
    @State private var searched = false

    var body: some View {
        Group {
            if results.isEmpty && searched {
                ScrollView { EmptyState(symbol: "magnifyingglass", title: "No matches", message: "Try a sender name, an amount or a word from the message.").padding(.top, 40) }
            } else {
                List(results) { m in
                    NavigationLink(value: ThreadRoute(key: m.threadKey)) { MessageRow(message: m) }
                }
                .listStyle(.plain)
                .accessibilityIdentifier("search-results")
            }
        }
        .task(id: query) {
            try? await Task.sleep(nanoseconds: 280_000_000)
            guard !Task.isCancelled else { return }
            let q = query.trimmingCharacters(in: .whitespaces)
            guard q.count >= 2 else {
                results = []
                return
            }
            var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.body.localizedStandardContains(q) || $0.sender.localizedStandardContains(q) },
                                                   sortBy: [SortDescriptor(\.date, order: .reverse)])
            d.fetchLimit = 200
            let found = (try? ctx.fetch(d)) ?? []
            // Conversations hidden behind Face ID stay out of search.
            let hidden = Set(((try? ctx.fetch(FetchDescriptor<ThreadRecord>(predicate: #Predicate { $0.isPrivate }))) ?? []).map(\.key))
            results = hidden.isEmpty ? found : found.filter { !hidden.contains($0.threadKey) }
            searched = true
        }
    }
}

struct LockedView: View {
    let title: String
    let message: String
    let unlock: () async -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "lock.fill").font(.system(size: 44)).foregroundStyle(Theme.brand).accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold))
            Text(message).font(.subheadline).foregroundStyle(Theme.subtle).multilineTextAlignment(.center)
            Button("Unlock with \(Biometrics.kindName)") { Task { await unlock() } }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: 280)
            Spacer()
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task { await unlock() }
    }
}

// MARK: - Drafts

struct DraftsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \DraftRecord.updated, order: .reverse) private var drafts: [DraftRecord]

    var body: some View {
        NavigationStack {
            Group {
                if drafts.isEmpty {
                    EmptyState(symbol: "doc.text.fill", title: "No drafts", message: "Messages you save, or ask to be reminded to send, wait here.")
                } else {
                    List {
                        ForEach(drafts) { draft in
                            Button {
                                dismiss()
                                model.compose = ComposeSeed(recipients: draft.recipients, body: draft.body, draftID: draft.id)
                            } label: {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(draft.recipients.isEmpty ? "No recipient yet" : draft.recipients).font(.subheadline.weight(.semibold))
                                    Text(draft.body).font(.subheadline).foregroundStyle(Theme.subtle).lineLimit(2)
                                    if let at = draft.sendAt {
                                        Label("Reminder to send: \(settings.fullDate(at))", systemImage: "clock").font(.caption).foregroundStyle(Theme.accent)
                                    }
                                }
                            }
                            .foregroundStyle(.primary)
                        }
                        .onDelete { offsets in
                            for i in offsets {
                                Notifier.cancelDraft(id: drafts[i].id)
                                ctx.delete(drafts[i])
                            }
                            try? ctx.save()
                        }
                    }
                }
            }
            .navigationTitle("Drafts and scheduled")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
        }
    }
}

// MARK: - Summary

struct SummaryView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Environment(\.dismiss) private var dismiss
    /// One conversation, or nil for the newest unread messages everywhere.
    let threadKey: String?
    @State private var lines: [String] = []
    @State private var usedModel = false
    @State private var working = true

    var body: some View {
        NavigationStack {
            List {
                if working {
                    HStack {
                        ProgressView()
                        Text("Reading…").foregroundStyle(Theme.subtle)
                    }
                } else {
                    Section {
                        ForEach(lines, id: \.self) { Label($0, systemImage: "circle.fill").labelStyle(SummaryLine()) }
                    } footer: {
                        Text(usedModel
                             ? "Written on this iPhone by Apple Intelligence. It can make mistakes; check the message itself for anything important."
                             : "Worked out on this iPhone by MsgIQ's built-in rules.")
                    }
                }
            }
            .navigationTitle(threadKey == nil ? "Catch me up" : "Summary")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Done")) { dismiss() } } }
            .task { await load() }
        }
        .presentationDetents([.medium, .large])
    }

    private func load() async {
        var d: FetchDescriptor<MessageRecord>
        if let key = threadKey {
            d = FetchDescriptor(predicate: #Predicate { $0.threadKey == key }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        } else {
            d = FetchDescriptor(predicate: #Predicate { $0.isRead == false }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        }
        d.fetchLimit = 60
        let messages = ((try? ctx.fetch(d)) ?? []).map(\.incoming)
        if messages.isEmpty {
            lines = [threadKey == nil ? "You have no unread messages." : "Nothing to summarise."]
            working = false
            return
        }
        let result = await Summarizer.summarize(messages, context: settings.analysisContext, now: Date(), allowModel: settings.useAppleIntelligence)
        lines = result.lines
        usedModel = result.usedAppleIntelligence
        working = false
    }
}

private struct SummaryLine: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            configuration.icon.font(.system(size: 6)).foregroundStyle(Theme.accent)
            configuration.title
        }
    }
}
