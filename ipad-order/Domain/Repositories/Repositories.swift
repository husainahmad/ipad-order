import Foundation

protocol AuthRepository {
    func login(username: String, password: String) async throws -> AuthResponse
    func getUser(username: String) async throws -> User
}

protocol DeviceRepository {
    func deviceConfiguration(address: String) async throws -> DeviceConfiguration
}

protocol MenuRepositoryProtocol {
    func getCategories() async throws -> [Category]
    func getProductsPage(categoryId: Int, beforeId: Int?, limit: Int) async throws -> ProductPageResponse
    func getCustomizations(productId: Int) async throws -> [ProductCustomization]
}

extension MenuRepositoryProtocol {
    func getProductsPage(categoryId: Int) async throws -> ProductPageResponse {
        try await getProductsPage(categoryId: categoryId, beforeId: nil, limit: 50)
    }

    func getProductsPage(categoryId: Int, beforeId: Int?) async throws -> ProductPageResponse {
        try await getProductsPage(categoryId: categoryId, beforeId: beforeId, limit: 50)
    }
}

protocol OrderRepository {
    func dailyOrdersPage(limit: Int, beforeId: Int?) async throws -> OrderPageResponse
    func confirmOrder(_ request: OrderRequest, idempotencyKey: String?) async throws -> Order
    func payOrder(_ request: PaymentRequest) async throws -> Order
    func voidOrder(_ orderId: Int) async throws
    func settlement(start: String, end: String) async throws -> Settlement
}

protocol CustomerRepository {
    func searchCustomers(_ search: String, page: Int, size: Int) async throws -> CustomerPage
    func createCustomer(_ request: CreateCustomerRequest) async throws -> Customer
}

protocol ReportRepository {
    func salesReport(start: String, end: String) async throws -> [SalesReportRow]
    func dailyReport(start: String, end: String) async throws -> [DailyReportRow]
    func orderVolume(start: String, end: String) async throws -> OrderVolume
    func settlement(start: String, end: String) async throws -> Settlement
}
