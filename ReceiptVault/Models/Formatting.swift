import Foundation

enum Currencies {
    static let common = [
        "SAR", "AED", "BHD", "KWD", "OMR", "QAR", "EGP", "USD", "EUR", "GBP",
        "INR", "PKR", "JPY", "CNY", "CAD", "AUD", "CHF", "TRY",
    ]

    static var defaultCode: String {
        let code = Locale.current.currency?.identifier ?? "SAR"
        return common.contains(code) ? code : "SAR"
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
