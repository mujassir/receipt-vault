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

enum AppTab: Hashable {
    case receipts, products, settings
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .receipts
    @State private var inboxDocument: PendingDocument?
    @State private var currentInboxURL: URL?

    var body: some View {
        TabView(selection: $selectedTab) {
            Tab("Receipts", systemImage: "doc.text", value: AppTab.receipts) {
                ReceiptListView()
            }
            Tab("Products", systemImage: "shippingbox", value: AppTab.products) {
                ProductListView()
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView()
            }
        }
        .onAppear(perform: openNextInboxItem)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { openNextInboxItem() }
        }
        .sheet(item: $inboxDocument, onDismiss: finishInboxItem) { document in
            ReceiptEditorView(mode: .new(document))
        }
    }

    /// Files shared through the Share Sheet wait in the App Group inbox; review them one at a time.
    private func openNextInboxItem() {
        guard inboxDocument == nil, let url = Inbox.nextFile() else { return }
        do {
            var document = try PendingDocument.fromFile(url)
            document.inboxURL = url
            currentInboxURL = url
            selectedTab = .receipts
            inboxDocument = document
        } catch {
            try? FileManager.default.removeItem(at: url)
            openNextInboxItem()
        }
    }

    /// Saved receipts were copied into Receipts/; cancelled ones are discarded. Either way the inbox copy goes.
    private func finishInboxItem() {
        if let url = currentInboxURL { try? FileManager.default.removeItem(at: url) }
        currentInboxURL = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { openNextInboxItem() }
    }
}

enum Inbox {
    static func nextFile() -> URL? {
        let dir = FileStore.shared.directory(.inbox)
        let files = (try? FileManager.default.contentsOfDirectory(
            at: dir, includingPropertiesForKeys: [.creationDateKey], options: [.skipsHiddenFiles])) ?? []
        return files.min { a, b in
            let da = (try? a.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let db = (try? b.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            return da < db
        }
    }
}
