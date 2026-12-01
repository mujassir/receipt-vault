import Foundation
import SwiftData

enum Persistence {
    static let schema = Schema([
        Receipt.self,
        Product.self,
        Category.self,
        ProductPhoto.self,
        Warranty.self,
        ReturnRecord.self,
    ])

    /// Opens the SwiftData store inside the App Group container.
    static func makeContainer() throws -> ModelContainer {
        let storeURL = FileStore.shared.directory(.database).appending(path: "ReceiptVault.store")
        let configuration = ModelConfiguration(schema: schema, url: storeURL)
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

/// Deleting a receipt also deletes its document file.
enum Records {
    @MainActor
    static func delete(_ receipt: Receipt, in context: ModelContext) {
        FileStore.shared.delete(receipt.documentPath)
        context.delete(receipt)
        try? context.save()
    }
}
