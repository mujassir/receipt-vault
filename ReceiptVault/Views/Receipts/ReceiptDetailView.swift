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

            if receipt.purpose == .loan {
                Section {
                    Toggle(isOn: Binding(get: { receipt.isRepaid }, set: setRepaid)) {
                        Label(receipt.isRepaid ? "Repaid" : "Not repaid yet",
                              systemImage: receipt.isRepaid ? "checkmark.circle.fill" : "hourglass")
                    }
                    if receipt.isRepaid, let date = receipt.repaidDate {
                        LabeledContent("Repaid on", value: date.formatted(date: .abbreviated, time: .omitted))
                    }
                } header: {
                    Text("Loan")
                }
            }

            Section("Details") {
                LabeledContent("Type") { Label(receipt.type.title, systemImage: receipt.type.symbolName) }
                let date = receipt.purchaseDate?.formatted(date: .abbreviated, time: .omitted) ?? ""
                let amount = Money.format(receipt.amount, receipt.currency) ?? ""
                switch receipt.type {
                case .transfer:
                    if let purpose = receipt.purpose {
                        LabeledContent("Purpose") { Label(purpose.title, systemImage: purpose.symbolName) }
                    }
                    LabeledRow(receipt.purpose == .loan ? "Lent to" : "Paid to", receipt.beneficiary)
                    LabeledRow("Amount", amount)
                    LabeledRow("Date", date)
                    LabeledRow("Bank / wallet", receipt.bank)
                    LabeledRow("Account", receipt.accountHint.isEmpty ? "" : "•••• \(receipt.accountHint)")
                    LabeledRow("Reference", receipt.reference)
                case .parking:
                    LabeledRow("Location", receipt.merchant)
                    LabeledRow("Fee", amount)
                    LabeledRow("Date", date)
                    LabeledRow("Plate", receipt.plate)
                    LabeledRow("Ticket", receipt.reference)
                    LabeledRow("VAT", Money.format(receipt.tax, receipt.currency) ?? "")
                case .grocery, .purchase:
                    LabeledRow("Store", receipt.merchant)
                    LabeledRow("Total", amount)
                    LabeledRow("Date", date)
                    LabeledRow("VAT", Money.format(receipt.tax, receipt.currency) ?? "")
                    LabeledRow("Receipt no.", receipt.reference)
                }
                LabeledRow("Added", receipt.createdAt.formatted(date: .abbreviated, time: .shortened))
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
            Text("The receipt and its document file are deleted.")
        }
    }

    private func setRepaid(_ repaid: Bool) {
        receipt.isRepaid = repaid
        receipt.repaidDate = repaid ? .now : nil
        receipt.updatedAt = .now
        try? context.save()
    }
}
