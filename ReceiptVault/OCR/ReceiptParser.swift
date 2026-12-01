import Foundation

/// Values read from a receipt or transfer confirmation. Every field is a suggestion the user reviews.
struct ParsedReceipt: Equatable {
    var type: ReceiptType = .purchase
    var merchant: String?
    var date: Date?
    var total: Decimal?
    var currency: String?
    var tax: Decimal?
    var reference: String?
    var beneficiary: String?
    var bank: String?
    var accountHint: String?
    var purpose: TransferPurpose?
    var plate: String?

    var isEmpty: Bool {
        merchant == nil && date == nil && total == nil && tax == nil && reference == nil
            && beneficiary == nil && bank == nil
    }
}

/// Heuristic parser for OCR lines from till receipts and bank/wallet transfer confirmations (English and Arabic).
enum ReceiptParser {
    static func parse(lines rawLines: [String], now: Date = .now, dayFirst: Bool = true) -> ParsedReceipt {
        let lines = rawLines.map(normalize).filter { !$0.isEmpty }
        let text = lines.joined(separator: "\n")
        var result = ParsedReceipt()

        result.type = isTransfer(text) ? .transfer : isParking(text) ? .parking : isGrocery(text) ? .grocery : .purchase
        result.currency = currency(in: text)
        result.total = total(in: lines, transfer: result.type == .transfer)
        result.tax = result.type == .transfer ? nil : tax(in: lines)
        result.date = date(in: lines, now: now, dayFirst: dayFirst)
        result.reference = reference(in: lines)
        result.bank = bank(in: text)
        result.accountHint = accountHint(in: text)

        if result.type == .transfer {
            result.beneficiary = beneficiary(in: lines)
            result.merchant = result.beneficiary
            result.purpose = containsAny(text, loanKeywords) ? .loan : nil
        } else {
            if result.type == .parking { result.plate = plate(in: lines) }
            result.merchant = merchant(in: lines)
        }
        return result
    }

    // MARK: - Receipt detection (photo library scan)

    private static let receiptVocabulary = [
        "total", "subtotal", "vat", "tax invoice", "invoice", "receipt", "amount", "cash", "change", "mada", "visa",
        "mastercard", "card", "qty", "transfer", "beneficiary", "iban", "reference", "transaction", "parking", "ticket",
        "paid", "payment", "sar", "ر.س", "ريال", "فاتورة", "الإجمالي", "الاجمالي", "المجموع", "المبلغ", "ضريبة",
        "تحويل", "المستفيد", "حوالة", "موقف", "مدى", "الكمية", "رقم العملية", "successful", "from account", "to account", "عملية ناجحة",
    ]

    /// True when OCR text reads like a receipt or transfer confirmation: several receipt words plus an amount.
    static func looksLikeReceipt(_ rawLines: [String]) -> Bool {
        let lines = rawLines.map(normalize).filter { !$0.isEmpty }
        guard lines.count >= 3 else { return false }
        let text = lower(lines.joined(separator: "\n"))
        let hits = Set(receiptVocabulary.filter { text.contains($0) }).count
        let hasAmount = lines.contains { !amounts(in: $0).isEmpty && currency(in: $0) != nil }
            || lines.contains { amounts(in: $0).contains(where: \.hasDecimals) }
        return hasAmount && (hits >= 3 || (hits >= 2 && isTransfer(text)))
    }

    // MARK: - Normalization

    private static let arabicDigits: [Character: Character] = [
        "٠": "0", "١": "1", "٢": "2", "٣": "3", "٤": "4", "٥": "5", "٦": "6", "٧": "7", "٨": "8", "٩": "9",
        "۰": "0", "۱": "1", "۲": "2", "۳": "3", "۴": "4", "۵": "5", "۶": "6", "۷": "7", "۸": "8", "۹": "9",
        "٫": ".", "٬": ",",
    ]

