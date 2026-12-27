import Foundation

/// Puts a message in one of four folders and says how sure it is and why.
/// Order of authority: the user's own rules, what the user taught it about a
/// sender, a detected one-time code, then weighted evidence from the sender
/// and the text.
public enum Classifier {
    /// Below this confidence the app shows "needs a look" instead of pretending to be sure.
    public static let reviewThreshold = 0.6

    static let serviceWords = ["booking", "booked", "confirmed", "ticket", "pnr", "order", "shipped", "delivered", "delivery", "appointment",
                               "bill", "due", "statement", "recharge", "successful", "policy", "premium", "invoice", "receipt", "registered",
                               "your request", "complaint", "service request", "application", "account", "a/c", "txn", "transaction", "emi",
                               "balance", "payment", "refund", "renewal", "subscription", "activated", "deactivated", "data usage", "pack",
                               "password", "login", "alert", "missed call", "available now", "is now available", "बिल", "खाते", "खाता"]
    static let chatty = ["hi ", "hello", "hey", "bro", "pls", "plz", "ok", "okay", "thanks", "thank you", "call me", "where are you", "reached",
                         "good morning", "good night", "love", "miss you", "see you", "coming", "lunch", "dinner", "mom", "dad", "papa", "aai",
                         "kaka", "bhai", "didi", "happy birthday", "congrats", "sorry", "lol", "haha", "काय", "कसा", "कैसे", "क्या हाल"]

    public struct Verdict: Equatable, Sendable {
        public var category: MessageCategory
        public var confidence: Double
        public var reasons: [String]
        public var blocked: Bool
    }

    static let feedbackAsks = ["tell us about your experience", "share your experience", "rate your experience", "how was your experience",
                               "share your feedback", "give your feedback", "your feedback", " rate us", "take a short survey", "take the survey"]

