import PDFKit
import SwiftData
import SwiftUI

struct ReceiptEditorView: View {
    enum Mode {
        case new(PendingDocument)
        case edit(Receipt)
    }

    let mode: Mode

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Product.name) private var allProducts: [Product]

    @State private var merchant = ""
    @State private var purchaseDate: Date? = .now
    @State private var amountText = ""
    @State private var taxText = ""
    @State private var currency = Currencies.defaultCode
    @State private var reference = ""
    @State private var tagsText = ""
    @State private var notes = ""
    @State private var linkedProductIDs: Set<UUID> = []
    @State private var errorMessage: String?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview
                        .frame(height: 220)
                        .listRowInsets(EdgeInsets())
                }

                Section("Details") {
                    TextField("Merchant", text: $merchant)
                    OptionalDatePicker(title: "Purchase Date", date: $purchaseDate)
                    HStack {
                        TextField("Total", text: $amountText).keyboardType(.decimalPad)
                        CurrencyPicker(code: $currency).labelsHidden().fixedSize()
                    }
                    TextField("Tax", text: $taxText).keyboardType(.decimalPad)
                    TextField("Transaction reference", text: $reference)
                        .autocorrectionDisabled()
                }

                Section {
                    NavigationLink {
                        ProductLinkPicker(products: allProducts, selection: $linkedProductIDs)
                    } label: {
                        LabeledContent("Linked products", value: linkedProductIDs.isEmpty ? "None" : "\(linkedProductIDs.count)")
                    }
                } header: {
                    Text("Products")
                } footer: {
                    Text("One receipt can cover several products.")
                }

                Section {
                    TextField("Tags", text: $tagsText)
                        .textInputAutocapitalization(.never)
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8)
                } footer: {
                    Text("Separate tags with commas.")
                }
            }
            .navigationTitle(isNew ? "New Receipt" : "Edit Receipt")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                }
            }
            .alert("Couldn't Save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onAppear(perform: load)
            .interactiveDismissDisabled(isNew)
        }
    }

    private var isNew: Bool {
        if case .new = mode { return true }
        return false
    }

    @ViewBuilder
    private var preview: some View {
        switch mode {
        case .new(let document):
            if document.kind == .image, let image = UIImage(data: document.data) {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxWidth: .infinity)
                    .background(Color(.secondarySystemBackground))
            } else {
                PDFDataPreview(data: document.data)
            }
        case .edit(let receipt):
            DocumentView(url: FileStore.shared.url(for: receipt.documentPath), kind: receipt.documentKind)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard case .edit(let receipt) = mode else { return }
        merchant = receipt.merchant
        purchaseDate = receipt.purchaseDate
        amountText = Money.text(receipt.amount)
        taxText = Money.text(receipt.tax)
        currency = receipt.currency
        reference = receipt.reference
        tagsText = receipt.tags.joined(separator: ", ")
        notes = receipt.notes
        linkedProductIDs = Set((receipt.products ?? []).map(\.id))
    }

    private func save() {
        let receipt: Receipt
        switch mode {
        case .new(let document):
            do {
                let path = try FileStore.shared.save(document.data, in: .receipts, fileExtension: document.fileExtension)
                receipt = Receipt(documentPath: path, documentKind: document.kind, currency: currency)
                context.insert(receipt)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        case .edit(let existing):
            receipt = existing
        }

        receipt.merchant = merchant.trimmed
        receipt.purchaseDate = purchaseDate
        receipt.amount = Money.parse(amountText)
        receipt.tax = Money.parse(taxText)
        receipt.currency = currency
        receipt.reference = reference.trimmed
        receipt.tags = tagsText.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
        receipt.notes = notes.trimmed
        receipt.updatedAt = .now

        for product in allProducts {
            let shouldLink = linkedProductIDs.contains(product.id)
            if shouldLink, product.receipt !== receipt {
                product.receipt = receipt
                if product.merchant.isEmpty { product.merchant = receipt.merchant }
                if product.purchaseDate == nil { product.purchaseDate = receipt.purchaseDate }
            } else if !shouldLink, product.receipt === receipt {
                product.receipt = nil
            }
        }

        do {
            try context.save()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ProductLinkPicker: View {
    let products: [Product]
    @Binding var selection: Set<UUID>

    var body: some View {
        List {
            if products.isEmpty {
                ContentUnavailableView("No Products", systemImage: "shippingbox",
                                       description: Text("Add products in the Products tab, then link them here."))
            }
            ForEach(products) { product in
                Button {
                    if selection.contains(product.id) { selection.remove(product.id) } else { selection.insert(product.id) }
                } label: {
                    HStack {
                        VStack(alignment: .leading) {
                            Text(product.name).foregroundStyle(.primary)
                            if let other = product.receipt?.merchant, !other.isEmpty, !selection.contains(product.id) {
                                Text("Linked to \(other)").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        if selection.contains(product.id) {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
            }
        }
        .navigationTitle("Link Products")
    }
}

private struct PDFDataPreview: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFKitView { PDFKitView(data: data) }
    func updateUIView(_ view: PDFKitView, context: Context) {}
}

final class PDFKitView: PDFView {
    convenience init(data: Data) {
        self.init(frame: .zero)
        autoScales = true
        backgroundColor = .secondarySystemBackground
        document = PDFDocument(data: data)
    }
}
