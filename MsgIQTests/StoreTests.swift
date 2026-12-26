import XCTest
import SwiftData
import IdentityLookup
import MsgIQCore
@testable import MsgIQ

/// Tests for the app's database layer. Every message here is invented.
final class StoreTests: XCTestCase {
    private func makeContainer() throws -> ModelContainer {
        let config = ModelConfiguration(UUID().uuidString, schema: Persistence.schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
        return try ModelContainer(for: Persistence.schema, configurations: [config])
    }

    private func sample(_ count: Int, seed: UInt64 = 7, now: Date = Date()) -> [IngestItem] {
        SyntheticDataset.generate(count: count, seed: seed, now: now).map { IngestItem($0.message) }
    }

    private func options(_ source: String = "import", now: Date = Date()) -> IngestOptions {
        var o = IngestOptions()
        o.source = source
        o.now = now
        return o
    }

    func testImportFilesEveryMessageOnce() async throws {
        let store = Store(modelContainer: try makeContainer())
        let items = sample(400)
        let first = try await store.ingest(items, options: options())
        XCTAssertEqual(first.added + first.duplicates, 400)
        XCTAssertGreaterThan(first.added, 300)
        let counts = try await store.counts()
        XCTAssertEqual(counts.messages, first.added)
        XCTAssertEqual(counts.personal + counts.transactions + counts.promotions + counts.otps, counts.messages)
        XCTAssertGreaterThan(counts.transactions, 0)
        XCTAssertGreaterThan(counts.otps, 0)
        XCTAssertGreaterThan(counts.payments, 0)

        let again = try await store.ingest(items, options: options())
        XCTAssertEqual(again.added, 0, "Importing the same messages twice must add nothing")
        XCTAssertEqual(again.duplicates, 400)
        let after = try await store.counts()
        XCTAssertEqual(after.messages, counts.messages)
        XCTAssertEqual(after.payments, counts.payments)
        XCTAssertEqual(after.reminders, counts.reminders)
    }

    func testThreadTotalsMatchMessages() async throws {
        let container = try makeContainer()
        let store = Store(modelContainer: container)
        _ = try await store.ingest(sample(600), options: options())
        let ctx = ModelContext(container)
        let threads = try ctx.fetch(FetchDescriptor<ThreadRecord>())
        XCTAssertFalse(threads.isEmpty)
        let total = threads.reduce(0) { $0 + $1.count }
        XCTAssertEqual(total, try ctx.fetchCount(FetchDescriptor<MessageRecord>()))
        for t in threads.prefix(40) {
            let key = t.key
            let n = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key }))
            XCTAssertEqual(n, t.count, "Thread \(key) count")
            let unread = try ctx.fetchCount(FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.threadKey == key && $0.isRead == false }))
            XCTAssertEqual(unread, t.unread, "Thread \(key) unread")
        }
    }

    func testOldImportsArriveReadAndNewOnesUnread() async throws {
        let container = try makeContainer()
        let store = Store(modelContainer: container)
        let now = Date()
        let old = IncomingMessage(sender: "+919800000001", body: "Reached home safely, will call later.", date: now.addingTimeInterval(-30 * 86_400), direction: .incoming)
        let new = IncomingMessage(sender: "+919800000002", body: "Are we still meeting for lunch today?", date: now.addingTimeInterval(-600), direction: .incoming)
        _ = try await store.ingest([IngestItem(old), IngestItem(new)], options: options(now: now))
        let ctx = ModelContext(container)
        let all = try ctx.fetch(FetchDescriptor<MessageRecord>())
        XCTAssertEqual(all.count, 2)
        XCTAssertEqual(all.first { $0.body.hasPrefix("Reached") }?.isRead, true)
        XCTAssertEqual(all.first { $0.body.hasPrefix("Are we") }?.isRead, false)
    }

    func testMovingAThreadKeepsEveryMessage() async throws {
        let container = try makeContainer()
        let store = Store(modelContainer: container)
        let now = Date()
        let texts = ["Hi, reached home safely", "Call me when you are free", "See you tomorrow at six"]
        let items = texts.enumerated().map { i, t in
            IngestItem(IncomingMessage(sender: "+919811122233", body: t, date: now.addingTimeInterval(Double(-i * 60)), direction: .incoming))
        }
        _ = try await store.ingest(items, options: options(now: now))
        let ctx = ModelContext(container)
        let before = try ctx.fetchCount(FetchDescriptor<MessageRecord>())
        let thread = try XCTUnwrap(try ctx.fetch(FetchDescriptor<ThreadRecord>()).first)
        DB.move(thread, to: .promotion, in: ctx)
        try ctx.save()
        XCTAssertEqual(try ctx.fetchCount(FetchDescriptor<MessageRecord>()), before)
        let moved = try ctx.fetch(FetchDescriptor<MessageRecord>())
        XCTAssertTrue(moved.allSatisfy { $0.category == "promotion" })
        let threads = try ctx.fetch(FetchDescriptor<ThreadRecord>())
        XCTAssertEqual(threads.reduce(0) { $0 + $1.count }, before)
        XCTAssertTrue(threads.allSatisfy { $0.category == "promotion" })
    }

    func testBlockedSenderStaysOutOfTheInbox() async throws {
        let container = try makeContainer()
        let store = Store(modelContainer: container)
        var o = options()
        let sender = "+919877700011"
        o.blockedSenders = [SenderAnalyzer.analyze(sender).key]
        _ = try await store.ingest([IngestItem(IncomingMessage(sender: sender, body: "Hello, call me back", date: Date(), direction: .incoming))], options: o)
        let ctx = ModelContext(container)
        let threads = try ctx.fetch(FetchDescriptor<ThreadRecord>())
        XCTAssertEqual(threads.count, 1)
        XCTAssertTrue(threads[0].isBlocked)
    }

    func testCleanUpDeletesOldOTPsButKeepsStarredOnes() async throws {
        let container = try makeContainer()
        let store = Store(modelContainer: container)
        let now = Date()
        let old = now.addingTimeInterval(-20 * 86_400)
        let a = IncomingMessage(sender: "AX-ICICIB", body: "482913 is your OTP for login to ICICI Bank. Do not share it with anyone.", date: old, direction: .incoming)
        let b = IncomingMessage(sender: "AX-ICICIB", body: "771204 is your OTP for login to ICICI Bank. Do not share it with anyone.", date: old.addingTimeInterval(60), direction: .incoming)
        let fresh = IncomingMessage(sender: "AX-ICICIB", body: "905512 is your OTP for login to ICICI Bank. Do not share it with anyone.", date: now.addingTimeInterval(-300), direction: .incoming)
        _ = try await store.ingest([IngestItem(a), IngestItem(b, isStarred: true), IngestItem(fresh)], options: options(now: now))
        let before = try await store.counts()
        XCTAssertEqual(before.otps, 3)
        let removed = try await store.applyRetention(RetentionPolicy(otpDays: 7), now: now)
        XCTAssertEqual(removed, 1)
        let ctx = ModelContext(container)
        let left = try ctx.fetch(FetchDescriptor<MessageRecord>())
        XCTAssertEqual(left.count, 2)
        XCTAssertTrue(left.contains { $0.isStarred })
        XCTAssertFalse(left.contains { $0.otp == "482913" })
    }

    func testEraseRemovesEverything() async throws {
        let store = Store(modelContainer: try makeContainer())
        _ = try await store.ingest(sample(200), options: options())
        try await store.eraseEverything()
        let counts = try await store.counts()
        XCTAssertEqual(counts, StoreCounts())
    }

    func testSampleDataCanBeRemovedWithoutTouchingRealMessages() async throws {
        let store = Store(modelContainer: try makeContainer())
        _ = try await store.ingest(sample(150), options: options("sample"))
        let mine = IncomingMessage(sender: "+919800055555", body: "This one is mine, keep it.", date: Date(), direction: .incoming)
        _ = try await store.ingest([IngestItem(mine)], options: options("manual"))
        try await store.removeSampleData()
        let counts = try await store.counts()
        XCTAssertEqual(counts.messages, 1)
        XCTAssertEqual(counts.payments, 0)
    }

    func testFinanceOverviewAndCSV() async throws {
        let store = Store(modelContainer: try makeContainer())
        _ = try await store.ingest(sample(800), options: options())
        let overview = try await store.financeOverview(now: Date(), calendar: .current)
        XCTAssertGreaterThan(overview.entryCount, 0)
        XCTAssertFalse(overview.accounts.isEmpty)
        XCTAssertFalse(overview.months.isEmpty)
        let order = overview.months.map { $0.year * 12 + $0.month }
        XCTAssertEqual(order, order.sorted(), "months run oldest to newest, so the screen shows the latest one")
        let csv = try await store.ledgerCSV(timeZone: .current)
        let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        XCTAssertGreaterThan(lines.count, 1, "A header line plus at least one payment")
        XCTAssertTrue(lines[0].lowercased().contains("date"))
    }

    func testWidgetSnapshotHidesAmountsWhenFinanceIsLocked() async throws {
        let store = Store(modelContainer: try makeContainer())
        _ = try await store.ingest(sample(500), options: options())
        let locked = try await store.widgetSnapshot(now: Date(), calendar: .current, hideAmounts: true)
        XCTAssertTrue(locked.hideAmounts)
        XCTAssertEqual(locked.monthSpent, 0)
        XCTAssertEqual(locked.monthReceived, 0)
        XCTAssertTrue(locked.topCategories.isEmpty)
        let data = try JSONEncoder().encode(locked)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("OTP"), "The widget summary must not carry message text")
    }

    // MARK: Backup

    func testBackupIsEncryptedAndRoundTrips() async throws {
        let source = Store(modelContainer: try makeContainer())
        _ = try await source.ingest(sample(300), options: options())
        let file = try await source.makeBackup(settings: nil)
        let sourceCounts = try await source.counts()
        XCTAssertEqual(file.messages.count, sourceCounts.messages)

        let plain = try JSONEncoder().encode(file)
        let sealed = try BackupCrypto.seal(plain, passphrase: "correct horse battery", rounds: 2_000)
        XCTAssertTrue(sealed.starts(with: BackupCrypto.magic))
        let body = try XCTUnwrap(file.messages.first?.b)
        XCTAssertNil(sealed.range(of: Data(body.utf8)), "Message text must not be readable in the backup file")

        XCTAssertThrowsError(try BackupCrypto.open(sealed, passphrase: "wrong passphrase"))
        var damaged = sealed
        damaged[damaged.count - 5] ^= 0xFF
        XCTAssertThrowsError(try BackupCrypto.open(damaged, passphrase: "correct horse battery"))

        let opened = try BackupCrypto.open(sealed, passphrase: "correct horse battery")
        let decoded = try JSONDecoder().decode(BackupFile.self, from: opened)
        let target = Store(modelContainer: try makeContainer())
        let summary = try await target.restore(decoded, options: options())
        XCTAssertEqual(summary.added, file.messages.count)
        let a = try await source.counts()
        let b = try await target.counts()
        XCTAssertEqual(a.messages, b.messages)
        XCTAssertEqual(a.transactions, b.transactions)
        XCTAssertEqual(a.payments, b.payments)
    }

    func testDefaultKeyStretchingIsSlowEnoughToMatter() {
        XCTAssertGreaterThanOrEqual(BackupCrypto.rounds, 200_000)
    }

    // MARK: Small pieces

    func testRupeesUseIndianGrouping() {
        XCTAssertEqual(Rupees.short(123_456_789), "₹12,34,567")
        XCTAssertEqual(Rupees.short(99_900), "₹999")
        XCTAssertEqual(Rupees.short(100_000), "₹1,000")
        XCTAssertEqual(Rupees.short(-250_000), "-₹2,500")
    }

    func testEveryLanguageHasEveryPhrase() {
        for (english, row) in Strings.table {
            XCTAssertEqual(row.count, 5, "\(english) needs mr, hi, gu, ta and te")
            XCTAssertFalse(row.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }, "\(english) has an empty translation")
        }
    }

    func testFilterMapsVerdictsToAppleActions() {
        func check(_ verdict: FilterVerdict, _ action: ILMessageFilterAction, _ sub: ILMessageFilterSubAction, line: UInt = #line) {
            let mapped = FilterDecision.map(verdict)
            XCTAssertEqual(mapped.action.rawValue, action.rawValue, line: line)
            XCTAssertEqual(mapped.subAction.rawValue, sub.rawValue, line: line)
        }
        check(.allow, .allow, ILMessageFilterSubAction.none)
        check(.junk, .junk, ILMessageFilterSubAction.none)
        check(.transactionFinance, .transaction, .transactionalFinance)
        check(.promotionCoupons, .promotion, .promotionalCoupons)
        check(.transactionCarrier, .transaction, ILMessageFilterSubAction.none)
    }

    func testFilterNeverHidesAOneTimeCodeAndHonoursBlocks() {
        var settings = FilterSettings()
        let otp = FilterDecision.verdict(sender: "AX-HDFCBK", body: "482913 is your OTP for HDFC Bank NetBanking. Do not share it with anyone.", settings: settings)
        XCTAssertEqual(otp, .allow)
        let debit = FilterDecision.verdict(sender: "VM-HDFCBK", body: "Rs.1,250.00 debited from A/c XX1234 on 20-12-26 to SWIGGY. UPI Ref 412345678901. Avl Bal Rs.45,200.50", settings: settings)
        XCTAssertEqual(debit, .transactionFinance)
        settings.blocked = [SenderAnalyzer.analyze("VM-HDFCBK").key]
        XCTAssertEqual(FilterDecision.verdict(sender: "VM-HDFCBK", body: "Rs.10 debited from A/c XX1234", settings: settings), .junk)
        settings.blocked = []
        settings.rules = [UserRule(field: .body, match: .contains, pattern: "lottery", action: .block)]
        XCTAssertEqual(FilterDecision.verdict(sender: "+919800000009", body: "You won a lottery, reply now", settings: settings), .junk)
    }
}
