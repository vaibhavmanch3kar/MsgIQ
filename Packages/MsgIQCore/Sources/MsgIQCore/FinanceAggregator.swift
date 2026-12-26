import Foundation

/// One transaction with the date of the message that reported it.
public struct LedgerEntry: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var date: Date
    public var info: TransactionInfo
    public var category: ExpenseCategory

    public init(id: String, date: Date, info: TransactionInfo, category: ExpenseCategory? = nil) {
        self.id = id
        self.date = date
        self.info = info
        self.category = category ?? info.category
    }
}

public struct AccountSummary: Hashable, Identifiable, Sendable {
    public var id: String { key }
    public var key: String
    public var institution: String
    public var instrument: Instrument
    public var mask: String?
    /// The most recent balance any message reported, and when. Not a live balance.
    public var lastReportedBalance: Paise?
    public var balanceDate: Date?
    public var availableLimit: Paise?
    public var lastActivity: Date
    public var transactionCount: Int

    public var title: String {
        let suffix = mask.map { " ••\($0)" } ?? ""
        return institution + suffix
    }
}

public struct MonthSummary: Equatable, Identifiable, Sendable {
    public var id: String { "\(year)-\(month)" }
    public var year: Int
    public var month: Int
    public var spent: Paise
    public var received: Paise
    public var refunds: Paise
    public var byCategory: [ExpenseCategory: Paise]
    public var count: Int
    /// Spending after refunds and reversals are taken off.
    public var netSpent: Paise { max(0, spent - refunds) }
}

public enum Cadence: String, Codable, Sendable {
    case weekly, monthly, quarterly, yearly

    public var days: Int {
        switch self { case .weekly: return 7; case .monthly: return 30; case .quarterly: return 91; case .yearly: return 365 }
    }
}

public struct RecurringPayment: Equatable, Identifiable, Sendable {
    public var id: String { name.lowercased() + "|" + cadence.rawValue }
    public var name: String
    public var typicalAmount: Paise
    public var cadence: Cadence
    public var occurrences: Int
    public var lastPaid: Date
    public var nextExpected: Date
    public var isSubscription: Bool
    public var category: ExpenseCategory
}

public enum FinanceAggregator {
    static let subscriptionBrands = ["netflix", "hotstar", "spotify", "prime", "youtube", "apple", "google", "sonyliv", "zee5", "icloud",
                                     "jiocinema", "gaana", "audible", "linkedin", "microsoft", "adobe", "chatgpt", "openai", "claude", "notion", "canva", "gym", "cult"]

    public static func accounts(from entries: [LedgerEntry]) -> [AccountSummary] {
        var map: [String: AccountSummary] = [:]
        for e in entries.sorted(by: { $0.date < $1.date }) {
            let key = e.info.accountKey
            var s = map[key] ?? AccountSummary(key: key, institution: e.info.institution, instrument: e.info.instrument, mask: e.info.accountMask,
                                                lastReportedBalance: nil, balanceDate: nil, availableLimit: nil, lastActivity: e.date, transactionCount: 0)
            s.transactionCount += 1
            s.lastActivity = max(s.lastActivity, e.date)
            if let b = e.info.balance { s.lastReportedBalance = b; s.balanceDate = e.date }
            if let l = e.info.availableLimit { s.availableLimit = l }
            map[key] = s
        }
        return map.values.sorted { $0.lastActivity > $1.lastActivity }
    }

    public static func months(from entries: [LedgerEntry], calendar: Calendar) -> [MonthSummary] {
        var map: [Int: MonthSummary] = [:]
        for e in entries {
            let c = calendar.dateComponents([.year, .month], from: e.date)
            guard let y = c.year, let m = c.month else { continue }
            let key = y * 100 + m
            var s = map[key] ?? MonthSummary(year: y, month: m, spent: 0, received: 0, refunds: 0, byCategory: [:], count: 0)
            s.count += 1
            switch e.info.kind {
            case .debit:
                s.spent += e.info.amount
                s.byCategory[e.category, default: 0] += e.info.amount
            case .credit:
                s.received += e.info.amount
            case .refund, .reversal:
                s.refunds += e.info.amount
            }
            map[key] = s
        }
        return map.keys.sorted(by: >).compactMap { map[$0] }
    }

