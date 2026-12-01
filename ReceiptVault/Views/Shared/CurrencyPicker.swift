import SwiftUI

/// Compact currency menu: primary and secondary currencies first, then "Other Currency…" with search.
struct CurrencyPicker: View {
    @Binding var code: String
    @AppStorage(Currencies.defaultKey) private var primary = Currencies.defaultCode
    @AppStorage(Currencies.secondaryKey) private var secondaryStored = ""
    @State private var showingAll = false

    var body: some View {
        Menu {
            ForEach(options, id: \.self) { option in
                Button {
                    code = option
                } label: {
                    if option == code {
                        Label("\(option) – \(Currencies.name(option))", systemImage: "checkmark")
                    } else {
                        Text("\(option) – \(Currencies.name(option))")
                    }
                }
            }
            Divider()
            Button("Other Currency…") { showingAll = true }
        } label: {
            HStack(spacing: 4) {
                Text(code).monospaced()
                Image(systemName: "chevron.up.chevron.down").font(.caption2)
            }
        }
        .sheet(isPresented: $showingAll) {
            NavigationStack {
                CurrencySearchList(selection: [code], limit: 1, excluded: []) { picked in
                    if let first = picked.first { code = first }
                    showingAll = false
                }
                .navigationTitle("Currency")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { showingAll = false }
                    }
                }
            }
        }
    }

    private var options: [String] {
        let preferred = [primary] + Currencies.decodeSecondary(secondaryStored).filter { $0 != primary }
        return preferred.contains(code) ? preferred : preferred + [code]
    }
}

/// Searchable list of all currencies. With `limit == 1` a tap picks and finishes;
/// otherwise taps toggle up to `limit` selections and every change is reported.
struct CurrencySearchList: View {
    @State var selection: [String]
    let limit: Int
    let excluded: Set<String>
    var onChange: ([String]) -> Void

    @State private var searchText = ""

    var body: some View {
        List {
            if limit > 1 {
                Section {
                    if selection.isEmpty {
                        Text("None selected").foregroundStyle(.secondary)
                    }
                    ForEach(selection, id: \.self) { code in
                        row(code)
                    }
                    .onDelete { offsets in
                        selection.remove(atOffsets: offsets)
                        onChange(selection)
                    }
                } header: {
                    Text("Selected (\(selection.count) of \(limit))")
                }
            }
            Section(limit > 1 ? "All Currencies" : "") {
                ForEach(filtered, id: \.self) { code in
                    row(code)
                }
            }
        }
        .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search code or name")
        .overlay {
            if filtered.isEmpty { ContentUnavailableView.search(text: searchText) }
        }
    }

    private var filtered: [String] {
        let query = searchText.trimmed
        return Currencies.all.filter { code in
            !excluded.contains(code) && (query.isEmpty
                || code.localizedCaseInsensitiveContains(query)
                || Currencies.name(code).localizedCaseInsensitiveContains(query))
        }
    }

    private func row(_ code: String) -> some View {
        let isSelected = selection.contains(code)
        let isFull = limit > 1 && selection.count >= limit && !isSelected
        return Button {
            toggle(code)
        } label: {
            HStack {
                Text(code).monospaced().frame(width: 48, alignment: .leading)
                Text(Currencies.name(code))
                Spacer()
                if isSelected { Image(systemName: "checkmark").foregroundStyle(.tint) }
            }
            .foregroundStyle(isFull ? .secondary : .primary)
            .contentShape(Rectangle())
        }
        .disabled(isFull)
    }

    private func toggle(_ code: String) {
        if limit == 1 {
            selection = [code]
        } else if let index = selection.firstIndex(of: code) {
            selection.remove(at: index)
        } else if selection.count < limit {
            selection.append(code)
        }
        onChange(selection)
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
