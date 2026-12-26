import Foundation

/// The two ways the app can run, decided at launch from what the system reports.
public enum MessagingMode: String, Codable, Sendable {
    /// The user chose MsgIQ as the default carrier messaging app (Apple allows this
    /// only for accounts registered in, and devices located in, the European Union).
    case fullCarrier
    /// Everywhere else, India included: iOS keeps SMS inside Apple Messages. MsgIQ
    /// filters unknown senders through Apple's filter extension and organises the
    /// messages the user imports, pastes or shares.
    case smartAssistant

    public var title: String {
        switch self {
        case .fullCarrier: return "Full Carrier Messaging"
        case .smartAssistant: return "Smart Assistant"
        }
    }
}

public enum FeatureStatus: String, Codable, CaseIterable, Sendable {
    case supportedTested = "Supported and tested"
    case pendingDevice = "Supported, pending physical-device testing"
    case regionRestricted = "Region-restricted"
    case entitlementRestricted = "Entitlement-restricted"
    case userAssisted = "User-assisted"
    case unsupportedByApple = "Unsupported by Apple"
    case notImplemented = "Not yet implemented"
}

public struct FeatureRow: Identifiable, Sendable {
    public var id: String { name }
    public var name: String
    public var smartAssistant: FeatureStatus
    public var fullCarrier: FeatureStatus
    public var note: String
}

/// The honest feature list shown inside the app (Settings → What works on this iPhone)
/// and mirrored in docs/FEATURE_MATRIX.md.
public enum CapabilityMatrix {
    public static let rows: [FeatureRow] = [
        FeatureRow(name: "Receive SMS, MMS and RCS inside MsgIQ", smartAssistant: .unsupportedByApple, fullCarrier: .entitlementRestricted,
                   note: "Needs Apple's Default Carrier Messaging App entitlement and an EU account and device."),
        FeatureRow(name: "Send SMS without leaving MsgIQ", smartAssistant: .userAssisted, fullCarrier: .entitlementRestricted,
                   note: "In Smart Assistant mode the system's own message sheet opens and you press Send."),
        FeatureRow(name: "Read messages already in Apple Messages", smartAssistant: .unsupportedByApple, fullCarrier: .unsupportedByApple,
                   note: "iOS gives no app access to the Messages history or to iMessage."),
        FeatureRow(name: "Sort unknown-sender SMS into Transactions, Promotions and Junk in Apple Messages", smartAssistant: .pendingDevice, fullCarrier: .pendingDevice,
                   note: "Done by the MsgIQ filter extension; you switch it on in Settings."),
        FeatureRow(name: "Import by paste, file or Share sheet", smartAssistant: .userAssisted, fullCarrier: .userAssisted,
                   note: "CSV, JSON, SMS Backup & Restore XML, or pasted text."),
        FeatureRow(name: "Smart inbox, search, star, archive, pin, rules", smartAssistant: .supportedTested, fullCarrier: .pendingDevice,
                   note: "Works on messages MsgIQ holds."),
        FeatureRow(name: "Finance from SMS", smartAssistant: .supportedTested, fullCarrier: .pendingDevice,
                   note: "Figures are what messages reported, not live bank balances."),
        FeatureRow(name: "Reminders with notifications", smartAssistant: .pendingDevice, fullCarrier: .pendingDevice,
                   note: "Extraction is tested; notification delivery needs a real iPhone."),
        FeatureRow(name: "Copy OTP from a message MsgIQ holds", smartAssistant: .supportedTested, fullCarrier: .pendingDevice,
                   note: "iOS itself offers codes from Apple Messages on the keyboard; MsgIQ cannot see those."),
        FeatureRow(name: "Scheduled sending", smartAssistant: .userAssisted, fullCarrier: .notImplemented,
                   note: "MsgIQ reminds you at the chosen time and opens the message ready to send."),
        FeatureRow(name: "Block a sender system-wide", smartAssistant: .unsupportedByApple, fullCarrier: .unsupportedByApple,
                   note: "MsgIQ can hide a sender inside MsgIQ and mark their SMS as junk through the filter."),
        FeatureRow(name: "Dual-SIM choice when sending", smartAssistant: .unsupportedByApple, fullCarrier: .entitlementRestricted,
                   note: "In Smart Assistant mode the system's sheet picks the line."),
        FeatureRow(name: "Summaries with Apple Intelligence", smartAssistant: .pendingDevice, fullCarrier: .pendingDevice,
                   note: "On supported iPhones; otherwise a built-in summary is used."),
        FeatureRow(name: "Live train status", smartAssistant: .notImplemented, fullCarrier: .notImplemented,
                   note: "Needs an online data source; MsgIQ makes no network calls."),
    ]
}

