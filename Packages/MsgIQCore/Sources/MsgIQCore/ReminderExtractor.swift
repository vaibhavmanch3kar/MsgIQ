import Foundation

/// Turns tickets, bills and appointments into reminder suggestions. A reminder
/// is only suggested when the message carries a date the parser understands.
public enum ReminderExtractor {
    static let pnr10 = Rx(#"\bpnr\s*(?:no\.?|number)?\s*[:#-]?\s*([0-9]{10})\b"#)
    static let pnrAir = Rx(#"\bpnr\s*(?:no\.?|number)?\s*(?:is)?\s*[:#-]?\s*([A-Z0-9]{6})\b"#)
    static let trainNo = Rx(#"\b(?:trn|train)\s*(?:no\.?|number)?\s*[:#-]?\s*([0-9]{5})\b"#)
    static let stations = Rx(#"\b([A-Z]{2,5})\s*(?:-|–|to|→)\s*([A-Z]{2,5})\b"#, caseInsensitive: false)
    static let flightNo = Rx(#"\b(6E|AI|UK|SG|QP|IX|G8|I5|S5|9I|EK|QR|SQ|BA|LH|EY)[ -]?([0-9]{2,4})\b"#, caseInsensitive: false)
    static let seat = Rx(#"\b(?:seat|seats|berth|coach)\s*(?:no\.?)?\s*[:#-]?\s*([A-Z]{0,2}[0-9]{1,3}(?:\s*[,/]\s*[A-Z]{0,2}[0-9]{1,3}){0,5})"#)
    static let bookingID = Rx(#"\b(?:booking|order|ticket|confirmation|reservation|appointment)\s*(?:id|no\.?|number|ref)\s*[:#-]?\s*([A-Z0-9-]{5,20})\b"#)
    static let policyNo = Rx(#"\b(?:policy)\s*(?:no\.?|number)?\s*[:#-]?\s*([A-Z0-9/-]{6,20})\b"#)
    static let consumerNo = Rx(#"\b(?:consumer|ca|account|customer|bp)\s*(?:no\.?|number|id)\s*[:#-]?\s*([0-9]{6,15})\b"#)
    static let doctorName = Rx(#"\b(dr\.?\s+[A-Z][A-Za-z.]{1,20}(?:\s+[A-Z][A-Za-z]{1,20})?)"#, caseInsensitive: false)
    static let dueAnchor = Rx(#"\b(?:due\s*(?:date|on|by|dt)?|pay\s*by|payable\s*by|last\s*date|before|on\s*or\s*before|expires?\s*on|expiring\s*on|valid\s*(?:till|until|upto|up\s*to)|renew(?:al)?\s*(?:date|on|by|due)?|debited\s*on|deducted\s*on)\b|देय|अंतिम तिथि|शेवटची तारीख|છેલ્લી તારીખ|கடைசி தேதி|చివరి తేదీ"#)
    static let travelAnchor = Rx(#"\b(?:doj|journey|departure|departs?|dep|boarding|travel\s*date|check-?in|show(?:time)?|appointment|scheduled|on)\b"#)

    struct Draft { var kind: ReminderKind; var title: String; var subtitle: String?; var reference: String?; var details: [String: String]; var anchor: Rx }

    static func amountNearDue(_ body: String, lower: String) -> Paise? {
        // Prefer "total due" over "minimum due" when both are printed.
        if let m = totalDue.first(in: lower), let p = m[1].flatMap(Amounts.parse) { return p }
        return Amounts.all(in: body).first?.amount
    }

    static let totalDue = Rx(#"(?:total\s*(?:amt|amount)?\s*due|total\s*due|amount\s*due|bill\s*(?:amt|amount)|amt\s*due|premium(?:\s*(?:amt|amount))?|emi(?:\s*(?:amt|amount))?(?:\s*of)?|of|for)\s*(?:is|of|:|-)?\s*(?:rs\.?|inr\.?|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#)

    public static func extract(body: String, lower: String, sender: SenderInfo, messageDate: Date, parser: DateParser) -> ReminderCandidate? {
        guard let draft = classify(body: body, lower: lower, sender: sender) else { return nil }
        let dates = parser.find(in: body, reference: messageDate)
        guard !dates.isEmpty else { return nil }

        // The date that follows an anchor word wins; otherwise the first date that is not in the past.
        var chosen: FoundDate?
        for a in draft.anchor.all(in: lower) {
            if let d = dates.first(where: { $0.location >= a.location && $0.location - a.end <= 40 }) { chosen = d; break }
        }
        let dayStart = parser.calendar.startOfDay(for: messageDate)
        if chosen == nil { chosen = dates.first(where: { $0.date >= dayStart }) }
        guard var due = chosen else { return nil }
        // A ticket or bill dated more than two years out is a misread.
        if due.date.timeIntervalSince(messageDate) > 2 * 366 * 86_400 { return nil }
        if due.date < dayStart.addingTimeInterval(-86_400) { return nil }

        var details = draft.details
        var hasTime = due.hasTime
        if !hasTime, [.train, .flight, .bus, .movie, .doctor].contains(draft.kind) {
            // "DP:16:55" or "at 7:30 PM" printed away from the date still belongs to the trip.
            if let t = parser.clocks(in: body).first {
                if let withTime = parser.calendar.date(bySettingHour: t.hour, minute: t.minute, second: 0, of: due.date) {
                    due = FoundDate(date: withTime, hasTime: true, hasYear: due.hasYear, location: due.location, length: due.length)
                    hasTime = true
                }
            }
        }
        var amount: Paise?
        if [.electricityBill, .creditCardDue, .insurance, .emi, .subscription, .bill].contains(draft.kind) {
            amount = amountNearDue(body, lower: lower)
        }
        if let s = seat.first(in: body)?[1], [.train, .bus, .movie, .flight].contains(draft.kind) { details["Seat"] = s.collapsedWhitespace }
        return ReminderCandidate(kind: draft.kind, title: draft.title, subtitle: draft.subtitle, due: due.date, hasTime: hasTime,
                                 amount: amount, reference: draft.reference, details: details)
    }

    static func classify(body: String, lower: String, sender: SenderInfo) -> Draft? {
        let brand = sender.brand
        // Promotions talk about bookings and bills too; they are not reminders.
        if sender.purpose == .promotional { return nil }

        // Train
        if let pnr = pnr10.first(in: lower)?[1], lower.containsAny(["trn", "train", "doj", "irctc", "berth", "coach", "chart"]) || sender.entity?.hasPrefix("IRCTC") == true {
            var details: [String: String] = [:]
            if let t = trainNo.first(in: lower)?[1] { details["Train"] = t }
            if let s = stations.first(in: body), let a = s[1], let b = s[2], a != b { details["Route"] = "\(a) → \(b)" }
            let title = details["Train"].map { "Train \($0)" } ?? "Train journey"
            return Draft(kind: .train, title: title, subtitle: details["Route"], reference: pnr, details: details, anchor: travelAnchor)
        }
        // Flight
        if let f = flightNo.first(in: body), lower.containsAny(["flight", "pnr", "boarding", "check-in", "checkin", "departure", "web check"]) {
            var details: [String: String] = ["Flight": "\(f[1] ?? "") \(f[2] ?? "")"]
            if let s = stations.all(in: body).first(where: { ($0[1]?.count ?? 0) == 3 && ($0[2]?.count ?? 0) == 3 }), let a = s[1], let b = s[2] { details["Route"] = "\(a) → \(b)" }
            let pnr = pnrAir.first(in: body)?[1]
            return Draft(kind: .flight, title: "Flight \(details["Flight"] ?? "")", subtitle: details["Route"], reference: pnr, details: details, anchor: travelAnchor)
        }
        // Bus
        if lower.containsAny(["bus ", "redbus", "abhibus", "boarding point", "msrtc", "ksrtc", "travels"]) && lower.containsAny(["ticket", "booking", "pnr", "boarding", "journey"]) {
            let ref = bookingID.first(in: body)?[1] ?? pnrAir.first(in: body)?[1]
            return Draft(kind: .bus, title: "Bus journey", subtitle: brand, reference: ref, details: [:], anchor: travelAnchor)
        }
        // Movie
        if lower.containsAny(["bookmyshow", "pvr", "inox", "cinepolis", "movie", "screen ", "audi ", "showtime"]) && lower.containsAny(["booking", "ticket", "seats", "seat", "confirmed"]) {
            return Draft(kind: .movie, title: "Movie booking", subtitle: brand, reference: bookingID.first(in: body)?[1], details: [:], anchor: travelAnchor)
        }
        // Hotel
        if lower.containsAny(["check-in", "check in", "checkin"]) && lower.containsAny(["hotel", "resort", "stay", "room", "oyo", "booking"]) {
            return Draft(kind: .hotel, title: "Hotel check-in", subtitle: brand, reference: bookingID.first(in: body)?[1], details: [:], anchor: travelAnchor)
        }
        // Doctor
        if lower.contains("appointment") && (lower.containsAny(["dr.", "dr ", "doctor", "clinic", "hospital", "opd", "consultation", "dentist", "lab", "health"]) || sender.sector == .health) {
            let name = doctorName.first(in: body)?[1]
            return Draft(kind: .doctor, title: name.map { "Appointment with \($0)" } ?? "Doctor appointment", subtitle: brand,
                         reference: bookingID.first(in: body)?[1], details: [:], anchor: travelAnchor)
        }
        // Credit card statement
        if lower.contains("credit card") || sender.sector == .card, lower.containsAny(["due", "statement", "minimum amount", "min amt", "total amt"]) && !lower.contains("otp") {
            let mask = FinanceExtractor.mask.first(in: body)?[1] ?? FinanceExtractor.maskLoose.first(in: body)?[1]
            let title = "Credit card payment" + (mask.map { " ••" + FinanceExtractor.cleanMask($0) } ?? "")
            return Draft(kind: .creditCardDue, title: title, subtitle: brand, reference: nil, details: [:], anchor: dueAnchor)
        }
        // EMI
        if FinanceExtractor.wordMatch("emi", in: lower) && lower.containsAny(["due", "will be debited", "will be deducted", "presented", "maintain sufficient", "payable"]) {
            return Draft(kind: .emi, title: "EMI payment", subtitle: brand, reference: nil, details: [:], anchor: dueAnchor)
        }
        // Insurance
        if lower.containsAny(["premium", "policy"]) && lower.containsAny(["due", "renew", "lapse", "expire", "expiring", "grace"]) {
            return Draft(kind: .insurance, title: "Insurance premium", subtitle: brand, reference: policyNo.first(in: body)?[1], details: [:], anchor: dueAnchor)
        }
        // Electricity
        if lower.containsAny(["electricity", "msedcl", "bescom", "power bill", "energy bill", "tata power", "adani electricity", "discom", "वीज", "बिजली"]) && lower.containsAny(["bill", "due", "बिल"]) {
            return Draft(kind: .electricityBill, title: "Electricity bill", subtitle: brand, reference: consumerNo.first(in: lower)?[1], details: [:], anchor: dueAnchor)
        }
        // School
        if lower.containsAny(["school", "ptm", "parent teacher", "parents meeting", "dear parent", "exam", "fees", "term fee", "class teacher"]) &&
            lower.containsAny(["school", "dear parent", "ptm", "student", "ward", "class "]) {
            let title = lower.contains("fee") ? "School fees" : lower.containsAny(["ptm", "meeting"]) ? "School meeting" : lower.contains("exam") ? "School exam" : "School notice"
            return Draft(kind: .school, title: title, subtitle: brand, reference: nil, details: [:], anchor: schoolAnchor)
        }
        // Subscription and plan renewals
        if lower.containsAny(["subscription", "auto-renew", "autorenew", "auto renew", "plan expires", "plan will expire", "validity expires", "recharge", "membership", "renews on", "pack expires", "plan is expiring"]) &&
            lower.containsAny(["renew", "expire", "expiring", "expiry", "valid till", "ends on"]) {
            return Draft(kind: .subscription, title: (brand.map { $0 + " " } ?? "") + "renewal", subtitle: nil, reference: nil, details: [:], anchor: dueAnchor)
        }
        // Delivery
        if lower.containsAny(["out for delivery", "arriving", "will be delivered", "expected delivery", "delivery by", "delivered by", "scheduled for delivery", "shipped", "dispatched"]) && !lower.contains("has been delivered") && !lower.contains("was delivered") {
            let info = OfferDeliveryExtractor.delivery(body: body, lower: lower, sender: sender, messageDate: Date(timeIntervalSince1970: 0), parser: nil)
            return Draft(kind: .delivery, title: "Delivery" + (info?.merchant.map { " from \($0)" } ?? ""), subtitle: info?.courier, reference: info?.trackingID, details: [:],
                         anchor: OfferDeliveryExtractor.deliveryAnchor)
        }
        // Any other bill with a due date
        if lower.containsAny(["bill", "invoice", "payment", "outstanding", "बिल"]) && lower.containsAny(Lexicon.dueWords) && !lower.contains("otp") {
            return Draft(kind: .bill, title: (brand.map { $0 + " " } ?? "") + "bill", subtitle: nil, reference: consumerNo.first(in: lower)?[1], details: [:], anchor: dueAnchor)
        }
        return nil
    }

    static let schoolAnchor = Rx(#"\b(?:due\s*(?:date|on|by)?|last\s*date|before|on|from|scheduled)\b"#)
}
