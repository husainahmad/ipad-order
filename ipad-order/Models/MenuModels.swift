import Foundation

struct Category: Codable, Identifiable, Hashable {
    let id: Int
    let name: String?
}

struct TierPrice: Codable, Hashable {
    let price: Double?
}

struct Sku: Codable, Identifiable, Hashable {
    let id: Int
    let name: String?
    let tierPrice: TierPrice?
    let trackInventory: Bool? = nil
    let availableQuantity: Double? = nil
    let outOfStock: Bool? = nil
    let orderable: Bool? = nil
    let backorderAllowed: Bool? = nil

    var price: Double { tierPrice?.price ?? 0 }

    /// Older responses omit the inventory fields; those items are always sellable.
    var isOrderable: Bool { orderable ?? !(outOfStock ?? false) }
}

struct ProductImage: Codable, Hashable {
    let id: Int?
    let fileName: String?
    let url: String?
    let mimeType: String?

    /// The hosted image location. The menu service uploads to ImgBB and stores the
    /// returned link, so the app never receives image bytes — only this URL.
    var urlValue: String { url ?? "" }
}

struct Product: Codable, Identifiable, Hashable {
    let id: Int
    let name: String?
    let categoryId: Int?
    let skus: [Sku]?
    let productImage: ProductImage?
    let outOfStock: Bool? = nil
    let orderable: Bool? = nil
    /// Product sell type as the catalogue sends it, "SIMPLE" or "COMBO".
    var type: String? = nil
    /// Combo group definitions for COMBO products; absent on simple products.
    var comboGroups: [ProductComboGroup]? = nil

    var nameValue: String { name ?? "" }

    /// Whether this product is a combo bundle requiring component selections.
    var isCombo: Bool {
        if let type, !type.isEmpty { return type.uppercased() == "COMBO" }
        return !(comboGroups ?? []).isEmpty
    }

    /// Product-level availability wins; when absent, fall back to its SKUs.
    var isOrderable: Bool {
        if let orderable { return orderable }
        if outOfStock == true { return false }
        let live = (skus ?? []).filter { $0.isOrderable }
        return live.isEmpty ? false : true
    }
}

/// One page of products plus the cursor for the next one. Paging is on a product id
/// rather than an offset, so an insert between requests cannot repeat a row.
struct ProductPageResponse: Decodable {
    let products: [Product]
    let nextCursor: Int?
    let hasMore: Bool?
}
