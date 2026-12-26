import Foundation

// MARK: - Basic values

/// Money in paise (1 rupee = 100 paise). Integers avoid rounding drift in totals.
public typealias Paise = Int64

public enum MessageCategory: String, Codable, CaseIterable, Sendable {
    case personal, transaction, promotion, otp
}

public enum MessageDirection: String, Codable, Sendable {
    case incoming, outgoing
}

public enum AppLanguage: String, Codable, CaseIterable, Sendable {
    case english = "en", hindi = "hi", marathi = "mr", gujarati = "gu", tamil = "ta", telugu = "te", other = "und"

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .hindi: return "हिन्दी"
        case .marathi: return "मराठी"
        case .gujarati: return "ગુજરાતી"
        case .tamil: return "தமிழ்"
        case .telugu: return "తెలుగు"
        case .other: return "Other"
        }
    }
}

/// One message as the engine sees it. It never holds anything the user did not
/// hand to the app (import, paste, share) or that the system did not deliver to
/// it (carrier messaging where Apple allows it).
public struct IncomingMessage: Codable, Equatable, Sendable {
    public var sender: String
    public var body: String
    public var date: Date
    public var direction: MessageDirection

    public init(sender: String, body: String, date: Date, direction: MessageDirection = .incoming) {
        self.sender = sender
        self.body = body
        self.date = date
        self.direction = direction
    }
}

// MARK: - Sender

public enum SenderKind: String, Codable, Sendable {
    case phoneNumber, header, shortCode, rcsAgent, email, unknown
}

/// The suffix TRAI's DLT rules add to a commercial header.
public enum HeaderPurpose: String, Codable, Sendable {
    case promotional = "P", service = "S", transactional = "T", government = "G"
}

public enum Sector: String, Codable, Sendable {
    case bank, card, wallet, telecom, ecommerce, travel, government, insurance, utility
    case courier, food, health, education, investment, entertainment, other
}

public struct SenderInfo: Codable, Equatable, Sendable {
    public var raw: String
    public var kind: SenderKind
    /// The header without the operator prefix and purpose suffix, upper-cased ("HDFCBK").
    public var entity: String?
    public var purpose: HeaderPurpose?
    public var brand: String?
    public var sector: Sector?
    /// Messages with the same key belong to one conversation.
    public var key: String
    public var displayName: String
}

// MARK: - Extraction results

public struct OTPResult: Codable, Equatable, Sendable {
    public var code: String
    /// What the code is for, when the message says so ("HDFC Bank", "login").
    public var purpose: String?
    public var validMinutes: Int?
}

public enum TransactionKind: String, Codable, Sendable {
    case debit, credit, refund, reversal
}

public enum Instrument: String, Codable, Sendable {
    case bankAccount, creditCard, debitCard, card, wallet
}

public enum ExpenseCategory: String, Codable, CaseIterable, Sendable {
    case food, groceries, shopping, travel, fuel, utilities, entertainment, health
    case education, insurance, investment, emi, rent, transfer, cash, income, other

    public var displayName: String {
        switch self {
        case .food: return "Food & dining"
        case .groceries: return "Groceries"
        case .shopping: return "Shopping"
        case .travel: return "Travel"
        case .fuel: return "Fuel"
        case .utilities: return "Bills & utilities"
        case .entertainment: return "Entertainment"
        case .health: return "Health"
        case .education: return "Education"
        case .insurance: return "Insurance"
        case .investment: return "Investments"
        case .emi: return "EMI & loans"
        case .rent: return "Rent"
        case .transfer: return "Transfers"
        case .cash: return "Cash withdrawal"
        case .income: return "Income"
        case .other: return "Other"
        }
    }
}

public struct TransactionInfo: Codable, Equatable, Sendable {
    public var kind: TransactionKind
    public var amount: Paise
    public var instrument: Instrument
    public var isUPI: Bool
    public var institution: String
    /// Last digits of the account or card as the message printed them.
    public var accountMask: String?
    public var counterparty: String?
    public var balance: Paise?
    public var availableLimit: Paise?
    public var reference: String?
    public var category: ExpenseCategory
    public var mentionsMandate: Bool

