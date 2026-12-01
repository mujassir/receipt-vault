import SwiftData
import SwiftUI

struct ReceiptListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Receipt.createdAt, order: .reverse) private var receipts: [Receipt]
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
                        Text("Scan a paper receipt or import an image or PDF.")
                    } actions: {
                        AddReceiptMenu(showingScanner: $showingScanner, showingPhotos: $showingPhotos,
                                       showingFiles: $showingFiles) {
                            Text("Add Receipt")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(filtered) { receipt in
                            NavigationLink(value: receipt) {
                                ReceiptRow(receipt: receipt)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { Records.delete(filtered[index], in: context) }
                        }
                    }
                    .searchable(text: $searchText, prompt: "Merchant, reference, tag")
                    .overlay {
                        if filtered.isEmpty { ContentUnavailableView.search(text: searchText) }
                    }
                }
            }
            .navigationTitle("Receipts")
            .navigationDestination(for: Receipt.self) { ReceiptDetailView(receipt: $0) }
            .navigationDestination(for: Product.self) { ProductDetailView(product: $0) }
            .toolbar {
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

    private var filtered: [Receipt] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return receipts }
        return receipts.filter { receipt in
            ([receipt.merchant, receipt.reference, receipt.notes, receipt.bank, receipt.ocrText] + receipt.tags
                + (receipt.products ?? []).map(\.name))
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
}

struct ReceiptRow: View {
    let receipt: Receipt

    var body: some View {
        HStack(spacing: 12) {
            FileThumbnail(path: receipt.documentPath, kind: receipt.documentKind,
                          placeholderSymbol: receipt.documentKind == .pdf ? "doc.richtext" : "doc")
            VStack(alignment: .leading, spacing: 2) {
                Text(receipt.displayTitle).font(.body.weight(.medium)).lineLimit(1)
                HStack(spacing: 4) {
                    if receipt.type == .transfer {
                        Image(systemName: receipt.type.symbolName).accessibilityLabel("Bank transfer")
                    }
                    Text(receipt.purchaseDate?.formatted(date: .abbreviated, time: .omitted) ?? "No date")
                }
                .font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = Money.format(receipt.amount, receipt.currency) {
                    Text(amount).font(.subheadline).monospacedDigit()
                }
                let count = receipt.products?.count ?? 0
                if count > 0 {
                    Text("\(count) product\(count == 1 ? "" : "s")").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
    }
}
