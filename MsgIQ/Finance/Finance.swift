import SwiftUI
import SwiftData
import Charts
import MsgIQCore

struct FinanceHome: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var phase
    @State private var unlocked = false
    @State private var overview = FinanceOverview()
    @State private var loaded = false
    @State private var csv: ShareFile?
    @State private var noDeviceLock = false

    private var locked: Bool { settings.financeLock && !unlocked }

    var body: some View {
        NavigationStack {
            Group {
                if locked {
                    LockedView(title: "Finance is locked", message: "Unlock to see spending and account activity worked out from your messages.") { await unlock() }
                } else if !loaded {
                    ProgressView()
                } else if overview.entryCount == 0 {
                    ScrollView {
                        EmptyState(symbol: "chart.pie.fill", title: "No payments found yet",
                                   message: "When you add bank, card, UPI or wallet messages, MsgIQ works out spending and account activity from them.")
                            .padding(.top, 40)
                    }
                } else {
                    content
                }
            }
            .navigationTitle(L("Finance"))
            .toolbar {
                if !locked && overview.entryCount > 0 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Toggle(isOn: $settings.showBalance) { Label("Show balances", systemImage: "eye") }
                            Button { Task { await exportCSV() } } label: { Label("Export as CSV", systemImage: "tablecells") }
                            if settings.financeLock {
                                Button { unlocked = false } label: { Label("Lock now", systemImage: "lock") }
                            }
                        } label: { Image(systemName: "ellipsis.circle") }
                            .accessibilityLabel("Finance options")
                    }
                }
            }
            .sheet(item: $csv) { file in ShareSheet(items: [file.url]) }
            .navigationDestination(for: AccountSummary.self) { AccountDetail(account: $0) }
            .alert("Set a passcode first", isPresented: $noDeviceLock) {
                Button("OK") {}
            } message: {
                Text("This iPhone has no passcode, so MsgIQ cannot lock Finance. It is shown unlocked.")
            }
        }
        .task(id: model.dataVersion) { if !locked { await load() } }
        .onChange(of: phase) { _, now in
            // Lock again whenever the app leaves the foreground.
            if now == .background && settings.financeLock { unlocked = false }
        }
    }

    private func unlock() async {
        switch await Biometrics.unlock(reason: "Show your finance summary") {
        case .unlocked:
            unlocked = true
            await load()
        case .noDeviceLock:
            noDeviceLock = true
            unlocked = true
            await load()
        case .failed:
            break
        }
    }

    private func load() async {
        if let o = try? await model.store.financeOverview(now: Date(), calendar: .current) { overview = o }
        loaded = true
    }

    private func exportCSV() async {
        guard let text = try? await model.store.ledgerCSV(timeZone: .current) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("MsgIQ-Transactions.csv")
        do {
            try Data(text.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            csv = ShareFile(url: url)
        } catch {
            model.say("Could not make the file")
        }
    }

    private func monthName(_ m: MonthSummary, short: Bool = false) -> String {
        var c = DateComponents()
        c.year = m.year
        c.month = m.month
        c.day = 1
        let date = Calendar.current.date(from: c) ?? Date()
        let f = DateFormatter()
        f.locale = Strings.locale
        f.dateFormat = short ? "MMM" : "LLLL yyyy"
        return f.string(from: date)
    }

    @ViewBuilder
    private var content: some View {
        let months = overview.months
        let current = months.last
        List {
            Section {
                Label("Estimates worked out from your messages. They are not live balances and may differ from your bank's records.", systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(Theme.subtle)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("finance-disclaimer")
            }
            if let m = current {
                Section(header: SectionHeaderText(monthName(m))) {
                    MoneyTiles(spent: m.netSpent, received: m.received)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    let cats = m.byCategory.filter { $0.value > 0 }.sorted { $0.value > $1.value }
                    if !cats.isEmpty {
                        Chart(cats, id: \.key) { item in
                            SectorMark(angle: .value("Amount", Double(item.value) / 100), innerRadius: .ratio(0.62), angularInset: 1.5)
                                .foregroundStyle(Theme.color(for: item.key))
                                .cornerRadius(3)
                        }
                        .frame(height: 170)
                        .accessibilityLabel("Spending by category")
                        ForEach(cats.prefix(6), id: \.key) { item in
                            HStack {
                                Circle().fill(Theme.color(for: item.key)).frame(width: 10, height: 10)
                                Text(item.key.displayName)
                                Spacer()
                                Text(Amounts.format(item.value, showPaise: false)).monospacedDigit().foregroundStyle(Theme.subtle)
                            }
                            .font(.subheadline)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            }
            if months.count > 1 {
                Section(header: SectionHeaderText("Month by month")) {
                    Chart(months.suffix(6)) { m in
                        BarMark(x: .value("Month", monthName(m, short: true)), y: .value("Spent", Double(m.netSpent) / 100))
                            .foregroundStyle(Theme.brand)
                            .cornerRadius(5)
                    }
                    .chartYAxis { AxisMarks(position: .leading) }
                    .frame(height: 170)
                    .accessibilityLabel("Spending in the last \(min(6, months.count)) months")
                }
            }
            Section {
                ForEach(overview.accounts) { account in
                    NavigationLink(value: account) { AccountRow(account: account, showBalance: settings.showBalance) }
                }
            } header: {
                Text("Accounts and cards").foregroundStyle(Theme.subtle)
            } footer: {
                Text("Balance powered by SMS. A balance is the last one a message mentioned, on the date shown.").foregroundStyle(Theme.subtle)
            }
            if !overview.recurring.isEmpty {
                Section {
                    ForEach(overview.recurring) { r in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(r.name).font(.body.weight(.medium))
                                if r.isSubscription { Text("Subscription").font(.caption2.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 2).background(Theme.violet.opacity(0.15), in: Capsule()) }
                                Spacer()
                                Text(Amounts.format(r.typicalAmount, showPaise: false)).monospacedDigit()
                            }
                            Text("\(r.cadence.rawValue.capitalized), seen \(r.occurrences) times. Next expected around \(settings.fullDate(r.nextExpected, withTime: false)).")
                                .font(.footnote)
                                .foregroundStyle(Theme.subtle)
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Repeating payments").foregroundStyle(Theme.subtle)
                } footer: {
                    Text("Found by spotting the same payee at a regular gap. The next date is a guess.").foregroundStyle(Theme.subtle)
                }
            }
        }
        .listStyle(.insetGrouped)
        .accessibilityIdentifier("finance-list")
    }
}



/// Side by side normally; one above the other at the accessibility text sizes.
struct MoneyTiles: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let spent: Int64
    let received: Int64
    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            MoneyTile(title: "Spent", amount: spent, tint: Theme.danger, symbol: "arrow.up.right")
            MoneyTile(title: "Received", amount: received, tint: Theme.mint, symbol: "arrow.down.left")
        }
    }
}

struct MoneyTile: View {
    let title: String
    let amount: Int64
    let tint: Color
    let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.footnote.weight(.semibold)).foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Text(Amounts.format(amount, showPaise: false)).font(.title3.weight(.bold)).monospacedDigit()
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct AccountRow: View {
    @EnvironmentObject private var settings: AppSettings
    let account: AccountSummary
    let showBalance: Bool

    private var symbol: String {
        switch account.instrument {
        case .creditCard, .debitCard, .card: return "creditcard.fill"
        case .wallet: return "wallet.bifold.fill"
        case .bankAccount: return "building.columns.fill"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).foregroundStyle(Theme.accent).frame(width: 38, height: 38)
                .background(Theme.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.title).font(.body.weight(.medium))
                Text("\(account.transactionCount) \(account.transactionCount == 1 ? "payment" : "payments"), last on \(settings.fullDate(account.lastActivity, withTime: false))").font(.footnote).foregroundStyle(Theme.subtle)
            }
            Spacer(minLength: 4)
            if let balance = account.lastReportedBalance {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(showBalance ? Amounts.format(balance, showPaise: false) : "₹ ••••").font(.subheadline.weight(.semibold)).monospacedDigit()
                    if let d = account.balanceDate { Text("as of \(settings.listDate(d))").font(.caption2).foregroundStyle(Theme.subtle) }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct AccountDetail: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var ctx
    @Query private var entries: [LedgerRecord]
    let account: AccountSummary

    init(account: AccountSummary) {
        self.account = account
        let key = account.key
        var d = FetchDescriptor<LedgerRecord>(predicate: #Predicate { $0.accountKey == key }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 500
        _entries = Query(d)
    }

    var body: some View {
        List {
            Section {
                if let balance = account.lastReportedBalance {
                    LabeledContent("Last balance in a message", value: settings.showBalance ? Amounts.format(balance) : "₹ ••••")
                    if let d = account.balanceDate { LabeledContent("Reported on", value: settings.fullDate(d)) }
                }
                if let limit = account.availableLimit {
                    LabeledContent("Available limit in a message", value: settings.showBalance ? Amounts.format(limit) : "₹ ••••")
                }
            } footer: {
                Text("From messages only. Check your bank's app or statement for the real figure.").foregroundStyle(Theme.subtle)
            }
            Section(header: SectionHeaderText("Payments")) {
                ForEach(entries) { e in
                    HStack(spacing: 10) {
                        Image(systemName: e.isMoneyIn ? "arrow.down.left.circle.fill" : "arrow.up.right.circle.fill")
                            .foregroundStyle(e.isMoneyIn ? Theme.mint : Theme.danger)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.counterparty ?? (e.isMoneyIn ? "Money in" : "Money out")).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text(settings.fullDate(e.date)).font(.caption).foregroundStyle(Theme.subtle)
                            Menu {
                                ForEach(ExpenseCategory.allCases, id: \.self) { c in
                                    Button(c.displayName) {
                                        e.category = c.rawValue
                                        try? ctx.save()
                                        Task { await model.refreshDerived() }
                                    }
                                }
                            } label: {
                                Text((ExpenseCategory(rawValue: e.category) ?? .other).displayName).font(.caption.weight(.semibold))
                            }
                            .accessibilityHint("Changes the category")
                        }
                        Spacer(minLength: 4)
                        Text((e.isMoneyIn ? "+" : "−") + Amounts.format(e.amount)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                }
            }
        }
        .navigationTitle(account.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ShareFile: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
