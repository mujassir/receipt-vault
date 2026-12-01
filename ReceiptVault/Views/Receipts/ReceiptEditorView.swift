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

    @State private var type: ReceiptType = .transfer
    @State private var merchant = ""
    @State private var beneficiary = ""
    @State private var bank = ""
    @State private var accountHint = ""
    @State private var purpose: TransferPurpose = .other
    @State private var isRepaid = false
    @State private var repaidDate: Date? = nil
    @State private var plate = ""
    @State private var purchaseDate: Date? = Self.initialDate
    @State private var amountText = ""
    @State private var taxText = ""
    @State private var currency = Currencies.defaultCode
    @State private var reference = ""
    @State private var tagsText = ""
    @State private var notes = ""
    @State private var ocrText = ""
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
                        ForEach(ReceiptType.allCases) { Text($0.shortTitle).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                switch type {
                case .transfer: transferSections
                case .parking: parkingSection
                case .grocery, .purchase: purchaseSection
                }

                Section {
                    TextField("Tags", text: $tagsText)
                        .textInputAutocapitalization(.never)
                    TextField(type == .transfer ? "Notes (what it was for)" : "Notes", text: $notes, axis: .vertical)
                        .lineLimit(3...8)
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

    // MARK: - Type sections

    @ViewBuilder
    private var transferSections: some View {
        Section("Transfer") {
            Picker("Purpose", selection: $purpose) {
                ForEach(TransferPurpose.allCases) { Label($0.title, systemImage: $0.symbolName).tag($0) }
            }
            TextField(purpose == .loan ? "Lent to" : "Paid to", text: $beneficiary)
            amountRow(label: "Amount")
            OptionalDatePicker(title: "Transfer Date", date: $purchaseDate)
            if purpose == .loan {
                Toggle("Repaid", isOn: $isRepaid)
                    .onChange(of: isRepaid) { _, repaid in
                        repaidDate = repaid ? (repaidDate ?? .now) : nil
                    }
                if isRepaid {
                    OptionalDatePicker(title: "Repaid On", date: $repaidDate)
                }
            }
        }
        Section("Bank Details") {
            TextField("Bank / wallet", text: $bank)
            TextField("Account last 4 digits", text: $accountHint)
                .keyboardType(.numberPad)
                .onChange(of: accountHint) { _, value in
                    let digits = String(value.filter(\.isNumber).suffix(4))
                    if digits != value { accountHint = digits }
                }
            TextField("Transfer reference", text: $reference)
                .autocorrectionDisabled()
        }
    }

    private var parkingSection: some View {
        Section("Parking") {
            TextField("Location / operator", text: $merchant)
            amountRow(label: "Fee")
            OptionalDatePicker(title: "Date", date: $purchaseDate)
            TextField("Plate number", text: $plate)
                .textInputAutocapitalization(.characters)
                .autocorrectionDisabled()
            TextField("Ticket number", text: $reference)
                .autocorrectionDisabled()
            TextField("VAT", text: $taxText).keyboardType(.decimalPad)
        }
    }

    private var purchaseSection: some View {
        Section(type == .grocery ? "Grocery" : "Details") {
            TextField("Store", text: $merchant)
            amountRow(label: "Total")
            OptionalDatePicker(title: "Date", date: $purchaseDate)
            TextField("VAT", text: $taxText).keyboardType(.decimalPad)
            TextField("Receipt / invoice number", text: $reference)
                .autocorrectionDisabled()
        }
    }

    private func amountRow(label: String) -> some View {
        HStack {
            TextField(label, text: $amountText).keyboardType(.decimalPad)
            CurrencyPicker(code: $currency).fixedSize()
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

    // MARK: - Load / OCR / Save

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard case .edit(let receipt) = mode else { return }
        type = receipt.type
        merchant = receipt.merchant
        beneficiary = receipt.beneficiary
        bank = receipt.bank
        accountHint = receipt.accountHint
        purpose = receipt.purpose ?? .other
        isRepaid = receipt.isRepaid
        repaidDate = receipt.repaidDate
        plate = receipt.plate
        purchaseDate = receipt.purchaseDate
        amountText = Money.text(receipt.amount)
        taxText = Money.text(receipt.tax)
        currency = receipt.currency
        reference = receipt.reference
        tagsText = receipt.tags.joined(separator: ", ")
        notes = receipt.notes
        ocrText = receipt.ocrText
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
        if merchant.isEmpty, parsed.type != .transfer, let value = parsed.merchant { merchant = value }
        if beneficiary.isEmpty, let value = parsed.beneficiary { beneficiary = value }
        if bank.isEmpty, let value = parsed.bank { bank = value }
        if accountHint.isEmpty, let value = parsed.accountHint { accountHint = value }
        if untouched, let value = parsed.purpose { purpose = value }
        if plate.isEmpty, let value = parsed.plate { plate = value }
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
        // Clear fields that don't belong to the chosen type.
        if type == .transfer {
            receipt.beneficiary = beneficiary.trimmed
            receipt.merchant = beneficiary.trimmed
            receipt.bank = bank.trimmed
            receipt.accountHint = accountHint
            receipt.purpose = purpose
            receipt.isRepaid = purpose == .loan && isRepaid
            receipt.repaidDate = receipt.isRepaid ? repaidDate : nil
            receipt.tax = nil
        } else {
            receipt.merchant = merchant.trimmed
            receipt.beneficiary = ""
            receipt.bank = ""
            receipt.accountHint = ""
            receipt.purpose = nil
            receipt.isRepaid = false
            receipt.repaidDate = nil
            receipt.tax = Money.parse(taxText)
        }
        receipt.plate = type == .parking ? plate.trimmed : ""
        receipt.purchaseDate = purchaseDate
        receipt.amount = Money.parse(amountText)
        receipt.currency = currency
        receipt.reference = reference.trimmed
        receipt.tags = tagsText.split(separator: ",").map { String($0).trimmed }.filter { !$0.isEmpty }
        receipt.notes = notes.trimmed
        receipt.ocrText = ocrText
        receipt.updatedAt = .now

        do {
            try context.save()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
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