    public init(kind: TransactionKind, amount: Paise, instrument: Instrument, isUPI: Bool, institution: String,
                accountMask: String? = nil, counterparty: String? = nil, balance: Paise? = nil, availableLimit: Paise? = nil,
                reference: String? = nil, category: ExpenseCategory, mentionsMandate: Bool) {
        self.kind = kind
        self.amount = amount
        self.instrument = instrument
        self.isUPI = isUPI
        self.institution = institution
        self.accountMask = accountMask
        self.counterparty = counterparty
        self.balance = balance
        self.availableLimit = availableLimit
        self.reference = reference
        self.category = category
        self.mentionsMandate = mentionsMandate
    }

    /// Stable identity for the account this entry belongs to.
    public var accountKey: String {
        "\(institution.uppercased())|\(instrument == .creditCard ? "CC" : instrument == .wallet ? "W" : "A")|\(accountMask ?? "-")"
    }

    /// Debits count as money out, refunds and reversals as money back.
    public var signedAmount: Paise {
        switch kind {
        case .debit: return -amount
        case .credit, .refund, .reversal: return amount
        }
    }
}

public enum ReminderKind: String, Codable, CaseIterable, Sendable {
    case train, flight, bus, hotel, movie, doctor, school, electricityBill, creditCardDue
    case insurance, emi, subscription, delivery, bill, custom

    public var displayName: String {
        switch self {
        case .train: return "Train journey"
        case .flight: return "Flight"
        case .bus: return "Bus ticket"
        case .hotel: return "Hotel stay"
        case .movie: return "Movie"
        case .doctor: return "Doctor appointment"
        case .school: return "School"
        case .electricityBill: return "Electricity bill"
        case .creditCardDue: return "Credit card due"
        case .insurance: return "Insurance renewal"
        case .emi: return "EMI"
        case .subscription: return "Subscription renewal"
        case .delivery: return "Delivery"
        case .bill: return "Bill"
        case .custom: return "Reminder"
        }
    }

    /// SF Symbol name used by the app; kept here so widgets and the app agree.
    public var symbol: String {
        switch self {
        case .train: return "tram.fill"
        case .flight: return "airplane"
        case .bus: return "bus.fill"
        case .hotel: return "bed.double.fill"
        case .movie: return "film.fill"
        case .doctor: return "stethoscope"
        case .school: return "graduationcap.fill"
        case .electricityBill: return "bolt.fill"
        case .creditCardDue: return "creditcard.fill"
        case .insurance: return "shield.lefthalf.filled"
        case .emi: return "indianrupeesign.circle.fill"
        case .subscription: return "arrow.triangle.2.circlepath"
        case .delivery: return "shippingbox.fill"
        case .bill: return "doc.text.fill"
        case .custom: return "bell.fill"
        }
    }
}

public struct ReminderCandidate: Codable, Equatable, Sendable {
    public var kind: ReminderKind
    public var title: String
    public var subtitle: String?
    public var due: Date
    public var hasTime: Bool
    public var amount: Paise?
    /// PNR, booking id, policy number, consumer number and the like.
    public var reference: String?
    public var details: [String: String]
}

public struct OfferInfo: Codable, Equatable, Sendable {
    public var merchant: String?
    public var code: String?
    public var discount: String?
    public var expires: Date?
}

public enum DeliveryStatus: String, Codable, Sendable {
    case ordered, shipped, outForDelivery, delivered, delayed, attemptFailed, returned

    public var displayName: String {
        switch self {
        case .ordered: return "Order placed"
        case .shipped: return "Shipped"
        case .outForDelivery: return "Out for delivery"
        case .delivered: return "Delivered"
        case .delayed: return "Delayed"
        case .attemptFailed: return "Delivery attempt failed"
        case .returned: return "Returned"
        }
    }
}

public struct DeliveryInfo: Codable, Equatable, Sendable {
    public var merchant: String?
    public var courier: String?
    public var trackingID: String?
    public var status: DeliveryStatus
    public var expected: Date?
}

// MARK: - Fraud

