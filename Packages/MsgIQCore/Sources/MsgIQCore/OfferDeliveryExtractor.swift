import Foundation

public enum OfferDeliveryExtractor {
    static let code = Rx(#"(?:code|coupon|promo(?:\s*code)?|voucher|use)\s*[:\-–]?\s*["']?([A-Z0-9]{4,16})\b"#, caseInsensitive: false)
    static let codeKeyword = Rx(#"(?:code|coupon|promo|voucher)\s*[:\-–]?\s*["']?([A-Z][A-Z0-9]{3,15})\b"#, caseInsensitive: true)
    static let percent = Rx(#"((?:flat|upto|up to|extra|get)?\s*[0-9]{1,2}\s*%\s*(?:off|cashback|discount|instant discount)?)"#)
    static let flat = Rx(#"((?:flat|save|get|extra)\s*(?:rs\.?|inr|₹)\s*[0-9][0-9,]*\s*(?:off|cashback|discount)?)"#)
    static let expiryAnchor = Rx(#"\b(?:valid\s*(?:till|until|upto|up\s*to|through|only\s*till)|expires?\s*(?:on)?|ends?\s*(?:on)?|offer\s*ends|till|until|before|last\s*day)\b"#)
    static let awb = Rx(#"\b(?:awb|tracking|consignment|shipment|docket|track(?:ing)?\s*id)\s*(?:no\.?|number|id)?\s*[:#-]?\s*([A-Z0-9]{8,22})\b"#)
    static let indiaPost = Rx(#"\b([A-Z]{2}[0-9]{9}IN)\b"#, caseInsensitive: false)
    static let orderID = Rx(#"\border\s*(?:id|no\.?|number|#)?\s*[:#-]?\s*([A-Z0-9-]{6,24})\b"#)
    static let deliveryAnchor = Rx(#"\b(?:by|on|arriving|expected|delivery|delivered)\b"#)

    static let couriers: [(String, String)] = [
        ("delhivery", "Delhivery"), ("blue dart", "Blue Dart"), ("bluedart", "Blue Dart"), ("ekart", "Ekart"), ("dtdc", "DTDC"),
        ("india post", "India Post"), ("speed post", "India Post"), ("xpressbees", "Xpressbees"), ("ecom express", "Ecom Express"),
        ("shadowfax", "Shadowfax"), ("fedex", "FedEx"), ("dhl", "DHL"), ("amazon", "Amazon"), ("shiprocket", "Shiprocket"),
        ("trackon", "Trackon"), ("professional courier", "Professional Couriers"),
    ]
    static let merchants = ["Amazon", "Flipkart", "Myntra", "AJIO", "Meesho", "Nykaa", "Swiggy", "Zomato", "BigBasket", "Blinkit", "Zepto",
                            "Croma", "Tata CLiQ", "JioMart", "FirstCry", "Lenskart", "Pepperfry", "Domino's", "Uber", "Ola", "MakeMyTrip",
                            "BookMyShow", "PharmEasy", "Netmeds", "Decathlon", "IKEA", "Snapdeal", "Purplle", "Mamaearth", "boAt"]
    static let notCodes: Set<String> = ["CODE", "COUPON", "OFFER", "FREE", "SALE", "TODAY", "ONLY", "FLAT", "UPTO", "EXTRA", "APPLY", "SHOP", "HURRY", "VALID", "FIRST", "ORDER", "THIS", "YOUR", "WITH", "FROM", "CLICK", "HTTPS", "HTTP", "TNCA", "DISCOUNT", "CASHBACK"]

    public static func merchant(in body: String, sender: SenderInfo) -> String? {
        if let b = sender.brand, sender.sector != .bank { return b }
        let lower = body.lowercased()
        for m in merchants where lower.contains(m.lowercased()) { return m }
        return sender.brand
    }

    public static func offer(body: String, lower: String, sender: SenderInfo, messageDate: Date, parser: DateParser) -> OfferInfo? {
        var found: String?
        for m in code.all(in: body) + codeKeyword.all(in: body) {
            guard let c = m[1]?.uppercased(), !notCodes.contains(c), c.rangeOfCharacter(from: .letters) != nil else { continue }
            // A real coupon is upper-case in the message; ordinary words after "use" are not codes.
            let original = m[1] ?? ""
            if original != original.uppercased() { continue }
            found = c
            break
        }
        let discount = (percent.first(in: lower)?[1] ?? flat.first(in: lower)?[1])?.collapsedWhitespace
        guard found != nil || discount != nil else { return nil }
        var expires: Date?
        let dates = parser.find(in: body, reference: messageDate)
        for a in expiryAnchor.all(in: lower) {
            if let d = dates.first(where: { $0.location >= a.location && $0.location - a.end <= 30 }) { expires = d.date; break }
        }
        if expires == nil, lower.containsAny(["today only", "ends today", "till midnight", "ends tonight"]) {
            expires = parser.calendar.startOfDay(for: messageDate)
        }
        return OfferInfo(merchant: merchant(in: body, sender: sender), code: found, discount: discount, expires: expires)
    }

    public static func delivery(body: String, lower: String, sender: SenderInfo, messageDate: Date, parser: DateParser?) -> DeliveryInfo? {
        let status: DeliveryStatus
        if lower.containsAny(["out for delivery", "will be delivered today", "arriving today"]) { status = .outForDelivery }
        else if lower.containsAny(["has been delivered", "was delivered", "is delivered", "delivered successfully", "successfully delivered", "delivered to"]) { status = .delivered }
        else if lower.containsAny(["delivery attempt", "could not be delivered", "couldn't be delivered", "unable to deliver", "undelivered", "missed delivery"]) { status = .attemptFailed }
        else if lower.containsAny(["delayed", "running late", "rescheduled"]) && lower.containsAny(["order", "shipment", "package", "parcel", "delivery"]) { status = .delayed }
        else if lower.containsAny(["returned", "return picked", "rto "]) && lower.containsAny(["order", "shipment", "package", "parcel"]) { status = .returned }
        else if lower.containsAny(["shipped", "dispatched", "in transit", "on its way", "on the way", "picked up", "arriving", "will be delivered", "expected delivery"]) { status = .shipped }
        else if lower.containsAny(["order placed", "order confirmed", "order has been placed", "order is confirmed", "order received", "thank you for your order", "successfully placed"]) { status = .ordered }
        else { return nil }
        guard lower.containsAny(["order", "shipment", "package", "parcel", "courier", "awb", "consignment", "item", "delivery", "delivered", "article"]) else { return nil }

        var courier: String?
        for (needle, name) in couriers where lower.contains(needle) { courier = name; break }
        if courier == nil, sender.sector == .courier { courier = sender.brand }
        let tracking = indiaPost.first(in: body)?[1] ?? awb.first(in: body)?[1] ?? orderID.first(in: body)?[1]
        var expected: Date?
        if let parser = parser, status != .delivered {
            let dates = parser.find(in: body, reference: messageDate)
            for a in deliveryAnchor.all(in: lower) {
                if let d = dates.first(where: { $0.location >= a.location && $0.location - a.end <= 30 }) { expected = d.date; break }
            }
            if expected == nil, status == .outForDelivery { expected = parser.calendar.startOfDay(for: messageDate) }
        }
        var seller = merchant(in: body, sender: sender)
        if seller == courier, sender.sector == .courier { seller = nil }
        return DeliveryInfo(merchant: seller, courier: courier, trackingID: tracking, status: status, expected: expected)
    }
}
