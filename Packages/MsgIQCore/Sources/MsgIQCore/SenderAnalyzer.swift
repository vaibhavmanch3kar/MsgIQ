import Foundation

/// Reads what a sender address says about who sent a message. Indian commercial
/// SMS comes from six-character headers ("VM-HDFCBK", and since TRAI's 2025 rule
/// "VM-HDFCBK-S" where the last letter states the purpose).
public enum SenderAnalyzer {
    struct Known { let brand: String; let sector: Sector }

    /// Header fragments → brand. Matching is by prefix of the entity, longest first.
    static let known: [(String, Known)] = [
        ("HDFCBK", .init(brand: "HDFC Bank", sector: .bank)), ("HDFCBN", .init(brand: "HDFC Bank", sector: .bank)),
        ("SBIINB", .init(brand: "SBI", sector: .bank)), ("SBIUPI", .init(brand: "SBI", sector: .bank)),
        ("SBIPSG", .init(brand: "SBI", sector: .bank)), ("CBSSBI", .init(brand: "SBI", sector: .bank)),
        ("ATMSBI", .init(brand: "SBI", sector: .bank)), ("SBIBNK", .init(brand: "SBI", sector: .bank)),
        ("SBICRD", .init(brand: "SBI Card", sector: .card)),
        ("ICICIB", .init(brand: "ICICI Bank", sector: .bank)), ("ICICIT", .init(brand: "ICICI Bank", sector: .bank)),
        ("AXISBK", .init(brand: "Axis Bank", sector: .bank)), ("KOTAKB", .init(brand: "Kotak Bank", sector: .bank)),
        ("PNBSMS", .init(brand: "PNB", sector: .bank)), ("BOBTXN", .init(brand: "Bank of Baroda", sector: .bank)),
        ("BOBSMS", .init(brand: "Bank of Baroda", sector: .bank)), ("CANBNK", .init(brand: "Canara Bank", sector: .bank)),
        ("UNIONB", .init(brand: "Union Bank", sector: .bank)), ("IDFCFB", .init(brand: "IDFC FIRST Bank", sector: .bank)),
        ("YESBNK", .init(brand: "YES Bank", sector: .bank)), ("INDUSB", .init(brand: "IndusInd Bank", sector: .bank)),
        ("FEDBNK", .init(brand: "Federal Bank", sector: .bank)), ("IDBIBK", .init(brand: "IDBI Bank", sector: .bank)),
        ("CENTBK", .init(brand: "Central Bank", sector: .bank)), ("IOBCHN", .init(brand: "IOB", sector: .bank)),
        ("BOIIND", .init(brand: "Bank of India", sector: .bank)), ("MAHABK", .init(brand: "Bank of Maharashtra", sector: .bank)),
        ("AUBANK", .init(brand: "AU Bank", sector: .bank)), ("RBLBNK", .init(brand: "RBL Bank", sector: .bank)),
        ("PAYTMB", .init(brand: "Paytm", sector: .wallet)), ("PAYTM", .init(brand: "Paytm", sector: .wallet)),
        ("PHONPE", .init(brand: "PhonePe", sector: .wallet)), ("GPAY", .init(brand: "Google Pay", sector: .wallet)),
        ("MOBIKW", .init(brand: "MobiKwik", sector: .wallet)), ("AMZPAY", .init(brand: "Amazon Pay", sector: .wallet)),
        ("AMAZON", .init(brand: "Amazon", sector: .ecommerce)), ("AMZNIN", .init(brand: "Amazon", sector: .ecommerce)),
        ("FLPKRT", .init(brand: "Flipkart", sector: .ecommerce)), ("MYNTRA", .init(brand: "Myntra", sector: .ecommerce)),
        ("AJIOCM", .init(brand: "AJIO", sector: .ecommerce)), ("MEESHO", .init(brand: "Meesho", sector: .ecommerce)),
        ("NYKAA", .init(brand: "Nykaa", sector: .ecommerce)),
        ("IRCTC", .init(brand: "IRCTC", sector: .travel)), ("INDIGO", .init(brand: "IndiGo", sector: .travel)),
        ("AIRIND", .init(brand: "Air India", sector: .travel)), ("REDBUS", .init(brand: "redBus", sector: .travel)),
        ("MMTRIP", .init(brand: "MakeMyTrip", sector: .travel)), ("OLACAB", .init(brand: "Ola", sector: .travel)),
        ("UBERIN", .init(brand: "Uber", sector: .travel)),
        ("LICIND", .init(brand: "LIC", sector: .insurance)), ("HDFCLI", .init(brand: "HDFC Life", sector: .insurance)),
        ("ICICPR", .init(brand: "ICICI Prudential", sector: .insurance)), ("STARHL", .init(brand: "Star Health", sector: .insurance)),
        ("AIRTEL", .init(brand: "Airtel", sector: .telecom)), ("JIOINF", .init(brand: "Jio", sector: .telecom)),
        ("JIOPAY", .init(brand: "Jio", sector: .telecom)), ("VICARE", .init(brand: "Vi", sector: .telecom)),
        ("BSNL", .init(brand: "BSNL", sector: .telecom)),
        ("SWIGGY", .init(brand: "Swiggy", sector: .food)), ("ZOMATO", .init(brand: "Zomato", sector: .food)),
        ("DOMINO", .init(brand: "Domino's", sector: .food)),
        ("BLUDRT", .init(brand: "Blue Dart", sector: .courier)), ("DELHVY", .init(brand: "Delhivery", sector: .courier)),
        ("DLHVRY", .init(brand: "Delhivery", sector: .courier)), ("EKARTL", .init(brand: "Ekart", sector: .courier)),
        ("DTDCEX", .init(brand: "DTDC", sector: .courier)), ("INPOST", .init(brand: "India Post", sector: .courier)),
        ("XPBEES", .init(brand: "Xpressbees", sector: .courier)),
        ("UIDAI", .init(brand: "UIDAI", sector: .government)), ("EPFOHO", .init(brand: "EPFO", sector: .government)),
        ("ITDEPT", .init(brand: "Income Tax Department", sector: .government)), ("ITDCPC", .init(brand: "Income Tax Department", sector: .government)),
        ("GOVTIN", .init(brand: "Government of India", sector: .government)), ("MYGOVT", .init(brand: "MyGov", sector: .government)),
        ("MSEDCL", .init(brand: "MSEDCL", sector: .utility)), ("TATAPW", .init(brand: "Tata Power", sector: .utility)),
        ("BESCOM", .init(brand: "BESCOM", sector: .utility)), ("ADANIE", .init(brand: "Adani Electricity", sector: .utility)),
        ("MGLGAS", .init(brand: "Mahanagar Gas", sector: .utility)), ("IGLGAS", .init(brand: "IGL", sector: .utility)),
        ("NETFLX", .init(brand: "Netflix", sector: .entertainment)), ("HOTSTR", .init(brand: "Hotstar", sector: .entertainment)),
        ("BMSHOW", .init(brand: "BookMyShow", sector: .entertainment)), ("PVRINX", .init(brand: "PVR INOX", sector: .entertainment)),
        ("ZERODH", .init(brand: "Zerodha", sector: .investment)), ("GROWWW", .init(brand: "Groww", sector: .investment)),
        ("APOLLO", .init(brand: "Apollo", sector: .health)), ("PHARME", .init(brand: "PharmEasy", sector: .health)),
        ("TATA1M", .init(brand: "Tata 1mg", sector: .health)),
    ]