public enum RiskLevel: Int, Codable, Comparable, Sendable {
    case none = 0, low, medium, high
    public static func < (a: RiskLevel, b: RiskLevel) -> Bool { a.rawValue < b.rawValue }

    public var displayName: String {
        switch self {
        case .none: return "No warning signs found"
        case .low: return "Minor warning signs"
        case .medium: return "Looks suspicious"
        case .high: return "Likely a scam"
        }
    }
}

public struct FraudReason: Codable, Equatable, Sendable {
    public var code: String
    public var explanation: String
    public var weight: Int
}

public struct URLFinding: Codable, Equatable, Sendable {
    public var url: String
    public var host: String
    public var registeredDomain: String
    public var issues: [String]
    public var isOfficial: Bool
}

public struct FraudAssessment: Codable, Equatable, Sendable {
    public var score: Int
    public var level: RiskLevel
    public var reasons: [FraudReason]
    public var urls: [URLFinding]

    public static let clean = FraudAssessment(score: 0, level: .none, reasons: [], urls: [])
}

// MARK: - Analysis

public struct Analysis: Codable, Equatable, Sendable {
    public var sender: SenderInfo
    public var category: MessageCategory
    /// 0…1. Below `Classifier.reviewThreshold` the app marks the message "needs a look".
    public var confidence: Double
    public var reasons: [String]
    public var language: AppLanguage
    public var otp: OTPResult?
    public var transaction: TransactionInfo?
    public var reminder: ReminderCandidate?
    public var offer: OfferInfo?
    public var delivery: DeliveryInfo?
    public var fraud: FraudAssessment
    /// True when a user rule said this sender or text is blocked.
    public var blockedByRule: Bool

    public var isSuspicious: Bool { fraud.level >= .medium }
    public var needsReview: Bool { confidence < Classifier.reviewThreshold }
}

// MARK: - User rules and feedback

public struct UserRule: Codable, Equatable, Identifiable, Sendable {
    public enum Field: String, Codable, CaseIterable, Sendable { case sender, body }
    public enum Match: String, Codable, CaseIterable, Sendable { case contains, equals, startsWith, regex }
    public enum Action: String, Codable, CaseIterable, Sendable {
        case personal, transaction, promotion, otp, block
    }

    public var id: UUID
    public var field: Field
    public var match: Match
    public var pattern: String
    public var action: Action
    public var isEnabled: Bool

    public init(id: UUID = UUID(), field: Field, match: Match, pattern: String, action: Action, isEnabled: Bool = true) {
        self.id = id
        self.field = field
        self.match = match
        self.pattern = pattern
        self.action = action
        self.isEnabled = isEnabled
    }

    public func matches(sender: String, body: String) -> Bool {
        guard isEnabled, !pattern.isEmpty else { return false }
        let value = (field == .sender ? sender : body)
        switch match {
        case .contains: return value.range(of: pattern, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        case .equals: return value.compare(pattern, options: [.caseInsensitive]) == .orderedSame
        case .startsWith: return value.lowercased().hasPrefix(pattern.lowercased())
        case .regex:
            // A user's pattern may be invalid; an invalid pattern matches nothing.
            guard pattern.count <= 200,
                  let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
            let limited = String(value.prefix(2000))
            return re.firstMatch(in: limited, options: [], range: NSRange(limited.startIndex..., in: limited)) != nil
        }
    }
}

/// Everything about the user that the engine may take into account.
public struct AnalysisContext: Sendable {
    public var rules: [UserRule]
    /// Sender key → category the user moved that sender's messages to.
    public var learnedSenders: [String: MessageCategory]
    public var timeZone: TimeZone
    /// True when the sender is in the user's contacts (the app decides; the engine never reads contacts).
    public var isKnownContact: Bool

    public init(rules: [UserRule] = [],
                learnedSenders: [String: MessageCategory] = [:],
                timeZone: TimeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current,
                isKnownContact: Bool = false) {
        self.rules = rules
        self.learnedSenders = learnedSenders
        self.timeZone = timeZone
        self.isKnownContact = isKnownContact
    }
}
