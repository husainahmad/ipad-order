import Foundation
@testable import ipad_order

struct TestRecommendationRepository: RecommendationRepositoryProtocol {
    func suggestions(_ request: RecommendationRequest) async throws -> RecommendationResponse {
        RecommendationResponse(suggestions: [])
    }

    func copy(_ request: RecommendationCopyRequest) async throws -> RecommendationCopyResponse {
        RecommendationCopyResponse(copies: [])
    }

    func bestSellers(limit: Int) async throws -> BestSellerResponse {
        BestSellerResponse(window: "7D", computedAt: nil, products: [])
    }
}
