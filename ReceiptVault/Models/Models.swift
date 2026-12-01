import Foundation
import SwiftData

enum DocumentKind: String, Codable {
    case image, pdf
}

@Model
final class Category {
    var id: UUID = UUID()
    var name: String = ""
    var isBuiltIn: Bool = false
    var sortOrder: Int = 0
    @Relationship(deleteRule: .nullify, inverse: \Product.category)
    var products: [Product]? = []

    init(name: String, isBuiltIn: Bool = false, sortOrder: Int = 0) {
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
    }

    static let builtInNames = [
        "Electronics", "Mobile Phones", "Computers & Accessories", "Home Appliances",
        "Kitchen Appliances", "Furniture", "Clothing", "Watches & Accessories",
        "Vehicles & Automotive", "Tools & Equipment", "Other",
    ]

    var symbolName: String {
        switch name {
        case "Electronics": "tv"
        case "Mobile Phones": "iphone"
        case "Computers & Accessories": "laptopcomputer"
        case "Home Appliances": "washer"
        case "Kitchen Appliances": "refrigerator"
        case "Furniture": "sofa"
        case "Clothing": "tshirt"
        case "Watches & Accessories": "applewatch"
        case "Vehicles & Automotive": "car"
        case "Tools & Equipment": "wrench.and.screwdriver"
        default: "shippingbox"
        }
    }
}

@Model
final class Receipt {
    var id: UUID = UUID()
    var merchant: String = ""
    var purchaseDate: Date?
    var amount: Decimal?
    var currency: String = "SAR"
    var tax: Decimal?
    var reference: String = ""
    var documentPath: String = ""
    var documentKindRaw: String = DocumentKind.image.rawValue
    var ocrText: String = ""
    var notes: String = ""
    var tags: [String] = []
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    @Relationship(deleteRule: .nullify, inverse: \Product.receipt)
    var products: [Product]? = []

    init(documentPath: String, documentKind: DocumentKind, currency: String) {
        self.documentPath = documentPath
        self.documentKindRaw = documentKind.rawValue
        self.currency = currency
    }

    var documentKind: DocumentKind { DocumentKind(rawValue: documentKindRaw) ?? .image }

    var displayTitle: String { merchant.isEmpty ? "Untitled receipt" : merchant }
}

@Model
final class Product {
    var id: UUID = UUID()
    var name: String = ""
    var brand: String = ""
    var model: String = ""
    var serial: String = ""
    var category: Category?
    var price: Decimal?
    var currency: String = "SAR"
    var purchaseDate: Date?
    var merchant: String = ""
    var receipt: Receipt?
    var notes: String = ""
    var createdAt: Date = Date()
    var updatedAt: Date = Date()
    @Relationship(deleteRule: .cascade, inverse: \ProductPhoto.product)
    var photos: [ProductPhoto]? = []
    @Relationship(deleteRule: .cascade, inverse: \Warranty.product)
    var warranties: [Warranty]? = []
    @Relationship(deleteRule: .cascade, inverse: \ReturnRecord.product)
    var returns: [ReturnRecord]? = []

    init(name: String, currency: String) {
        self.name = name
        self.currency = currency
    }

    var sortedPhotos: [ProductPhoto] {
        (photos ?? []).sorted { $0.createdAt < $1.createdAt }
    }

    var subtitle: String {
        [brand, model].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

@Model
final class ProductPhoto {
    var id: UUID = UUID()
    var path: String = ""
    var createdAt: Date = Date()
    var product: Product?

    init(path: String) {
        self.path = path
    }
}

/// UI arrives in a later milestone; the model exists now so the schema is stable.
@Model
final class Warranty {
    var id: UUID = UUID()
    var provider: String = ""
    var startDate: Date?
    /// Nil for lifetime warranties.
    var endDate: Date?
    var isLifetime: Bool = false
    var durationMonths: Int?
    var reference: String = ""
    var documentPath: String?
    var notes: String = ""
    var product: Product?

    init() {}
}

/// UI arrives in a later milestone; the model exists now so the schema is stable.
@Model
final class ReturnRecord {
    var id: UUID = UUID()
    var eligibleFrom: Date?
    var returnDeadline: Date?
    var exchangeDeadline: Date?
    /// Only user-set outcomes are stored (returned/exchanged/refunded); date-based status is computed.
    var outcomeRaw: String?
    var refundAmount: Decimal?
    var notes: String = ""
    var product: Product?

    init() {}
}