    static func normalize(_ line: String) -> String {
        String(line.map { arabicDigits[$0] ?? $0 })
            .replacingOccurrences(of: "\u{200F}", with: "")
            .replacingOccurrences(of: "\u{200E}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func lower(_ s: String) -> String { s.lowercased() }

    private static func containsAny(_ line: String, _ keywords: [String]) -> Bool {
        let l = lower(line)
        return keywords.contains { l.contains($0) }
    }

    // MARK: - Type

    private static let transferKeywords = [
        "transfer", "transferred", "beneficiary", "iban", "sent to", "money sent", "remittance",
        "sarie", "instant payment", "تحويل", "حوالة", "حواله", "المستفيد", "مستفيد", "آيبان", "ايبان",
        // Banking-app confirmation screens
        "transaction successful", "successful transaction", "transaction completed", "transaction complete",
        "transfer successful", "transferred successfully", "payment successful", "operation successful",
        "from account", "to account", "debit account", "credit account", "debited from", "credited to",
        "عملية ناجحة", "تمت العملية بنجاح", "تمت بنجاح", "من حساب", "إلى حساب", "الى حساب",
        "الحساب المحول منه", "الحساب المحول إليه", "الحساب المحول اليه",
    ]

    static func isTransfer(_ text: String) -> Bool {
        let l = lower(text)
        let hits = transferKeywords.filter { l.contains($0) }.count
        return hits >= 1 && !l.contains("tax invoice") && !l.contains("فاتورة ضريبية")
            || hits >= 2
    }

    private static let parkingKeywords = [
        "parking", "car park", "carpark", "mawgif", "mawaqif", "entry time", "exit time", "time in", "time out",
        "parking fee", "valet", "موقف", "مواقف", "وقت الدخول", "وقت الخروج", "رسوم الوقوف",
    ]

    static func isParking(_ text: String) -> Bool { containsAny(text, parkingKeywords) }

    private static let groceryKeywords = [
        "supermarket", "hypermarket", "grocery", "groceries", "mini market", "minimarket", "panda", "tamimi", "danube",
        "othaim", "lulu", "carrefour", "bindawood", "bin dawood", "nesto", "manuel market", "farm superstores",
        "al raya", "fresh market", "vegetables", "fruits", "bakery",
        "سوبرماركت", "هايبر", "بقالة", "تموينات", "بنده", "التميمي", "الدانوب", "العثيم", "لولو", "كارفور",
        "بن داود", "أسواق", "اسواق", "خضار", "مخبز",
    ]

    static func isGrocery(_ text: String) -> Bool { containsAny(text, groceryKeywords) }

    private static let loanKeywords = ["loan", "lend", "borrow", "قرض", "سلفة", "سلفه", "دين", "استلاف"]

    // MARK: - Money

    private static let amountRegex = try! NSRegularExpression(
        pattern: #"(?<![\d.,])(\d{1,3}(?:,\d{3})+|\d{1,7})(?:\.(\d{1,2}))?(?![\d,]*\d)(?!\s*%)"#)

    /// Money-looking numbers on a line, in order. Skips percentages and long IDs.
    static func amounts(in line: String) -> [(value: Decimal, hasDecimals: Bool)] {
        let ns = line as NSString
        return amountRegex.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let whole = ns.substring(with: m.range(at: 1)).replacingOccurrences(of: ",", with: "")
            let frac = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : nil
            guard let value = Decimal(string: frac.map { "\(whole).\($0)" } ?? whole) else { return nil }
            return (value, frac != nil)
        }
    }

    private static let totalKeywords: [[String]] = [
        ["grand total", "total amount", "amount due", "net total", "total due", "total paid", "الإجمالي", "الاجمالي", "اجمالي", "إجمالي"],
        ["total", "المجموع", "المبلغ الإجمالي"],
        ["amount", "transfer amount", "amount paid", "paid", "المبلغ", "مبلغ"],
        ["parking fee", "fee", "charge", "رسوم الوقوف", "رسوم"],
    ]
    private static let notTotalKeywords = ["subtotal", "sub total", "sub-total", "total vat", "total tax", "excl", "before vat", "قبل الضريبة", "items", "qty", "quantity", "balance", "الرصيد", "fees", "transfer fee", "commission", "عمولة", "رسوم التحويل", "change", "cash"]

    static func total(in lines: [String], transfer: Bool) -> Decimal? {
        for tier in totalKeywords {
            var best: Decimal?
            for (i, line) in lines.enumerated() where containsAny(line, tier) && !containsAny(line, notTotalKeywords) {
                let onLine = amounts(in: line)
                let candidate = onLine.last { $0.hasDecimals }?.value ?? onLine.last?.value
                    ?? (i + 1 < lines.count ? amounts(in: lines[i + 1]).first?.value : nil)
                if let candidate, candidate > 0, best == nil || candidate > best! { best = candidate }
            }
            if let best { return best }
        }
        let candidates = lines.filter { !containsAny($0, notTotalKeywords) }
        // Fallback 1: the largest amount with decimals in the document.
        if let best = candidates.flatMap({ amounts(in: $0) }).filter(\.hasDecimals).map(\.value).filter({ $0 > 0 }).max() {
            return best
        }
        // Fallback 2: a whole amount next to a currency, e.g. "SAR 150".
        return candidates.filter { currency(in: $0) != nil && !looksLikeDateOrTime($0) }
            .flatMap { amounts(in: $0) }.map(\.value).filter { $0 > 0 }.max()
    }

    private static func looksLikeDateOrTime(_ line: String) -> Bool {
        line.range(of: #"\d{1,2}:\d{2}|\d{1,4}[/.\-]\d{1,2}[/.\-]\d{1,4}"#, options: .regularExpression) != nil
    }

    static func tax(in lines: [String]) -> Decimal? {
        let keys = ["vat", "tax", "ضريبة", "الضريبة"]
        let skip = ["vat no", "vat number", "vat reg", "tax no", "tax number", "tax id", "trn", "الرقم الضريبي", "رقم ضريبي", "tax invoice", "فاتورة ضريبية", "incl", "شامل", "before", "excl", "total amount"]
        for (i, line) in lines.enumerated() where containsAny(line, keys) && !containsAny(line, skip) {
            if let value = amounts(in: line).last(where: \.hasDecimals)?.value { return value }
            if i + 1 < lines.count, let value = amounts(in: lines[i + 1]).first(where: \.hasDecimals)?.value { return value }
        }
        return nil
    }

    private static let currencyPatterns: [(code: String, tokens: [String])] = [
        ("SAR", ["sar", "s.r", " sr", "sr ", "ر.س", "ر س", "ريال", "\u{FDFC}", "\u{20C1}"]),
        ("AED", ["aed", "د.إ", "درهم"]),
        ("KWD", ["kwd", "د.ك"]),
        ("QAR", ["qar", "ر.ق"]),
        ("BHD", ["bhd", "د.ب"]),
        ("OMR", ["omr", "ر.ع"]),
        ("EGP", ["egp", "ج.م"]),
        ("USD", ["usd", "$"]),
        ("EUR", ["eur", "€"]),
        ("GBP", ["gbp", "£"]),
        ("INR", ["inr", "₹"]),
        ("PKR", ["pkr"]),
    ]

    static func currency(in text: String) -> String? {
        let l = " " + lower(text) + " "
        var best: (code: String, count: Int)?
        for (code, tokens) in currencyPatterns {
            let count = tokens.reduce(0) { $0 + l.components(separatedBy: $1).count - 1 }
            if count > 0, best == nil || count > best!.count { best = (code, count) }
        }
        return best?.code
    }

    // MARK: - Dates

    private static let numericDate = try! NSRegularExpression(
        pattern: #"\b(\d{1,4})[/.\-](\d{1,2})[/.\-](\d{1,4})\b"#)

    static func date(in lines: [String], now: Date, dayFirst: Bool) -> Date? {
        let calendar = Calendar(identifier: .gregorian)
        let earliest = calendar.date(from: DateComponents(year: 2000, month: 1, day: 1))!
        let latest = now.addingTimeInterval(86_400)
        func valid(_ d: Date?) -> Date? { d.flatMap { $0 >= earliest && $0 <= latest ? $0 : nil } }

        // Prefer lines labelled as a date.
        let labelled = lines.filter { containsAny($0, ["date", "التاريخ", "تاريخ"]) }
        for line in labelled + lines {
            let ns = line as NSString
            for m in numericDate.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                let a = Int(ns.substring(with: m.range(at: 1)))!
                let b = Int(ns.substring(with: m.range(at: 2)))!
                let c = Int(ns.substring(with: m.range(at: 3)))!
                var comps = DateComponents()
                if a > 31 {                                                          // yyyy-MM-dd
                    comps.year = a; comps.month = b; comps.day = c
                } else {
                    comps.year = c < 100 ? 2000 + c : c
                    if a > 12 { comps.day = a; comps.month = b }                       // dd/MM
                    else if b > 12 { comps.month = a; comps.day = b }                  // MM/dd
                    else if dayFirst { comps.day = a; comps.month = b }
                    else { comps.month = a; comps.day = b }
                }
                // Hijri years (14xx) fall before `earliest` and are skipped by `valid`.
                guard (1...12).contains(comps.month ?? 0), (1...31).contains(comps.day ?? 0) else { continue }
                if let d = valid(calendar.date(from: comps)) { return d }
            }
        }
        // Written dates, e.g. "12 Nov 2026" or "November 12, 2026".
        let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        let yearPattern = try! NSRegularExpression(pattern: #"\b(19|20)\d{2}\b"#)
        for line in labelled + lines {
            let ns = line as NSString
            for m in detector?.matches(in: line, range: NSRange(location: 0, length: ns.length)) ?? [] {
                let matched = ns.substring(with: m.range)
                guard matched.rangeOfCharacter(from: .letters) != nil,
                      yearPattern.firstMatch(in: matched, range: NSRange(location: 0, length: (matched as NSString).length)) != nil
                else { continue }
                if let d = valid(m.date) { return d }
            }
        }
        return nil
    }

    // MARK: - Reference, bank, account

    private static let referenceLabels = [
        "reference number", "reference no", "ref no", "ref. no", "ref #", "ref:", "ref ", "reference", "transaction id",
        "transaction no", "transaction number", "transaction ref", "transfer number", "transfer no", "operation number",
        "ticket no", "ticket number", "ticket #", "ticket", "invoice no", "invoice number", "invoice #", "receipt no", "receipt number", "receipt #", "order no", "order number", "rrn",
        "رقم العملية", "الرقم المرجعي", "رقم المرجع", "المرجع", "رقم الحوالة", "رقم التحويل", "رقم الفاتورة", "رقم الإيصال", "رقم التذكرة",
    ]
    private static let tokenRegex = try! NSRegularExpression(pattern: #"[A-Za-z0-9][A-Za-z0-9\-]{4,}"#)

    static func reference(in lines: [String]) -> String? {
        for (i, line) in lines.enumerated() where containsAny(line, referenceLabels) {
            for candidateLine in [stripLabels(line, referenceLabels)] + (i + 1 < lines.count ? [lines[i + 1]] : []) {
                let ns = candidateLine as NSString
                let tokens = tokenRegex.matches(in: candidateLine, range: NSRange(location: 0, length: ns.length))
                    .map { ns.substring(with: $0.range) }
                    .filter { $0.rangeOfCharacter(from: .decimalDigits) != nil && !$0.contains("/") }
                if let token = tokens.max(by: { $0.count < $1.count }) { return token }
            }
        }
        return nil
    }

    static let banks: [(name: String, aliases: [String])] = [
        ("Al Rajhi Bank", ["al rajhi", "alrajhi", "rajhi", "الراجحي"]),
        ("Saudi National Bank", ["saudi national bank", "snb", "alahli", "al ahli", "الأهلي", "الاهلي"]),
        ("Riyad Bank", ["riyad bank", "riyadbank", "بنك الرياض"]),
        ("SAB", ["sabb", "saudi awwal", "السعودي الأول", "ساب"]),
        ("Alinma Bank", ["alinma", "الإنماء", "الانماء"]),
        ("Bank Albilad", ["albilad", "al bilad", "البلاد"]),
        ("Arab National Bank", ["arab national bank", "anb", "العربي الوطني"]),
        ("Bank AlJazira", ["aljazira", "al jazira", "الجزيرة"]),
        ("Saudi Investment Bank", ["saudi investment bank", "saib", "الاستثمار"]),
        ("Banque Saudi Fransi", ["fransi", "bsf", "الفرنسي"]),
        ("STC Bank", ["stc bank", "stc pay", "stcpay", "إس تي سي"]),
        ("urpay", ["urpay"]),
        ("D360 Bank", ["d360"]),
        ("Emirates NBD", ["emirates nbd"]),
        ("Apple Pay", ["apple pay"]),
    ]

    static func bank(in text: String) -> String? {
        let l = lower(text)
        return banks.first { $0.aliases.contains { alias in
            alias.count <= 4 ? l.range(of: "\\b\(alias)\\b", options: .regularExpression) != nil : l.contains(alias)
        } }?.name
    }

    private static let ibanRegex = try! NSRegularExpression(pattern: #"\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]){10,30}\b"#)
    private static let maskedRegex = try! NSRegularExpression(pattern: #"[*xX•·]{2,}\s?-?\s?(\d{4})\b"#)

    /// Last 4 digits only; the full IBAN is never kept.
    static func accountHint(in text: String) -> String? {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        if let m = maskedRegex.firstMatch(in: text, range: range) {
            return ns.substring(with: m.range(at: 1))
        }
        if let m = ibanRegex.firstMatch(in: text.uppercased(), range: range) {
            let digits = ns.substring(with: m.range).filter(\.isNumber)
            return digits.count >= 4 ? String(digits.suffix(4)) : nil
        }
        return nil
    }

    private static let plateLabels = ["plate number", "plate no", "plate", "vehicle no", "vehicle", "car no", "رقم اللوحة", "اللوحة", "لوحة"]

    static func plate(in lines: [String]) -> String? {
        for (i, line) in lines.enumerated() where containsAny(line, plateLabels) {
            for candidate in [stripLabels(line, plateLabels)] + (i + 1 < lines.count ? [lines[i + 1]] : []) {
                let value = candidate.trimmingCharacters(in: CharacterSet(charactersIn: " :-|#\t"))
                let digits = value.filter(\.isNumber).count
                if (1...4).contains(digits), value.count <= 12 { return value }
            }
        }
        return nil
    }

    // MARK: - Names

    private static let beneficiaryLabels = [
        "beneficiary name", "beneficiary", "recipient name", "recipient", "paid to", "sent to", "transfer to",
        "to account name", "to account", "credit account", "إلى حساب", "الى حساب", "الحساب المحول إليه", "الحساب المحول اليه",
        "اسم المستفيد", "المستفيد", "المستلم", "إلى", "الى",
    ]

    static func beneficiary(in lines: [String]) -> String? {
        for (i, line) in lines.enumerated() {
            let isLabel = containsAny(line, beneficiaryLabels) || lower(line).hasPrefix("to ") || lower(line).hasPrefix("to:")
            guard isLabel, !containsAny(line, ["iban", "bank", "بنك", "آيبان", "ايبان", "account number", "رقم الحساب"]) else { continue }
            var rest = stripLabels(line, beneficiaryLabels)
            if lower(rest).hasPrefix("to") { rest = String(rest.dropFirst(2)) }
            rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: " :-|\t"))
            if let name = cleanName(rest) { return name }
            if i + 1 < lines.count, let name = cleanName(lines[i + 1]) { return name }
        }
        return nil
    }

    private static let merchantSkip = [
        "receipt", "invoice", "tax", "welcome", "vat", "date", "time", "tel", "phone", "mobile", "cr ", "c.r", "www", "http",
        "simplified", "cashier", "branch", "فاتورة", "ضريب", "مرحبا", "هاتف", "سجل", "الفرع", "copy", "duplicate",
    ]

    static func merchant(in lines: [String]) -> String? {
        for line in lines.prefix(5) where !containsAny(line, merchantSkip) {
            if let name = cleanName(line) { return name }
        }
        return nil
    }

    /// A plausible name: mostly letters, not a number, amount or date.
    private static func cleanName(_ raw: String) -> String? {
        let s = raw.trimmingCharacters(in: CharacterSet(charactersIn: " :-|*•\t"))
        let letters = s.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        let digits = s.filter(\.isNumber).count
        guard letters >= 3, digits <= letters / 2, s.count <= 60 else { return nil }
        return s
    }

    private static func stripLabels(_ line: String, _ labels: [String]) -> String {
        var result = line
        for label in labels.sorted(by: { $0.count > $1.count }) {
            if let r = result.range(of: label, options: [.caseInsensitive]) {
                result.removeSubrange(r)
                break
            }
        }
        return result.trimmingCharacters(in: CharacterSet(charactersIn: " :-|#\t"))
    }
}
