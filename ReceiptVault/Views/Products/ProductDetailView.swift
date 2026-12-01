import SwiftData
import SwiftUI

struct ProductDetailView: View {
    @Bindable var product: Product
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showingEditor = false
    @State private var confirmingDelete = false
    @State private var viewingPhoto: ProductPhoto?

    var body: some View {
        List {
            if !product.sortedPhotos.isEmpty {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(product.sortedPhotos) { photo in
                                Button { viewingPhoto = photo } label: {
                                    FileThumbnail(path: photo.path, placeholderSymbol: "photo",
                                                  size: CGSize(width: 120, height: 120))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }
            }

            Section("Details") {
                LabeledRow("Brand", product.brand)
                LabeledRow("Model", product.model)
                LabeledRow("Serial number", product.serial)
                LabeledRow("Category", product.category?.name ?? "")
            }

            Section("Purchase") {
                LabeledRow("Price", Money.format(product.price, product.currency) ?? "")
                LabeledRow("Purchase date", product.purchaseDate?.formatted(date: .abbreviated, time: .omitted) ?? "")
                LabeledRow("Merchant", product.merchant)
            }

            Section("Receipt") {
                if let receipt = product.receipt {
                    NavigationLink(value: receipt) {
                        ReceiptRow(receipt: receipt)
                    }
                } else {
                    Text("No receipt linked").foregroundStyle(.secondary)
                }
            }

            if !product.notes.isEmpty {
                Section("Notes") { Text(product.notes) }
            }

            Section {
                Button("Delete Product", role: .destructive) { confirmingDelete = true }
            }
        }
        .navigationTitle(product.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            Button("Edit") { showingEditor = true }
        }
        .sheet(isPresented: $showingEditor) {
            ProductEditorView(product: product)
        }
        .fullScreenCover(item: $viewingPhoto) { photo in
            FullScreenDocumentView(url: FileStore.shared.url(for: photo.path), kind: .image)
        }
        .confirmationDialog("Delete this product?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Product", role: .destructive) {
                dismiss()
                Records.delete(product, in: context)
            }
        } message: {
            Text("Its photos are deleted too. A linked receipt is kept.")
        }
    }
}

/// A label/value row that hides itself when the value is empty.
struct LabeledRow: View {
    let label: String
    let value: String

    init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }

    var body: some View {
        if !value.isEmpty {
            LabeledContent(label, value: value)
                .textSelection(.enabled)
        }
    }
}
