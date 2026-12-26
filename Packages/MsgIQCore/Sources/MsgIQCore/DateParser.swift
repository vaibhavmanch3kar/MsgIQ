import Foundation

public struct FoundDate: Equatable, Sendable {
    public let date: Date
    public let hasTime: Bool
    public let hasYear: Bool
    /// UTF-16 offset and length of the date text in the message.
    public let location: Int
    public let length: Int
    public var end: Int { location + length }
}

/// Finds dates and times the way Indian service messages write them:
/// 25-12-26, 25/12/2026, 25 Dec 2026, 25Dec26, Dec 25, tomorrow, 4:55 PM, 16:55 hrs.
public struct DateParser: Sendable {
    public let calendar: Calendar

    public init(timeZone: TimeZone = TimeZone(identifier: "Asia/Kolkata") ?? .current) {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        calendar = c
    }

    static let months = ["jan": 1, "feb": 2, "mar": 3, "apr": 4, "may": 5, "jun": 6, "jul": 7, "aug": 8, "sep": 9, "oct": 10, "nov": 11, "dec": 12]
    static let mon = "jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec"

    static let iso = Rx(#"(?<![0-9])(20[0-9]{2})-([0-9]{2})-([0-9]{2})(?![0-9])"#)
    static let numeric = Rx(#"(?<![0-9.,])([0-9]{1,2})[-/.]([0-9]{1,2})[-/.](20[0-9]{2}|[0-9]{2})(?![0-9])"#)
    static let dayMonth = Rx("(?<![0-9.,:])([0-9]{1,2})(?:st|nd|rd|th)?[\\s\\-/]{0,2}(\(mon))[a-z]{0,6}\\.?(?:[\\s\\-/,']{1,3}(20[0-9]{2}|[0-9]{2})(?![0-9:.]))?")
    static let monthDay = Rx("\\b(\(mon))[a-z]{0,6}\\.?\\s+([0-9]{1,2})(?:st|nd|rd|th)?(?![0-9:])(?:,?\\s+(20[0-9]{2})(?![0-9]))?")
    static let relative = Rx(#"\b(day after tomorrow|tomorrow|today|tonight)\b|(आज|उद्या|कल|આજે|આવતીકાલે|இன்று|நாளை|ఈరోజు|రేపు)"#)
    static let clock = Rx(#"(?<![0-9.,:/-])([0-9]{1,2})[:.]([0-9]{2})(?::[0-9]{2})?\s*(am|pm|a\.m\.?|p\.m\.?|hrs|hours|hr)?(?![0-9])"#)
    static let hourOnly = Rx(#"(?<![0-9.,:/-])([0-9]{1,2})\s*(am|pm)\b"#)
    static let military = Rx(#"(?<![0-9.,:/-])([0-2][0-9])([0-5][0-9])\s*(?:hrs|hours)\b"#)

    struct Clock { let hour: Int; let minute: Int; let location: Int; let end: Int }

    func clocks(in text: String) -> [Clock] {
        var out: [Clock] = []
        for m in DateParser.clock.all(in: text) {
            guard var h = Int(m[1] ?? ""), let min = Int(m[2] ?? ""), min < 60 else { continue }
            let suffix = (m[3] ?? "").lowercased()
            // "12.50" with no am/pm is an amount or a version, not a time.
            if suffix.isEmpty, text.utf16Slice(m.location, m.end).contains(".") { continue }
            if suffix.hasPrefix("p"), h < 12 { h += 12 }
            if suffix.hasPrefix("a"), h == 12 { h = 0 }
            guard h < 24 else { continue }
            out.append(Clock(hour: h, minute: min, location: m.location, end: m.end))
        }
        for m in DateParser.hourOnly.all(in: text) {
            guard var h = Int(m[1] ?? ""), h >= 1, h <= 12 else { continue }
            let pm = (m[2] ?? "").lowercased() == "pm"
            if pm, h < 12 { h += 12 }
            if !pm, h == 12 { h = 0 }
            if !out.contains(where: { $0.location <= m.location && $0.end >= m.end }) {
                out.append(Clock(hour: h, minute: 0, location: m.location, end: m.end))
            }
        }
        for m in DateParser.military.all(in: text) {
            guard let h = Int(m[1] ?? ""), let min = Int(m[2] ?? ""), h < 24 else { continue }
            out.append(Clock(hour: h, minute: min, location: m.location, end: m.end))
        }
        return out.sorted { $0.location < $1.location }
    }

    private func make(day: Int, month: Int, year: Int?, reference: Date) -> (Date, Bool)? {
        guard (1...31).contains(day), (1...12).contains(month) else { return nil }
        func build(_ y: Int) -> Date? {
            var c = DateComponents()
            c.year = y; c.month = month; c.day = day; c.hour = 0; c.minute = 0
            guard let d = calendar.date(from: c) else { return nil }
            let back = calendar.dateComponents([.day, .month], from: d)
            return (back.day == day && back.month == month) ? d : nil
        }
        if var y = year {
            if y < 100 { y += 2000 }
            guard (2000...2100).contains(y), let d = build(y) else { return nil }
            return (d, true)
        }
        // No year: take the occurrence closest to the message, leaning to the future.
        let refYear = calendar.component(.year, from: reference)
        guard let thisYear = build(refYear) else {
            return build(refYear + 1).map { ($0, false) }
        }
        if thisYear < reference.addingTimeInterval(-45 * 86_400), let next = build(refYear + 1) {
            return (next, false)
        }
        if thisYear > reference.addingTimeInterval(320 * 86_400), let prev = build(refYear - 1) {
            return (prev, false)
        }
        return (thisYear, false)
    }

    public func find(in text: String, reference: Date) -> [FoundDate] {
        struct Raw { let day: Date; let hasYear: Bool; let location: Int; let end: Int }
        var raws: [Raw] = []
        func add(_ made: (Date, Bool)?, _ m: Rx.Match) {
            guard let made = made else { return }
            if raws.contains(where: { $0.location < m.end && m.location < $0.end }) { return }
            raws.append(Raw(day: made.0, hasYear: made.1, location: m.location, end: m.end))
        }

        for m in DateParser.iso.all(in: text) {
            add(make(day: Int(m[3] ?? "") ?? 0, month: Int(m[2] ?? "") ?? 0, year: Int(m[1] ?? ""), reference: reference), m)
        }
        for m in DateParser.numeric.all(in: text) {
            guard let a = Int(m[1] ?? ""), let b = Int(m[2] ?? ""), let y = Int(m[3] ?? "") else { continue }
            // Day first, as written in India. Only an impossible month flips the order.
            let (day, month) = (b > 12 && a <= 12) ? (b, a) : (a, b)
            add(make(day: day, month: month, year: y, reference: reference), m)
        }
        for m in DateParser.dayMonth.all(in: text) {
            guard let d = Int(m[1] ?? ""), let mo = DateParser.months[(m[2] ?? "").lowercased()] else { continue }
            add(make(day: d, month: mo, year: m[3].flatMap { Int($0) }, reference: reference), m)
        }
        for m in DateParser.monthDay.all(in: text) {
            guard let mo = DateParser.months[(m[1] ?? "").lowercased()], let d = Int(m[2] ?? "") else { continue }
            add(make(day: d, month: mo, year: m[3].flatMap { Int($0) }, reference: reference), m)
        }
        let startOfReference = calendar.startOfDay(for: reference)
        for m in DateParser.relative.all(in: text) {
            let word = (m[0] ?? "").lowercased()
            let offset: Int
            switch word {
            case "day after tomorrow": offset = 2
            case "tomorrow", "उद्या", "कल", "આવતીકાલે", "நாளை", "రేపు": offset = 1
            default: offset = 0
            }
            if let d = calendar.date(byAdding: .day, value: offset, to: startOfReference) {
                add((d, true), m)
            }
        }
        raws.sort { $0.location < $1.location }

        var times = clocks(in: text)
        var result: [FoundDate] = []
        for (index, r) in raws.enumerated() {
            // A time belongs to a date when it follows closely, before the next date starts.
            let nextStart = index + 1 < raws.count ? raws[index + 1].location : Int.max
            var chosen: Int?
            for (ti, t) in times.enumerated() where t.location >= r.end && t.location - r.end <= 28 && t.location < nextStart {
                chosen = ti; break
            }
            if chosen == nil {
                for (ti, t) in times.enumerated() where t.end <= r.location && r.location - t.end <= 6 {
                    chosen = ti
                }
            }
            if let ti = chosen {
                let t = times.remove(at: ti)
                let withTime = calendar.date(bySettingHour: t.hour, minute: t.minute, second: 0, of: r.day) ?? r.day
                result.append(FoundDate(date: withTime, hasTime: true, hasYear: r.hasYear, location: r.location, length: max(r.end, t.end) - r.location))
            } else {
                result.append(FoundDate(date: r.day, hasTime: false, hasYear: r.hasYear, location: r.location, length: r.end - r.location))
            }
        }
        return result
    }

    /// The first date at or after a UTF-16 offset, used to read "due on <date>".
    public func firstDate(in text: String, after offset: Int, within distance: Int = 60, reference: Date) -> FoundDate? {
        find(in: text, reference: reference).first { $0.location >= offset && $0.location - offset <= distance }
    }
}
