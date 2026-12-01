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

    @State private var type: ReceiptType = .purchase
    @State private var merchant = ""
    @State private var beneficiary = ""
    @State private var bank = ""
    @State private var accountHint = ""
    @State private var purchaseDate: Date? = Self.initialDate
    @State private var amountText = ""
    @State private var taxText = ""
    @State private var currency = Currencies.defaultCode
    @State private var reference = ""
    @State private var tagsText = ""
    @State private var notes = ""
    @State private var ocrText = ""
    @State private var linkedProductIDs: Set<UUID> = []
    @State private var errorMessage: String?
    @State private var loaded = false
    @State private var scanState: ScanState = .idle

    private static let initialDate = Calendar.current.startOfDay(for: .now)

    enum ScanState: Equatable {
        case idle, reading, filled, nothingFound
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    preview
                        .frame(height: 220)
                        .listRowInsets(EdgeInsets())
                }

                scanStatusSection

                Section {
                    Picker("Type", selection: $type) {
                        ForEach(ReceiptType.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                if type == .transfer {
                    Section("Transfer") {
                        TextField("Beneficiary (paid to)", text: $beneficiary)
                        TextField("Bank / wallet", text: $bank)
                        TextField("Account last 4 digits", text: $accountHint)
                            .keyboardType(.numberPad)
                            .onChange(of: accountHint) { _, value in
                                let digits = String(value.filter(\.isNumber).suffix(4))
                                if digits != value { accountHint = digits }
                            }
                    }
                }

                Section("Details") {
                    if type == .purchase {
                        TextField("Merchant", text: $merchant)
                    }
                    OptionalDatePicker(title: type == .transfer ? "Transfer Date" : "Purchase Date", date: $purchaseDate)
                    HStack {
                        TextField(type == .transfer ? "Amount" : "Total", text: $amountText).keyboardType(.decimalPad)
                        CurrencyPicker(code: $currency).labelsHidden().fixedSize()
                    }
                    if type == .purchase {
                        TextField("Tax", text: $taxText).keyboardType(.decimalPad)
                    }
                    TextField(type == .transfer ? "Transfer reference" : "Transaction reference", text: $reference)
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
            .task {
                if isNew { await readDocument() }
            }
            .interactiveDismissDisabled(isNew)
        }
    }

    @ViewBuilder
    private var scanStatusSection: some View {
        Section {
            switch scanState {
            case .reading:
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Reading receipt…").foregroundStyle(.secondary)
                }
            case .filled:
                Label("Filled in from the document. Please check the values.", systemImage: "text.viewfinder")
                    .foregroundStyle(.secondary)
            case .nothingFound:
                Label("Couldn't read details from this document. Fill them in below.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
            case .idle:
                if !isNew {
                    Button {
                        Task { await readDocument() }
                    } label: {
                        Label("Read Details from Document", systemImage: "text.viewfinder")
                    }
                }
            }
        }
        .font(.subheadline)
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
        type = receipt.type
        merchant = receipt.merchant
        beneficiary = receipt.beneficiary
        bank = receipt.bank
        accountHint = receipt.accountHint
        purchaseDate = receipt.purchaseDate
        amountText = Money.text(receipt.amount)
        taxText = Money.text(receipt.tax)
        currency = receipt.currency
        reference = receipt.reference
        tagsText = receipt.tags.joined(separator: ", ")
        notes = receipt.notes
        ocrText = receipt.ocrText
        linkedProductIDs = Set((receipt.products ?? []).map(\.id))
    }

    /// Runs on-device OCR and fills only the fields the user hasn't filled.
    private func readDocument() async {
        let data: Data
        let kind: DocumentKind
        switch mode {
        case .new(let document):
            data = document.data
            kind = document.kind
        case .edit(let receipt):
            guard let fileData = try? Data(contentsOf: FileStore.shared.url(for: receipt.documentPath)) else {
                scanState = .nothingFound
                return
            }
            data = fileData
            kind = receipt.documentKind
        }

        scanState = .reading
        let output = await ReceiptReader.read(data: data, kind: kind)
        ocrText = output.text
        let parsed = output.parsed
        guard !parsed.isEmpty else {
            scanState = .nothingFound
            return
        }

        let untouched = merchant.isEmpty && beneficiary.isEmpty && amountText.isEmpty
        if untouched { type = parsed.type }
        if merchant.isEmpty, parsed.type == .purchase, let value = parsed.merchant { merchant = value }
        if beneficiary.isEmpty, let value = parsed.beneficiary { beneficiary = value }
        if bank.isEmpty, let value = parsed.bank { bank = value }
        if accountHint.isEmpty, let value = parsed.accountHint { accountHint = value }
        if let value = parsed.date, purchaseDate == nil || purchaseDate == Self.initialDate { purchaseDate = value }
        if amountText.isEmpty, let value = parsed.total { amountText = Money.text(value) }
        if taxText.isEmpty, let value = parsed.tax { taxText = Money.text(value) }
        if let value = parsed.currency, untouched { currency = value }
        if reference.isEmpty, let value = parsed.reference { reference = value }
        scanState = .filled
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

        receipt.type = type
        if type == .transfer {
            receipt.beneficiary = beneficiary.trimmed
            receipt.bank = bank.trimmed
            receipt.accountHint = accountHint
            receipt.merchant = beneficiary.trimmed
            receipt.tax = nil
        } else {
            receipt.merchant = merchant.trimmed
            receipt.beneficiary = ""
            receipt.bank = ""
            receipt.accountHint = ""
            receipt.tax = Money.parse(taxText)
        }
        receipt.purchaseDate = purchaseDate
        receipt.amount = Money.parse(amountText)
        receipt.currency = currency
        receipt.reference = reference.trimmed
        receipt.tags = tagsText.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
        receipt.notes = notes.trimmed
        receipt.ocrText = ocrText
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

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.autoScales = true
        view.backgroundColor = .secondarySystemBackground
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {}
}
