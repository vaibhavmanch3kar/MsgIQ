import Foundation

/// Reads bank, card, wallet and UPI alerts. Everything it reports is what a
/// message said at the time; it is never a live balance.
public enum FinanceExtractor {
    static let debitVerb = Rx(#"\b(debited|spent|withdrawn|deducted|paid|purchase|sent|dr\.?|transferred|payment of)\b|डेबिट|निकाले|कापले|वजा|ડેબિટ|டெபிட்|பற்று|డెబిట్"#)
    static let creditVerb = Rx(#"\b(credited|received|deposited|refund(?:ed)?|reversed|reversal|cr\.?|added to)\b|क्रेडिट|जमा|ક્રેડિટ|જમા|கிரெடிட்|வரவு|క్రెడిట్|జమ"#)
    static let mask = Rx(#"(?:a/c|ac|acct|account|card|a/c no\.?|खाते|खाता|ખાતા)\.?\s*(?:no\.?|number)?\s*(?:ending|ending with|ending in)?\s*[:#-]?\s*((?:[xX*•.]+\s*-?\s*)?[0-9]{3,6})(?![0-9])"#)
    static let maskLoose = Rx(#"(?<![A-Za-z0-9])[xX*•]{2,}\s*-?\s*([0-9]{3,6})(?![0-9])"#)
    static let balance = Rx(#"(?:avl\.?|avbl\.?|avail(?:able)?\.?|a/c|ac|total|clr|clear|net|current|closing|शेष|शिल्लक)?\s*\.?\s*(?:bal(?:ance)?|शेष|शिल्लक)\.?\s*(?:is|of|:|-|as on [^:]{0,24}:)?\s*(?:rs\.?|inr\.?|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#)
    static let limit = Rx(#"(?:avl\.?|avbl\.?|avail(?:able)?\.?)\s*(?:credit\s*)?(?:lmt|limit)\.?\s*(?:is|of|:|-)?\s*(?:rs\.?|inr\.?|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#)
    static let reference = Rx(#"(?:upi\s*(?:ref|txn|transaction)?\s*(?:no|id|number)?|ref(?:erence)?\s*(?:no|number|id)?|rrn|txn\s*(?:id|no|ref)?|utr|imps\s*ref(?:\s*no)?)\.?\s*[:#-]?\s*([A-Z]{0,4}[0-9]{8,16})"#)
    static let vpa = Rx(#"\b([A-Za-z0-9][A-Za-z0-9._-]{1,48}@[A-Za-z][A-Za-z0-9]{1,20})\b"#)
    static let toParty = Rx(#"\b(?:to|at|towards|for)\s+(?:vpa\s+|upi\s+id\s+|merchant\s+)?([A-Za-z0-9][A-Za-z0-9@._&'* -]{1,44}?)(?=\s+(?:on|ref|upi|via|using|avl|avbl|bal|dt|dated|at|not you|if not)\b|\s*[.,;(]|\s*$)"#)
    static let fromParty = Rx(#"\b(?:from|by)\s+(?:vpa\s+|upi\s+id\s+)?([A-Za-z0-9][A-Za-z0-9@._&'* -]{1,44}?)(?=\s+(?:on|ref|upi|via|using|avl|avbl|bal|dt|dated|to)\b|\s*[.,;(]|\s*$)"#)

    static let futureOrIntent = ["will be debited", "will be deducted", "will be auto-debited", "will be auto debited", "shall be debited",
                                 "is due", "due on", "due date", "due by", "payment due", "pay now", "requested money", "has requested",
                                 "collect request", "to be debited", "scheduled for", "upcoming", "reminder:", "is scheduled"]
    static let promoBait = ["pre-approved", "preapproved", "loan offer", "eligible for", "get cashback", "win rs", "earn rs", "upto rs",
                            "up to rs", "apply now", "cashback of up to", "limit increase", "offer valid", "t&c", "shop now"]
    static let bankNames: [(String, String)] = [
        ("hdfc", "HDFC Bank"), ("state bank", "SBI"), ("sbi", "SBI"), ("icici", "ICICI Bank"), ("axis", "Axis Bank"),
        ("kotak", "Kotak Bank"), ("punjab national", "PNB"), ("pnb", "PNB"), ("bank of baroda", "Bank of Baroda"), ("bob", "Bank of Baroda"),
        ("canara", "Canara Bank"), ("union bank", "Union Bank"), ("idfc", "IDFC FIRST Bank"), ("yes bank", "YES Bank"),
        ("indusind", "IndusInd Bank"), ("federal bank", "Federal Bank"), ("idbi", "IDBI Bank"), ("bank of india", "Bank of India"),
        ("bank of maharashtra", "Bank of Maharashtra"), ("au small", "AU Bank"), ("rbl", "RBL Bank"), ("paytm", "Paytm"),
        ("phonepe", "PhonePe"), ("amazon pay", "Amazon Pay"), ("mobikwik", "MobiKwik"), ("airtel payments", "Airtel Payments Bank"),
    ]

    static let categoryWords: [(ExpenseCategory, [String])] = [
        (.food, ["swiggy", "zomato", "domino", "pizza", "mcdonald", "kfc", "restaurant", "cafe", "starbucks", "burger", "eatery", "dhaba", "hotel sai"]),
        (.groceries, ["bigbasket", "blinkit", "zepto", "dmart", "d-mart", "grofers", "instamart", "kirana", "supermarket", "reliance fresh", "more retail", "jiomart"]),
        (.shopping, ["amazon", "flipkart", "myntra", "ajio", "meesho", "nykaa", "croma", "reliance digital", "decathlon", "ikea", "lifestyle", "pantaloons", "tata cliq"]),
        (.travel, ["irctc", "uber", "ola", "rapido", "makemytrip", "goibibo", "indigo", "air india", "vistara", "spicejet", "akasa", "redbus", "metro", "fastag", "toll", "cleartrip", "yatra", "abhibus"]),
        (.fuel, ["petrol", "fuel", "hpcl", "bpcl", "iocl", "indian oil", "bharat petroleum", "hp petrol", "shell"]),
        (.utilities, ["electricity", "msedcl", "bescom", "tata power", "adani electricity", "airtel", "jio", "vodafone", "vi prepaid", "bsnl", "recharge", "broadband", "gas", "water bill", "dth", "tata play", "bill payment", "bbps", "postpaid"]),
        (.entertainment, ["netflix", "hotstar", "spotify", "bookmyshow", "pvr", "inox", "prime video", "youtube", "sonyliv", "zee5", "gaana", "apple.com/bill", "apple services", "google play"]),
        (.health, ["pharmacy", "apollo", "1mg", "pharmeasy", "netmeds", "hospital", "clinic", "diagnostic", "medical", "medplus", "lab"]),
        (.education, ["school", "college", "university", "tuition", "fees", "byju", "unacademy", "coursera", "udemy", "academy"]),
        (.insurance, ["lic", "insurance", "premium", "policy", "hdfc life", "icici pru", "star health", "max life"]),
        (.investment, ["zerodha", "groww", "upstox", "mutual fund", "sip", "nps", "ppf", "angel one", "kuvera", "coin by", "smallcase", "demat"]),
        (.emi, ["emi", "loan", "bajaj fin", "home credit", "nach", "ecs"]),
        (.rent, ["rent", "nobroker", "housing society", "maintenance"]),
        (.cash, ["atm", "cash withdrawal", "cash wdl", "withdrawn at"]),
    ]

    public static func expenseCategory(for text: String, kind: TransactionKind, isUPI: Bool, counterparty: String?) -> ExpenseCategory {
        if kind == .credit { return .income }
        let lower = text.lowercased()
        let party = counterparty?.lowercased() ?? ""
        for (category, words) in categoryWords {
            for w in words {
                if w.count <= 4 {
                    // Short words must stand alone ("ola" is not part of "chola").
                    if wordMatch(w, in: party) || wordMatch(w, in: lower) { return category }
                } else if party.contains(w) || lower.contains(w) {
                    return category
                }
            }
        }
        if isUPI, let p = counterparty, p.contains("@") || p.split(separator: " ").count <= 3 { return .transfer }
        return .other
    }

    static func wordMatch(_ word: String, in text: String) -> Bool {
        guard !text.isEmpty else { return false }
        var search = text.startIndex..<text.endIndex
        while let r = text.range(of: word, range: search) {
            let beforeOK = r.lowerBound == text.startIndex || !text[text.index(before: r.lowerBound)].isLetter
            let afterOK = r.upperBound == text.endIndex || !text[r.upperBound].isLetter
            if beforeOK && afterOK { return true }
            search = r.upperBound..<text.endIndex
        }
        return false
    }

    static func cleanMask(_ raw: String) -> String {
        String(raw.filter { $0.isNumber }.suffix(4))
    }

    static func tidyParty(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: CharacterSet(charactersIn: " .,-*'"))
        for cut in [" on ", " ref ", " upi ", " via ", " avl ", " bal ", " not you", " if not"] {
            if let r = s.range(of: cut, options: .caseInsensitive) { s = String(s[..<r.lowerBound]) }
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " .,-*'"))
        let lower = s.lowercased()
        let noise = ["your", "a/c", "ac", "account", "the", "you", "bank", "card", "your a/c", "your account", "be", "avoid", "know", "block", "report", "us", "rs", "inr", "upi", "download", "view", "check"]
        if s.count < 2 || noise.contains(lower) { return nil }
        if lower.hasPrefix("your ") || lower.hasPrefix("a/c") || lower.hasPrefix("ac ") || lower.hasPrefix("account") || lower.hasPrefix("rs") || lower.hasPrefix("inr") { return nil }
        if s.allSatisfy({ $0.isNumber || $0 == " " }) { return nil }
        return s.count > 40 ? String(s.prefix(40)) : s
    }

    public static func extract(body: String, lower: String, sender: SenderInfo) -> TransactionInfo? {
        let amounts = Amounts.all(in: body)
        guard !amounts.isEmpty else { return nil }
        let debit = debitVerb.first(in: lower)
        let credit = creditVerb.first(in: lower)
        guard debit != nil || credit != nil else { return nil }
        if lower.containsAny(futureOrIntent) { return nil }

        let maskMatch = mask.first(in: body)?[1] ?? maskLoose.first(in: body)?[1]
        let isUPI = lower.contains("upi") || vpa.test(body)
        let mentionsCard = lower.contains("card")
        let mentionsWallet = lower.contains("wallet")
        let financialSender = sender.sector == .bank || sender.sector == .card || sender.sector == .wallet
        let hasContext = maskMatch != nil || isUPI || mentionsWallet || financialSender ||
            (mentionsCard && (lower.contains("ending") || lower.contains("xx")))
        guard hasContext else { return nil }
        if lower.containsAny(promoBait), maskMatch == nil { return nil }
        if sender.purpose == .promotional { return nil }

        // Which verb governs the amount: the one that appears first in the text.
        var kind: TransactionKind
        switch (debit, credit) {
        case let (d?, c?): kind = d.location <= c.location ? .debit : .credit
        case (_?, nil): kind = .debit
        default: kind = .credit
        }
        if lower.contains("refund") && kind == .credit { kind = .refund }
        if (lower.contains("reversed") || lower.contains("reversal")) && kind == .credit { kind = .reversal }
        // "Dr." and "Cr." only count next to an amount or account, not inside names ("Dr. Rao").
        if kind == .debit, let d = debit, (d[1] ?? "").hasPrefix("dr"), maskMatch == nil, !financialSender { return nil }

        let balanceMatch = balance.first(in: lower)
        let limitMatch = limit.first(in: lower)
        var skip: [Int] = []
        if let b = balanceMatch { skip.append(b.location) }
        if let l = limitMatch { skip.append(l.location) }
        func isSkipped(_ location: Int) -> Bool {
            for s in skip where location >= s && location <= s + 60 { return true }
            return false
        }
        guard let amount = amounts.first(where: { !isSkipped($0.location) })?.amount, amount > 0 else { return nil }

        var instrument: Instrument = .bankAccount
        if lower.contains("credit card") || sender.sector == .card { instrument = .creditCard }
        else if lower.contains("debit card") { instrument = .debitCard }
        else if mentionsWallet || (sender.sector == .wallet && maskMatch == nil && !lower.contains("a/c")) { instrument = .wallet }
        else if mentionsCard && !lower.contains("a/c") { instrument = .card }

        var institution = sender.sector == .bank || sender.sector == .card || sender.sector == .wallet ? (sender.brand ?? "") : ""
        if institution.isEmpty {
            for (needle, name) in bankNames {
                if needle.count <= 4 ? wordMatch(needle, in: lower) : lower.contains(needle) { institution = name; break }
            }
        }
        if institution.isEmpty { institution = sender.brand ?? sender.entity ?? "Unknown" }

        var counterparty: String?
        if kind == .debit {
            counterparty = toParty.all(in: body).compactMap { $0[1].flatMap(tidyParty) }.first
        } else {
            counterparty = fromParty.all(in: body).compactMap { $0[1].flatMap(tidyParty) }.first
        }
        if counterparty == nil, let v = vpa.first(in: body)?[1] { counterparty = v }
        if kind == .debit, counterparty == nil, lower.contains("atm") { counterparty = "ATM" }

        let ref = reference.first(in: body)?[1]
        let category = expenseCategory(for: body, kind: kind, isUPI: isUPI, counterparty: counterparty)
        return TransactionInfo(
            kind: kind, amount: amount, instrument: instrument, isUPI: isUPI, institution: institution,
            accountMask: maskMatch.map(cleanMask), counterparty: counterparty,
            balance: balanceMatch?[1].flatMap(Amounts.parse), availableLimit: limitMatch?[1].flatMap(Amounts.parse),
            reference: ref, category: category,
            mentionsMandate: lower.containsAny(["mandate", "autopay", "auto-pay", "auto pay", "standing instruction", "si txn", "e-mandate", "subscription", "recurring"]))
    }
}
