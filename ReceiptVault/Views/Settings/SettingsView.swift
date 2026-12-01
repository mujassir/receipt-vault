import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(Currencies.defaultKey) private var primaryCurrency = Currencies.defaultCode
    @AppStorage(Currencies.secondaryKey) private var secondaryStored = ""
    @Query private var receipts: [Receipt]
    @Query private var products: [Product]

    private var secondary: [String] { Currencies.decodeSecondary(secondaryStored) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        PrimaryCurrencyView(primary: $primaryCurrency, secondaryStored: $secondaryStored)
                    } label: {
                        LabeledContent("Primary currency", value: primaryCurrency)
                    }
                    NavigationLink {
                        CurrencySearchList(selection: secondary, limit: Currencies.maxSecondary,
                                           excluded: [primaryCurrency]) { codes in
                            secondaryStored = Currencies.encodeSecondary(codes)
                        }
                        .navigationTitle("Secondary Currencies")
                    } label: {
                        LabeledContent("Secondary currencies", value: secondary.isEmpty ? "None" : secondary.joined(separator: ", "))
                    }
                } header: {
                    Text("Currencies")
                } footer: {
                    Text("New receipts and products use the primary currency. Secondary currencies (up to \(Currencies.maxSecondary)) appear first when choosing a currency.")
                }

                Section("Organize") {
                    NavigationLink {
                        CategoryManagerView()
                    } label: {
                        Label("Categories", systemImage: "square.grid.2x2")
                    }
                }

                Section("Data") {
                    LabeledContent("Receipts", value: "\(receipts.count)")
                    LabeledContent("Products", value: "\(products.count)")
                    LabeledContent("Storage used", value: StorageUsage.formatted())
                    Label("Export & backup coming soon", systemImage: "square.and.arrow.up")
                        .foregroundStyle(.secondary)
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.versionString)
                } header: {
                    Text("About")
                } footer: {
                    Text("Receipt Vault keeps your records on this device. No account, no ads, no tracking.")
                }
            }
            .navigationTitle("Settings")
        }
    }
}

private struct PrimaryCurrencyView: View {
    @Binding var primary: String
    @Binding var secondaryStored: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        CurrencySearchList(selection: [primary], limit: 1, excluded: []) { picked in
            guard let code = picked.first else { return }
            primary = code
            // A currency can't be both primary and secondary.
            secondaryStored = Currencies.encodeSecondary(Currencies.decodeSecondary(secondaryStored).filter { $0 != code })
            dismiss()
        }
        .navigationTitle("Primary Currency")
    }
}

struct CategoryManagerView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var adding = false
    @State private var renaming: Category?
    @State private var nameText = ""

    var body: some View {
        List {
            Section("Built-in") {
                ForEach(categories.filter(\.isBuiltIn)) { category in
                    Label(category.name, systemImage: category.symbolName)
                }
            }
            Section {
                ForEach(custom) { category in
                    Button {
                        nameText = category.name
                        renaming = category
                    } label: {
                        Label(category.name, systemImage: category.symbolName)
                            .foregroundStyle(.primary)
                    }
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(custom[index]) }
                    try? context.save()
                }
            } header: {
                Text("Custom")
            } footer: {
                Text(custom.isEmpty ? "Tap + to add your own category."
                     : "Deleting a category keeps its products; they become uncategorized.")
            }
        }
        .navigationTitle("Categories")
        .toolbar {
            Button {
                nameText = ""
                adding = true
            } label: {
                Label("Add Category", systemImage: "plus")
            }
        }
        .alert("New Category", isPresented: $adding) {
            TextField("Name", text: $nameText)
            Button("Cancel", role: .cancel) {}
            Button("Add") { add() }
        }
        .alert("Rename Category", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $nameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") { rename() }
        }
    }

    private var custom: [Category] { categories.filter { !$0.isBuiltIn } }

    private func isDuplicate(_ name: String, excluding: Category? = nil) -> Bool {
        categories.contains { $0 !== excluding && $0.name.caseInsensitiveCompare(name) == .orderedSame }
    }

    private func add() {
        let name = nameText.trimmed
        guard !name.isEmpty, !isDuplicate(name) else { return }
        context.insert(Category(name: name, sortOrder: (categories.map(\.sortOrder).max() ?? 0) + 1))
        try? context.save()
    }

    private func rename() {
        let name = nameText.trimmed
        guard let category = renaming, !name.isEmpty, !isDuplicate(name, excluding: category) else { return }
        category.name = name
        try? context.save()
    }
}

enum StorageUsage {
    /// Total size of the app's data in the App Group container.
    static func formatted() -> String {
        var total: Int64 = 0
        let locations: [StorageLocation] = [.database, .receipts, .productPhotos]
        for location in locations {
            let dir = FileStore.shared.directory(location)
            guard let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else { continue }
            for case let url as URL in files {
                total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            }
        }
        return ByteCountFormatter.string(fromByteCount: total, countStyle: .file)
    }
}

extension Bundle {
    var versionString: String {
        let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let build = object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(version) (\(build))"
    }
}
