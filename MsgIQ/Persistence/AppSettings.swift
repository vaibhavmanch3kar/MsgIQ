import Foundation
import SwiftUI
import MsgIQCore

enum SwipeAction: String, CaseIterable, Codable, Identifiable {
    case markRead, archive, delete, pin, moveTo, block, none
    var id: String { rawValue }
    var title: String {
        switch self {
        case .markRead: return "Mark read or unread"
        case .archive: return "Archive"
        case .delete: return "Delete"
        case .pin: return "Pin"
        case .moveTo: return "Move to"
        case .block: return "Block"
        case .none: return "Nothing"
        }
    }
    var symbol: String {
        switch self {
        case .markRead: return "envelope.open"
        case .archive: return "archivebox"
        case .delete: return "trash"
        case .pin: return "pin"
        case .moveTo: return "folder"
        case .block: return "hand.raised"
        case .none: return "circle.slash"
        }
    }
}

enum ThemeChoice: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "Use system theme"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

/// Everything the user can change in Settings. Kept in the app's own preferences;
/// only the filter rules are mirrored to the shared space for the SMS filter.
@MainActor
final class AppSettings: ObservableObject {
    let defaults: UserDefaults
    private let mirrorsToFilter: Bool

    @Published var onboardingDone: Bool { didSet { defaults.set(onboardingDone, forKey: "onboardingDone") } }
    /// "system" or a language code (en, mr, hi, gu, ta, te).
    @Published var language: String { didSet { defaults.set(language, forKey: "language"); Strings.select(language) } }
    @Published var theme: ThemeChoice { didSet { defaults.set(theme.rawValue, forKey: "theme") } }
    @Published var defaultFolder: MessageCategory { didSet { defaults.set(defaultFolder.rawValue, forKey: "defaultFolder") } }
    @Published var signature: String { didSet { defaults.set(signature, forKey: "signature") } }
    @Published var use24Hour: Bool { didSet { defaults.set(use24Hour, forKey: "use24Hour") } }
    /// 0 = small, 1 = standard, 2 = large, 3 = extra large (applied on top of the system text size).
    @Published var fontStep: Int { didSet { defaults.set(fontStep, forKey: "fontStep") } }
    @Published var showQuickReplies: Bool { didSet { defaults.set(showQuickReplies, forKey: "showQuickReplies") } }
    @Published var quickReplies: [String] { didSet { defaults.set(quickReplies, forKey: "quickReplies") } }
    @Published var financeLock: Bool { didSet { defaults.set(financeLock, forKey: "financeLock") } }
    @Published var showBalance: Bool { didSet { defaults.set(showBalance, forKey: "showBalance") } }
    @Published var leftSwipe: SwipeAction { didSet { defaults.set(leftSwipe.rawValue, forKey: "leftSwipe") } }
    @Published var rightSwipe: SwipeAction { didSet { defaults.set(rightSwipe.rawValue, forKey: "rightSwipe") } }
    @Published var retention: RetentionPolicy { didSet { saveJSON(retention, "retention") } }
    @Published var notifyReminders: Bool { didSet { defaults.set(notifyReminders, forKey: "notifyReminders") } }
    @Published var notifyScheduled: Bool { didSet { defaults.set(notifyScheduled, forKey: "notifyScheduled") } }
    @Published var reminderLeadMinutes: Int { didSet { defaults.set(reminderLeadMinutes, forKey: "reminderLeadMinutes") } }
    @Published var useAppleIntelligence: Bool { didSet { defaults.set(useAppleIntelligence, forKey: "useAppleIntelligence") } }
    @Published var rules: [UserRule] { didSet { saveJSON(rules, "rules"); mirror() } }
    @Published var learnedSenders: [String: MessageCategory] { didSet { saveJSON(learnedSenders, "learnedSenders"); mirror() } }
    @Published var blockedSenders: Set<String> { didSet { saveJSON(Array(blockedSenders), "blockedSenders"); mirror() } }
    @Published var lastBackup: Date? { didSet { defaults.set(lastBackup, forKey: "lastBackup") } }

