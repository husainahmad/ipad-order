import Foundation

/// One cart line sent to the recommendation engine.
struct RecommendationItem: Encodable {
    let productId: Int
    let categoryId: Int?
    let skuId: Int
    let quantity: Int
}

struct RecommendationRequest: Encodable {
    let customerId: Int?
    let orderType: String?
    let language: String
    let limit: Int
    let items: [RecommendationItem]
}

struct RecommendationResponse: Decodable {
    let suggestions: [UpsellSuggestion]
}

/// A display-only suggestion. Price is informational; checkout re-prices it.
struct UpsellSuggestion: Decodable, Identifiable, Hashable {
    let productId: Int
    let skuId: Int
    let categoryId: Int?
    let name: String
    let skuName: String?
    let imageUrl: String?
    let price: Double
    let reason: String
    let score: Double
    let requiresCustomization: Bool
    var copy: String?

    var id: Int { productId }

    var fallbackCopy: String {
        switch reason {
        case "FREQUENTLY_BOUGHT_WITH": return L10n.t("Frequently bought with this order")
        case "CUSTOMER_FAVORITE": return L10n.t("A favourite of this customer")
        default: return L10n.t("Popular today")
        }
    }

    var displayCopy: String { copy ?? fallbackCopy }
}

struct RecommendationCopyRequest: Encodable {
    let language: String
    let cartNames: [String]
    let maxCharacters: Int
    let candidates: [Candidate]

    struct Candidate: Encodable {
        let productId: Int
        let name: String
        let reason: String
    }
}

struct RecommendationCopyResponse: Decodable {
    let copies: [Copy]

    struct Copy: Decodable {
        let productId: Int
        let copy: String
    }
}

struct BestSellerResponse: Decodable {
    let window: String?
    let computedAt: String?
    let products: [BestSellerProduct]
}

struct BestSellerProduct: Decodable {
    let productId: Int
    let units: Int
    let revenue: Double?
}
