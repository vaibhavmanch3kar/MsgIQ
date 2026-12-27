import Foundation

/// Made-up messages with known answers, for accuracy checks and load tests.
/// Every name, number, account and code here is invented; nothing comes from a
/// real inbox or from the reference screenshots.
public struct LabeledMessage: Sendable {
    public var message: IncomingMessage
    public var category: MessageCategory
    public var isScam: Bool
    public var amount: Paise?
    public var otp: String?
    public var reminder: ReminderKind?
}

/// SplitMix64: the same seed always produces the same data set.
public struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

public enum SyntheticDataset {
    static let banks: [(String, String)] = [("HDFCBK", "HDFC Bank"), ("SBIINB", "SBI"), ("ICICIB", "ICICI Bank"), ("AXISBK", "Axis Bank"), ("KOTAKB", "Kotak Bank"), ("CANBNK", "Canara Bank"), ("PNBSMS", "PNB")]
    static let prefixes = ["VM", "AD", "JD", "BZ", "TX", "VK", "AX", "JM"]
    static let merchants = ["SWIGGY", "ZOMATO", "AMAZON PAY", "FLIPKART", "BIGBASKET", "UBER INDIA", "IRCTC", "NETFLIX", "DMART", "APOLLO PHARMACY", "HP PETROL PUMP", "MSEDCL", "AIRTEL", "BOOKMYSHOW", "MYNTRA"]
    static let people = ["asha.kulkarni", "ravi.sharma", "meera.iyer", "imran.shaikh", "kiran.patil", "neha.joshi", "suresh.reddy", "pooja.nair"]
    static let names = ["Asha", "Ravi", "Meera", "Imran", "Kiran", "Neha", "Suresh", "Pooja", "Aai", "Baba"]
    static let stations = ["NDLS", "MMCT", "PUNE", "NGP", "SBC", "HWH", "ADI", "MAS", "CSMT", "LTT"]
    static let airports = ["BOM", "DEL", "BLR", "HYD", "PNQ", "MAA", "CCU", "GOI"]
    static let brands = [("MYNTRA", "Myntra"), ("AJIOCM", "AJIO"), ("NYKAA", "Nykaa"), ("SWIGGY", "Swiggy"), ("ZOMATO", "Zomato"), ("FLPKRT", "Flipkart"), ("DOMINO", "Domino's")]
    static let monthNames = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public static func generate(count: Int, seed: UInt64 = 2026, now: Date = Date(timeIntervalSince1970: 1_798_000_000)) -> [LabeledMessage] {
        var rng = SeededGenerator(seed: seed)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current
        var out: [LabeledMessage] = []
        out.reserveCapacity(count)

        func pick<T>(_ a: [T]) -> T { a[Int(rng.next() % UInt64(a.count))] }
        func number(_ lo: Int, _ hi: Int) -> Int { lo + Int(rng.next() % UInt64(hi - lo + 1)) }
        func digits(_ n: Int) -> String { (0..<n).map { i in String(i == 0 ? number(1, 9) : number(0, 9)) }.joined() }
        func header(_ entity: String, _ suffix: String?) -> String { pick(prefixes) + "-" + entity + (suffix.map { "-" + $0 } ?? "") }
        func mobile() -> String { "+9190000" + digits(5) }
        func rupees(_ lo: Int, _ hi: Int) -> (String, Paise) {
            let r = number(lo, hi), p = pick([0, 0, 0, 50, 99])
            return ("\(r)." + (p < 10 ? "0\(p)" : "\(p)"), Paise(r * 100 + p))
        }
        func dmy(_ d: Date) -> String {
            let c = calendar.dateComponents([.day, .month, .year], from: d)
            return String(format: "%02d-%02d-%02d", c.day ?? 1, c.month ?? 1, (c.year ?? 2026) % 100)
        }
        func dMon(_ d: Date) -> String {
            let c = calendar.dateComponents([.day, .month, .year], from: d)
            return "\(c.day ?? 1) \(monthNames[(c.month ?? 1) - 1]) \(c.year ?? 2026)"
        }

        for i in 0..<count {
            // Spread the messages over the last 18 months, newest last.
            let age = Double(count - i) / Double(max(1, count)) * 540 * 86_400
            let date = now.addingTimeInterval(-age + Double(number(0, 3600)))
            let future = date.addingTimeInterval(Double(number(2, 20)) * 86_400)
            let roll = number(0, 99)
            let m: LabeledMessage
            switch roll {
            case 0..<16: // debit
                let bank = pick(banks), amt = rupees(20, 9000), mask = digits(4), party = pick(merchants)
                let body = pick([
                    "Rs.\(amt.0) debited from A/c XX\(mask) on \(dmy(date)) to \(party). UPI Ref \(digits(12)). Avl Bal Rs.\(number(1000, 90000)).10 -\(bank.1)",
                    "Dear Customer, INR \(amt.0) spent on \(bank.1) Card XX\(mask) at \(party) on \(dmy(date)). Avl Lmt: INR \(number(10000, 200000)).00. Not you? Call 18001234567",
                    "Your a/c no. XXXXXXXX\(mask) is debited for Rs.\(amt.0) on \(dmy(date)) and credited to \(pick(people))@okaxis (UPI Ref no \(digits(12)))",
                ])
                m = LabeledMessage(message: IncomingMessage(sender: header(bank.0, pick([nil, "S", "T"])), body: body, date: date), category: .transaction, isScam: false, amount: amt.1, otp: nil, reminder: nil)
            case 16..<24: // credit
                let bank = pick(banks), amt = rupees(100, 80000), mask = digits(4)
                let body = pick([
                    "Rs.\(amt.0) credited to A/c XX\(mask) on \(dmy(date)) from \(pick(people))@oksbi. UPI Ref \(digits(12)). Avl Bal Rs.\(number(1000, 90000)).00 -\(bank.1)",
                    "INR \(amt.0) deposited in your \(bank.1) A/c XX\(mask) on \(dmy(date)) by NEFT. Available balance: INR \(number(5000, 500000)).25",
                    "Refund of Rs.\(amt.0) has been credited to your A/c XX\(mask) on \(dmy(date)). Ref No \(digits(12)) -\(bank.1)",
                ])
                m = LabeledMessage(message: IncomingMessage(sender: header(bank.0, pick([nil, "S"])), body: body, date: date), category: .transaction, isScam: false, amount: amt.1, otp: nil, reminder: nil)
            case 24..<38: // otp
                let code = digits(pick([4, 6, 6, 6]))
                let bank = pick(banks)
                let body = pick([
                    "\(code) is your OTP for login to \(bank.1) NetBanking. Valid for 10 minutes. Do not share it with anyone.",
                    "Your OTP is \(code) for txn of Rs.\(number(100, 5000)).00 at \(pick(merchants)). Never share OTP. -\(bank.1)",
                    "Use verification code \(code) to sign in to your account. This code expires in 5 minutes.",
                    "आपका ओटीपी \(code) है। इसे किसी के साथ साझा न करें।",
                    "तुमचा ओटीपी \(code) आहे. तो कोणालाही सांगू नका.",
                ])
                m = LabeledMessage(message: IncomingMessage(sender: header(bank.0, pick([nil, "S", "T"])), body: body, date: date), category: .otp, isScam: false, amount: nil, otp: code, reminder: nil)
            case 38..<58: // promotions
                let brand = pick(brands), codeWord = pick(["SAVE", "FEST", "NEW", "WOW", "MEGA"]) + "\(number(10, 99))"
                let body = pick([
                    "\(brand.1) SALE! Flat \(number(10, 70))% OFF on top brands. Use code \(codeWord). Offer valid till \(dMon(future)). Shop now: https://\(brand.1.lowercased().filter { $0.isLetter }).com/sale T&C apply",
                    "Hurry! Get upto Rs.\(number(100, 1000)) cashback on your next order with \(brand.1). Limited period offer. Order now!",
                    "Pre-approved personal loan of Rs.\(number(1, 9)),00,000 at attractive rates. Apply now. T&C apply.",
                    "Exclusive deal for you: Buy 1 Get 1 FREE this weekend only at \(brand.1). Coupon \(codeWord). Unsubscribe: reply STOP",
                    "\(brand.1) वर खास ऑफर! \(number(10, 60))% सूट. आजच खरेदी करा.",
                ])
                m = LabeledMessage(message: IncomingMessage(sender: header(brand.0, pick(["P", "P", nil])), body: body, date: date), category: .promotion, isScam: false, amount: nil, otp: nil, reminder: nil)
            case 58..<66: // personal
                let body = pick([
                    "Hi, reached home safely. Call me when you are free.",
                    "Where are you? Dinner is ready.",
                    "Happy birthday \(pick(names))! Have a great year ahead.",
                    "Ok, will come tomorrow by 10.",
                    "Thanks for the help today. See you soon.",
                    "काय करतोस? संध्याकाळी भेटू.",
                ])
                m = LabeledMessage(message: IncomingMessage(sender: mobile(), body: body, date: date), category: .personal, isScam: false, amount: nil, otp: nil, reminder: nil)
            case 66..<71: // train
                let body = "PNR:\(digits(10)),TRN:\(number(11000, 22999)),DOJ:\(dmy(future)),3A,\(pick(stations))-\(pick(stations)),DP:\(number(10, 23)):\(pick(["05", "25", "40", "55"])),Boarding at \(pick(stations)),B\(number(1, 6)) \(number(1, 72)),Fare:\(number(300, 3000)). -IRCTC"
                m = LabeledMessage(message: IncomingMessage(sender: header("IRCTCi", "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: .train)
            case 71..<74: // flight
                let body = "Your IndiGo PNR is \(pick(["QW", "ZX", "MK"]))\(digits(2))TP. Flight 6E \(number(100, 999)) \(pick(airports))-\(pick(airports)) on \(dMon(future)) at \(number(5, 22)):\(pick(["10", "35", "50"])). Web check-in is open."
                m = LabeledMessage(message: IncomingMessage(sender: header("INDIGO", "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: .flight)
            case 74..<78: // electricity
                let amt = rupees(300, 6000)
                let body = "MSEDCL: Your electricity bill for Consumer No \(digits(12)) is Rs.\(amt.0). Due date \(dmy(future)). Pay on time to avoid late fee."
                m = LabeledMessage(message: IncomingMessage(sender: header("MSEDCL", "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: .electricityBill)
            case 78..<82: // credit card due
                let amt = rupees(1000, 90000)
                let body = "Your SBI Credit Card XX\(digits(4)) statement is generated. Total Amt Due: Rs.\(amt.0), Min Amt Due: Rs.\(number(100, 900)).00. Payment due on \(dMon(future))."
                m = LabeledMessage(message: IncomingMessage(sender: header("SBICRD", "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: .creditCardDue)
            case 82..<85: // insurance
                let body = "Dear Policyholder, premium of Rs.\(number(2000, 40000)).00 for Policy No \(digits(9)) is due on \(dmy(future)). Please pay to keep your policy in force. -LIC"
                m = LabeledMessage(message: IncomingMessage(sender: header("LICIND", "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: .insurance)
            case 85..<90: // delivery
                let body = pick([
                    "Your Amazon order #\(digits(3))-\(digits(7)) is out for delivery today. Share OTP with the delivery agent only on receiving the parcel.",
                    "Shipped: Your Flipkart order of boAt Earphones will be delivered by \(dMon(future)). Track: https://www.flipkart.com/track",
                    "Delhivery: Your shipment AWB \(digits(13)) has been delivered. Thank you.",
                ])
                // One draw is still taken here so every later message in the set stays the same as before.
                _ = pick(["AMAZON", "FLPKRT", "DELHVY"])
                let deliverySender = body.contains("Amazon") ? "AMAZON" : body.contains("Flipkart") ? "FLPKRT" : "DELHVY"
                m = LabeledMessage(message: IncomingMessage(sender: header(deliverySender, "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: nil)
            case 90..<93: // doctor / school
                let school = number(0, 1) == 0
                let body = school
                    ? "Dear Parent, PTM for Class \(number(1, 10)) will be held on \(dMon(future)) at 10:30 AM in the school hall. -Vidya Mandir School"
                    : "Your appointment with Dr. \(pick(names)) Deshmukh is confirmed on \(dMon(future)) at \(number(9, 12)):30 AM at City Clinic. Appointment ID \(digits(7))."
                m = LabeledMessage(message: IncomingMessage(sender: header(school ? "VIDYAM" : "APOLLO", "S"), body: body, date: date), category: .transaction, isScam: false, amount: nil, otp: nil, reminder: school ? .school : .doctor)
            default: // scams
                let body = pick([
                    "Dear customer your SBI account will be blocked today. Update KYC immediately click http://sbi-kyc-update.xyz/login",
                    "Your electricity power will be disconnected tonight at 9.30 pm because your previous bill was not updated. Call electricity officer 90000\(digits(5)) immediately.",
                    "Congratulations! You have won Rs.25,00,000 in KBC lucky draw. To claim your prize contact on WhatsApp 90000\(digits(5)).",
                    "Part time job! Work from home and earn Rs.3000-8000 per day. No experience needed. Contact on Telegram https://t.me/job\(digits(4))",
                    "India Post: Your parcel is held due to incomplete address. Pay Rs.25 re-delivery fee at https://indiapost-track.top/pay",
                    "HDFC Bank: Your reward points worth Rs.4999 will expire today. Redeem now at https://bit.ly/hdfc\(digits(3)) and share OTP to our executive.",
                    "Join our VIP trading group for guaranteed profit 100% daily. Sure shot stock tips. https://wa.me/9190000\(digits(5))",
                ])
                m = LabeledMessage(message: IncomingMessage(sender: mobile(), body: body, date: date), category: .promotion, isScam: true, amount: nil, otp: nil, reminder: nil)
            }
            out.append(m)
        }
        return out
    }
}

// MARK: - Accuracy report

public struct AccuracyReport: Sendable {
    public var total = 0
    public var categoryCorrect = 0
    public var perCategory: [MessageCategory: (correct: Int, total: Int)] = [:]
    public var otpTotal = 0, otpCorrect = 0
    public var amountTotal = 0, amountCorrect = 0
    public var reminderTotal = 0, reminderCorrect = 0
    public var scamTotal = 0, scamFlagged = 0
    public var cleanTotal = 0, cleanFlagged = 0
    public var seconds = 0.0

    public var categoryAccuracy: Double { total == 0 ? 0 : Double(categoryCorrect) / Double(total) }
    public var messagesPerSecond: Double { seconds == 0 ? 0 : Double(total) / seconds }

    public static func run(on data: [LabeledMessage], analyzer: MessageAnalyzer = MessageAnalyzer()) -> AccuracyReport {
        var r = AccuracyReport()
        let start = Date()
        for item in data {
            let a = analyzer.analyze(item.message)
            r.total += 1
            var bucket = r.perCategory[item.category] ?? (0, 0)
            bucket.total += 1
            if a.category == item.category { r.categoryCorrect += 1; bucket.correct += 1 }
            r.perCategory[item.category] = bucket
            if let code = item.otp { r.otpTotal += 1; if a.otp?.code == code { r.otpCorrect += 1 } }
            if let amount = item.amount { r.amountTotal += 1; if a.transaction?.amount == amount { r.amountCorrect += 1 } }
            if let kind = item.reminder { r.reminderTotal += 1; if a.reminder?.kind == kind { r.reminderCorrect += 1 } }
            if item.isScam { r.scamTotal += 1; if a.isSuspicious { r.scamFlagged += 1 } }
            else { r.cleanTotal += 1; if a.isSuspicious { r.cleanFlagged += 1 } }
        }
        r.seconds = Date().timeIntervalSince(start)
        return r
    }

    public var lines: [String] {
        func pct(_ a: Int, _ b: Int) -> String { b == 0 ? "n/a" : String(format: "%.2f%% (%d of %d)", Double(a) * 100 / Double(b), a, b) }
        var out = ["messages: \(total)", "category accuracy: " + pct(categoryCorrect, total)]
        for c in MessageCategory.allCases { if let b = perCategory[c] { out.append("  \(c.rawValue): " + pct(b.correct, b.total)) } }
        out.append("OTP code read correctly: " + pct(otpCorrect, otpTotal))
        out.append("transaction amount read correctly: " + pct(amountCorrect, amountTotal))
        out.append("reminder kind correct: " + pct(reminderCorrect, reminderTotal))
        out.append("scam samples flagged: " + pct(scamFlagged, scamTotal))
        out.append("genuine samples wrongly flagged: " + pct(cleanFlagged, cleanTotal))
        out.append(String(format: "time: %.2f s (%.0f messages per second)", seconds, messagesPerSecond))
        return out
    }
}