    static func normalizedName(_ raw: String) -> String {
        var s = raw.lowercased()
        if let at = s.firstIndex(of: "@") { s = String(s[..<at]) }
        s = s.filter { $0.isLetter || $0 == " " }
        return s.split(separator: " ").prefix(2).joined(separator: " ")
    }

    static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid]
    }

    /// Payees paid at a steady interval for similar amounts, at least three times.
    public static func recurring(from entries: [LedgerEntry], now: Date) -> [RecurringPayment] {
        var groups: [String: [LedgerEntry]] = [:]
        for e in entries where e.info.kind == .debit {
            guard let party = e.info.counterparty else { continue }
            let key = normalizedName(party)
            guard key.count >= 3 else { continue }
            groups[key, default: []].append(e)
        }
        var result: [RecurringPayment] = []
        for (key, list) in groups where list.count >= 3 {
            let sorted = list.sorted { $0.date < $1.date }
            let gaps = zip(sorted, sorted.dropFirst()).map { $1.date.timeIntervalSince($0.date) / 86_400 }
            let gap = median(gaps)
            let cadence: Cadence
            switch gap {
            case 5.5...8.5: cadence = .weekly
            case 26...35: cadence = .monthly
            case 85...97: cadence = .quarterly
            case 350...380: cadence = .yearly
            default: continue
            }
            // Most gaps must agree with the cadence, otherwise it is just a shop visited often.
            let tolerance = Double(cadence.days) * 0.2 + 2
            let steady = gaps.filter { abs($0 - Double(cadence.days)) <= tolerance }.count
            guard Double(steady) >= Double(gaps.count) * 0.6 else { continue }
            let amounts = sorted.map { Double($0.info.amount) }
            let typical = median(amounts)
            guard typical > 0 else { continue }
            let similar = amounts.filter { abs($0 - typical) <= typical * 0.25 }.count
            let mandate = sorted.contains { $0.info.mentionsMandate }
            guard Double(similar) >= Double(amounts.count) * 0.6 || mandate else { continue }
            guard let last = sorted.last else { continue }
            let brandHit = subscriptionBrands.contains { key.contains($0) }
            let name = last.info.counterparty ?? key
            result.append(RecurringPayment(
                name: name, typicalAmount: Paise(typical), cadence: cadence, occurrences: sorted.count, lastPaid: last.date,
                nextExpected: last.date.addingTimeInterval(Double(cadence.days) * 86_400),
                isSubscription: brandHit || mandate || last.category == .entertainment, category: last.category))
        }
        return result.sorted { $0.nextExpected < $1.nextExpected }
    }

    // MARK: CSV

    static func csvField(_ value: String) -> String {
        var v = value.replacingOccurrences(of: "\r", with: " ").replacingOccurrences(of: "\n", with: " ")
        // A spreadsheet would run a cell that starts with one of these as a formula.
        if let first = v.first, "=+-@\t".contains(first) { v = "'" + v }
        if v.contains(",") || v.contains("\"") || v.contains("'") && v.hasPrefix("'") {
            v = "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return v
    }

    public static func csv(from entries: [LedgerEntry], timeZone: TimeZone) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = timeZone
        f.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = ["Date,Type,Amount (INR),Institution,Account,Instrument,UPI,Counterparty,Category,Reference,Balance reported (INR)"]
        for e in entries.sorted(by: { $0.date > $1.date }) {
            let i = e.info
            let amount = String(format: "%.2f", Double(i.amount) / 100)
            let balance = i.balance.map { String(format: "%.2f", Double($0) / 100) } ?? ""
            let row = [f.string(from: e.date), i.kind.rawValue, amount, i.institution, i.accountMask.map { "XX" + $0 } ?? "", i.instrument.rawValue,
                       i.isUPI ? "yes" : "no", i.counterparty ?? "", e.category.displayName, i.reference ?? "", balance]
            lines.append(row.map(csvField).joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }
}
