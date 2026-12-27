import Foundation

/// Parsers for text and files the user chooses to hand to the app. Nothing here
/// reads Apple's Messages store; iOS does not allow that and the app does not try.
public enum MessageImporter {
    public enum Format: String, Sendable { case csv, smsBackupXML, json, pastedBlocks, singleMessage }

    public struct Result: Sendable {
        public var format: Format
        public var messages: [IncomingMessage]
        public var skipped: Int
    }

    public static let maximumBodyLength = 4000

    // MARK: Entry point

    public static func parse(text: String, defaultSender: String = "", now: Date) -> Result {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Result(format: .singleMessage, messages: [], skipped: 0) }
        if trimmed.hasPrefix("<") && trimmed.contains("<sms ") { return parseSMSBackupXML(trimmed, now: now) }
        if trimmed.hasPrefix("[") || trimmed.hasPrefix("{"), let r = parseJSON(trimmed, now: now) { return r }
        if let r = parseCSV(trimmed, now: now) { return r }
        if let r = parseBlocks(trimmed, defaultSender: defaultSender, now: now) { return r }
        let body = String(trimmed.prefix(maximumBodyLength))
        return Result(format: .singleMessage, messages: [IncomingMessage(sender: defaultSender.isEmpty ? "Pasted" : defaultSender, body: body, date: now)], skipped: 0)
    }

    // MARK: Dates

    static let dateFormats = ["yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd'T'HH:mm:ss.SSSZ", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm", "dd-MM-yyyy HH:mm:ss",
                              "dd-MM-yyyy HH:mm", "dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "dd/MM/yyyy, HH:mm", "dd/MM/yy, HH:mm", "dd/MM/yy HH:mm",
                              "dd MMM yyyy HH:mm", "dd MMM yyyy, hh:mm a", "dd MMM yyyy hh:mm a", "MMM d, yyyy h:mm:ss a", "MMM d, yyyy h:mm a",
                              "yyyy-MM-dd", "dd-MM-yyyy", "dd/MM/yyyy", "dd MMM yyyy"]

    static func makeFormatters() -> [DateFormatter] {
        dateFormats.map { format in
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.timeZone = TimeZone(identifier: "Asia/Kolkata")
            f.dateFormat = format
            return f
        }
    }

    static func parseDate(_ raw: String, formatters: [DateFormatter]) -> Date? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        // Epoch seconds or milliseconds, as Android exports write them.
        if s.allSatisfy({ $0.isNumber }), let n = Double(s) {
            if n > 1_000_000_000_000 { return Date(timeIntervalSince1970: n / 1000) }
            if n > 600_000_000 { return Date(timeIntervalSince1970: n) }
            return nil
        }
        for f in formatters { if let d = f.date(from: s) { return d } }
        return nil
    }

    // MARK: CSV (RFC 4180)

    public static func csvRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var quoted = false
        var i = text.startIndex
        while i < text.endIndex {
            let c = text[i]
            if quoted {
                if c == "\"" {
                    let next = text.index(after: i)
                    if next < text.endIndex, text[next] == "\"" { field.append("\""); i = next }
                    else { quoted = false }
                } else { field.append(c) }
            } else if c == "\"" { quoted = true }
            else if c == "," { row.append(field); field = "" }
            else if c == "\n" || c == "\r\n" { row.append(field); field = ""; rows.append(row); row = [] }
            else if c == "\r" { /* lone carriage return */ }
            else { field.append(c) }
            i = text.index(after: i)
        }
        if !field.isEmpty || !row.isEmpty { row.append(field); rows.append(row) }
        return rows.filter { !($0.count == 1 && $0[0].trimmingCharacters(in: .whitespaces).isEmpty) }
    }

    static let senderColumns = ["sender", "from", "address", "number", "phone", "contact", "name", "sender id", "senderid"]
    static let bodyColumns = ["body", "message", "text", "content", "sms", "msg"]
    static let dateColumns = ["date", "time", "timestamp", "datetime", "received", "date/time", "sent", "message date"]
    /// Desktop exports of an iPhone backup leave the sender empty on the
    /// user's own messages and name the conversation in a column like this.
    static let chatColumns = ["chat session", "chat", "conversation"]
    static let typeColumns = ["type", "direction", "folder"]

    static func parseCSV(_ text: String, now: Date) -> Result? {
        guard let firstLine = text.split(whereSeparator: { $0 == "\n" || $0 == "\r\n" }).first, firstLine.contains(",") else { return nil }
        let rows = csvRows(text)
        guard rows.count >= 2 else { return nil }
        let header = rows[0].map { $0.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "\u{FEFF}", with: "") }
        guard let bodyIndex = header.firstIndex(where: { bodyColumns.contains($0) }) else { return nil }
        let senderIndex = header.firstIndex(where: { senderColumns.contains($0) })
        let dateIndex = header.firstIndex(where: { dateColumns.contains($0) })
        let typeIndex = header.firstIndex(where: { typeColumns.contains($0) })
        let chatIndex = header.firstIndex(where: { chatColumns.contains($0) })
        let formatters = makeFormatters()
        var out: [IncomingMessage] = []
        var skipped = 0
        for row in rows.dropFirst() {
            guard bodyIndex < row.count else { skipped += 1; continue }
            let body = row[bodyIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { skipped += 1; continue }
            var sender = senderIndex.flatMap { $0 < row.count ? row[$0].trimmingCharacters(in: .whitespaces) : nil } ?? ""
            if sender.isEmpty, let c = chatIndex, c < row.count { sender = row[c].trimmingCharacters(in: .whitespaces) }
            let date = dateIndex.flatMap { $0 < row.count ? parseDate(row[$0], formatters: formatters) : nil } ?? now
            var direction = MessageDirection.incoming
            if let t = typeIndex, t < row.count {
                let v = row[t].lowercased()
                if v == "2" || v.contains("sent") || v.contains("out") { direction = .outgoing }
            }
            out.append(IncomingMessage(sender: sender.isEmpty ? "Unknown" : sender, body: String(body.prefix(maximumBodyLength)), date: date, direction: direction))
        }
        return Result(format: .csv, messages: out, skipped: skipped)
    }

    // MARK: "SMS Backup & Restore" XML

    static let smsTag = Rx(#"<sms\s([^>]*?)/?>"#)
    static let attribute = Rx(#"([a-zA-Z_]+)\s*=\s*"([^"]*)""#)

    static func unescapeXML(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var out = s
        for (a, b) in [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&#10;", "\n"), ("&#13;", ""), ("&#39;", "'"), ("&amp;", "&")] {
            out = out.replacingOccurrences(of: a, with: b)
        }
        return out
    }

    static func parseSMSBackupXML(_ text: String, now: Date) -> Result {
        var out: [IncomingMessage] = []
        var skipped = 0
        let formatters = makeFormatters()
        for tag in smsTag.all(in: text) {
            guard let attrs = tag[1] else { continue }
            var map: [String: String] = [:]
            for a in attribute.all(in: attrs) {
                if let k = a[1], let v = a[2] { map[k.lowercased()] = v }
            }
            guard let rawBody = map["body"], !rawBody.isEmpty else { skipped += 1; continue }
            let body = unescapeXML(rawBody)
            let sender = unescapeXML(map["address"] ?? "Unknown")
            let date = parseDate(map["date"] ?? "", formatters: formatters) ?? now
            let direction: MessageDirection = map["type"] == "2" ? .outgoing : .incoming
            out.append(IncomingMessage(sender: sender, body: String(body.prefix(maximumBodyLength)), date: date, direction: direction))
        }
        return Result(format: .smsBackupXML, messages: out, skipped: skipped)
    }

    // MARK: JSON

    static func parseJSON(_ text: String, now: Date) -> Result? {
        guard let data = text.data(using: .utf8), let any = try? JSONSerialization.jsonObject(with: data) else { return nil }
        var items: [[String: Any]] = []
        if let array = any as? [[String: Any]] { items = array }
        else if let dict = any as? [String: Any] {
            for key in ["messages", "sms", "data", "items"] {
                if let array = dict[key] as? [[String: Any]] { items = array; break }
            }
        }
        guard !items.isEmpty else { return nil }
        let formatters = makeFormatters()
        var out: [IncomingMessage] = []
        var skipped = 0
        func string(_ d: [String: Any], _ keys: [String]) -> String? {
            for (k, v) in d where keys.contains(k.lowercased()) {
                if let s = v as? String { return s }
                if let n = v as? NSNumber { return n.stringValue }
            }
            return nil
        }
        for item in items {
            guard let body = string(item, bodyColumns), !body.isEmpty else { skipped += 1; continue }
            let sender = string(item, senderColumns) ?? "Unknown"
            let date = string(item, dateColumns).flatMap { parseDate($0, formatters: formatters) } ?? now
            let type = (string(item, typeColumns) ?? "").lowercased()
            let direction: MessageDirection = (type == "2" || type.contains("sent") || type.contains("out")) ? .outgoing : .incoming
            out.append(IncomingMessage(sender: sender, body: String(body.prefix(maximumBodyLength)), date: date, direction: direction))
        }
        return Result(format: .json, messages: out, skipped: skipped)
    }

    // MARK: Pasted blocks

    static let fromLine = Rx(#"^\s*(?:from|sender)\s*[:\-]\s*(.+)$"#)
    static let dateLine = Rx(#"^\s*(?:date|time|received|sent)\s*[:\-]\s*(.+)$"#)

    /// Messages separated by blank lines, each optionally starting with "From:" and "Date:" lines.
    static func parseBlocks(_ text: String, defaultSender: String, now: Date) -> Result? {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let blocks = normalized.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let hasLabels = fromLine.test(normalized.split(separator: "\n").first.map(String.init) ?? "") || normalized.lowercased().contains("\nfrom:")
        guard blocks.count >= 2 || hasLabels else { return nil }
        let formatters = makeFormatters()
        var out: [IncomingMessage] = []
        var sequence = 0.0
        for block in blocks {
            var sender = defaultSender
            var date: Date?
            var bodyLines: [String] = []
            for line in block.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
                if bodyLines.isEmpty, let m = fromLine.first(in: line), let v = m[1] { sender = v.trimmingCharacters(in: .whitespaces); continue }
                if bodyLines.isEmpty, let m = dateLine.first(in: line), let v = m[1], let d = parseDate(v, formatters: formatters) { date = d; continue }
                bodyLines.append(line)
            }
            let body = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty else { continue }
            // Keep paste order when no dates were given.
            sequence += 1
            out.append(IncomingMessage(sender: sender.isEmpty ? "Pasted" : sender, body: String(body.prefix(maximumBodyLength)),
                                       date: date ?? now.addingTimeInterval(-sequence)))
        }
        return out.isEmpty ? nil : Result(format: .pastedBlocks, messages: out, skipped: 0)
    }
}

// MARK: - Housekeeping rules

/// "Delete older OTP / promotional / blocked messages" from Settings → Message rules.
public struct RetentionPolicy: Codable, Equatable, Sendable {
    /// Days to keep; nil means never delete.
    public var otpDays: Int?
    public var promotionDays: Int?
    public var blockedDays: Int?

    public init(otpDays: Int? = nil, promotionDays: Int? = nil, blockedDays: Int? = nil) {
        self.otpDays = otpDays
        self.promotionDays = promotionDays
        self.blockedDays = blockedDays
    }

    public static let choices: [Int?] = [nil, 1, 7, 30, 90]

    /// The date before which messages of a kind should go, or nil to keep them all.
    public func cutoff(for category: MessageCategory, isBlocked: Bool, now: Date) -> Date? {
        let days: Int?
        if isBlocked { days = blockedDays }
        else if category == .otp { days = otpDays }
        else if category == .promotion { days = promotionDays }
        else { days = nil }
        return days.map { now.addingTimeInterval(-Double($0) * 86_400) }
    }

    /// Starred messages are never removed by housekeeping.
    public func shouldDelete(category: MessageCategory, isBlocked: Bool, isStarred: Bool, date: Date, now: Date) -> Bool {
        guard !isStarred, let limit = cutoff(for: category, isBlocked: isBlocked, now: now) else { return false }
        return date < limit
    }
}

public enum QuickReplies {
    public static let defaults = ["OK", "Thanks!", "On my way", "Call you later", "Can't talk now", "Yes", "No", "Please call me"]

    /// A short list fitted to the last message received.
    public static func suggestions(for lastIncoming: String?, saved: [String] = defaults) -> [String] {
        guard let text = lastIncoming?.lowercased(), !text.isEmpty else { return Array(saved.prefix(6)) }
        var out: [String] = []
        if text.contains("?") { out += ["Yes", "No", "Let me check"] }
        if text.containsAny(["where are you", "reached", "coming", "kuthe", "kahan"]) { out += ["On my way", "Reaching in 10 minutes"] }
        if text.containsAny(["thank", "thanks", "dhanyavad"]) { out += ["You're welcome"] }
        if text.containsAny(["call me", "call back", "missed call"]) { out += ["Calling you now", "Call you later"] }
        if text.containsAny(["birthday", "congrat", "anniversary"]) { out += ["Thank you so much!"] }
        for s in saved where !out.contains(s) { out.append(s) }
        return Array(out.prefix(6))
    }
}
