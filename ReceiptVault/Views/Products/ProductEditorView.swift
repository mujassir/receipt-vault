import PhotosUI
import SwiftData
import SwiftUI

struct ProductEditorView: View {
    /// Nil when creating a new product.
    let product: Product?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Receipt.createdAt, order: .reverse) private var receipts: [Receipt]

    @State private var name = ""
    @State private var brand = ""
    @State private var model = ""
    @State private var serial = ""
    @State private var category: Category?
    @State private var priceText = ""
    @State private var currency = Currencies.defaultCode
    @State private var purchaseDate: Date?
    @State private var merchant = ""
    @State private var receipt: Receipt?
    @State private var notes = ""

    @State private var existingPhotos: [ProductPhoto] = []
    @State private var removedPhotos: [ProductPhoto] = []
    @State private var newPhotoData: [Data] = []
    @State private var pickerItems: [PhotosPickerItem] = []

    @State private var addingCategory = false
    @State private var newCategoryName = ""
    @State private var errorMessage: String?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name (required)", text: $name)
                    TextField("Brand", text: $brand)
                    TextField("Model", text: $model)
                    TextField("Serial number", text: $serial)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }

                Section("Category") {
                    Picker("Category", selection: $category) {
                        Text("None").tag(Category?.none)
                        ForEach(categories) { Text($0.name).tag(Optional($0)) }
                    }
                    Button("New Category…") { addingCategory = true }
                }

                Section("Purchase") {
                    HStack {
                        TextField("Price", text: $priceText).keyboardType(.decimalPad)
                        CurrencyPicker(code: $currency).labelsHidden().fixedSize()
                    }
                    OptionalDatePicker(title: "Purchase Date", date: $purchaseDate)
                    TextField("Merchant", text: $merchant)
                }

                Section("Receipt") {
                    Picker("Linked receipt", selection: $receipt) {
                        Text("None").tag(Receipt?.none)
                        ForEach(receipts) { receipt in
                            Text(receiptLabel(receipt)).tag(Optional(receipt))
                        }
                    }
                    if receipt != nil, merchant.isEmpty || purchaseDate == nil {
                        Button("Fill merchant and date from receipt") { fillFromReceipt() }
                    }
                }

                photosSection

                Section("Notes") {
                    TextField("Notes", text: $notes, axis: .vertical).lineLimit(3...8)
                }
            }
            .navigationTitle(product == nil ? "New Product" : "Edit Product")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }.disabled(name.trimmed.isEmpty)
                }
            }
            .alert("New Category", isPresented: $addingCategory) {
                TextField("Name", text: $newCategoryName)
                Button("Cancel", role: .cancel) { newCategoryName = "" }
                Button("Add") { addCategory() }
            }
            .alert("Couldn't Save", isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
            .onChange(of: pickerItems) { _, items in
                Task { await loadPickedPhotos(items) }
            }
            .onAppear(perform: load)
        }
    }

    private var photosSection: some View {
        Section("Photos") {
            if !existingPhotos.isEmpty || !newPhotoData.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(existingPhotos) { photo in
                            FileThumbnail(path: photo.path, placeholderSymbol: "photo", size: CGSize(width: 72, height: 72))
                                .overlay(alignment: .topTrailing) {
                                    removeButton {
                                        existingPhotos.removeAll { $0.id == photo.id }
                                        removedPhotos.append(photo)
                                    }
                                }
                        }
                        ForEach(newPhotoData.indices, id: \.self) { index in
                            Group {
                                if let image = UIImage(data: newPhotoData[index]) {
                                    Image(uiImage: image).resizable().scaledToFill()
                                } else {
                                    Color.secondary
                                }
                            }
                            .frame(width: 72, height: 72)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .overlay(alignment: .topTrailing) {
                                removeButton { newPhotoData.remove(at: index) }
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .images) {
                Label("Add Photos", systemImage: "photo.on.rectangle")
            }
        }
    }

    private func removeButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.6))
        }
        .buttonStyle(.borderless)
        .padding(2)
        .accessibilityLabel("Remove photo")
    }

    private func receiptLabel(_ receipt: Receipt) -> String {
        var parts = [receipt.displayTitle]
        if let date = receipt.purchaseDate { parts.append(date.formatted(date: .abbreviated, time: .omitted)) }
        return parts.joined(separator: " · ")
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let product else { return }
        name = product.name
        brand = product.brand
        model = product.model
        serial = product.serial
        category = product.category
        priceText = Money.text(product.price)
        currency = product.currency
        purchaseDate = product.purchaseDate
        merchant = product.merchant
        receipt = product.receipt
        notes = product.notes
        existingPhotos = product.sortedPhotos
    }

    private func fillFromReceipt() {
        guard let receipt else { return }
        if merchant.isEmpty { merchant = receipt.merchant }
        if purchaseDate == nil { purchaseDate = receipt.purchaseDate }
    }

    private func addCategory() {
        let trimmed = newCategoryName.trimmed
        newCategoryName = ""
        guard !trimmed.isEmpty else { return }
        if let existing = categories.first(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            category = existing
            return
        }
        let new = Category(name: trimmed, sortOrder: (categories.map(\.sortOrder).max() ?? 0) + 1)
        context.insert(new)
        category = new
    }

    private func loadPickedPhotos(_ items: [PhotosPickerItem]) async {
        guard !items.isEmpty else { return }
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self) {
                newPhotoData.append(data)
            }
        }
        pickerItems = []
    }

    private func save() {
        let target = product ?? Product(name: name.trimmed, currency: currency)
        if product == nil { context.insert(target) }

        target.name = name.trimmed
        target.brand = brand.trimmed
        target.model = model.trimmed
        target.serial = serial.trimmed
        target.category = category
        target.price = Money.parse(priceText)
        target.currency = currency
        target.purchaseDate = purchaseDate
        target.merchant = merchant.trimmed
        target.receipt = receipt
        target.notes = notes.trimmed
        target.updatedAt = .now

        for photo in removedPhotos {
            FileStore.shared.delete(photo.path)
            context.delete(photo)
        }
        do {
            for data in newPhotoData {
                let path = try FileStore.shared.save(data, in: .productPhotos, fileExtension: ImageData.fileExtension(for: data))
                let photo = ProductPhoto(path: path)
                photo.product = target
                context.insert(photo)
            }
            try context.save()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

enum ImageData {
    /// Picks a file extension from the image's leading bytes; keeps the original encoding.
    static func fileExtension(for data: Data) -> String {
        let bytes = [UInt8](data.prefix(12))
        if bytes.starts(with: [0xFF, 0xD8]) { return "jpg" }
        if bytes.starts(with: [0x89, 0x50, 0x4E, 0x47]) { return "png" }
        if bytes.count >= 12, String(bytes: bytes[4..<8], encoding: .ascii) == "ftyp" {
            let brand = String(bytes: bytes[8..<12], encoding: .ascii) ?? ""
            return brand.hasPrefix("avi") ? "avif" : "heic"
        }
        if bytes.starts(with: [0x47, 0x49, 0x46]) { return "gif" }
        return "jpg"
    }
}
