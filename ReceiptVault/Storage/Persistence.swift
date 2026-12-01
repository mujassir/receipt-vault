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

    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Category>())) ?? 0
        guard count == 0 else { return }
        for (index, name) in Category.builtInNames.enumerated() {
            context.insert(Category(name: name, isBuiltIn: true, sortOrder: index))
        }
        try? context.save()
    }
}

/// Deletion rules: deleting a receipt keeps its products (link is cleared);
/// deleting a product removes its photos, warranties and return records. Files go with their records.
enum Records {
    @MainActor
    static func delete(_ receipt: Receipt, in context: ModelContext) {
        FileStore.shared.delete(receipt.documentPath)
        context.delete(receipt)
        try? context.save()
    }

    @MainActor
    static func delete(_ product: Product, in context: ModelContext) {
        for photo in product.photos ?? [] { FileStore.shared.delete(photo.path) }
        for warranty in product.warranties ?? [] { FileStore.shared.delete(warranty.documentPath) }
        context.delete(product)
        try? context.save()
    }
}
