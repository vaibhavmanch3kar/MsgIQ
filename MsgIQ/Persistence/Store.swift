import Foundation
import SwiftData
import CryptoKit
import MsgIQCore

struct IngestItem: Sendable {
    var message: IncomingMessage
    /// nil lets the age of the message decide.
    var isRead: Bool?
    var isStarred = false
    var forcedCategory: MessageCategory?

    init(_ message: IncomingMessage, isRead: Bool? = nil, isStarred: Bool = false, forcedCategory: MessageCategory? = nil) {
        self.message = message
        self.isRead = isRead
        self.isStarred = isStarred
        self.forcedCategory = forcedCategory
    }
}

struct IngestOptions: Sendable {
    var source = "import"
    var context = AnalysisContext()
    var blockedSenders: Set<String> = []
    var now = Date()
    /// Older messages arrive already read, so an import does not show thousands of unread dots.
    var unreadWindowDays = 2.0
}

struct IngestSummary: Sendable, Equatable {
    var added = 0
    var duplicates = 0
    var personal = 0
    var transactions = 0
    var promotions = 0
    var otps = 0
    var reminders = 0
    var payments = 0
    var suspicious = 0
    var seconds = 0.0
}

struct StoreCounts: Sendable, Equatable {
    var messages = 0
    var personal = 0
    var transactions = 0
    var promotions = 0
    var otps = 0
    var reminders = 0
    var payments = 0
    var suspicious = 0
}

struct FinanceOverview: Sendable {
    var accounts: [AccountSummary] = []
    var months: [MonthSummary] = []
    var recurring: [RecurringPayment] = []
    var entryCount = 0
}

struct BackupMessage: Codable, Sendable {
    var s: String
    var b: String
    var d: Double
    var o: Bool
    var r: Bool
    var st: Bool
    var c: String?
}

struct BackupReminder: Codable, Sendable {
    var id: String
    var kind: String
    var title: String
    var subtitle: String?
    var due: Double
    var hasTime: Bool
    var amount: Int64?
    var reference: String?
    var notes: String
    var isDone: Bool
}

struct BackupFile: Codable, Sendable {
    var version = 1
    var created = Date()
    var messages: [BackupMessage] = []
    var reminders: [BackupReminder] = []
    /// The app's settings (rules, blocked senders and so on) as their own JSON.
    var settings: Data?
}

enum Fingerprint {
    private static let hex = Array("0123456789abcdef".utf8)

    /// The same sender, second, direction and text always give the same value,
    /// which is how a second import of one file adds nothing.
    static func of(_ m: IncomingMessage) -> String {
        let text = "\(m.sender)\u{1}\(Int(m.date.timeIntervalSince1970))\u{1}\(m.direction.rawValue)\u{1}\(m.body)"
        let digest = SHA256.hash(data: Data(text.utf8))
        var out = [UInt8]()
        out.reserveCapacity(32)
        for byte in digest.prefix(16) {
            out.append(hex[Int(byte >> 4)])
            out.append(hex[Int(byte & 15)])
        }
        return String(decoding: out, as: UTF8.self)
    }
}

enum ParallelAnalysis {
    /// Runs `work` for 0..<count on all cores and returns the results in order.
    static func run(count: Int, _ work: @Sendable (Int) -> Analysis) -> [Analysis] {
        guard count > 0 else { return [] }
        let out = UnsafeMutablePointer<Analysis?>.allocate(capacity: count)
        out.initialize(repeating: nil, count: count)
        defer {
            out.deinitialize(count: count)
            out.deallocate()
        }
        let box = PointerBox(pointer: out)
        DispatchQueue.concurrentPerform(iterations: count) { i in
            box.pointer[i] = work(i)
        }
        return (0..<count).compactMap { out[$0] }
    }

    private struct PointerBox: @unchecked Sendable {
        let pointer: UnsafeMutablePointer<Analysis?>
    }
}

