import Foundation

/// The App Group shared container that holds all persistent data (spec: "Storage: App Group container").
enum AppGroup {
    static let identifier: String =
        Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
        ?? "group.com.mujassir.receiptvault"

    /// Root of all persistent data. Falls back to the app's own sandbox only when the
    /// App Group entitlement is missing (e.g. an unsigned simulator build).
    static let rootURL: URL = {
        if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) {
            return url
        }
        return URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }()
}

/// Fixed folders inside the container. Paths stored in the database are relative to the container root.
enum StorageLocation: CaseIterable {
    case database, receipts, productPhotos, thumbnails, inbox

    var relativePath: String {
        switch self {
        case .database: "Library/Application Support/Database"
        case .receipts: "Library/Application Support/Receipts"
        case .productPhotos: "Library/Application Support/ProductPhotos"
        case .thumbnails: "Library/Caches/Thumbnails"
        case .inbox: "Inbox"
        }
    }
}
