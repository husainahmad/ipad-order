import Foundation

struct MenuRepository: MenuRepositoryProtocol {

    private let client: APIClient

    init(client: APIClient = .shared) {
        self.client = client
    }

    func getCategories() async throws -> [Category] {
        if let cached = JsonCache.readCategories() {
            return cached
        }
        let data = try await client.categories()
        JsonCache.writeCategories(data)
        return data
    }

    func getProducts(categoryId: Int) async throws -> [Product] {
        if let cached = JsonCache.readProducts(categoryId: categoryId) {
            return cached
        }
        let data = try await client.productsByCategory(categoryId)
        JsonCache.writeProducts(categoryId: categoryId, products: data)
        return data
    }

    /// One cursor page of a category's products. Pages are not cached individually;
    /// only the first page is written to the cache so a cold start still has content.
    func getProductsPage(categoryId: Int, beforeId: Int? = nil,
                         limit: Int = 50) async throws -> ProductPageResponse {
        let page = try await client.productsByCategoryPage(categoryId,
                                                           limit: limit,
                                                           beforeId: beforeId)
        if beforeId == nil {
            JsonCache.writeProducts(categoryId: categoryId, products: page.products)
        }
        return page
    }

    func getCustomizations(productId: Int) async throws -> [ProductCustomization] {
        try await client.productCustomizations(productId)
    }

    func clearCache() {
        JsonCache.clear()
    }
}