    public static func classify(sender: SenderInfo, body: String, lower: String, otp: OTPResult?, transaction: TransactionInfo?,
                                reminder: ReminderCandidate?, delivery: DeliveryInfo?, offer: OfferInfo?, fraud: FraudAssessment,
                                context: AnalysisContext) -> Verdict {
        // 1. The user's rules always win.
        for rule in context.rules where rule.matches(sender: sender.raw, body: body) {
            switch rule.action {
            case .block:
                return Verdict(category: .promotion, confidence: 1, reasons: ["Your rule blocks this sender or text."], blocked: true)
            case .personal: return Verdict(category: .personal, confidence: 1, reasons: ["Your rule files this under Personal."], blocked: false)
            case .transaction: return Verdict(category: .transaction, confidence: 1, reasons: ["Your rule files this under Transactions."], blocked: false)
            case .promotion: return Verdict(category: .promotion, confidence: 1, reasons: ["Your rule files this under Promotions."], blocked: false)
            case .otp: return Verdict(category: .otp, confidence: 1, reasons: ["Your rule files this under OTP."], blocked: false)
            }
        }
        // 2. A one-time code is unmistakable and time-critical.
        if otp != nil {
            return Verdict(category: .otp, confidence: 0.95, reasons: ["Contains a one-time code."], blocked: false)
        }
        // 3. What the user taught the app about this sender.
        if let learned = context.learnedSenders[sender.key] {
            return Verdict(category: learned, confidence: 0.92, reasons: ["You moved this sender's messages here before."], blocked: false)
        }

        var personal = 0.0, transactionScore = 0.0, promotion = 0.0
        var reasons: [String] = []

        switch sender.kind {
        case .phoneNumber:
            personal += 2.2
            reasons.append("Sent from an ordinary phone number.")
        case .header:
            switch sender.purpose {
            case .promotional?:
                promotion += 4
                reasons.append("The sender name is registered for promotions (-P).")
            case .service?, .transactional?:
                transactionScore += 3
                reasons.append("The sender name is registered for service messages.")
            case .government?:
                transactionScore += 3
                reasons.append("The sender name is registered to a government body (-G).")
            case nil:
                transactionScore += 0.8
                promotion += 0.6
            }
        case .shortCode:
            promotion += 0.8
            transactionScore += 0.6
        case .rcsAgent:
            promotion += 1.0
            transactionScore += 0.5
        case .email, .unknown:
            personal += 0.6
        }
        if context.isKnownContact {
            personal += 3
            reasons.append("The sender is in your contacts.")
        }

        if let t = transaction {
            transactionScore += 5
            reasons.append("Reports a \(t.kind.rawValue) of \(Amounts.format(t.amount)).")
        }
        if reminder != nil {
            transactionScore += 2.5
            reasons.append("Carries a date you may want a reminder for.")
        }
        if let d = delivery {
            transactionScore += 2.5
            reasons.append("Delivery update: \(d.status.displayName.lowercased()).")
        }

        var promoHits = 0
        for w in Lexicon.promo where lower.contains(w) { promoHits += 1 }
        if promoHits > 0 {
            promotion += min(4.5, Double(promoHits) * 1.1)
            reasons.append("Uses promotional wording.")
        }
        if offer?.code != nil { promotion += 1.5 }
        if transaction == nil, reminder == nil, delivery == nil, otp == nil,
           sender.kind != .phoneNumber, feedbackAsks.contains(where: { lower.contains($0) }) {
            // A request to rate or review a service is marketing, not a record of anything.
            promotion += 3.5
            reasons.append("Asks for feedback or a rating.")
        }
        var serviceHits = 0
        for w in serviceWords where lower.contains(w) { serviceHits += 1 }
        if serviceHits > 0, sender.kind != .phoneNumber || serviceHits >= 2 {
            transactionScore += min(3, Double(serviceHits) * 0.7)
        }
        if sender.kind == .phoneNumber || sender.kind == .unknown {
            var chat = 0
            for w in chatty where lower.contains(w) { chat += 1 }
            if chat > 0 { personal += min(2, Double(chat) * 0.8) }
            if body.count < 60, promoHits == 0 { personal += 0.8 }
        }
        if !fraud.urls.isEmpty, sender.kind == .phoneNumber, !context.isKnownContact { promotion += 1.2 }
        if fraud.level >= .medium, sender.kind == .phoneNumber, !context.isKnownContact {
            // Scam texts from mobile numbers are unsolicited bulk messages, not personal chats.
            promotion += 2.5
            reasons.append("Shows scam warning signs.")
        }
        if sender.sector == .bank || sender.sector == .card || sender.sector == .government || sender.sector == .utility || sender.sector == .insurance {
            if promoHits <= 1 { transactionScore += 1.2 }
        }

        let ranked: [(MessageCategory, Double)] = [(.transaction, transactionScore), (.promotion, promotion), (.personal, personal)].sorted { $0.1 > $1.1 }
        let top = ranked[0], second = ranked[1]
        let total = max(0.001, transactionScore + promotion + personal)
        // Confidence blends the winner's share with its lead over the runner-up.
        let share = top.1 / total
        let margin = (top.1 - second.1) / max(top.1, 0.001)
        var confidence = min(0.97, 0.35 + 0.35 * share + 0.3 * margin)
        if top.1 < 1.2 { confidence = min(confidence, 0.5) }
        var category = top.0
        if top.1 == 0 {
            category = sender.kind == .header || sender.kind == .shortCode ? .promotion : .personal
            confidence = 0.4
        }
        if reasons.isEmpty { reasons.append("No strong signal; filed by sender type.") }
        return Verdict(category: category, confidence: (confidence * 100).rounded() / 100, reasons: reasons, blocked: false)
    }
}

/// The one entry point the app, the filter extension and the tests use.
public struct MessageAnalyzer: Sendable {
    public var context: AnalysisContext
    let parser: DateParser

    public init(context: AnalysisContext = AnalysisContext()) {
        self.context = context
        self.parser = DateParser(timeZone: context.timeZone)
    }

    public var calendar: Calendar { parser.calendar }

