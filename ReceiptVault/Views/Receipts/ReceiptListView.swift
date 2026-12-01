import SwiftData
import SwiftUI

struct ReceiptListView: View {
    enum Filter: Hashable {
        case all, type(ReceiptType), loansOwed

        var title: String {
            switch self {
            case .all: "All"
            case .type(let type): type.shortTitle
            case .loansOwed: "Loans Owed"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Query(sort: \Receipt.createdAt, order: .reverse) private var receipts: [Receipt]
    @State private var filter: Filter = .all
    @State private var searchText = ""
    @State private var showingScanner = false
    @State private var showingPhotos = false
    @State private var showingFiles = false
    @State private var pending: PendingDocument?

    var body: some View {
        NavigationStack {
            Group {
                if receipts.isEmpty {
                    ContentUnavailableView {
                        Label("No Receipts", systemImage: "doc.text")
                    } description: {
                        Text("Add bank transfers, grocery receipts and parking tickets. Scan paper, pick a screenshot, or share from any app.")
                    } actions: {
                        if DocumentScanner.isAvailable {
                            Button { showingScanner = true } label: {
                                Label("Scan Receipt", systemImage: "camera.viewfinder")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        AddReceiptMenu(showingScanner: $showingScanner, showingPhotos: $showingPhotos,
                                       showingFiles: $showingFiles) {
                            Text(DocumentScanner.isAvailable ? "Other Ways to Add" : "Add Receipt")
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    List {
                        filterBar
                        if !outstandingLoans.isEmpty, filter == .all || filter == .type(.transfer) {
                            loansSummary
                        }
                        ForEach(filtered) { receipt in
                            NavigationLink(value: receipt) {
                                ReceiptRow(receipt: receipt)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { Records.delete(filtered[index], in: context) }
                        }
                    }
                    .searchable(text: $searchText, prompt: "Name, bank, reference, plate")
                    .overlay {
                        if filtered.isEmpty {
                            if searchText.isEmpty {
                                ContentUnavailableView("Nothing Here", systemImage: filterSymbol,
                                                       description: Text("No \(filter.title.lowercased()) receipts yet."))
                            } else {
                                ContentUnavailableView.search(text: searchText)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Receipts")
            .navigationDestination(for: Receipt.self) { ReceiptDetailView(receipt: $0) }
            .toolbar {
                if DocumentScanner.isAvailable {
                    ToolbarItem(placement: .primaryAction) {
                        Button { showingScanner = true } label: {
                            Label("Scan Receipt", systemImage: "camera.viewfinder")
                        }
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    AddReceiptMenu(showingScanner: $showingScanner, showingPhotos: $showingPhotos,
                                   showingFiles: $showingFiles) {
                        Label("Add Receipt", systemImage: "plus")
                    }
                }
            }
            .modifier(ReceiptSourceModifier(showingScanner: $showingScanner, showingPhotos: $showingPhotos,
                                            showingFiles: $showingFiles) { pending = $0 })
            .sheet(item: $pending) { document in
                ReceiptEditorView(mode: .new(document))
            }
        }
    }

    private var filterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(.all, symbol: "tray.full")
                ForEach(ReceiptType.allCases) { chip(.type($0), symbol: $0.symbolName) }
                if !outstandingLoans.isEmpty { chip(.loansOwed, symbol: "person.2") }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func chip(_ value: Filter, symbol: String) -> some View {
        let selected = filter == value
        return Button {
            filter = value
        } label: {
            Label(value.title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: Capsule())
                .foregroundStyle(selected ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// Money lent to friends and family that hasn't come back, totalled per currency.
    private var loansSummary: some View {
        Button {
            filter = .loansOwed
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "person.2.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
                    .frame(width: 44, height: 44)
                    .background(.tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Owed to you").font(.subheadline).foregroundStyle(.secondary)
                    Text(owedTotals).font(.headline).monospacedDigit()
                    Text("\(outstandingLoans.count) unpaid loan\(outstandingLoans.count == 1 ? "" : "s")")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .buttonStyle(.plain)
    }

    private var outstandingLoans: [Receipt] { receipts.filter(\.isOutstandingLoan) }

    private var owedTotals: String {
        let byCurrency = Dictionary(grouping: outstandingLoans, by: \.currency)
            .mapValues { $0.compactMap(\.amount).reduce(0, +) }
        return byCurrency.keys.sorted { a, b in a == Currencies.defaultCode || (b != Currencies.defaultCode && a < b) }
            .compactMap { Money.format(byCurrency[$0], $0) }
            .joined(separator: " + ")
    }

    private var filterSymbol: String {
        switch filter {
        case .all: "tray"
        case .type(let type): type.symbolName
        case .loansOwed: "person.2"
        }
    }

    private var filtered: [Receipt] {
        let byFilter: [Receipt]
        switch filter {
        case .all: byFilter = receipts
        case .type(let type): byFilter = receipts.filter { $0.type == type }
        case .loansOwed: byFilter = outstandingLoans
        }
        let query = searchText.trimmed
        guard !query.isEmpty else { return byFilter }
        return byFilter.filter { receipt in
            ([receipt.merchant, receipt.reference, receipt.notes, receipt.bank, receipt.plate, receipt.ocrText] + receipt.tags)
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
}

struct ReceiptRow: View {
    let receipt: Receipt

    var body: some View {
        HStack(spacing: 12) {
            FileThumbnail(path: receipt.documentPath, kind: receipt.documentKind,
                          placeholderSymbol: receipt.type.symbolName)
            VStack(alignment: .leading, spacing: 2) {
                Text(receipt.displayTitle).font(.body.weight(.medium)).lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: receipt.purpose?.symbolName ?? receipt.type.symbolName)
                    Text(subtitle)
                }
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = Money.format(receipt.amount, receipt.currency) {
                    Text(amount).font(.subheadline).monospacedDigit()
                }
                if receipt.purpose == .loan {
                    Text(receipt.isRepaid ? "Repaid" : "Owed")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(receipt.isRepaid ? Color.green : Color.orange)
                }
            }
        }
    }

    private var subtitle: String {
        let date = receipt.purchaseDate?.formatted(date: .abbreviated, time: .omitted) ?? "No date"
        switch receipt.type {
        case .transfer: return [receipt.purpose?.shortTitle ?? "Transfer", date].joined(separator: " · ")
        case .parking: return receipt.plate.isEmpty ? date : "\(receipt.plate) · \(date)"
        case .grocery, .purchase: return date
        }
    }
}
