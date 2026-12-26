import Foundation
import SwiftData
import MsgIQCore

// The app's own database. It lives in the app's private folder (not the shared
// app-group folder), so neither the SMS filter nor the widgets can open it.

@Model
final class MessageRecord {
    #Index<MessageRecord>([\.threadKey, \.date], [\.date], [\.fingerprint], [\.risk, \.date], [\.isStarred, \.date], [\.category, \.date])

    @Attribute(.unique) var fingerprint: String
    var senderKey: String
    var sender: String
    /// senderKey + "|" + category: one conversation per sender per tab.
    var threadKey: String
    var body: String
    var date: Date
    var outgoing: Bool
    var category: String
    var confidence: Double
    var isRead: Bool
    var isStarred: Bool
    /// RiskLevel raw value, 0...3.
    var risk: Int
    var otp: String?
    var language: String
    /// Paise, when the message reports a payment.
    var amount: Int64?
    var isCredit: Bool
    /// "import", "sample", "manual", "sent", "carrier"
    var source: String
    /// True once the user has filed this message by hand.
    var userFiled: Bool

    init(fingerprint: String, senderKey: String, sender: String, threadKey: String, body: String, date: Date, outgoing: Bool,
         category: String, confidence: Double, isRead: Bool, isStarred: Bool, risk: Int, otp: String?, language: String,
         amount: Int64?, isCredit: Bool, source: String, userFiled: Bool) {
        self.fingerprint = fingerprint
        self.senderKey = senderKey
        self.sender = sender
        self.threadKey = threadKey
        self.body = body
        self.date = date
        self.outgoing = outgoing
        self.category = category
        self.confidence = confidence
        self.isRead = isRead
        self.isStarred = isStarred
        self.risk = risk
        self.otp = otp
        self.language = language
        self.amount = amount
        self.isCredit = isCredit
        self.source = source
        self.userFiled = userFiled
    }

    var incoming: IncomingMessage { IncomingMessage(sender: sender, body: body, date: date, direction: outgoing ? .outgoing : .incoming) }
    var categoryValue: MessageCategory { MessageCategory(rawValue: category) ?? .personal }
}

@Model
final class ThreadRecord {
    #Index<ThreadRecord>([\.category, \.lastDate], [\.senderKey], [\.key])

    @Attribute(.unique) var key: String
    var senderKey: String
    var title: String
    var category: String
    var lastBody: String
    var lastDate: Date
    var unread: Int
    var count: Int
    /// 1 when pinned, else 0 (a number so the list can sort on it).
    var pinRank: Int
    var isArchived: Bool
    var isBlocked: Bool
    var isPrivate: Bool
    var maxRisk: Int

    init(key: String, senderKey: String, title: String, category: String, lastBody: String, lastDate: Date) {
        self.key = key
        self.senderKey = senderKey
        self.title = title
        self.category = category
        self.lastBody = lastBody
        self.lastDate = lastDate
        self.unread = 0
        self.count = 0
        self.pinRank = 0
        self.isArchived = false
        self.isBlocked = false
        self.isPrivate = false
        self.maxRisk = 0
    }
}

@Model
final class LedgerRecord {
    #Index<LedgerRecord>([\.date], [\.accountKey, \.date], [\.fingerprint])

    @Attribute(.unique) var fingerprint: String
    var date: Date
    var kind: String
    var amount: Int64
    var instrument: String
    var isUPI: Bool
    var institution: String
    var mask: String?
    var counterparty: String?
    var balance: Int64?
    var limit: Int64?
    var reference: String?
    var category: String
    var mandate: Bool
    var accountKey: String

    init(fingerprint: String, date: Date, info: TransactionInfo) {
        self.fingerprint = fingerprint
        self.date = date
        self.kind = info.kind.rawValue
        self.amount = info.amount
        self.instrument = info.instrument.rawValue
        self.isUPI = info.isUPI
        self.institution = info.institution
        self.mask = info.accountMask
        self.counterparty = info.counterparty
        self.balance = info.balance
        self.limit = info.availableLimit
        self.reference = info.reference
        self.category = info.category.rawValue
        self.mandate = info.mentionsMandate
        self.accountKey = info.accountKey
    }

    var info: TransactionInfo {
        TransactionInfo(kind: TransactionKind(rawValue: kind) ?? .debit, amount: amount, instrument: Instrument(rawValue: instrument) ?? .bankAccount,
                        isUPI: isUPI, institution: institution, accountMask: mask, counterparty: counterparty, balance: balance,
                        availableLimit: limit, reference: reference, category: ExpenseCategory(rawValue: category) ?? .other, mentionsMandate: mandate)
    }
    var entry: LedgerEntry { LedgerEntry(id: fingerprint, date: date, info: info, category: ExpenseCategory(rawValue: category) ?? .other) }
    var isMoneyIn: Bool { kind != TransactionKind.debit.rawValue }
}

