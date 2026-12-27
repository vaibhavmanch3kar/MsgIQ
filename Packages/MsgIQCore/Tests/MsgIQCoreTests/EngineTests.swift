import XCTest
@testable import MsgIQCore

/// All sample messages are invented. No real inbox or screenshot data is used.
final class EngineTests: XCTestCase {
    let ist = TimeZone(identifier: "Asia/Kolkata")!
    /// 15 Dec 2026, 10:00 IST
    var now: Date {
        var c = DateComponents()
        c.year = 2026; c.month = 12; c.day = 15; c.hour = 10
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = ist
        return cal.date(from: c)!
    }
    var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = ist
        return c
    }

    func analyze(_ sender: String, _ body: String, known: Bool = false, context: AnalysisContext = AnalysisContext()) -> Analysis {
        MessageAnalyzer(context: context).analyze(IncomingMessage(sender: sender, body: body, date: now), isKnownContact: known)
    }

    func parts(_ d: Date) -> DateComponents { cal.dateComponents([.year, .month, .day, .hour, .minute], from: d) }

    // MARK: Amounts

    func testAmountFormattingUsesIndianGrouping() {
        XCTAssertEqual(Amounts.format(123456789), "₹12,34,567.89")
        XCTAssertEqual(Amounts.format(50000), "₹500.00")
        XCTAssertEqual(Amounts.format(99), "₹0.99")
    }

    func testAmountParsing() {
        XCTAssertEqual(Amounts.parse("1,250.50"), 125050)
        XCTAssertEqual(Amounts.all(in: "Rs.1,250.50 debited").first?.amount, 125050)
        XCTAssertEqual(Amounts.all(in: "INR 500 spent").first?.amount, 50000)
        XCTAssertEqual(Amounts.all(in: "₹ 2,00,000 credited").first?.amount, 20000000)
        XCTAssertTrue(Amounts.all(in: "no money here").isEmpty)
    }

    // MARK: Senders

    func testDLTHeaderIsRecognised() {
        let s = SenderAnalyzer.analyze("VM-HDFCBK-S")
        XCTAssertEqual(s.kind, .header)
        XCTAssertEqual(s.entity, "HDFCBK")
        XCTAssertEqual(s.purpose, .service)
        XCTAssertEqual(s.brand, "HDFC Bank")
        XCTAssertEqual(s.sector, .bank)
    }

    func testPromotionalHeaderSuffix() {
        XCTAssertEqual(SenderAnalyzer.analyze("AD-MYNTRA-P").purpose, .promotional)
    }

    func testPhoneNumbersShareOneKeyAcrossFormats() {
        let a = SenderAnalyzer.analyze("+91 90000 12345")
        let b = SenderAnalyzer.analyze("9000012345")
        XCTAssertEqual(a.kind, .phoneNumber)
        XCTAssertEqual(a.key, b.key)
    }

    func testContactNameIsNotAHeader() {
        XCTAssertEqual(SenderAnalyzer.analyze("Mom").kind, .unknown)
    }

    // MARK: Dates

    func testDayFirstNumericDate() {
        let found = DateParser(timeZone: ist).find(in: "due on 05-01-2027", reference: now)
        XCTAssertEqual(found.count, 1)
        let p = parts(found[0].date)
        XCTAssertEqual(p.day, 5); XCTAssertEqual(p.month, 1); XCTAssertEqual(p.year, 2027)
    }

    func testNamedMonthWithTime() {
        let found = DateParser(timeZone: ist).find(in: "Appointment on 22 Dec 2026 at 5:30 PM", reference: now)
        XCTAssertFalse(found.isEmpty)
        let p = parts(found[0].date)
        XCTAssertEqual(p.day, 22); XCTAssertEqual(p.month, 12); XCTAssertEqual(p.hour, 17); XCTAssertEqual(p.minute, 30)
        XCTAssertTrue(found[0].hasTime)
    }

    func testYearlessDateRollsToNextYear() {
        let found = DateParser(timeZone: ist).find(in: "Pay by 10 Jan", reference: now)
        XCTAssertFalse(found.isEmpty)
        XCTAssertEqual(parts(found[0].date).year, 2027)
    }

    func testTomorrow() {
        let found = DateParser(timeZone: ist).find(in: "Your order arrives tomorrow", reference: now)
        XCTAssertFalse(found.isEmpty)
        XCTAssertEqual(parts(found[0].date).day, 16)
    }

    // MARK: OTP

    func testOTPIsExtracted() {
        let a = analyze("JD-ICICIB-S", "123456 is your OTP for txn of INR 2,500.00 at AMAZON. Valid for 10 mins. Do not share with anyone.")
        XCTAssertEqual(a.category, .otp)
        XCTAssertEqual(a.otp?.code, "123456")
        XCTAssertEqual(a.otp?.validMinutes, 10)
        XCTAssertNil(a.transaction, "An OTP for a payment is not a completed payment")
    }

    func testOTPDoesNotPickTheAmountOrAccount() {
        let a = analyze("VM-SBIINB-S", "OTP for Rs 4500 payment from A/c XX1234 is 908172. Never share OTP.")
        XCTAssertEqual(a.otp?.code, "908172")
    }

    func testHindiOTP() {
        let a = analyze("VM-SBIINB-S", "आपका ओटीपी 445566 है। इसे किसी के साथ साझा न करें।")
        XCTAssertEqual(a.otp?.code, "445566")
        XCTAssertEqual(a.language, .hindi)
    }

    func testOrdinaryNumberIsNotAnOTP() {
        let a = analyze("+919000012345", "Call me on 98200 when you reach, flat 4021")
        XCTAssertNil(a.otp)
    }

    // MARK: Finance

    func testUPIDebit() {
        let a = analyze("VM-HDFCBK-S", "Rs.450.00 debited from A/c XX4321 on 14-12-26 to VPA swiggy@icici (UPI Ref No 634512345678). Avl Bal Rs.12,345.67. Not you? Call 18002586161")
        XCTAssertEqual(a.category, .transaction)
        let t = try? XCTUnwrap(a.transaction)
        XCTAssertEqual(t?.kind, .debit)
        XCTAssertEqual(t?.amount, 45000)
        XCTAssertEqual(t?.isUPI, true)
        XCTAssertEqual(t?.accountMask, "4321")
        XCTAssertEqual(t?.balance, 1234567)
        XCTAssertEqual(t?.reference, "634512345678")
        XCTAssertEqual(t?.category, .food)
        XCTAssertEqual(t?.institution, "HDFC Bank")
    }

    func testSalaryCredit() {
        let a = analyze("AD-SBIINB-S", "Your A/c X5678 is credited with INR 85,000.00 on 01-12-26 by NEFT from ACME TECH PVT LTD. Avl Bal INR 1,02,340.10")
        XCTAssertEqual(a.transaction?.kind, .credit)
        XCTAssertEqual(a.transaction?.amount, 8500000)
        XCTAssertEqual(a.transaction?.balance, 10234010)
    }

    func testCreditCardSpend() {
        let a = analyze("JM-SBICRD-S", "Rs.2,199.00 spent on your SBI Credit Card ending 9012 at FLIPKART on 13/12/26. Avl limit Rs.48,000.00")
        XCTAssertEqual(a.transaction?.instrument, .creditCard)
        XCTAssertEqual(a.transaction?.amount, 219900)
        XCTAssertEqual(a.transaction?.availableLimit, 4800000)
        XCTAssertEqual(a.transaction?.category, .shopping)
    }

    func testRefund() {
        let a = analyze("VM-AMZPAY-S", "Refund of Rs 799.00 for your order has been credited to your A/c XX4321 on 12-12-26.")
        XCTAssertEqual(a.transaction?.kind, .refund)
        XCTAssertEqual(a.transaction?.amount, 79900)
    }

    func testFutureDebitIsNotATransaction() {
        let a = analyze("VM-HDFCBK-S", "Rs 1,499 will be debited from A/c XX4321 on 20-12-26 towards your NETFLIX mandate.")
        XCTAssertNil(a.transaction)
    }

    func testLoanOfferIsNotATransaction() {
        let a = analyze("AD-HDFCBK-P", "Pre-approved personal loan of Rs 5,00,000 credited in 10 minutes! Apply now. T&C apply.")
        XCTAssertNil(a.transaction)
        XCTAssertEqual(a.category, .promotion)
    }

    func testMarathiDebit() {
        let a = analyze("VM-MAHABK-S", "तुमच्या खाते XX2211 मधून Rs 300.00 डेबिट झाले आहेत. शिल्लक Rs 5,000.00")
        XCTAssertEqual(a.language, .marathi)
        XCTAssertEqual(a.transaction?.kind, .debit)
        XCTAssertEqual(a.transaction?.amount, 30000)
    }

    // MARK: Reminders

    func testTrainTicket() {
        let a = analyze("AX-IRCTC-S", "PNR:2345678901,TRN:12123,DOJ:25-12-26,SL,PUNE-CSMT,DP:07:15,Boarding at PUNE,Seat S4 32. IRCTC")
        XCTAssertEqual(a.reminder?.kind, .train)
        XCTAssertEqual(a.reminder?.reference, "2345678901")
        let p = parts(a.reminder!.due)
        XCTAssertEqual(p.day, 25); XCTAssertEqual(p.month, 12)
        XCTAssertEqual(a.category, .transaction)
    }

    func testFlight() {
        let a = analyze("VK-INDIGO-S", "Your IndiGo PNR is AB12CD. Flight 6E 5312 BOM-DEL on 28 Dec 2026 departs 06:40 hrs. Web check-in opens 48 hrs before.")
        XCTAssertEqual(a.reminder?.kind, .flight)
        XCTAssertEqual(parts(a.reminder!.due).day, 28)
    }

    func testCreditCardDue() {
        let a = analyze("JM-SBICRD-S", "Total amount due on your SBI Credit Card ending 9012 is Rs.12,450.00. Minimum due Rs.625.00. Payment due date 05-01-2027.")
        XCTAssertEqual(a.reminder?.kind, .creditCardDue)
        XCTAssertEqual(a.reminder?.amount, 1245000)
        XCTAssertEqual(parts(a.reminder!.due).month, 1)
        XCTAssertNil(a.transaction)
    }

    func testElectricityBill() {
        let a = analyze("VM-MSEDCL-S", "MSEDCL: Bill of Rs.1,840.00 for Consumer No 170012345678 is due on 24-12-2026. Pay online to avoid late fee.")
        XCTAssertEqual(a.reminder?.kind, .electricityBill)
        XCTAssertEqual(a.reminder?.amount, 184000)
    }

    func testInsurancePremium() {
        let a = analyze("BZ-LICIND-S", "Premium of Rs.6,120.00 under Policy No 912345678 is due on 28/12/2026. Please pay to keep your policy in force. LIC")
        XCTAssertEqual(a.reminder?.kind, .insurance)
    }

    func testDoctorAppointment() {
        let a = analyze("VM-APOLLO-S", "Your appointment with Dr. Mehta Rao is confirmed on 22 Dec 2026 at 5:30 PM at Apollo Clinic, Pune.")
        XCTAssertEqual(a.reminder?.kind, .doctor)
        XCTAssertTrue(a.reminder?.hasTime ?? false)
    }

    func testPastDatedBillGivesNoReminder() {
        let a = analyze("VM-MSEDCL-S", "MSEDCL: Bill of Rs.1,840.00 for Consumer No 170012345678 was due on 24-09-2026.")
        XCTAssertNil(a.reminder)
    }

    // MARK: Fraud Shield

    func testKYCScamIsHighRisk() {
        let a = analyze("+919000054321", "Dear customer your SBI account will be blocked today. Update KYC immediately click http://sbi-kyc-update.xyz/login")
        XCTAssertEqual(a.fraud.level, .high)
        XCTAssertTrue(a.isSuspicious)
        XCTAssertFalse(a.fraud.reasons.isEmpty, "Every warning must explain itself")
        XCTAssertEqual(FilterVerdict.from(a), .junk)
    }

    func testElectricityScamGetsNoReminder() {
        let a = analyze("+919000096203", "Your electricity power will be disconnected tonight at 9.30 pm because your previous bill was not updated. Call electricity officer 9000073603 immediately.")
        XCTAssertEqual(a.fraud.level, .high)
        XCTAssertNil(a.reminder)
        XCTAssertNotEqual(a.category, .personal)
    }

    func testGenuineBankAlertIsNotFlagged() {
        let a = analyze("VM-HDFCBK-S", "Rs.450.00 debited from A/c XX4321 on 14-12-26 to VPA swiggy@icici (UPI Ref No 634512345678). Not you? Call 18002586161")
        XCTAssertFalse(a.isSuspicious)
    }

    func testOfficialDomainIsRecognised() {
        XCTAssertTrue(FraudShield.inspect(url: "https://www.onlinesbi.sbi/login").isOfficial || FraudShield.inspect(url: "https://www.hdfcbank.com/x").isOfficial)
        XCTAssertTrue(FraudShield.inspect(url: "https://incometax.gov.in/iec/foportal").isOfficial)
    }

    func testLookalikeAndShortenerAreReported() {
        let f = FraudShield.inspect(url: "http://hdfcbank-rewards.top/claim")
        XCTAssertFalse(f.isOfficial)
        XCTAssertFalse(f.issues.isEmpty)
        XCTAssertFalse(FraudShield.inspect(url: "https://bit.ly/3abcd").issues.isEmpty)
    }

    func testRegisteredDomain() {
        XCTAssertEqual(FraudShield.registeredDomain(of: "secure.login.hdfcbank.com"), "hdfcbank.com")
        XCTAssertEqual(FraudShield.registeredDomain(of: "www.incometax.gov.in"), "incometax.gov.in")
    }

    func testOTPShareRequestFromStrangerIsFlagged() {
        let a = analyze("+919000011111", "Sir I am calling from bank, please share the OTP sent to your phone to stop the transaction")
        XCTAssertTrue(a.isSuspicious)
    }

    func testFriendlyMessageIsClean() {
        let a = analyze("+919000022222", "Hi, are we still meeting for lunch tomorrow?", known: true)
        XCTAssertEqual(a.category, .personal)
        XCTAssertEqual(a.fraud.level, .none)
    }

    // MARK: Offers and deliveries

    func testOffer() {
        let a = analyze("AD-MYNTRA-P", "Myntra End of Reason Sale! Flat 50% off on top brands. Use code STYLE50. Valid till 31 Dec 2026. Shop now")
        XCTAssertEqual(a.category, .promotion)
        XCTAssertEqual(a.offer?.code, "STYLE50")
        XCTAssertNotNil(a.offer?.expires)
    }

    func testDelivery() {
        let a = analyze("VM-BLUDRT-S", "Your shipment AWB 78451236985 from Amazon is out for delivery today. Blue Dart")
        XCTAssertEqual(a.delivery?.status, .outForDelivery)
        XCTAssertEqual(a.delivery?.trackingID, "78451236985")
        XCTAssertEqual(a.category, .transaction)
    }

    // MARK: Rules and learning

    func testUserRuleBlocksSender() {
        let rule = UserRule(field: .sender, match: .contains, pattern: "MYNTRA", action: .block)
        let a = analyze("AD-MYNTRA-P", "Sale is live", context: AnalysisContext(rules: [rule]))
        XCTAssertTrue(a.blockedByRule)
        XCTAssertEqual(FilterVerdict.from(a), .junk)
    }

    func testBrokenUserRegexNeverCrashes() {
        let rule = UserRule(field: .body, match: .regex, pattern: "([unclosed", action: .promotion)
        XCTAssertFalse(rule.matches(sender: "x", body: "anything"))
    }

    func testLearnedSenderMovesFutureMessages() {
        let key = SenderAnalyzer.analyze("AD-NYKAA-P").key
        let a = analyze("AD-NYKAA-P", "Your beauty picks are waiting", context: AnalysisContext(learnedSenders: [key: .personal]))
        XCTAssertEqual(a.category, .personal)
    }

    func testOTPIsNeverFilteredAsJunk() {
        let a = analyze("+919000033333", "Your verification code is 482913")
        XCTAssertEqual(FilterVerdict.from(a), .allow)
    }

    func testOutgoingMessageIsPersonal() {
        let a = MessageAnalyzer().analyze(IncomingMessage(sender: "+919000012345", body: "Rs 500 debited lol", date: now, direction: .outgoing))
        XCTAssertEqual(a.category, .personal)
        XCTAssertNil(a.transaction)
    }

    // MARK: Languages

    func testLanguageDetection() {
        XCTAssertEqual(LanguageDetector.detect("Your account has been credited"), .english)
        XCTAssertEqual(LanguageDetector.detect("तुमच्या खात्यात पैसे जमा झाले आहेत"), .marathi)
        XCTAssertEqual(LanguageDetector.detect("आपके खाते में पैसे जमा हो गए हैं"), .hindi)
        XCTAssertEqual(LanguageDetector.detect("તમારા ખાતામાં રકમ જમા થઈ છે"), .gujarati)
        XCTAssertEqual(LanguageDetector.detect("உங்கள் கணக்கில் பணம் வரவு வைக்கப்பட்டது"), .tamil)
        XCTAssertEqual(LanguageDetector.detect("మీ ఖాతాలో డబ్బు జమ చేయబడింది"), .telugu)
    }

    // MARK: Importers

    func testCSVImport() {
        let csv = "Sender,Message,Date\nVM-HDFCBK-S,\"Rs.100.00 debited, from A/c XX1 \"\"test\"\"\",2026-12-01 10:00:00\n+919000012345,Hello there,2026-12-02 11:30:00\n"
        let r = MessageImporter.parse(text: csv, now: now)
        XCTAssertEqual(r.format, .csv)
        XCTAssertEqual(r.messages.count, 2)
        XCTAssertEqual(r.messages[0].body, "Rs.100.00 debited, from A/c XX1 \"test\"")
        XCTAssertEqual(r.messages[1].sender, "+919000012345")
    }

    func testCSVImportFromAnIPhoneBackupExport() {
        let csv = "Chat Session,Message Date,Delivered Date,Read Date,Edited Date,Service,Type,Sender ID,Sender Name,Status,Replying to,Subject,Text,Attachment,Attachment type\nVM-HDFCBK-S,2026-12-01 10:00:00,,,,SMS,Incoming,VM-HDFCBK-S,,Read,,,Rs.100.00 debited from A/c XX1,,\n+919000012345,2026-12-02 11:30:00,,,,SMS,Outgoing,,,Sent,,,On my way,,\n"
        let r = MessageImporter.parse(text: csv, now: now)
        XCTAssertEqual(r.format, .csv)
        XCTAssertEqual(r.messages.count, 2)
        guard r.messages.count == 2 else { return }
        XCTAssertEqual(r.messages[0].sender, "VM-HDFCBK-S")
        XCTAssertNotEqual(r.messages[0].date, now, "The message date column must be read")
        XCTAssertEqual(r.messages[1].sender, "+919000012345", "An outgoing row takes the conversation as its sender")
        XCTAssertEqual(r.messages[1].direction, .outgoing)
    }

    func testSMSBackupXMLImport() {
        let xml = """
        <?xml version='1.0' encoding='UTF-8'?><smses count="2">
        <sms protocol="0" address="VM-SBIINB-S" date="1796000000000" type="1" body="A/c X1 credited &amp; updated" read="1" />
        <sms protocol="0" address="+919000012345" date="1796000100000" type="2" body="On my way" read="1" />
        </smses>
        """
        let r = MessageImporter.parse(text: xml, now: now)
        XCTAssertEqual(r.format, .smsBackupXML)
        XCTAssertEqual(r.messages.count, 2)
        XCTAssertEqual(r.messages[0].body, "A/c X1 credited & updated")
        XCTAssertEqual(r.messages[1].direction, .outgoing)
        XCTAssertEqual(r.messages[0].date.timeIntervalSince1970, 1_796_000_000, accuracy: 1)
    }

    func testJSONImport() {
        let json = #"[{"sender":"AD-MYNTRA-P","body":"Sale","date":"2026-12-01T10:00:00+0530"},{"from":"Asha","text":"Hi"}]"#
        let r = MessageImporter.parse(text: json, now: now)
        XCTAssertEqual(r.format, .json)
        XCTAssertEqual(r.messages.count, 2)
    }

    func testPastedSingleMessage() {
        let r = MessageImporter.parse(text: "Rs.450.00 debited from A/c XX4321", defaultSender: "VM-HDFCBK-S", now: now)
        XCTAssertEqual(r.messages.count, 1)
        XCTAssertEqual(r.messages[0].sender, "VM-HDFCBK-S")
    }

    func testPastedBlocks() {
        let text = "From: VM-HDFCBK-S\nDate: 2026-12-01 10:00\nRs.450.00 debited from A/c XX4321\n\nFrom: Asha\nSee you at 6"
        let r = MessageImporter.parse(text: text, now: now)
        XCTAssertEqual(r.format, .pastedBlocks)
        XCTAssertEqual(r.messages.count, 2)
        XCTAssertEqual(r.messages[1].body, "See you at 6")
    }

    func testEmptyImport() {
        XCTAssertTrue(MessageImporter.parse(text: "   \n ", now: now).messages.isEmpty)
    }

    // MARK: Retention

    func testRetentionKeepsStarredAndRespectsNever() {
        let p = RetentionPolicy(otpDays: 1, promotionDays: nil, blockedDays: 7)
        let old = now.addingTimeInterval(-3 * 86_400)
        XCTAssertTrue(p.shouldDelete(category: .otp, isBlocked: false, isStarred: false, date: old, now: now))
        XCTAssertFalse(p.shouldDelete(category: .otp, isBlocked: false, isStarred: true, date: old, now: now))
        XCTAssertFalse(p.shouldDelete(category: .promotion, isBlocked: false, isStarred: false, date: old, now: now))
        XCTAssertFalse(p.shouldDelete(category: .personal, isBlocked: true, isStarred: false, date: old, now: now))
        XCTAssertFalse(p.shouldDelete(category: .transaction, isBlocked: false, isStarred: false, date: .distantPast, now: now))
    }

    // MARK: Finance roll-ups

    func entry(_ id: String, daysAgo: Double, _ kind: TransactionKind, _ amount: Paise, party: String? = nil, balance: Paise? = nil, category: ExpenseCategory = .other) -> LedgerEntry {
        let info = TransactionInfo(kind: kind, amount: amount, instrument: .bankAccount, isUPI: false, institution: "HDFC Bank", accountMask: "4321",
                                   counterparty: party, balance: balance, availableLimit: nil, reference: nil, category: category, mentionsMandate: false)
        return LedgerEntry(id: id, date: now.addingTimeInterval(-daysAgo * 86_400), info: info)
    }

    func testAccountKeepsLatestReportedBalance() {
        let accounts = FinanceAggregator.accounts(from: [
            entry("1", daysAgo: 5, .debit, 10000, balance: 900000),
            entry("2", daysAgo: 1, .debit, 20000, balance: 880000),
            entry("3", daysAgo: 0.5, .debit, 5000)
        ])
        XCTAssertEqual(accounts.count, 1)
        XCTAssertEqual(accounts[0].lastReportedBalance, 880000)
        XCTAssertEqual(accounts[0].transactionCount, 3)
    }

    func testMonthSummary() {
        let months = FinanceAggregator.months(from: [
            entry("1", daysAgo: 2, .debit, 100000, category: .food),
            entry("2", daysAgo: 3, .debit, 50000, category: .fuel),
            entry("3", daysAgo: 4, .credit, 900000, category: .income),
            entry("4", daysAgo: 1, .refund, 20000, category: .food)
        ], calendar: cal)
        XCTAssertEqual(months.count, 1)
        XCTAssertEqual(months[0].spent, 150000)
        XCTAssertEqual(months[0].received, 900000)
        XCTAssertEqual(months[0].refunds, 20000)
        XCTAssertEqual(months[0].netSpent, 130000)
        XCTAssertEqual(months[0].byCategory[.fuel], 50000)
    }

    func testRecurringPaymentIsDetected() {
        let entries = (0..<4).map { entry("n\($0)", daysAgo: Double($0) * 30 + 2, .debit, 64900, party: "NETFLIX", category: .entertainment) }
        let r = FinanceAggregator.recurring(from: entries, now: now)
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(r.first?.cadence, .monthly)
        XCTAssertEqual(r.first?.typicalAmount, 64900)
        XCTAssertEqual(r.first?.isSubscription, true)
    }

    func testOneOffPaymentsAreNotRecurring() {
        let entries = [entry("a", daysAgo: 3, .debit, 12000, party: "CHAI POINT"), entry("b", daysAgo: 40, .debit, 99900, party: "DMART")]
        XCTAssertTrue(FinanceAggregator.recurring(from: entries, now: now).isEmpty)
    }

    func testCSVExportGuardsAgainstFormulas() {
        let csv = FinanceAggregator.csv(from: [entry("1", daysAgo: 1, .debit, 10000, party: "=HYPERLINK(\"http://x\")")], timeZone: ist)
        let lines = csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        XCTAssertEqual(lines.count, 2)
        guard lines.count == 2 else { return }
        XCTAssertFalse(lines[1].contains(",=HYPERLINK"), "A cell must never start with = in the export")
        XCTAssertTrue(lines[1].contains("100.00"))
    }

    // MARK: Misc

    func testQuickRepliesAnswerAQuestion() {
        XCTAssertTrue(QuickReplies.suggestions(for: "Are you coming?").contains("Yes"))
        XCTAssertFalse(QuickReplies.suggestions(for: nil).isEmpty)
    }

    func testCapabilityMatrixNeverClaimsCarrierMessagingIsTested() {
        XCTAssertFalse(CapabilityMatrix.rows.isEmpty)
        for row in CapabilityMatrix.rows {
            XCTAssertNotEqual(row.fullCarrier, .supportedTested, "\(row.name): carrier mode has not been run on a device")
        }
    }

    func testTrainReminderOffersOfficialRailwayLinksOnly() {
        for d in OfficialDestinations.actions(for: .train) {
            XCTAssertTrue(d.url.hasPrefix("https://www.indianrail.gov.in") || d.url.hasPrefix("https://www.irctc.co.in"))
        }
    }

    func testVeryLongMessageIsHandled() {
        let a = analyze("AD-MYNTRA-P", String(repeating: "sale offer discount ", count: 2000))
        XCTAssertEqual(a.category, .promotion)
    }

    func testEmptyBodyIsHandled() {
        let a = analyze("+919000012345", "")
        XCTAssertNil(a.otp); XCTAssertNil(a.transaction); XCTAssertNil(a.reminder)
    }

    // MARK: Synthetic data

    func testSyntheticDataIsRepeatable() {
        let a = SyntheticDataset.generate(count: 200, seed: 7), b = SyntheticDataset.generate(count: 200, seed: 7)
        XCTAssertEqual(a.map(\.message), b.map(\.message))
    }

    func testAccuracyOnTwoThousandSyntheticMessages() {
        let data = SyntheticDataset.generate(count: 2000)
        let analyzer = MessageAnalyzer()
        var right = 0, scams = 0, scamsCaught = 0, falseAlarms = 0
        for item in data {
            let a = analyzer.analyze(item.message)
            if a.category == item.category { right += 1 }
            if item.isScam { scams += 1; if a.isSuspicious { scamsCaught += 1 } } else if a.isSuspicious { falseAlarms += 1 }
            if let code = item.otp { XCTAssertEqual(a.otp?.code, code) }
            if let amount = item.amount { XCTAssertEqual(a.transaction?.amount, amount) }
        }
        XCTAssertGreaterThanOrEqual(Double(right) / Double(data.count), 0.97)
        XCTAssertGreaterThanOrEqual(Double(scamsCaught) / Double(max(1, scams)), 0.95)
        XCTAssertLessThanOrEqual(Double(falseAlarms) / Double(data.count), 0.01)
    }

    // MARK: Found on a tester's iPhone, 27 December 2026

    func testFeedbackRequestIsNotATransaction() {
        let body = "Hey CUSTOMER NAME,\nPlease tell us about your experience of using Native Water Purifier.\nClick here - https://b.example.in/ABCDEF/hx8yz5\nRegards\nTeam NATIVE, Urban Company"
        XCTAssertEqual(analyze("URBNCP", body).category, .promotion)
        XCTAssertEqual(analyze("VM-URBNCP-S", body).category, .promotion)
    }

    func testFeedbackWordingDoesNotMoveARealPayment() {
        let a = analyze("VM-HDFCBK-S", "Rs.450.00 debited from A/c XX1234 on 20-12-26 to SWIGGY. Share your feedback at hdfcbank.com. Avl Bal Rs.12,000.00")
        XCTAssertEqual(a.category, .transaction)
    }

    func testSampleDeliverySenderMatchesItsText() {
        for m in SyntheticDataset.generate(count: 2_000, seed: 7) where m.message.body.contains("Flipkart order") {
            XCTAssertTrue(m.message.sender.contains("FLPKRT"), m.message.sender)
        }
    }
}
