import SwiftUI

struct CurrencyPicker: View {
    @Binding var code: String

    var body: some View {
        Picker("Currency", selection: $code) {
            ForEach(options, id: \.self) { Text($0).tag($0) }
        }
    }

    private var options: [String] {
        Currencies.common.contains(code) ? Currencies.common : [code] + Currencies.common
    }
}

/// A date that can be left empty.
struct OptionalDatePicker: View {
    let title: String
    @Binding var date: Date?

    var body: some View {
        if let value = date {
            HStack {
                DatePicker(title, selection: Binding(get: { value }, set: { date = $0 }), displayedComponents: .date)
                Button {
                    date = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear \(title)")
            }
        } else {
            Button("Add \(title)") { date = .now }
        }
    }
}
