import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(Currencies.defaultKey) private var primaryCurrency = Currencies.defaultCode
    @AppStorage(Currencies.secondaryKey) private var secondaryStored = ""
    @Query private var receipts: [Receipt]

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


                Section("Data") {
                    LabeledContent("Receipts", value: "\(receipts.count)")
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

enum StorageUsage {
    /// Total size of the app's data in the App Group container.
    static func formatted() -> String {
        var total: Int64 = 0
        let locations: [StorageLocation] = [.database, .receipts]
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
