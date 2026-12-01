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
    }

    var body: some Scene {
        WindowGroup {
            RootView()
        }
        .modelContainer(container)
    }
}

enum AppTab: Hashable {
    case scan, receipts, settings
}

struct RootView: View {
    @Environment(\.scenePhase) private var scenePhase
    @State private var selectedTab: AppTab = .receipts
    @State private var inboxDocument: PendingDocument?
    @State private var currentInboxURL: URL?
    @State private var showingScanner = false
    @State private var showingPhotos = false
    @State private var showingFiles = false
    @State private var scannedDocument: PendingDocument?

    var body: some View {
        TabView(selection: tabSelection) {
            // Acts as a button: opens the camera scanner and leaves the current tab selected.
            Tab("Scan", systemImage: "camera.viewfinder", value: AppTab.scan) {
                Color.clear
            }
            Tab("Receipts", systemImage: "doc.text", value: AppTab.receipts) {
                ReceiptListView()
            }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) {
                SettingsView()
            }
        }
        .onAppear(perform: openNextInboxItem)
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { openNextInboxItem() }
        }
        .modifier(ReceiptSourceModifier(showingScanner: $showingScanner, showingPhotos: $showingPhotos,
                                        showingFiles: $showingFiles) { document in
            selectedTab = .receipts
            scannedDocument = document
        })
        .sheet(item: $scannedDocument) { document in
            ReceiptEditorView(mode: .new(document))
        }
        .background {
            // Separate host so the inbox sheet doesn't collide with the scan sheet.
            Color.clear.sheet(item: $inboxDocument, onDismiss: finishInboxItem) { document in
                ReceiptEditorView(mode: .new(document))
            }
        }
    }

    /// Selecting the Scan tab opens the scanner (or Photos where there's no camera) instead of switching tabs.
    private var tabSelection: Binding<AppTab> {
        Binding {
            selectedTab
        } set: { tab in
            if tab == .scan {
                if DocumentScanner.isAvailable { showingScanner = true } else { showingPhotos = true }
            } else {
                selectedTab = tab
            }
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