/// A short, deterministic digest used when Apple Intelligence is not available.
public enum Digest {
    public struct Input: Sendable {
        public var analyses: [Analysis]
        public var now: Date
        public init(analyses: [Analysis], now: Date) { self.analyses = analyses; self.now = now }
    }

    public static func summary(_ input: Input) -> [String] {
        var lines: [String] = []
        let transactions = input.analyses.compactMap { $0.transaction }
        let spent = transactions.filter { $0.kind == .debit }.reduce(Paise(0)) { $0 + $1.amount }
        let received = transactions.filter { $0.kind == .credit }.reduce(Paise(0)) { $0 + $1.amount }
        if spent > 0 {
            let n = transactions.filter { $0.kind == .debit }.count
            lines.append("\(n) payment\(n == 1 ? "" : "s") totalling \(Amounts.format(spent, showPaise: false)) reported.")
        }
        if received > 0 { lines.append("\(Amounts.format(received, showPaise: false)) received.") }
        let upcoming = input.analyses.compactMap { $0.reminder }.filter { $0.due >= input.now }.sorted { $0.due < $1.due }
        if let first = upcoming.first {
            lines.append("\(upcoming.count) upcoming date\(upcoming.count == 1 ? "" : "s"); next: \(first.title).")
        }
        let otps = input.analyses.filter { $0.otp != nil }.count
        if otps > 0 { lines.append("\(otps) one-time code\(otps == 1 ? "" : "s").") }
        let offers = input.analyses.filter { $0.category == .promotion && !$0.isSuspicious }.count
        if offers > 0 { lines.append("\(offers) promotional message\(offers == 1 ? "" : "s").") }
        let risky = input.analyses.filter { $0.isSuspicious }.count
        if risky > 0 { lines.append("\(risky) message\(risky == 1 ? "" : "s") with scam warning signs. Do not tap links in them.") }
        if lines.isEmpty { lines.append("Nothing that needs your attention.") }
        return lines
    }
}

/// Destinations the app may offer as actions. Each is the organisation's own
/// published address; the app opens them in the user's browser or dialler and
/// never contacts them itself.
public enum OfficialDestinations {
    public struct Destination: Identifiable, Sendable {
        public var id: String { title }
        public var title: String
        public var url: String
    }

    public static let reportCyberFraud = Destination(title: "Report on the National Cyber Crime Portal", url: "https://cybercrime.gov.in")
    public static let cyberHelpline = Destination(title: "Call cyber-fraud helpline 1930", url: "tel:1930")
    public static let reportSpamTelecom = Destination(title: "Report on Sanchar Saathi (Chakshu)", url: "https://sancharsaathi.gov.in")

    public static func actions(for kind: ReminderKind) -> [Destination] {
        switch kind {
        case .train:
            return [Destination(title: "Check PNR on Indian Railways", url: "https://www.indianrail.gov.in/enquiry/PNR/PnrEnquiry.html"),
                    Destination(title: "Open IRCTC", url: "https://www.irctc.co.in")]
        default:
            return []
        }
    }
}