@Model
final class ReminderRecord {
    #Index<ReminderRecord>([\.due], [\.isDone, \.due])

    @Attribute(.unique) var id: String
    var kind: String
    var title: String
    var subtitle: String?
    var due: Date
    var hasTime: Bool
    var amount: Int64?
    var reference: String?
    var notes: String
    var isDone: Bool
    var doneAt: Date?
    var isManual: Bool
    /// The message this came from, if any.
    var sourceFingerprint: String?
    /// kind + "|" + reference, used to merge repeat messages about one booking or bill.
    var mergeKey: String?

    init(id: String = UUID().uuidString, kind: String, title: String, subtitle: String?, due: Date, hasTime: Bool, amount: Int64?,
         reference: String?, notes: String = "", isManual: Bool, sourceFingerprint: String?, mergeKey: String?) {
        self.id = id
        self.kind = kind
        self.title = title
        self.subtitle = subtitle
        self.due = due
        self.hasTime = hasTime
        self.amount = amount
        self.reference = reference
        self.notes = notes
        self.isDone = false
        self.doneAt = nil
        self.isManual = isManual
        self.sourceFingerprint = sourceFingerprint
        self.mergeKey = mergeKey
    }

    var kindValue: ReminderKind { ReminderKind(rawValue: kind) ?? .custom }
}

@Model
final class OfferRecord {
    #Index<OfferRecord>([\.date])

    @Attribute(.unique) var fingerprint: String
    var merchant: String
    var code: String?
    var discount: String?
    var expires: Date?
    var date: Date
    var body: String

    init(fingerprint: String, merchant: String, code: String?, discount: String?, expires: Date?, date: Date, body: String) {
        self.fingerprint = fingerprint
        self.merchant = merchant
        self.code = code
        self.discount = discount
        self.expires = expires
        self.date = date
        self.body = body
    }
}

@Model
final class DeliveryRecord {
    #Index<DeliveryRecord>([\.date])

    /// The tracking number when there is one, else the message fingerprint.
    @Attribute(.unique) var key: String
    var sourceFingerprint: String
    var merchant: String
    var courier: String?
    var trackingID: String?
    var status: String
    var expected: Date?
    var date: Date
    var body: String

    init(key: String, sourceFingerprint: String, merchant: String, courier: String?, trackingID: String?, status: String, expected: Date?, date: Date, body: String) {
        self.key = key
        self.sourceFingerprint = sourceFingerprint
        self.merchant = merchant
        self.courier = courier
        self.trackingID = trackingID
        self.status = status
        self.expected = expected
        self.date = date
        self.body = body
    }

    var statusValue: DeliveryStatus { DeliveryStatus(rawValue: status) ?? .shipped }
}

@Model
final class DraftRecord {
    @Attribute(.unique) var id: String
    var recipients: String
    var body: String
    var updated: Date
    /// When the user asked to be reminded to send it.
    var sendAt: Date?

    init(id: String = UUID().uuidString, recipients: String, body: String, updated: Date = Date(), sendAt: Date? = nil) {
        self.id = id
        self.recipients = recipients
        self.body = body
        self.updated = updated
        self.sendAt = sendAt
    }
}

enum Persistence {
    static let schema = Schema([MessageRecord.self, ThreadRecord.self, LedgerRecord.self, ReminderRecord.self,
                                OfferRecord.self, DeliveryRecord.self, DraftRecord.self])

    static func makeContainer(inMemory: Bool) -> ModelContainer {
        let config: ModelConfiguration
        if inMemory {
            config = ModelConfiguration("MsgIQ-memory", schema: schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
        } else {
            config = ModelConfiguration("MsgIQ", schema: schema, isStoredInMemoryOnly: false, groupContainer: .none, cloudKitDatabase: .none)
        }
        do {
            return try ModelContainer(for: schema, configurations: [config])
        } catch {
            // A database that cannot be opened must not stop the app from starting.
            let fallback = ModelConfiguration("MsgIQ-fallback", schema: schema, isStoredInMemoryOnly: true, groupContainer: .none, cloudKitDatabase: .none)
            // swiftlint:disable:next force_try
            return try! ModelContainer(for: schema, configurations: [fallback])
        }
    }
}
