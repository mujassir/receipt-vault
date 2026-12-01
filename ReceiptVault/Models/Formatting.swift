import Foundation

enum Currencies {
    /// Primary currency: one code. New receipts and products start with it.
    static let defaultKey = "defaultCurrency"
    /// Secondary currencies: up to `maxSecondary` codes, stored comma-separated.
    static let secondaryKey = "secondaryCurrencies"
    static let maxSecondary = 3

    /// Every ISO currency the system knows, sorted by code.
    static let all: [String] = Locale.commonISOCurrencyCodes.sorted()

    static func name(_ code: String) -> String {
        Locale.current.localizedString(forCurrencyCode: code) ?? code
    }

    /// The user's primary currency (Settings), else the device locale's currency, else SAR.
    static var defaultCode: String {
        if let saved = UserDefaults.standard.string(forKey: defaultKey), !saved.isEmpty { return saved }
        return Locale.current.currency?.identifier ?? "SAR"
    }

    static func decodeSecondary(_ stored: String) -> [String] {
        stored.split(separator: ",").map(String.init).filter { !$0.isEmpty }
    }

    static func encodeSecondary(_ codes: [String]) -> String {
        codes.prefix(maxSecondary).joined(separator: ",")
    }

    /// Primary first, then secondaries: the quick choices in currency pickers.
    static var preferred: [String] {
        let primary = defaultCode
        let secondary = decodeSecondary(UserDefaults.standard.string(forKey: secondaryKey) ?? "")
        return [primary] + secondary.filter { $0 != primary }
    }
}

enum Money {
    static func format(_ amount: Decimal?, _ currency: String) -> String? {
        guard let amount else { return nil }
        return amount.formatted(.currency(code: currency))
    }

    /// Parses user input like "1,299.50". Empty input means no value.
    static func parse(_ text: String) -> Decimal? {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let value = try? Decimal(trimmed, format: .number) { return value }
        return Decimal(string: trimmed.replacingOccurrences(of: ",", with: ""))
    }

    static func text(_ amount: Decimal?) -> String {
        guard let amount else { return "" }
        return amount.formatted(.number.grouping(.never))
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
