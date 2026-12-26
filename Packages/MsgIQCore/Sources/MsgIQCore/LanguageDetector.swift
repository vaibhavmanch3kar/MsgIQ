import Foundation

/// Decides which of the six supported languages a message is written in by
/// counting letters per script. Hindi and Marathi share Devanagari, so common
/// function words settle those two. Runs anywhere; the app may refine the
/// answer with NaturalLanguage where that framework exists.
public enum LanguageDetector {
    static let marathiMarkers = ["आहे", "आणि", "तुमच्या", "तुमचे", "तुमचा", "नाही", "साठी", "झाले", "झाला", "करा", "आपल्या", "मध्ये", "केले", "रुपये जमा झाले", "ळ", "खात्या", "पर्यंत", "कृपया"]
    static let hindiMarkers = ["है", "हैं", "और", "आपका", "आपके", "आपकी", "नहीं", "के लिए", "करें", "गया", "किया", "में", "से", "खाते", "तक", "कृपया"]

    public static func detect(_ text: String) -> AppLanguage {
        var devanagari = 0, gujarati = 0, tamil = 0, telugu = 0, latin = 0, otherLetters = 0
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x0900...0x097F: devanagari += 1
            case 0x0A80...0x0AFF: gujarati += 1
            case 0x0B80...0x0BFF: tamil += 1
            case 0x0C00...0x0C7F: telugu += 1
            case 0x41...0x5A, 0x61...0x7A: latin += 1
            default:
                if scalar.properties.isAlphabetic { otherLetters += 1 }
            }
        }
        let indic = devanagari + gujarati + tamil + telugu
        // Service messages mix English brand names into Indian-language text, so a
        // modest share of Indic letters is enough to call the language.
        if indic >= 6, Double(indic) >= Double(latin) * 0.35 {
            let top = max(devanagari, gujarati, tamil, telugu)
            if top == gujarati { return .gujarati }
            if top == tamil { return .tamil }
            if top == telugu { return .telugu }
            var marathi = 0, hindi = 0
            for w in marathiMarkers where text.contains(w) { marathi += 1 }
            for w in hindiMarkers where text.contains(w) { hindi += 1 }
            return marathi > hindi ? .marathi : .hindi
        }
        if latin >= 3, latin >= otherLetters { return .english }
        if latin + indic + otherLetters == 0 { return .other }
        return otherLetters > latin ? .other : .english
    }
}

/// Words that carry the same meaning across the supported languages. They let
/// the English-centred rules work on Hindi, Marathi, Gujarati, Tamil and Telugu
/// service messages too.
enum Lexicon {
    static let otp = ["otp", "one time password", "one-time password", "verification code", "security code", "login code",
                      "passcode", "auth code", "authentication code", "one time pin", "ओटीपी", "सत्यापन कोड", "वन टाइम पासवर्ड",
                      "ઓટીપી", "ஓடிபி", "ఓటీపీ", "ఓటిపి", "वेरिफिकेशन कोड", "पडताळणी कोड"]
    static let debit = ["debited", "spent", "withdrawn", "deducted", "paid", "purchase", "sent", "डेबिट", "निकाले", "कापले", "कट गए", "खर्च",
                        "ડેબિટ", "பற்று", "டெபிட்", "డెబిట్", "वजा"]
    static let credit = ["credited", "received", "deposited", "refund", "reversed", "क्रेडिट", "जमा", "ક્રેડિટ", "જમા", "வரவு", "கிரெடிட்", "క్రెడిట్", "జమ"]
    static let promo = ["offer", "sale", "% off", "discount", "cashback", "buy now", "shop now", "t&c", "hurry", "limited period",
                        "deal", "coupon", "voucher", "free", "win ", "lucky", "exclusive", "flat rs", "upto", "up to", "subscribe",
                        "book now", "apply now", "pre-approved", "preapproved", "click", "unsubscribe", "opt out", "ऑफर", "छूट", "सूट",
                        "ऑफ", "ઓફર", "சலுகை", "ஆஃபர்", "ఆఫర్", "मोफत", "मुफ्त"]
    static let dueWords = ["due", "देय", "अंतिम तिथि", "शेवटची तारीख", "છેલ્લી તારીખ", "கடைசி தேதி", "చివరి తేదీ", "pay by", "last date"]
}
