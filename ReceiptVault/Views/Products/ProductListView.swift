import SwiftData
import SwiftUI

struct ProductListView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Product.createdAt, order: .reverse) private var products: [Product]
    @State private var searchText = ""
    @State private var showingEditor = false

    var body: some View {
        NavigationStack {
            Group {
                if products.isEmpty {
                    ContentUnavailableView {
                        Label("No Products", systemImage: "shippingbox")
                    } description: {
                        Text("Add the things you own to keep their details and receipts together.")
                    } actions: {
                        Button("Add Product") { showingEditor = true }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    List {
                        ForEach(filtered) { product in
                            NavigationLink(value: product) {
                                ProductRow(product: product)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets { Records.delete(filtered[index], in: context) }
                        }
                    }
                    .searchable(text: $searchText, prompt: "Name, brand, model, serial")
                    .overlay {
                        if filtered.isEmpty { ContentUnavailableView.search(text: searchText) }
                    }
                }
            }
            .navigationTitle("Products")
            .navigationDestination(for: Product.self) { ProductDetailView(product: $0) }
            .navigationDestination(for: Receipt.self) { ReceiptDetailView(receipt: $0) }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showingEditor = true } label: { Label("Add Product", systemImage: "plus") }
                }
            }
            .sheet(isPresented: $showingEditor) {
                ProductEditorView(product: nil)
            }
        }
    }

    private var filtered: [Product] {
        let query = searchText.trimmed
        guard !query.isEmpty else { return products }
        return products.filter { product in
            [product.name, product.brand, product.model, product.serial, product.merchant,
             product.notes, product.category?.name ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }
}

struct ProductRow: View {
    let product: Product

    var body: some View {
        HStack(spacing: 12) {
            FileThumbnail(path: product.sortedPhotos.first?.path,
                          placeholderSymbol: product.category?.symbolName ?? "shippingbox",
                          size: CGSize(width: 48, height: 48))
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).font(.body.weight(.medium)).lineLimit(1)
                if !product.subtitle.isEmpty {
                    Text(product.subtitle).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                if let price = Money.format(product.price, product.currency) {
                    Text(price).font(.subheadline).monospacedDigit()
                }
                if product.receipt != nil {
                    Image(systemName: "doc.text").font(.caption).foregroundStyle(.secondary)
                        .accessibilityLabel("Has receipt")
                }
            }
        }
    }
}
