import WidgetKit
import SwiftUI
#if canImport(ActivityKit)
import ActivityKit
#endif

@main
struct MsgIQWidgetBundle: WidgetBundle {
    var body: some Widget {
        RemindersWidget()
        SpendingWidget()
        ReminderLiveActivity()
    }
}

private let brandBlue = Color(red: 0.16, green: 0.42, blue: 0.96)
private let brandMint = Color(red: 0.10, green: 0.70, blue: 0.55)

struct SnapshotEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot

    static var sample: SnapshotEntry {
        var s = WidgetSnapshot()
        let now = Date()
        s.reminders = [
            .init(id: "1", title: "Electricity bill", symbol: "bolt.fill", due: now.addingTimeInterval(86_400), hasTime: false),
            .init(id: "2", title: "Train to Pune", symbol: "tram.fill", due: now.addingTimeInterval(2 * 86_400), hasTime: true),
            .init(id: "3", title: "Doctor appointment", symbol: "stethoscope", due: now.addingTimeInterval(4 * 86_400), hasTime: true),
        ]
        s.monthLabel = "This month"
        s.monthSpent = 18_450_00
        s.monthReceived = 52_000_00
        s.topCategories = [.init(name: "Shopping", paise: 6_200_00), .init(name: "Food", paise: 4_100_00), .init(name: "Bills", paise: 3_300_00)]
        s.hideAmounts = false
        return SnapshotEntry(date: now, snapshot: s)
    }
}

struct SnapshotProvider: TimelineProvider {
    func placeholder(in context: Context) -> SnapshotEntry { .sample }

    func getSnapshot(in context: Context, completion: @escaping (SnapshotEntry) -> Void) {
        completion(context.isPreview ? .sample : SnapshotEntry(date: Date(), snapshot: WidgetSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SnapshotEntry>) -> Void) {
        let now = Date()
        let snapshot = WidgetSnapshot.load()
        // One entry now, and one each time a reminder passes so it drops off the list.
        var dates = [now]
        dates += snapshot.reminders.map(\.due).filter { $0 > now }.prefix(4)
        let entries = dates.map { SnapshotEntry(date: $0, snapshot: snapshot) }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(3600))))
    }
}

// MARK: - Reminders

struct RemindersWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MsgIQReminders", provider: SnapshotProvider()) { entry in
            RemindersWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "msgiq://reminders"))
        }
        .configurationDisplayName("Upcoming reminders")
        .description("Bills, tickets and appointments MsgIQ found in your messages.")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct RemindersWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    private var upcoming: [WidgetSnapshot.Reminder] {
        let startOfDay = Calendar.current.startOfDay(for: entry.date)
        return entry.snapshot.reminders.filter { $0.hasTime ? $0.due >= entry.date : $0.due >= startOfDay }
    }

    private func when(_ r: WidgetSnapshot.Reminder) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        if cal.isDate(r.due, inSameDayAs: entry.date) {
            if !r.hasTime { return "Today" }
            f.timeStyle = .short
            f.dateStyle = .none
            return f.string(from: r.due)
        }
        f.setLocalizedDateFormatFromTemplate(r.hasTime ? "d MMM j:mm" : "d MMM")
        return f.string(from: r.due)
    }

    var body: some View {
        switch family {
        case .accessoryRectangular:
            if let first = upcoming.first {
                VStack(alignment: .leading, spacing: 1) {
                    Label(first.title, systemImage: first.symbol).font(.headline).lineLimit(1)
                    Text(when(first)).font(.caption)
                    if upcoming.count > 1 { Text("+\(upcoming.count - 1) more").font(.caption2).foregroundStyle(.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Label("No reminders", systemImage: "bell")
            }
        default:
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Image(systemName: "bell.badge.fill").foregroundStyle(brandBlue)
                    Text("Reminders").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Spacer()
                }
                if upcoming.isEmpty {
                    Spacer()
                    Text("Nothing coming up").font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                } else {
                    ForEach(upcoming.prefix(family == .systemSmall ? 2 : 3)) { r in
                        HStack(spacing: 8) {
                            if family != .systemSmall { Image(systemName: r.symbol).foregroundStyle(brandBlue).frame(width: 20) }
                            VStack(alignment: .leading, spacing: 0) {
                                Text(r.title).font(.subheadline.weight(.medium)).lineLimit(1)
                                Text(when(r)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Spending

struct SpendingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "MsgIQSpending", provider: SnapshotProvider()) { entry in
            SpendingWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
                .widgetURL(URL(string: "msgiq://finance"))
        }
        .configurationDisplayName("Spending this month")
        .description("An estimate from your bank messages. Amounts stay hidden while Finance is locked.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct SpendingWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SnapshotEntry

    var body: some View {
        let s = entry.snapshot
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "chart.pie.fill").foregroundStyle(brandMint)
                Text(s.monthLabel.isEmpty ? "This month" : s.monthLabel).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                Spacer()
            }
            if s.hideAmounts {
                Spacer()
                Label("Locked", systemImage: "lock.fill").font(.headline)
                Text("Open MsgIQ to see spending").font(.caption).foregroundStyle(.secondary)
                Spacer()
            } else {
                Text(Rupees.short(s.monthSpent)).font(.title2.weight(.bold)).minimumScaleFactor(0.6).lineLimit(1)
                Text("spent, from SMS").font(.caption2).foregroundStyle(.secondary)
                if family == .systemMedium {
                    HStack(spacing: 10) {
                        ForEach(s.topCategories.prefix(3)) { c in
                            VStack(alignment: .leading, spacing: 0) {
                                Text(c.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                                Text(Rupees.short(c.paise)).font(.caption.weight(.semibold)).lineLimit(1)
                            }
                        }
                    }
                } else {
                    Text("In: \(Rupees.short(s.monthReceived))").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Live Activity

struct ReminderLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ReminderActivityAttributes.self) { context in
            HStack(spacing: 12) {
                Image(systemName: context.attributes.symbol).font(.title2).foregroundStyle(brandBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.title).font(.headline).lineLimit(1)
                    if !context.state.note.isEmpty { Text(context.state.note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer()
                Text(timerInterval: Date()...max(Date().addingTimeInterval(1), context.state.due), countsDown: true)
                    .font(.title3.weight(.semibold).monospacedDigit())
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: 90)
            }
            .padding()
            .activityBackgroundTint(Color(.systemBackground).opacity(0.85))
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Image(systemName: context.attributes.symbol).foregroundStyle(brandBlue)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.title).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: Date()...max(Date().addingTimeInterval(1), context.state.due), countsDown: true)
                        .monospacedDigit()
                        .frame(maxWidth: 70)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if !context.state.note.isEmpty { Text(context.state.note).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                }
            } compactLeading: {
                Image(systemName: context.attributes.symbol).foregroundStyle(brandBlue)
            } compactTrailing: {
                Text(timerInterval: Date()...max(Date().addingTimeInterval(1), context.state.due), countsDown: true)
                    .monospacedDigit()
                    .frame(maxWidth: 52)
            } minimal: {
                Image(systemName: context.attributes.symbol).foregroundStyle(brandBlue)
            }
            .widgetURL(URL(string: "msgiq://reminders"))
        }
    }
}
