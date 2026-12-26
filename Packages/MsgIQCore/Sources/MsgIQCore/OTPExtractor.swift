import Foundation

/// Finds the one-time code in a message the app already holds. It cannot and
/// does not read codes from the system: iOS shows those itself.
public enum OTPExtractor {
    static let candidate = Rx(#"(?<![0-9A-Za-z.,/₹-])(?:([A-Z])-)?([0-9]{4,8}|[0-9]{3}[\s-][0-9]{3})(?![0-9A-Za-z/]|[.,][0-9]|-[0-9])"#, caseInsensitive: false)
    static let validity = Rx(#"(?:valid|expires?|expire in|validity)[^0-9]{0,20}([0-9]{1,3})\s*(min|minute|mins|minutes|hour|hours|hr|hrs|sec|seconds)"#)
    static let purposeRx = Rx(#"(?:otp|code|password)\s+(?:for|to)\s+([A-Za-z][A-Za-z0-9 .&'-]{2,40}?)(?=\s+(?:is|at|on|of|txn|transaction)\b|[.,:]|$)"#)
    static let blockersBefore = ["rs", "rs.", "inr", "₹", "a/c", "ac", "acct", "account", "card", "ending", "xx", "ref", "no.", "txn",
                                 "order", "pnr", "call", "helpline", "contact", "dial", "upi", "id", "amt", "amount", "policy", "awb"]

    public static func extract(body: String, lower: String, sender: SenderInfo) -> OTPResult? {
        guard let keyword = Lexicon.otp.first(where: { lower.contains($0) }) ?? fallbackKeyword(lower) else { return nil }
        // A warning that merely mentions OTPs ("never share your OTP") has no code to find.
        let keywordOffsets = offsets(of: keyword, in: lower)
        var best: (code: String, score: Int)?
        for m in candidate.all(in: body) {
            guard let digits = m[2] else { continue }
            let code = digits.filter { $0.isNumber }
            guard (4...8).contains(code.count) else { continue }
            let before = lower.utf16Slice(m.location - 14, m.location).trimmingCharacters(in: .whitespaces)
            let lastWord = before.split(whereSeparator: { $0 == " " || $0 == ":" || $0 == "-" || $0 == "*" }).last.map(String.init) ?? ""
            if blockersBefore.contains(lastWord) { continue }
            let after = lower.utf16Slice(m.end, m.end + 12)
            if after.hasPrefix(" min") || after.hasPrefix(" hour") || after.hasPrefix(" sec") || after.hasPrefix(" day") || after.hasPrefix("%") { continue }
            // Years and round figures are rarely codes.
            if code.count == 4, let n = Int(code), (1990...2099).contains(n) {
                let ctx = lower.utf16Slice(m.location - 12, m.end + 6)
                if ctx.containsAny(DateParser.months.keys.map { $0 }) || ctx.contains("©") { continue }
            }
            var score = 10
            let nearest = keywordOffsets.map { abs($0 - m.location) }.min() ?? 999
            score += max(0, 60 - nearest)
            let lead = lower.utf16Slice(m.location - 24, m.location)
            if lead.contains(" is") || lead.hasSuffix(": ") || lead.hasSuffix(":") || lead.contains("otp") || lead.contains("code") { score += 25 }
            let trail = lower.utf16Slice(m.end, m.end + 26)
            if trail.hasPrefix(" is your") || trail.hasPrefix(" is the") || trail.contains("otp") || trail.contains("code") { score += 25 }
            if code.count == 6 { score += 8 }
            if m[1] != nil { score += 15 }
            if best == nil || score > best!.score { best = (code, score) }
        }
        guard let found = best, found.score >= 25 else { return nil }

        var minutes: Int?
        if let v = validity.first(in: lower), let n = Int(v[1] ?? "") {
            let unit = v[2] ?? ""
            minutes = unit.hasPrefix("h") ? n * 60 : unit.hasPrefix("s") ? max(1, n / 60) : n
        }
        var purpose = purposeRx.first(in: body)?[1]?.trimmingCharacters(in: .whitespaces)
        if purpose == nil { purpose = sender.brand }
        return OTPResult(code: found.code, purpose: purpose, validMinutes: minutes)
    }

    /// "123456 is your code", "use 123456 to verify" carry no keyword from the lexicon.
    static func fallbackKeyword(_ lower: String) -> String? {
        for k in ["is your code", "to verify", "to log in", "to login", "to sign in", "verification", "verify your"] where lower.contains(k) { return k }
        return nil
    }

    static func offsets(of needle: String, in haystack: String) -> [Int] {
        var result: [Int] = []
        var search = haystack.startIndex..<haystack.endIndex
        while let r = haystack.range(of: needle, range: search) {
            result.append(r.lowerBound.utf16Offset(in: haystack))
            search = r.upperBound..<haystack.endIndex
        }
        return result
    }
}