    init(defaults: UserDefaults = .standard, mirrorsToFilter: Bool = true) {
        self.defaults = defaults
        self.mirrorsToFilter = mirrorsToFilter
        func json<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
            defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
        }
        onboardingDone = defaults.bool(forKey: "onboardingDone")
        language = defaults.string(forKey: "language") ?? "system"
        theme = ThemeChoice(rawValue: defaults.string(forKey: "theme") ?? "") ?? .system
        defaultFolder = MessageCategory(rawValue: defaults.string(forKey: "defaultFolder") ?? "") ?? .personal
        signature = defaults.string(forKey: "signature") ?? ""
        use24Hour = defaults.bool(forKey: "use24Hour")
        fontStep = defaults.object(forKey: "fontStep") as? Int ?? 1
        showQuickReplies = defaults.object(forKey: "showQuickReplies") as? Bool ?? true
        quickReplies = defaults.stringArray(forKey: "quickReplies") ?? QuickReplies.defaults
        financeLock = defaults.object(forKey: "financeLock") as? Bool ?? true
        showBalance = defaults.bool(forKey: "showBalance")
        leftSwipe = SwipeAction(rawValue: defaults.string(forKey: "leftSwipe") ?? "") ?? .markRead
        rightSwipe = SwipeAction(rawValue: defaults.string(forKey: "rightSwipe") ?? "") ?? .moveTo
        retention = json("retention", RetentionPolicy.self) ?? RetentionPolicy()
        notifyReminders = defaults.object(forKey: "notifyReminders") as? Bool ?? true
        notifyScheduled = defaults.object(forKey: "notifyScheduled") as? Bool ?? true
        reminderLeadMinutes = defaults.object(forKey: "reminderLeadMinutes") as? Int ?? 60
        useAppleIntelligence = defaults.object(forKey: "useAppleIntelligence") as? Bool ?? true
        rules = json("rules", [UserRule].self) ?? []
        learnedSenders = json("learnedSenders", [String: MessageCategory].self) ?? [:]
        blockedSenders = Set(json("blockedSenders", [String].self) ?? [])
        lastBackup = defaults.object(forKey: "lastBackup") as? Date
        Strings.select(language)
    }

    private func saveJSON<T: Encodable>(_ value: T, _ key: String) {
        if let data = try? JSONEncoder().encode(value) { defaults.set(data, forKey: key) }
    }

    /// Copies the rules (never any message) to where the SMS filter can read them.
    private func mirror() {
        guard mirrorsToFilter else { return }
        let shared = AppGroup.defaults
        if let d = try? JSONEncoder().encode(rules) { shared.set(d, forKey: SharedKeys.filterRules) }
        if let d = try? JSONEncoder().encode(learnedSenders) { shared.set(d, forKey: SharedKeys.filterLearned) }
        if let d = try? JSONEncoder().encode(Array(blockedSenders)) { shared.set(d, forKey: SharedKeys.filterBlocked) }
    }

    var analysisContext: AnalysisContext {
        AnalysisContext(rules: rules, learnedSenders: learnedSenders, timeZone: .current)
    }

    func ingestOptions(source: String) -> IngestOptions {
        var o = IngestOptions()
        o.source = source
        o.context = analysisContext
        o.blockedSenders = blockedSenders
        return o
    }

    var textScale: DynamicTypeSize? {
        switch fontStep {
        case 0: return .small
        case 2: return .xLarge
        case 3: return .xxxLarge
        default: return nil
        }
    }

    // MARK: Backup of settings

    private struct Portable: Codable {
        var rules: [UserRule]
        var learned: [String: MessageCategory]
        var blocked: [String]
        var signature: String
        var quickReplies: [String]
        var retention: RetentionPolicy
    }

    func exportPortable() -> Data? {
        try? JSONEncoder().encode(Portable(rules: rules, learned: learnedSenders, blocked: Array(blockedSenders), signature: signature,
                                           quickReplies: quickReplies, retention: retention))
    }

    func importPortable(_ data: Data?) {
        guard let data, let p = try? JSONDecoder().decode(Portable.self, from: data) else { return }
        rules = p.rules
        learnedSenders = p.learned
        blockedSenders = Set(p.blocked)
        signature = p.signature
        quickReplies = p.quickReplies
        retention = p.retention
    }

    func timeText(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Strings.locale
        f.dateFormat = use24Hour ? "HH:mm" : "h:mm a"
        return f.string(from: date)
    }

    /// "10:42", "Yesterday", "Mon", "12 Dec" or "12 Dec 2025" depending on how old the date is.
    func listDate(_ date: Date, now: Date = Date()) -> String {
        let cal = Calendar.current
        if cal.isDate(date, inSameDayAs: now) { return timeText(date) }
        if let y = cal.date(byAdding: .day, value: -1, to: now), cal.isDate(date, inSameDayAs: y) { return L("Yesterday") }
        let f = DateFormatter()
        f.locale = Strings.locale
        if now.timeIntervalSince(date) < 6 * 86_400, date < now {
            f.dateFormat = "EEE"
        } else if cal.component(.year, from: date) == cal.component(.year, from: now) {
            f.dateFormat = "d MMM"
        } else {
            f.dateFormat = "d MMM yyyy"
        }
        return f.string(from: date)
    }

    func fullDate(_ date: Date, withTime: Bool = true) -> String {
        let f = DateFormatter()
        f.locale = Strings.locale
        f.dateFormat = withTime ? (use24Hour ? "EEE, d MMM yyyy, HH:mm" : "EEE, d MMM yyyy, h:mm a") : "EEE, d MMM yyyy"
        return f.string(from: date)
    }
}
