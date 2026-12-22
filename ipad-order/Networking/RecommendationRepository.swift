import Foundation

protocol RecommendationRepositoryProtocol {
    func suggestions(_ request: RecommendationRequest) async throws -> RecommendationResponse
    func copy(_ request: RecommendationCopyRequest) async throws -> RecommendationCopyResponse
    func bestSellers(limit: Int) async throws -> BestSellerResponse
}

struct RecommendationRepository: RecommendationRepositoryProtocol {
    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func suggestions(_ request: RecommendationRequest) async throws -> RecommendationResponse {
        try await client.recommendations(request)
    }

    func copy(_ request: RecommendationCopyRequest) async throws -> RecommendationCopyResponse {
        try await client.recommendationCopy(request)
    }

    func bestSellers(limit: Int) async throws -> BestSellerResponse {
        try await client.bestSellers(limit: limit)
    }
}
