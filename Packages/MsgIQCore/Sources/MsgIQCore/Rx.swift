import Foundation

/// A compiled regular expression. Patterns in this package are constants, so a
/// pattern that fails to compile is a programming error caught by the tests.
public final class Rx: @unchecked Sendable {
    public struct Match {
        public let groups: [String?]
        /// Offset and length of the whole match in UTF-16 units.
        public let location: Int
        public let length: Int
        public var end: Int { location + length }
        public subscript(_ i: Int) -> String? { i < groups.count ? groups[i] : nil }
    }

    private let re: NSRegularExpression

    public init(_ pattern: String, caseInsensitive: Bool = true) {
        var options: NSRegularExpression.Options = []
        if caseInsensitive { options.insert(.caseInsensitive) }
        do {
            re = try NSRegularExpression(pattern: pattern, options: options)
        } catch {
            fatalError("Invalid built-in pattern: \(pattern)")
        }
    }

    private func convert(_ r: NSTextCheckingResult, _ s: String) -> Match {
        var groups: [String?] = []
        groups.reserveCapacity(r.numberOfRanges)
        for i in 0..<r.numberOfRanges {
            let range = r.range(at: i)
            if range.location == NSNotFound, range.length == 0 {
                groups.append(nil)
            } else if let swiftRange = Range(range, in: s) {
                groups.append(String(s[swiftRange]))
            } else {
                groups.append(nil)
            }
        }
        return Match(groups: groups, location: r.range.location, length: r.range.length)
    }

    public func first(in s: String) -> Match? {
        guard let r = re.firstMatch(in: s, options: [], range: NSRange(s.startIndex..., in: s)) else { return nil }
        return convert(r, s)
    }

    public func all(in s: String) -> [Match] {
        re.matches(in: s, options: [], range: NSRange(s.startIndex..., in: s)).map { convert($0, s) }
    }

    public func test(_ s: String) -> Bool {
        re.firstMatch(in: s, options: [], range: NSRange(s.startIndex..., in: s)) != nil
    }
}

extension String {
    /// Text between two UTF-16 offsets, clamped to the string.
    func utf16Slice(_ from: Int, _ to: Int) -> String {
        let count = utf16.count
        let a = max(0, min(count, from)), b = max(0, min(count, to))
        guard a < b else { return "" }
        let start = String.Index(utf16Offset: a, in: self)
        let end = String.Index(utf16Offset: b, in: self)
        return String(self[start..<end])
    }

    func containsAny(_ needles: [String]) -> Bool {
        for n in needles where contains(n) { return true }
        return false
    }

    func firstContained(_ needles: [String]) -> String? {
        for n in needles where contains(n) { return n }
        return nil
    }

    var collapsedWhitespace: String {
        split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" || $0 == "\r" }).joined(separator: " ")
    }
}

public enum Amounts {
    static let prefixed = Rx(#"(?:rs\.?|inr\.?|₹|rupees)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#)
    static let suffixed = Rx(#"(?<![0-9.,xX*])([0-9][0-9,]*(?:\.[0-9]{1,2})?)\s*(?:rs\b|inr\b|rupees\b|/-)"#)

    public static func parse(_ text: String) -> Paise? {
        var cleaned = text.replacingOccurrences(of: ",", with: "")
        if cleaned.hasSuffix(".") { cleaned.removeLast() }
        let parts = cleaned.split(separator: ".", omittingEmptySubsequences: false)
        guard let whole = parts.first, let rupees = Int64(whole), rupees >= 0, rupees < 1_000_000_000_000 else { return nil }
        var paise: Int64 = 0
        if parts.count > 1 {
            var fraction = String(parts[1].prefix(2))
            while fraction.count < 2 { fraction.append("0") }
            paise = Int64(fraction) ?? 0
        }
        return rupees * 100 + paise
    }

    /// Every amount in the text with its UTF-16 offset, in reading order.
    public static func all(in text: String) -> [(amount: Paise, location: Int)] {
        var found: [(Paise, Int)] = []
        for m in prefixed.all(in: text) {
            if let g = m[1], let p = parse(g) { found.append((p, m.location)) }
        }
        if found.isEmpty {
            for m in suffixed.all(in: text) {
                if let g = m[1], let p = parse(g) { found.append((p, m.location)) }
            }
        }
        return found.sorted { $0.1 < $1.1 }.map { (amount: $0.0, location: $0.1) }
    }

    /// 123456789 paise → "₹12,34,567.89" with Indian digit grouping.
    public static func format(_ paise: Paise, symbol: String = "₹", showPaise: Bool = true) -> String {
        let negative = paise < 0
        let value = abs(paise)
        let rupees = String(value / 100)
        var grouped = ""
        if rupees.count > 3 {
            let head = rupees.dropLast(3)
            let tail = rupees.suffix(3)
            var pieces: [String] = []
            var rest = Substring(head)
            while rest.count > 2 {
                pieces.insert(String(rest.suffix(2)), at: 0)
                rest = rest.dropLast(2)
            }
            if !rest.isEmpty { pieces.insert(String(rest), at: 0) }
            grouped = pieces.joined(separator: ",") + "," + tail
        } else {
            grouped = rupees
        }
        let fraction = value % 100
        let cents = (showPaise || fraction != 0) ? "." + (fraction < 10 ? "0\(fraction)" : "\(fraction)") : ""
        return (negative ? "-" : "") + symbol + grouped + cents
    }
}
