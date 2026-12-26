import Foundation

/// The small shared space between the app, the SMS filter and the widgets.
/// It holds settings and a widget summary only. Message text is never put here.
enum AppGroup {
    static let id = "group.com.nirvaish.msgiq"
    static var defaults: UserDefaults { UserDefaults(suiteName: id) ?? .standard }
}

enum SharedKeys {
    /// JSON: user rules for the filter extension.
    static let filterRules = "filter.rules"
    /// JSON: sender key → category the user chose.
    static let filterLearned = "filter.learned"
    /// JSON: sender keys the user blocked.
    static let filterBlocked = "filter.blocked"
    /// JSON: `WidgetSnapshot`.
    static let widgetSnapshot = "widget.snapshot"
}

/// What the widgets show. Written by the app, read by the widget extension.
struct WidgetSnapshot: Codable, Equatable {
    struct Reminder: Codable, Equatable, Identifiable {
        var id: String
        var title: String
        var symbol: String
        var due: Date
        var hasTime: Bool
    }
    struct Slice: Codable, Equatable, Identifiable {
        var id: String { name }
        var name: String
        var paise: Int64
    }

    var reminders: [Reminder] = []
    var monthLabel: String = ""
    var monthSpent: Int64 = 0
    var monthReceived: Int64 = 0
    var topCategories: [Slice] = []
    /// True when the user locks Finance: the widget then shows no amounts.
    var hideAmounts: Bool = true
    var updated: Date = Date()

    static func load() -> WidgetSnapshot {
        guard let data = AppGroup.defaults.data(forKey: SharedKeys.widgetSnapshot),
              let snap = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else { return WidgetSnapshot() }
        return snap
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { AppGroup.defaults.set(data, forKey: SharedKeys.widgetSnapshot) }
    }
}

enum Rupees {
    /// 123456789 paise → "₹12,34,567" (Indian grouping, no paise) for small widget text.
    static func short(_ paise: Int64) -> String {
        let rupees = String(abs(paise) / 100)
        guard rupees.count > 3 else { return (paise < 0 ? "-₹" : "₹") + rupees }
        var head = String(rupees.dropLast(3))
        let tail = String(rupees.suffix(3))
        var groups: [String] = []
        while head.count > 2 {
            groups.insert(String(head.suffix(2)), at: 0)
            head = String(head.dropLast(2))
        }
        if !head.isEmpty { groups.insert(head, at: 0) }
        return (paise < 0 ? "-₹" : "₹") + groups.joined(separator: ",") + "," + tail
    }
}
