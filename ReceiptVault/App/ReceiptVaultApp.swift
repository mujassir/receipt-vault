import SwiftData
import SwiftUI

@main
struct ReceiptVaultApp: App {
    let container: ModelContainer

    init() {
        do {
            container = try Persistence.makeContainer()
        } catch {
            fatalError("Could not open the Receipt Vault store: \(error)")
        }
        Persistence.seedIfNeeded(container.mainContext)
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    var body: some View {
        TabView {
            Tab("Receipts", systemImage: "doc.text") {
                ReceiptListView()
            }
            Tab("Products", systemImage: "shippingbox") {
                ProductListView()
            }
            Tab("Settings", systemImage: "gearshape") {
                SettingsView()
            }
        }
    }
}