    public func analyze(_ message: IncomingMessage, isKnownContact: Bool? = nil) -> Analysis {
        var ctx = context
        if let known = isKnownContact { ctx.isKnownContact = known }
        let body = message.body.count > 4000 ? String(message.body.prefix(4000)) : message.body
        let lower = body.lowercased()
        let sender = SenderAnalyzer.analyze(message.sender)
        let language = LanguageDetector.detect(body)

        if message.direction == .outgoing {
            return Analysis(sender: sender, category: .personal, confidence: 1, reasons: ["You wrote this message."], language: language,
                            otp: nil, transaction: nil, reminder: nil, offer: nil, delivery: nil, fraud: .clean, blockedByRule: false)
        }

        let otp = OTPExtractor.extract(body: body, lower: lower, sender: sender)
        let transaction = otp == nil ? FinanceExtractor.extract(body: body, lower: lower, sender: sender) : nil
        let fraud = FraudShield.assess(body: body, lower: lower, sender: sender, hasOTP: otp != nil, isKnownContact: ctx.isKnownContact)
        // A high-risk text from an unregistered sender must not create a bill reminder or a
        // delivery card: that would lend a scam the app's own credibility.
        let untrusted = fraud.level == .high && sender.kind != .header
        let delivery = (otp == nil && !untrusted) ? OfferDeliveryExtractor.delivery(body: body, lower: lower, sender: sender, messageDate: message.date, parser: parser) : nil
        let reminder = (otp == nil && !untrusted) ? ReminderExtractor.extract(body: body, lower: lower, sender: sender, messageDate: message.date, parser: parser) : nil
        let offer = (otp == nil && transaction == nil) ? OfferDeliveryExtractor.offer(body: body, lower: lower, sender: sender, messageDate: message.date, parser: parser) : nil
        let verdict = Classifier.classify(sender: sender, body: body, lower: lower, otp: otp, transaction: transaction, reminder: reminder,
                                          delivery: delivery, offer: offer, fraud: fraud, context: ctx)
        return Analysis(sender: sender, category: verdict.category, confidence: verdict.confidence, reasons: verdict.reasons, language: language,
                        otp: otp, transaction: transaction, reminder: reminder,
                        offer: verdict.category == .promotion || offer?.code != nil ? offer : nil,
                        delivery: delivery, fraud: fraud, blockedByRule: verdict.blocked)
    }
}

// MARK: - SMS filter verdict

/// What the SMS filter extension should tell iOS. It mirrors Apple's
/// IdentityLookup actions without importing that framework here.
public enum FilterVerdict: String, Equatable, Sendable {
    case allow, junk
    case promotionOffers, promotionCoupons, promotionOthers
    case transactionFinance, transactionOrders, transactionReminders, transactionHealth
    case transactionCarrier, transactionRewards, transactionPublicServices, transactionOthers

    public static func from(_ a: Analysis) -> FilterVerdict {
        if a.blockedByRule { return .junk }
        // A one-time code is never filtered away, whatever else the text looks like.
        if a.otp != nil { return .allow }
        if a.fraud.level == .high { return .junk }
        switch a.category {
        case .otp, .personal:
            return .allow
        case .promotion:
            if a.offer?.code != nil { return .promotionCoupons }
            if a.offer != nil { return .promotionOffers }
            return .promotionOthers
        case .transaction:
            if a.transaction != nil { return .transactionFinance }
            if a.delivery != nil { return .transactionOrders }
            if let r = a.reminder {
                if r.kind == .doctor { return .transactionHealth }
                return .transactionReminders
            }
            switch a.sender.sector {
            case .bank?, .card?, .wallet?, .investment?, .insurance?: return .transactionFinance
            case .ecommerce?, .courier?, .food?: return .transactionOrders
            case .health?: return .transactionHealth
            case .telecom?: return .transactionCarrier
            case .government?, .utility?: return .transactionPublicServices
            default: return .transactionOthers
            }
        }
    }
}
