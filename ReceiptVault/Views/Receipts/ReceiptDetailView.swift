import SwiftData
import SwiftUI

struct ReceiptDetailView: View {
    @Bindable var receipt: Receipt
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var showingEditor = false
    @State private var showingFullScreen = false
    @State private var confirmingDelete = false

    private var fileURL: URL { FileStore.shared.url(for: receipt.documentPath) }

    var body: some View {
        List {
            Section {
                Button { showingFullScreen = true } label: {
                    DocumentView(url: fileURL, kind: receipt.documentKind)
                        .frame(height: 360)
                        .allowsHitTesting(false)
                }
                .buttonStyle(.plain)
                .listRowInsets(EdgeInsets())
                .accessibilityLabel("Open receipt document")
            }

            Section("Details") {
                LabeledContent("Type") { Label(receipt.type.title, systemImage: receipt.type.symbolName) }
                if receipt.type == .transfer {
                    LabeledRow("Beneficiary", receipt.beneficiary)
                    LabeledRow("Bank / wallet", receipt.bank)
                    LabeledRow("Account", receipt.accountHint.isEmpty ? "" : "•••• \(receipt.accountHint)")
                } else {
                    LabeledRow("Merchant", receipt.merchant)
                }
                LabeledRow("Date", receipt.purchaseDate?.formatted(date: .abbreviated, time: .omitted) ?? "")
                LabeledRow(receipt.type == .transfer ? "Amount" : "Total", Money.format(receipt.amount, receipt.currency) ?? "")
                LabeledRow("Tax", Money.format(receipt.tax, receipt.currency) ?? "")
                LabeledRow("Reference", receipt.reference)
                LabeledRow("Added", receipt.createdAt.formatted(date: .abbreviated, time: .shortened))
            }

            Section("Products") {
                let products = (receipt.products ?? []).sorted { $0.name < $1.name }
                if products.isEmpty {
                    Text("No products linked").foregroundStyle(.secondary)
                } else {
                    ForEach(products) { product in
                        NavigationLink(value: product) { ProductRow(product: product) }
                    }
                }
            }

            if !receipt.tags.isEmpty {
                Section("Tags") { Text(receipt.tags.joined(separator: ", ")) }
            }

            if !receipt.notes.isEmpty {
                Section("Notes") { Text(receipt.notes) }
            }

            Section {
                Button("Delete Receipt", role: .destructive) { confirmingDelete = true }
            }
        }
        .navigationTitle(receipt.displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                ShareLink(item: fileURL)
                Button("Edit") { showingEditor = true }
            }
        }
        .sheet(isPresented: $showingEditor) {
            ReceiptEditorView(mode: .edit(receipt))
        }
        .fullScreenCover(isPresented: $showingFullScreen) {
            FullScreenDocumentView(url: fileURL, kind: receipt.documentKind)
        }
        .confirmationDialog("Delete this receipt?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete Receipt", role: .destructive) {
                dismiss()
                Records.delete(receipt, in: context)
            }
        } message: {
            Text("The document file is deleted. Linked products are kept.")
        }
    }
}