    static let headerRx = Rx(#"^(?:([A-Z]{2})[-–\s])?([A-Z0-9]{3,9})(?:[-–\s]([PSTG]))?$"#, caseInsensitive: true)
    static let phoneRx = Rx(#"^\+?[0-9][0-9\s\-()]{6,16}$"#)

    public static func lookup(entity: String) -> (brand: String, sector: Sector)? {
        let e = entity.uppercased()
        var best: (String, Known)?
        for item in known where e.hasPrefix(item.0) || item.0.hasPrefix(e) && e.count >= 5 {
            if best == nil || item.0.count > best!.0.count { best = item }
        }
        if let b = best { return (b.1.brand, b.1.sector) }
        return nil
    }

    public static func analyze(_ rawSender: String) -> SenderInfo {
        let raw = rawSender.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty {
            return SenderInfo(raw: raw, kind: .unknown, entity: nil, purpose: nil, brand: nil, sector: nil, key: "unknown", displayName: "Unknown sender")
        }
        let lower = raw.lowercased()

        // RCS business agents arrive as "name_agent@rbm.goog".
        if lower.contains("@rbm.goog") || lower.hasSuffix("_agent") || lower.contains("_agent@") {
            let name = lower.components(separatedBy: "@").first ?? lower
            var words = name.split(separator: "_").map(String.init)
            if words.last == "agent" { words.removeLast() }
            // The piece before "agent" is usually a random id; drop it when it has digits or no vowels.
            if let last = words.last, words.count > 1,
               last.rangeOfCharacter(from: .decimalDigits) != nil || last.rangeOfCharacter(from: CharacterSet(charactersIn: "aeiou")) == nil || last.count >= 8 {
                words.removeLast()
            }
            let display = words.map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " ")
            return SenderInfo(raw: raw, kind: .rcsAgent, entity: nil, purpose: nil, brand: display.isEmpty ? nil : display, sector: nil,
                              key: "rcs:" + (name), displayName: display.isEmpty ? raw : display)
        }
        if raw.contains("@"), raw.contains(".") {
            return SenderInfo(raw: raw, kind: .email, entity: nil, purpose: nil, brand: nil, sector: nil, key: "mail:" + lower, displayName: raw)
        }

        let digits = raw.filter { $0.isNumber }
        let hasLetters = raw.rangeOfCharacter(from: .letters) != nil
        if !hasLetters, phoneRx.test(raw) {
            if digits.count <= 6 {
                return SenderInfo(raw: raw, kind: .shortCode, entity: digits, purpose: nil, brand: nil, sector: nil, key: "code:" + digits, displayName: digits)
            }
            let national = digits.count > 10 ? String(digits.suffix(10)) : digits
            let display = digits.count == 12 && digits.hasPrefix("91") ? "+91 " + national.prefix(5) + " " + national.suffix(5)
                : (raw.hasPrefix("+") ? "+" + digits : digits)
            return SenderInfo(raw: raw, kind: .phoneNumber, entity: nil, purpose: nil, brand: nil, sector: nil, key: "tel:" + national, displayName: display)
        }
        if !hasLetters, !digits.isEmpty {
            return SenderInfo(raw: raw, kind: .shortCode, entity: digits, purpose: nil, brand: nil, sector: nil, key: "code:" + digits, displayName: digits)
        }

        if let m = headerRx.first(in: raw), let entityRaw = m[2] {
            var entity = entityRaw.uppercased()
            var purpose = m[3].flatMap { HeaderPurpose(rawValue: $0.uppercased()) }
            // "HDFCBK-S" without an operator prefix parses with the prefix group empty; nothing to fix.
            // A header such as "AD-650019" is a numeric promotional header.
            if entity.allSatisfy({ $0.isNumber }) && purpose == nil { purpose = .promotional }
            entity = String(entity.prefix(9))
            // A bare word with lower-case letters ("Mom", "Asha") is a saved name, not a header.
            if m[1] == nil, m[3] == nil, raw != raw.uppercased() {
                return SenderInfo(raw: raw, kind: .unknown, entity: nil, purpose: nil, brand: nil, sector: nil, key: "raw:" + lower, displayName: raw)
            }
            let info = lookup(entity: entity)
            return SenderInfo(raw: raw, kind: .header, entity: entity, purpose: purpose, brand: info?.brand, sector: info?.sector,
                              key: "hdr:" + entity, displayName: info?.brand ?? entity)
        }
        return SenderInfo(raw: raw, kind: .unknown, entity: nil, purpose: nil, brand: nil, sector: nil, key: "raw:" + lower, displayName: raw)
    }
}
