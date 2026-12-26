import Foundation

/// Offline scam screening. Every point of the score comes with a sentence the
/// user can read, and the result is advice: it can miss scams and it can flag
/// genuine messages.
public enum FraudShield {
    static let urlRx = Rx(#"((?:https?://|www\.)[^\s<>"'，。]+|\b[a-z0-9][a-z0-9-]{0,40}(?:\.[a-z0-9-]{1,30}){0,3}\.(?:com|in|co|net|org|xyz|top|info|live|click|link|site|online|shop|app|io|me|ly|gl|gd|cc|tk|ml|cf|gq|buzz|icu|work|loan|vip|club|store|biz|page|dev|ai|to|it|goog)(?:/[^\s<>"']*)?)"#)
    static let ipHost = Rx(#"^[0-9]{1,3}(?:\.[0-9]{1,3}){3}$"#)
    static let phoneInBody = Rx(#"(?<![0-9])(?:\+?91[\s-]?)?[6-9][0-9]{4}[\s-]?[0-9]{5}(?![0-9])"#)

    static let shorteners: Set<String> = ["bit.ly", "tinyurl.com", "cutt.ly", "t.co", "rb.gy", "is.gd", "shorturl.at", "ow.ly", "goo.gl", "t.ly",
                                          "tiny.cc", "rebrand.ly", "buff.ly", "s.id", "v.gd", "shorte.st", "lnkd.in", "urlz.fr", "bitly.com", "u.to", "qr.ae"]
    static let riskyTLDs: Set<String> = ["xyz", "top", "click", "link", "live", "buzz", "icu", "tk", "ml", "cf", "gq", "work", "loan", "vip", "club", "site", "online", "shop", "page", "biz"]
    static let secondLevel: Set<String> = ["co", "gov", "org", "net", "ac", "nic", "edu", "res", "gen", "firm", "ind", "com", "bank"]

    /// Brand word → registered domains that brand really uses. Kept deliberately small and conservative.
    static let official: [(token: String, domains: [String])] = [
        ("sbi", ["sbi.co.in", "onlinesbi.sbi", "sbicard.com", "sbi.bank.in", "onlinesbi.com", "sbiyono.sbi"]),
        ("hdfc", ["hdfcbank.com", "hdfc.com", "hdfclife.com", "hdfcbank.bank.in", "hdfcergo.com", "hdfcsec.com"]),
        ("icici", ["icicibank.com", "icicilombard.com", "iciciprulife.com", "icicidirect.com", "icici.bank.in"]),
        ("axis", ["axisbank.com", "axis.bank.in", "axisbank.co.in"]),
        ("kotak", ["kotak.com", "kotak.bank.in", "kotaksecurities.com"]),
        ("pnb", ["pnbindia.in", "pnb.bank.in", "netpnb.com"]),
        ("canara", ["canarabank.com", "canarabank.in", "canarabank.bank.in"]),
        ("paytm", ["paytm.com", "paytm.in", "paytmbank.com", "p.paytm.me", "paytm.me"]),
        ("phonepe", ["phonepe.com"]),
        ("irctc", ["irctc.co.in", "irctc.com", "indianrail.gov.in"]),
        ("amazon", ["amazon.in", "amazon.com", "amzn.in", "amzn.to", "amzn.eu"]),
        ("flipkart", ["flipkart.com", "fkrt.it", "fkrt.co", "fkrt.cc"]),
        ("indiapost", ["indiapost.gov.in"]),
        ("uidai", ["uidai.gov.in"]),
        ("aadhaar", ["uidai.gov.in"]),
        ("incometax", ["incometax.gov.in"]),
        ("epfo", ["epfindia.gov.in"]),
        ("lic", ["licindia.in"]),
        ("airtel", ["airtel.in", "airtel.com", "i.airtel.in"]),
        ("jio", ["jio.com", "jio.me", "jiocinema.com", "jiomart.com"]),
        ("bajaj", ["bajajfinserv.in", "bajajallianz.com", "bajajfinservmarkets.in", "bfl.one"]),
        ("google", ["google.com", "g.co", "goo.gl", "google.co.in", "rbm.goog"]),
        ("netflix", ["netflix.com"]),
        ("swiggy", ["swiggy.com", "swiggy.in"]),
        ("zomato", ["zomato.com", "zoma.to"]),
        ("bluedart", ["bluedart.com"]),
        ("delhivery", ["delhivery.com"]),
        ("dtdc", ["dtdc.in", "dtdc.com"]),
        ("fedex", ["fedex.com"]),
        ("dhl", ["dhl.com", "dhl.co.in"]),
    ]
    static let lookalikeSuffixes = ["kyc", "bank", "net", "online", "card", "update", "secure", "reward", "rewards", "care", "help", "support", "login", "verify", "pay", "refund", "india", "customer", "alert", "points"]

    static let impersonated: [(String, String)] = [
        ("sbi", "SBI"), ("state bank", "SBI"), ("hdfc", "HDFC Bank"), ("icici", "ICICI Bank"), ("axis bank", "Axis Bank"), ("kotak", "Kotak Bank"),
        ("pnb", "PNB"), ("paytm", "Paytm"), ("phonepe", "PhonePe"), ("rbi", "RBI"), ("reserve bank", "RBI"), ("income tax", "Income Tax Department"),
        ("india post", "India Post"), ("aadhaar", "UIDAI"), ("uidai", "UIDAI"), ("epfo", "EPFO"), ("customs", "Customs"), ("police", "Police"),
        ("cbi", "CBI"), ("electricity", "the electricity board"), ("trai", "TRAI"), ("courier", "a courier company"), ("fedex", "FedEx"),
        ("bank", "a bank"),
    ]

    public static func registeredDomain(of host: String) -> String {
        let labels = host.lowercased().split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return host.lowercased() }
        if labels.count >= 3, secondLevel.contains(labels[labels.count - 2]), labels[labels.count - 1].count == 2 {
            return labels.suffix(3).joined(separator: ".")
        }
        return labels.suffix(2).joined(separator: ".")
    }

    public static func host(of url: String) -> String {
        var s = url.lowercased()
        for prefix in ["https://", "http://"] where s.hasPrefix(prefix) { s = String(s.dropFirst(prefix.count)) }
        if let at = s.firstIndex(of: "@"), let slash = s.firstIndex(of: "/"), at < slash { s = String(s[s.index(after: at)...]) }
        else if let at = s.firstIndex(of: "@"), s.firstIndex(of: "/") == nil { s = String(s[s.index(after: at)...]) }
        if let end = s.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" || $0 == ":" }) { s = String(s[..<end]) }
        if s.hasPrefix("www.") { s = String(s.dropFirst(4)) }
        return s.trimmingCharacters(in: CharacterSet(charactersIn: ".,;)"))
    }

    static func isOfficialDomain(_ domain: String) -> Bool {
        if domain.hasSuffix(".gov.in") || domain.hasSuffix(".nic.in") || domain == "gov.in" { return true }
        for entry in official where entry.domains.contains(domain) { return true }
        return false
    }

    static func brandImitated(by host: String, domain: String) -> String? {
        let pieces = host.split(whereSeparator: { !$0.isLetter }).map(String.init)
        for entry in official {
            if entry.domains.contains(domain) { return nil }
            let token = entry.token
            if token.count <= 4 {
                for p in pieces {
                    if p == token { return token }
                    if p.hasPrefix(token), lookalikeSuffixes.contains(String(p.dropFirst(token.count))) { return token }
                    if p.hasSuffix(token), lookalikeSuffixes.contains(String(p.dropLast(token.count))) { return token }
                }
            } else if host.contains(token) {
                return token
            }
        }
        return nil
    }

    public static func inspect(url: String) -> URLFinding {
        let h = host(of: url)
        let domain = registeredDomain(of: h)
        var issues: [String] = []
        let official = isOfficialDomain(domain)
        if ipHost.test(h) { issues.append("The link points to a bare number address instead of a named website.") }
        if shorteners.contains(domain) || shorteners.contains(h) { issues.append("The link is shortened, so the real website is hidden.") }
        if h.contains("xn--") { issues.append("The link uses look-alike letters in its address.") }
        if url.lowercased().hasPrefix("http://") { issues.append("The link is not encrypted (http).") }
        if let tld = domain.split(separator: ".").last, riskyTLDs.contains(String(tld)), !official { issues.append("The website ends in .\(tld), which scam pages often use.") }
        if url.lowercased().contains(".apk") { issues.append("The link downloads an app file directly.") }
        if url.contains("@"), !url.lowercased().hasPrefix("mailto") , h != url.lowercased() , url.firstIndex(of: "@")! < (url.dropFirst(8).firstIndex(of: "/") ?? url.endIndex) {
            issues.append("The link hides its real destination behind an @ sign.")
        }
        if !official, let brand = brandImitated(by: h, domain: domain) {
            issues.append("The address mentions “\(brand)” but \(domain) is not a website that brand is known to use.")
        }
        if h.split(separator: ".").count >= 5 { issues.append("The address has an unusually long chain of sub-domains.") }
        return URLFinding(url: url, host: h, registeredDomain: domain, issues: issues, isOfficial: official)
    }

    public static func urls(in body: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for m in urlRx.all(in: body) {
            guard var u = m[1] else { continue }
            u = u.trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!)]}"))
            // "Rs.500" or "a.m" are not links: a bare domain needs a dot followed by letters only at the end of the host.
            let h = host(of: u)
            guard h.contains("."), let tld = h.split(separator: ".").last, tld.allSatisfy({ $0.isLetter }) || ipHost.test(h) else { continue }
            if h.split(separator: ".").first.map({ $0.allSatisfy { $0.isNumber } }) == true, !ipHost.test(h) { continue }
            if seen.insert(u.lowercased()).inserted { out.append(u) }
        }
        return out
    }

    public static func assess(body: String, lower: String, sender: SenderInfo, hasOTP: Bool, isKnownContact: Bool = false) -> FraudAssessment {
        var reasons: [FraudReason] = []
        func add(_ code: String, _ weight: Int, _ text: String) {
            if !reasons.contains(where: { $0.code == code }) { reasons.append(FraudReason(code: code, explanation: text, weight: weight)) }
        }
        let findings = urls(in: body).map(inspect)
        let personalNumber = sender.kind == .phoneNumber
        let unverifiedSender = personalNumber || sender.kind == .unknown || sender.kind == .email

        // Links
        for f in findings {
            for issue in f.issues {
                let heavy = issue.contains("not a website that brand") || issue.contains("bare number") || issue.contains("app file") || issue.contains("look-alike")
                add("url:" + String(issue.prefix(24)), heavy ? 35 : 14, issue)
            }
        }
        if !findings.isEmpty, personalNumber { add("link-from-number", 12, "A link sent from an ordinary mobile number, not from a registered sender name.") }

        // Impersonation: an ordinary number speaking as a bank, department or courier.
        if unverifiedSender, !isKnownContact {
            for (needle, name) in impersonated {
                let hit = needle.count <= 4 ? FinanceExtractor.wordMatch(needle, in: lower) : lower.contains(needle)
                if hit, lower.containsAny(["dear customer", "dear user", "your account", "your a/c", "kyc", "blocked", "suspended", "verify", "update", "click", "call", "pending", "parcel", "refund", "disconnect", "penalty", "arrest", "fine"]) {
                    add("impersonation", 30, "It speaks as \(name), but it came from an ordinary number rather than that organisation's registered sender name.")
                    break
                }
            }
        }

        // KYC, blocking and disconnection threats
        if lower.containsAny(["kyc"]) && lower.containsAny(["update", "expire", "expired", "pending", "suspend", "block", "verify", "complete", "link"]) {
            add("kyc", personalNumber || !findings.isEmpty ? 30 : 12, "It pushes you to update KYC. Banks do not ask for KYC through a link or a phone number in a message.")
        }
        if lower.containsAny(["will be blocked", "has been blocked", "will be suspended", "has been suspended", "account blocked", "account suspended", "will be deactivated", "will be closed", "debit card blocked", "pan card", "pan not linked", "will be frozen"]) &&
            (lower.containsAny(["click", "call", "link", "update", "verify", "contact"]) || !findings.isEmpty) {
            add("block-threat", 26, "It threatens to block or suspend something unless you act.")
        }
        if lower.containsAny(["electricity", "power", "light bill", "bijli", "वीज", "बिजली"]) && lower.containsAny(["disconnect", "cut tonight", "will be cut", "disconnected", "काट"]) && (phoneInBody.test(body) || personalNumber) {
            add("power-cut", 34, "Threat of power disconnection with a personal number to call: a well-known scam pattern.")
        }

        // Secrets
        if lower.containsAny(["share otp", "share your otp", "share the otp", "tell otp", "send otp", "provide otp", "otp to our executive", "share cvv", "share pin", "upi pin to receive", "enter upi pin to receive", "enter your pin to receive", "enter pin to receive", "share your pin", "share card details"]) {
            add("asks-secret", 45, "It asks you to share an OTP, PIN or CVV. No genuine organisation asks for these.")
        }
        if lower.containsAny(["anydesk", "teamviewer", "quicksupport", "rustdesk", "screen share", "screen sharing", "remote access", "install the app", "download app", "install apk", ".apk"]) {
            add("remote-app", 34, "It asks you to install an app or share your screen, which lets a stranger control your phone.")
        }

        // Lottery, jobs, investments
        if lower.containsAny(["lottery", "lucky draw", "you have won", "you won", "u have won", "congratulations! you", "prize money", "kbc", "jackpot", "lucky winner", "claim your prize", "won rs", "won a"]) {
            add("lottery", 34, "It says you won a prize or lottery. Winnings you never entered for are bait.")
        }
        if lower.containsAny(["work from home", "part time job", "part-time job", "earn rs", "earn upto", "earn up to", "daily income", "per day", "daily earning", "online job", "typing job", "like youtube", "hiring", "job offer", "salary rs", "data entry"]) &&
            lower.containsAny(["whatsapp", "telegram", "wa.me", "t.me", "click", "contact", "earn", "no experience", "registration fee", "per day", "daily"]) {
            add("job", 30, "A job or easy-income offer that moves you to WhatsApp, Telegram or a link.")
        }
        if lower.containsAny(["guaranteed return", "guaranteed profit", "double your money", "100% profit", "assured return", "sure shot", "stock tips", "multibagger", "crypto", "bitcoin", "forex", "daily profit", "investment plan", "risk free", "risk-free", "ipo allotment guaranteed", "trading group"]) {
            add("investment", 30, "It promises guaranteed or unusually high returns. Genuine investments never guarantee profit.")
        }

        // Payment tricks
        if lower.containsAny(["collect request", "approve the request", "accept the request", "scan the qr to receive", "scan qr to receive", "refund pending", "refund is pending", "claim your refund", "claim refund", "customs fee", "customs duty", "parcel is held", "parcel held", "package is on hold", "delivery failed", "re-delivery fee", "redelivery fee", "address incomplete", "pay rs", "processing fee", "registration fee", "token amount", "cashback pending", "reward points expir", "redeem your points", "points will expire"]) &&
            (unverifiedSender || findings.contains(where: { !$0.isOfficial })) {
            add("payment-trick", 30, "It wants you to pay a fee, approve a request or follow a link to get money or a parcel.")
        }

        // Pressure
        if lower.containsAny(["immediately", "urgent", "within 24 hours", "within 24 hrs", "today itself", "last warning", "final notice", "final reminder", "act now", "avoid legal", "legal action", "fir ", "arrest", "तुरंत", "ताबडतोब", "तात्काळ"]) && !reasons.isEmpty {
            add("pressure", 12, "It rushes you with a deadline or a threat.")
        }
        if phoneInBody.test(body), personalNumber, reasons.contains(where: { ["kyc", "block-threat", "impersonation", "power-cut"].contains($0.code) }) {
            add("callback", 12, "It asks you to call a personal mobile number.")
        }

        var score = reasons.reduce(0) { $0 + $1.weight }
        // Genuine signals take some of the score back.
        let registered = sender.kind == .header && sender.brand != nil && sender.purpose != .promotional
        let onlyOfficialLinks = !findings.isEmpty && findings.allSatisfy { $0.isOfficial && $0.issues.isEmpty }
        if registered && (findings.isEmpty || onlyOfficialLinks) { score = Int(Double(score) * 0.4) }
        else if sender.kind == .header && findings.isEmpty { score = Int(Double(score) * 0.7) }
        if isKnownContact { score = Int(Double(score) * 0.6) }
        if hasOTP, findings.isEmpty, !reasons.contains(where: { $0.code == "asks-secret" }) { score = Int(Double(score) * 0.3) }
        score = min(100, max(0, score))

        let level: RiskLevel = score >= 60 ? .high : score >= 34 ? .medium : score >= 14 ? .low : .none
        return FraudAssessment(score: score, level: level, reasons: reasons.sorted { $0.weight > $1.weight }, urls: findings)
    }
}
