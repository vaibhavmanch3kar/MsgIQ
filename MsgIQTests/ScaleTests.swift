import XCTest
import SwiftData
import MsgIQCore
@testable import MsgIQ

/// Import, search and summary timings on invented datasets.
/// 1,000 and 10,000 always run. Set MSGIQ_BENCH_LARGE=1 for 20,000, 50,000 and 100,000
/// (with xcodebuild: TEST_RUNNER_MSGIQ_BENCH_LARGE=1).
final class ScaleTests: XCTestCase {
    private func run(_ size: Int) async throws {
        let config = ModelConfiguration(UUID().uuidString, schema: Persistence.schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
        let container = try ModelContainer(for: Persistence.schema, configurations: [config])
        let store = Store(modelContainer: container)
        let now = Date()

        var clock = Date()
        let items = SyntheticDataset.generate(count: size, seed: 2026, now: now).map { IngestItem($0.message) }
        let generate = Date().timeIntervalSince(clock)

        clock = Date()
        var options = IngestOptions()
        options.now = now
        let summary = try await store.ingest(items, options: options)
        let ingest = Date().timeIntervalSince(clock)
        XCTAssertEqual(summary.added + summary.duplicates, size)

        clock = Date()
        let counts = try await store.counts()
        let countTime = Date().timeIntervalSince(clock)
        XCTAssertEqual(counts.messages, summary.added)

        let ctx = ModelContext(container)
        clock = Date()
        var inbox = FetchDescriptor<ThreadRecord>(predicate: #Predicate { $0.category == "transaction" && $0.isArchived == false && $0.isBlocked == false },
                                                  sortBy: [SortDescriptor(\.pinRank, order: .reverse), SortDescriptor(\.lastDate, order: .reverse)])
        inbox.fetchLimit = 60
        let firstPage = try ctx.fetch(inbox)
        let inboxTime = Date().timeIntervalSince(clock)
        XCTAssertFalse(firstPage.isEmpty)

        clock = Date()
        let word = "debited"
        var search = FetchDescriptor<MessageRecord>(predicate: #Predicate { $0.body.localizedStandardContains(word) || $0.sender.localizedStandardContains(word) },
                                                    sortBy: [SortDescriptor(\.date, order: .reverse)])
        search.fetchLimit = 200
        let hits = try ctx.fetch(search)
        let searchTime = Date().timeIntervalSince(clock)

        clock = Date()
        let overview = try await store.financeOverview(now: now, calendar: .current)
        let financeTime = Date().timeIntervalSince(clock)
        XCTAssertGreaterThan(overview.entryCount, 0)

        clock = Date()
        let again = try await store.ingest(Array(items.prefix(min(size, 2_000))), options: options)
        let dedupTime = Date().timeIntervalSince(clock)
        XCTAssertEqual(again.added, 0)

        let line = String(format: "APPBENCH|%d|generate=%.2f|ingest=%.2f|perSecond=%.0f|counts=%.3f|inbox=%.3f|search=%.3f|searchHits=%d|finance=%.3f|dedup2k=%.2f|threads=%d",
                          size, generate, ingest, Double(size) / max(ingest, 0.001), countTime, inboxTime, searchTime, hits.count, financeTime, dedupTime,
                          try ctx.fetchCount(FetchDescriptor<ThreadRecord>()))
        print(line)
        let attachment = XCTAttachment(string: line)
        attachment.name = "benchmark-\(size)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private var large: Bool { ProcessInfo.processInfo.environment["MSGIQ_BENCH_LARGE"] == "1" }

    func testDataset001000() async throws { try await run(1_000) }
    func testDataset010000() async throws { try await run(10_000) }

    func testDataset020000() async throws {
        try XCTSkipUnless(large, "Set MSGIQ_BENCH_LARGE=1 to run")
        try await run(20_000)
    }

    func testDataset050000() async throws {
        try XCTSkipUnless(large, "Set MSGIQ_BENCH_LARGE=1 to run")
        try await run(50_000)
    }

    func testDataset100000() async throws {
        try XCTSkipUnless(large, "Set MSGIQ_BENCH_LARGE=1 to run")
        try await run(100_000)
    }
}