/// Small database helpers that work on whichever context they are handed
/// (the screen's own, or a background one).
enum DB {
    static func thread(_ key: String, in ctx: ModelContext) throws -> ThreadRecord? {
        var d = FetchDescriptor<ThreadRecord>(predicate: #Predicate { $0.key == key })
        d.fetchLimit = 1
        return try ctx.fetch(d).first
    }

    static func preview(_ body: String) -> String {
        let flat = body.replacingOccurrences(of: "\n", with: " ")
        return flat.count > 140 ? String(flat.prefix(140)) : flat
    }

    /// Recounts one conversation from its messages; removes it when none are left.
    static func recalc(threadKey key: String, in ctx: ModelContext) throws {
        guard let t = try thread(key, in: ctx) else { return }
        let count = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key }))
        if count == 0 {
            ctx.delete(t)
            return
        }
        let unread = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key && $0.isRead == false }))
        var latest = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        latest.fetchLimit = 1
        var riskiest = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key }, sortBy: [SortDescriptor(\.risk, order: .reverse)])
        riskiest.fetchLimit = 1
        t.count = count
        t.unread = unread
        if let m = try ctx.fetch(latest).first {
            t.lastDate = m.date
            t.lastBody = preview(m.body)
        }
        t.maxRisk = try ctx.fetch(riskiest).first?.risk ?? 0
    }

    static func markRead(_ thread: ThreadRecord, in ctx: ModelContext) {
        guard thread.unread > 0 else { return }
        let key = thread.key
        if let unread = try? ctx.fetch(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key && $0.isRead == false })) {
            for m in unread { m.isRead = true }
        }
        thread.unread = 0
        try? ctx.save()
    }

    static func markUnread(_ thread: ThreadRecord, in ctx: ModelContext) {
        let key = thread.key
        var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key && $0.outgoing == false }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 1
        if let m = try? ctx.fetch(d).first, m.isRead {
            m.isRead = false
            thread.unread += 1
            try? ctx.save()
        }
    }

    /// Removes what was derived from the given messages (payments, offers, reminders, deliveries).
    static func deleteDerived(fingerprints: [String], in ctx: ModelContext) throws {
        // Reminders are matched in memory: the database cannot run "is in this list" on an optional column.
        let wanted = Set(fingerprints)
        let auto = try ctx.fetch(FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.isManual == false }))
        for reminder in auto {
            if let source = reminder.sourceFingerprint, wanted.contains(source) { ctx.delete(reminder) }
        }
        var start = 0
        while start < fingerprints.count {
            let chunk = Array(fingerprints[start..<min(start + 400, fingerprints.count)])
            try ctx.delete(model: LedgerRecord.self, where: #Predicate { chunk.contains($0.fingerprint) })
            try ctx.delete(model: OfferRecord.self, where: #Predicate { chunk.contains($0.fingerprint) })
            try ctx.delete(model: DeliveryRecord.self, where: #Predicate { chunk.contains($0.sourceFingerprint) })
            start += 400
        }
    }

    static func delete(_ message: MessageRecord, in ctx: ModelContext) {
        let key = message.threadKey
        let fp = message.fingerprint
        ctx.delete(message)
        try? ctx.save()
        try? deleteDerived(fingerprints: [fp], in: ctx)
        try? ctx.save()
        try? recalc(threadKey: key, in: ctx)
        try? ctx.save()
    }

    static func delete(_ thread: ThreadRecord, in ctx: ModelContext) {
        let key = thread.key
        let prints = ((try? ctx.fetch(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key }))) ?? []).map(\.fingerprint)
        try? ctx.delete(model: MessageRecord.self, where: #Predicate { $0.threadKey == key })
        try? deleteDerived(fingerprints: prints, in: ctx)
        ctx.delete(thread)
        try? ctx.save()
    }

    /// Files one message under another tab.
    static func move(_ message: MessageRecord, to category: MessageCategory, in ctx: ModelContext) {
        guard message.category != category.rawValue else { return }
        let oldKey = message.threadKey
        let newKey = message.senderKey + "|" + category.rawValue
        let old = try? thread(oldKey, in: ctx)
        var target = try? thread(newKey, in: ctx)
        if target == nil {
            let made = ThreadRecord(key: newKey, senderKey: message.senderKey, title: old?.title ?? message.sender, category: category.rawValue,
                                    lastBody: preview(message.body), lastDate: message.date)
            made.isBlocked = old?.isBlocked ?? false
            ctx.insert(made)
            target = made
        }
        message.category = category.rawValue
        message.threadKey = newKey
        message.userFiled = true
        try? ctx.save()
        try? recalc(threadKey: oldKey, in: ctx)
        try? recalc(threadKey: newKey, in: ctx)
        try? ctx.save()
    }

    /// Files a whole conversation under another tab.
    static func move(_ thread: ThreadRecord, to category: MessageCategory, in ctx: ModelContext) {
        guard thread.category != category.rawValue else { return }
        let oldKey = thread.key
        let newKey = thread.senderKey + "|" + category.rawValue
        let messages = (try? ctx.fetch(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == oldKey }))) ?? []
        if (try? self.thread(newKey, in: ctx)) == nil {
            let made = ThreadRecord(key: newKey, senderKey: thread.senderKey, title: thread.title, category: category.rawValue,
                                    lastBody: thread.lastBody, lastDate: thread.lastDate)
            made.pinRank = thread.pinRank
            made.isArchived = thread.isArchived
            made.isBlocked = thread.isBlocked
            made.isPrivate = thread.isPrivate
            ctx.insert(made)
        }
        for m in messages {
            m.category = category.rawValue
            m.threadKey = newKey
            m.userFiled = true
        }
        try? ctx.save()
        try? recalc(threadKey: oldKey, in: ctx)
        try? recalc(threadKey: newKey, in: ctx)
        try? ctx.save()
    }

    static func setBlocked(senderKey: String, blocked: Bool, in ctx: ModelContext) {
        let threads = (try? ctx.fetch(FetchDescriptor<ThreadRecord>(predicate: #Predicate { $0.senderKey == senderKey }))) ?? []
        for t in threads { t.isBlocked = blocked }
        try? ctx.save()
    }
}

/// Background work on the database: imports, clean-up, totals and backups.
@ModelActor
actor Store {
    // MARK: Import

    func ingest(_ items: [IngestItem], options: IngestOptions, progress: (@Sendable (Int, Int) -> Void)? = nil) throws -> IngestSummary {
        let started = Date()
        var summary = IngestSummary()
        let analyzer = MessageAnalyzer(context: options.context)
        let batchSize = 500
        let batchesPerContext = 8
        var index = 0
        var batchNumber = 0
        // A fresh context every few thousand rows keeps memory flat on a 100,000-message import.
        var ctx = ModelContext(modelContainer)
        ctx.autosaveEnabled = false
        var threads: [String: ThreadRecord] = [:]
        var merged: [String: ReminderRecord] = [:]
        var deliveries: [String: DeliveryRecord] = [:]

        while index < items.count {
            if batchNumber > 0, batchNumber % batchesPerContext == 0 {
                ctx = ModelContext(modelContainer)
                ctx.autosaveEnabled = false
                threads.removeAll(keepingCapacity: true)
                merged.removeAll(keepingCapacity: true)
                deliveries.removeAll(keepingCapacity: true)
            }
            let end = min(index + batchSize, items.count)
            let prints = items[index..<end].map { Fingerprint.of($0.message) }
            var seen = Set(try ctx.fetch(FetchDescriptor<MessageRecord>(predicate: #Predicate { prints.contains($0.fingerprint) })).map(\.fingerprint))
            // Reading the messages is the slow part, so every core shares it.
            let base = index
            let analyses = ParallelAnalysis.run(count: end - index) { analyzer.analyze(items[base + $0].message) }

            for offset in 0..<(end - index) {
                let item = items[index + offset]
                let fp = prints[offset]
                if seen.contains(fp) {
                    summary.duplicates += 1
                    continue
                }
                seen.insert(fp)
                let m = item.message
                let a = analyses[offset]
                let category = item.forcedCategory ?? a.category
                let senderKey = a.sender.key
                let blocked = a.blockedByRule || options.blockedSenders.contains(senderKey)
                let outgoing = m.direction == .outgoing
                let read = outgoing ? true : (item.isRead ?? (options.now.timeIntervalSince(m.date) > options.unreadWindowDays * 86_400))
                let threadKey = senderKey + "|" + category.rawValue

                let record = MessageRecord(fingerprint: fp, senderKey: senderKey, sender: m.sender, threadKey: threadKey, body: m.body, date: m.date,
                                           outgoing: outgoing, category: category.rawValue, confidence: a.confidence, isRead: read,
                                           isStarred: item.isStarred, risk: a.fraud.level.rawValue, otp: a.otp?.code, language: a.language.rawValue,
                                           amount: a.transaction?.amount, isCredit: a.transaction.map { $0.kind != .debit } ?? false,
                                           source: options.source, userFiled: item.forcedCategory != nil)
                ctx.insert(record)

                var thread = threads[threadKey]
                if thread == nil { thread = try DB.thread(threadKey, in: ctx) }
                if thread == nil {
                    let made = ThreadRecord(key: threadKey, senderKey: senderKey, title: a.sender.displayName, category: category.rawValue,
                                            lastBody: "", lastDate: .distantPast)
                    ctx.insert(made)
                    thread = made
                }
                if let t = thread {
                    threads[threadKey] = t
                    t.count += 1
                    if !read { t.unread += 1 }
                    if m.date >= t.lastDate {
                        t.lastDate = m.date
                        t.lastBody = DB.preview(m.body)
                    }
                    if a.fraud.level.rawValue > t.maxRisk { t.maxRisk = a.fraud.level.rawValue }
                    if blocked { t.isBlocked = true }
                }

                summary.added += 1
                switch category {
                case .personal: summary.personal += 1
                case .transaction: summary.transactions += 1
                case .promotion: summary.promotions += 1
                case .otp: summary.otps += 1
                }
                if a.isSuspicious { summary.suspicious += 1 }
                if blocked || outgoing { continue }

                if let t = a.transaction {
                    ctx.insert(LedgerRecord(fingerprint: fp, date: m.date, info: t))
                    summary.payments += 1
                }
                if let r = a.reminder {
                    let mergeKey = r.reference.map { r.kind.rawValue + "|" + $0 }
                    var existing: ReminderRecord?
                    if let k = mergeKey {
                        existing = merged[k]
                        if existing == nil {
                            var d = FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.mergeKey == k })
                            d.fetchLimit = 1
                            existing = try ctx.fetch(d).first
                        }
                    }
                    if let e = existing {
                        // A later message about the same booking or bill updates it.
                        e.due = r.due
                        e.hasTime = r.hasTime
                        if let amount = r.amount { e.amount = amount }
                        if let k = mergeKey { merged[k] = e }
                    } else {
                        let made = ReminderRecord(id: fp, kind: r.kind.rawValue, title: r.title, subtitle: r.subtitle, due: r.due, hasTime: r.hasTime,
                                                  amount: r.amount, reference: r.reference, isManual: false, sourceFingerprint: fp, mergeKey: mergeKey)
                        ctx.insert(made)
                        if let k = mergeKey { merged[k] = made }
                        summary.reminders += 1
                    }
                }
                if category == .promotion, !a.isSuspicious, let o = a.offer {
                    ctx.insert(OfferRecord(fingerprint: fp, merchant: o.merchant ?? a.sender.displayName, code: o.code, discount: o.discount,
                                           expires: o.expires, date: m.date, body: m.body))
                }
                if let d = a.delivery {
                    let key = d.trackingID ?? fp
                    var existing = deliveries[key]
                    if existing == nil {
                        var fd = FetchDescriptor<DeliveryRecord>(predicate: #Predicate { $0.key == key })
                        fd.fetchLimit = 1
                        existing = try ctx.fetch(fd).first
                    }
                    if let e = existing {
                        if m.date >= e.date {
                            e.status = d.status.rawValue
                            e.date = m.date
                            e.body = m.body
                            if let expected = d.expected { e.expected = expected }
                        }
                        deliveries[key] = e
                    } else {
                        let made = DeliveryRecord(key: key, sourceFingerprint: fp, merchant: d.merchant ?? d.courier ?? a.sender.displayName, courier: d.courier,
                                                  trackingID: d.trackingID, status: d.status.rawValue, expected: d.expected, date: m.date, body: m.body)
                        ctx.insert(made)
                        deliveries[key] = made
                    }
                }
            }
            try ctx.save()
            index = end
            batchNumber += 1
            progress?(index, items.count)
        }
        summary.seconds = Date().timeIntervalSince(started)
        return summary
    }

    // MARK: Counts

    func counts() throws -> StoreCounts {
        let ctx = ModelContext(modelContainer)
        var c = StoreCounts()
        c.messages = try ctx.fetchCount(FetchDescriptor<MessageRecord>())
        c.personal = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.category == "personal" }))
        c.transactions = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.category == "transaction" }))
        c.promotions = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.category == "promotion" }))
        c.otps = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.category == "otp" }))
        c.reminders = try ctx.fetchCount(FetchDescriptor<ReminderRecord>())
        c.payments = try ctx.fetchCount(FetchDescriptor<LedgerRecord>())
        c.suspicious = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.risk >= 2 }))
        return c
    }

    // MARK: Read state

    func markAllRead() throws {
        let ctx = ModelContext(modelContainer)
        ctx.autosaveEnabled = false
        while true {
            var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.isRead == false })
            d.fetchLimit = 2000
            let page = try ctx.fetch(d)
            if page.isEmpty { break }
            for m in page { m.isRead = true }
            try ctx.save()
        }
        for t in try ctx.fetch(FetchDescriptor<ThreadRecord>(predicate: #Predicate { $0.unread > 0 })) { t.unread = 0 }
        try ctx.save()
    }

    // MARK: Housekeeping

    /// Applies the user's "delete older…" choices. Starred messages always stay.
    @discardableResult
    func applyRetention(_ policy: RetentionPolicy, now: Date) throws -> Int {
        let ctx = ModelContext(modelContainer)
        ctx.autosaveEnabled = false
        var removed = 0
        var touched = Set<String>()

        func sweep(_ descriptor: FetchDescriptor<MessageRecord>) throws {
            var d = descriptor
            d.fetchLimit = 1000
            while true {
                let page = try ctx.fetch(d)
                if page.isEmpty { break }
                let prints = page.map(\.fingerprint)
                for m in page {
                    touched.insert(m.threadKey)
                    ctx.delete(m)
                }
                removed += page.count
                try ctx.save()
                try DB.deleteDerived(fingerprints: prints, in: ctx)
                try ctx.save()
            }
        }

        if let cutoff = policy.cutoff(for: .otp, isBlocked: false, now: now) {
            try sweep(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.category == "otp" && $0.date < cutoff && $0.isStarred == false }))
        }
        if let cutoff = policy.cutoff(for: .promotion, isBlocked: false, now: now) {
            try sweep(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.category == "promotion" && $0.date < cutoff && $0.isStarred == false }))
        }
        if let cutoff = policy.cutoff(for: .personal, isBlocked: true, now: now) {
            let blockedKeys = try ctx.fetch(FetchDescriptor<ThreadRecord>(predicate: #Predicate { $0.isBlocked })).map(\.key)
            var start = 0
            while start < blockedKeys.count {
                let chunk = Array(blockedKeys[start..<min(start + 200, blockedKeys.count)])
                try sweep(FetchDescriptor<MessageRecord>(predicate: #Predicate { chunk.contains($0.threadKey) && $0.date < cutoff && $0.isStarred == false }))
                start += 200
            }
        }
        for key in touched { try DB.recalc(threadKey: key, in: ctx) }
        try ctx.save()
        return removed
    }

    func eraseEverything() throws {
        let ctx = ModelContext(modelContainer)
        try ctx.delete(model: MessageRecord.self)
        try ctx.delete(model: ThreadRecord.self)
        try ctx.delete(model: LedgerRecord.self)
        try ctx.delete(model: ReminderRecord.self)
        try ctx.delete(model: OfferRecord.self)
        try ctx.delete(model: DeliveryRecord.self)
        try ctx.delete(model: DraftRecord.self)
        try ctx.save()
    }

    /// Removes the invented sample messages and everything derived from them.
    func removeSampleData() throws {
        let ctx = ModelContext(modelContainer)
        ctx.autosaveEnabled = false
        var touched = Set<String>()
        while true {
            var d = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.source == "sample" })
            d.fetchLimit = 1000
            let page = try ctx.fetch(d)
            if page.isEmpty { break }
            let prints = page.map(\.fingerprint)
            for m in page {
                touched.insert(m.threadKey)
                ctx.delete(m)
            }
            try ctx.save()
            try DB.deleteDerived(fingerprints: prints, in: ctx)
            try ctx.save()
        }
        for key in touched { try DB.recalc(threadKey: key, in: ctx) }
        try ctx.save()
    }

    // MARK: Finance

    func financeOverview(now: Date, calendar: Calendar) throws -> FinanceOverview {
        let ctx = ModelContext(modelContainer)
        let entries = try ctx.fetch(FetchDescriptor<LedgerRecord>()).map(\.entry)
        var o = FinanceOverview()
        o.entryCount = entries.count
        o.accounts = FinanceAggregator.accounts(from: entries).sorted { $0.lastActivity > $1.lastActivity }
        o.months = FinanceAggregator.months(from: entries, calendar: calendar).sorted { ($0.year, $0.month) > ($1.year, $1.month) }
        o.recurring = FinanceAggregator.recurring(from: entries, now: now)
        return o
    }

    func ledgerCSV(timeZone: TimeZone) throws -> String {
        let ctx = ModelContext(modelContainer)
        return FinanceAggregator.csv(from: try ctx.fetch(FetchDescriptor<LedgerRecord>()).map(\.entry), timeZone: timeZone)
    }

    // MARK: Widgets

    func widgetSnapshot(now: Date, calendar: Calendar, hideAmounts: Bool) throws -> WidgetSnapshot {
        let ctx = ModelContext(modelContainer)
        var snap = WidgetSnapshot()
        snap.hideAmounts = hideAmounts
        snap.updated = now
        var upcoming = FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.isDone == false && $0.due >= now }, sortBy: [SortDescriptor(\.due)])
        upcoming.fetchLimit = 6
        snap.reminders = try ctx.fetch(upcoming).map {
            WidgetSnapshot.Reminder(id: $0.id, title: $0.title, symbol: $0.kindValue.symbol, due: $0.due, hasTime: $0.hasTime)
        }
        let parts = calendar.dateComponents([.year, .month], from: now)
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.dateFormat = "MMMM yyyy"
        snap.monthLabel = f.string(from: now)
        if !hideAmounts, let start = calendar.date(from: parts) {
            let entries = try ctx.fetch(FetchDescriptor<LedgerRecord>(predicate: #Predicate { $0.date >= start })).map(\.entry)
            if let month = FinanceAggregator.months(from: entries, calendar: calendar).first(where: { $0.year == parts.year && $0.month == parts.month }) {
                snap.monthSpent = month.netSpent
                snap.monthReceived = month.received
                snap.topCategories = month.byCategory.filter { $0.key != .income && $0.value > 0 }.sorted { $0.value > $1.value }.prefix(3)
                    .map { WidgetSnapshot.Slice(name: $0.key.displayName, paise: $0.value) }
            }
        }
        return snap
    }

    /// The next reminders that still lie ahead, for scheduling notifications.
    func upcomingReminders(now: Date, limit: Int) throws -> [(id: String, title: String, subtitle: String, due: Date, hasTime: Bool)] {
        let ctx = ModelContext(modelContainer)
        var d = FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.isDone == false && $0.due > now }, sortBy: [SortDescriptor(\.due)])
        d.fetchLimit = limit
        return try ctx.fetch(d).map { (id: $0.id, title: $0.title, subtitle: $0.subtitle ?? $0.kindValue.displayName, due: $0.due, hasTime: $0.hasTime) }
    }

    // MARK: Backup

    func makeBackup(settings: Data?) throws -> BackupFile {
        let ctx = ModelContext(modelContainer)
        var file = BackupFile()
        file.settings = settings
        var offset = 0
        while true {
            var d = FetchDescriptor<MessageRecord>(sortBy: [SortDescriptor(\.date)])
            d.fetchLimit = 5000
            d.fetchOffset = offset
            let page = try ctx.fetch(d)
            if page.isEmpty { break }
            for m in page where m.source != "sample" {
                file.messages.append(BackupMessage(s: m.sender, b: m.body, d: m.date.timeIntervalSince1970, o: m.outgoing, r: m.isRead,
                                                   st: m.isStarred, c: m.userFiled ? m.category : nil))
            }
            offset += page.count
        }
        for r in try ctx.fetch(FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.isManual || $0.isDone })) {
            file.reminders.append(BackupReminder(id: r.id, kind: r.kind, title: r.title, subtitle: r.subtitle, due: r.due.timeIntervalSince1970,
                                                 hasTime: r.hasTime, amount: r.amount, reference: r.reference, notes: r.notes, isDone: r.isDone))
        }
        return file
    }

    func restore(_ file: BackupFile, options: IngestOptions, progress: (@Sendable (Int, Int) -> Void)? = nil) throws -> IngestSummary {
        let items = file.messages.map {
            IngestItem(IncomingMessage(sender: $0.s, body: $0.b, date: Date(timeIntervalSince1970: $0.d), direction: $0.o ? .outgoing : .incoming),
                       isRead: $0.r, isStarred: $0.st, forcedCategory: $0.c.flatMap { MessageCategory(rawValue: $0) })
        }
        var opts = options
        opts.source = "import"
        let summary = try ingest(items, options: opts, progress: progress)
        let ctx = ModelContext(modelContainer)
        for r in file.reminders {
            let id = r.id
            var d = FetchDescriptor<ReminderRecord>(predicate: #Predicate { $0.id == id })
            d.fetchLimit = 1
            if let existing = try ctx.fetch(d).first {
                existing.isDone = r.isDone
            } else if !r.id.isEmpty {
                let made = ReminderRecord(id: r.id, kind: r.kind, title: r.title, subtitle: r.subtitle, due: Date(timeIntervalSince1970: r.due),
                                          hasTime: r.hasTime, amount: r.amount, reference: r.reference, notes: r.notes, isManual: true,
                                          sourceFingerprint: nil, mergeKey: nil)
                made.isDone = r.isDone
                ctx.insert(made)
            }
        }
        try ctx.save()
        return summary
    }
}
