import Foundation
import SwiftData

enum DocumentKind: String, Codable {
    case image, pdf
}

/// What a receipt records. Raw values are stored; `purchase` is shown as "Other".
enum ReceiptType: String, Codable, CaseIterable, Identifiable {
    case transfer, grocery, parking, purchase

    var id: String { rawValue }

    var title: String {
        switch self {
        case .transfer: "Bank Transfer"
        case .grocery: "Grocery"
        case .parking: "Parking"
        case .purchase: "Other"
        }
    }

    var shortTitle: String {
        switch self {
        case .transfer: "Transfer"
        case .grocery: "Grocery"
        case .parking: "Parking"
        case .purchase: "Other"
        }
    }

    var symbolName: String {
        switch self {
        case .transfer: "arrow.left.arrow.right"
        case .grocery: "cart"
        case .parking: "parkingsign.circle"
        case .purchase: "doc.text"
        }
    }
}

/// Why money was transferred.
enum TransferPurpose: String, Codable, CaseIterable, Identifiable {
    case loan, service, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .loan: "Loan to friend / family"
        case .service: "Service payment"
        case .other: "Other"
        }
    }

    var shortTitle: String {
        switch self {
        case .loan: "Loan"
        case .service: "Service"
        case .other: "Other"
        }
    }

    var symbolName: String {
        switch self {
        case .loan: "person.2"
        case .service: "wrench.and.screwdriver"
        case .other: "ellipsis.circle"
        }
    }
}

// MARK: - Dormant models
// Products and categories are hidden from the UI for now. Their models stay in the schema so
// existing stores open without a migration and the feature can return later.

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
    var typeRaw: String = ReceiptType.purchase.rawValue
    /// Transfer receipts: who was paid. `merchant` mirrors it so lists and search treat both types alike.
    var beneficiary: String = ""
    /// Transfer receipts: the bank or wallet used (e.g. Al Rajhi, STC Pay).
    var bank: String = ""
    /// Transfer receipts: last 4 digits of the IBAN/account only — never the full number.
    var accountHint: String = ""
    /// Transfer receipts: loan / service / other. Empty for non-transfers.
    var purposeRaw: String = ""
    /// Loans: whether the money has come back, and when.
    var isRepaid: Bool = false
    var repaidDate: Date?
    /// Parking receipts: vehicle plate number. Location/operator is kept in `merchant`.
    var plate: String = ""
    /// Photos library asset this receipt was imported from, so library scans skip it next time.
    var sourceAssetID: String = ""
    @Relationship(deleteRule: .nullify, inverse: \Product.receipt)
    var products: [Product]? = []

    init(documentPath: String, documentKind: DocumentKind, currency: String) {
        self.documentPath = documentPath
        self.documentKindRaw = documentKind.rawValue
        self.currency = currency
    }

    var documentKind: DocumentKind { DocumentKind(rawValue: documentKindRaw) ?? .image }

    var type: ReceiptType {
        get { ReceiptType(rawValue: typeRaw) ?? .purchase }
        set { typeRaw = newValue.rawValue }
    }

    var purpose: TransferPurpose? {
        get { TransferPurpose(rawValue: purposeRaw) }
        set { purposeRaw = newValue?.rawValue ?? "" }
    }

    /// A loan that hasn't been paid back yet.
    var isOutstandingLoan: Bool { type == .transfer && purpose == .loan && !isRepaid }

    var displayTitle: String {
        if !merchant.isEmpty { return merchant }
        switch type {
        case .transfer: return "Untitled transfer"
        case .parking: return "Parking"
        case .grocery: return "Groceries"
        case .purchase: return "Untitled receipt"
        }
    }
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
