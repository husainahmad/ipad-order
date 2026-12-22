import Foundation

enum ApiError: LocalizedError {
    case invalidResponse
    case http(Int)
    /// A rejection that came with a human-readable explanation, e.g. the customer
    /// service's `DUPLICATE_CUSTOMER`. Prefer this over `http` whenever the body
    /// carries a message, so the teller sees "Phone already registered" rather
    /// than "HTTP 409".
    case server(code: String?, message: String)
    case network(String)
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .invalidResponse: return "Invalid server response"
        case .http(let code): return "HTTP \(code)"
        case .server(_, let message): return message
        case .network(let message): return "Network error: \(message)"
        case .notAuthenticated: return "Not authenticated"
        }
    }
}

final class APIClient {

    static let shared = APIClient()

    private let session: URLSession
    private let tokenStore: TokenStoring
    private let config: AppConfiguring
    private let refreshGate = RefreshGate()

    init(session: URLSession? = nil,
         tokenStore: TokenStoring = DefaultTokenStore(),
         config: AppConfiguring = DefaultAppConfig()) {
        if let session {
            self.session = session
        } else {
            let sessionConfiguration = URLSessionConfiguration.default
            sessionConfiguration.timeoutIntervalForRequest = 30
            sessionConfiguration.timeoutIntervalForResource = 60
            self.session = URLSession(configuration: sessionConfiguration)
        }
        self.tokenStore = tokenStore
        self.config = config
    }

    // MARK: - Auth

    func login(username: String, password: String) async throws -> AuthResponse {
        let body = try JSONEncoder().encode(LoginRequest(username: username, password: password))
        return try await send(method: "POST",
                              base: config.baseURL,
                              path: "api/v1/auth/login",
                              body: body,
                              authenticated: false)
    }

    func deviceConfiguration(address: String) async throws -> DeviceConfiguration {
        let query = [URLQueryItem(name: "address", value: address)]
        let response: ApiResponse<DeviceConfiguration> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/devices/configuration", query: query)
        guard let configuration = response.data else { throw ApiError.invalidResponse }
        return configuration
    }

    // MARK: - Menu

    func categories() async throws -> [Category] {
        let response: ApiResponse<[Category]> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/category/tier")
        return response.data ?? []
    }

    func productsByCategory(_ categoryId: Int) async throws -> [Product] {
        let response: ApiResponse<[Product]> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/product/category/\(categoryId)/price")
        return response.data ?? []
    }

    /// One cursor page of a category's products with the operator's tier pricing.
    ///
    /// `beforeId` is the cursor the previous page returned. Paging on an id rather than
    /// an offset means a product inserted between two requests cannot make the next page
    /// repeat a row the cashier has already seen.
    func productsByCategoryPage(_ categoryId: Int, limit: Int = 50,
                                beforeId: Int? = nil) async throws -> ProductPageResponse {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let beforeId {
            query.append(URLQueryItem(name: "beforeId", value: String(beforeId)))
        }
        let response: ApiResponse<ProductPageResponse> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/product/category/\(categoryId)/price/page", query: query)
        guard let page = response.data else { throw ApiError.invalidResponse }
        return page
    }

    func getUser(username: String) async throws -> User {
        let response: ApiResponse<User> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/user/\(username)")
        guard let user = response.data else {
            throw ApiError.invalidResponse
        }
        return user
    }

    func productCustomizations(_ productId: Int) async throws -> [ProductCustomization] {
        let response: ApiResponse<[ProductCustomization]> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/product/\(productId)/customization")
        return response.data ?? []
    }

    func bestSellers(limit: Int = 20) async throws -> BestSellerResponse {
        let query = [URLQueryItem(name: "limit", value: String(limit))]
        let response: ApiResponse<BestSellerResponse> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/best-sellers", query: query)
        guard let data = response.data else { throw ApiError.invalidResponse }
        return data
    }

    // MARK: - Recommendations

    func recommendations(_ request: RecommendationRequest) async throws -> RecommendationResponse {
        let body = try JSONEncoder().encode(request)
        let response: ApiResponse<RecommendationResponse> = try await send(
            method: "POST", base: config.baseURL,
            path: "api/v1/recommendations", body: body)
        guard let data = response.data else { throw ApiError.invalidResponse }
        return data
    }

    func recommendationCopy(_ request: RecommendationCopyRequest) async throws -> RecommendationCopyResponse {
        let body = try JSONEncoder().encode(request)
        return try await send(
            method: "POST", base: config.baseURL,
            path: "api/v1/ai/recommendation-copy", body: body)
    }

    // MARK: - Customers

    /// Searches customers by free text. The service matches name, phone and email, so
    /// a phone number typed at the till finds the customer without a dedicated
    /// phone-only endpoint.
    func searchCustomers(_ search: String, page: Int = 0, size: Int = 20) async throws -> CustomerPage {
        let query = [
            URLQueryItem(name: "search", value: search),
            URLQueryItem(name: "page", value: String(page)),
            URLQueryItem(name: "size", value: String(size))
        ]
        return try await send(method: "GET", base: config.baseURL,
                              path: "api/v1/customers", query: query)
    }

    func createCustomer(_ request: CreateCustomerRequest) async throws -> Customer {
        let body = try JSONEncoder().encode(request)
        return try await send(method: "POST", base: config.baseURL,
                              path: "api/v1/customers", body: body)
    }

    // MARK: - Orders

    func dailyOrders() async throws -> [Order] {
        let response: ApiResponse<[Order]> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/order")
        return response.data ?? []
    }

    /// One page of today's orders, newest first.
    ///
    /// `beforeId` is the cursor the previous page returned. Paging on an id rather than an
    /// offset means a sale confirmed between two requests cannot make the next page repeat
    /// a row the cashier has already seen.
    func dailyOrdersPage(limit: Int = 50, beforeId: Int? = nil) async throws -> OrderPageResponse {
        var query = [URLQueryItem(name: "limit", value: String(limit))]
        if let beforeId {
            query.append(URLQueryItem(name: "beforeId", value: String(beforeId)))
        }
        let response: ApiResponse<OrderPageResponse> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/order/page", query: query)
        guard let page = response.data else { throw ApiError.invalidResponse }
        return page
    }

    func confirmOrder(_ request: OrderRequest, idempotencyKey: String? = nil) async throws -> Order {
        let body = try JSONEncoder().encode(request)
        let headers = idempotencyKey.map { ["Idempotency-Key": $0] }
        let response: ApiResponse<Order> = try await send(
            method: "POST", base: config.baseURL, path: "api/v1/order",
            body: body, headers: headers)
        guard let order = response.data else {
            throw ApiError.invalidResponse
        }
        return order
    }

    func appendOrderItems(_ request: OrderItemsRequest) async throws -> Order {
        let body = try JSONEncoder().encode(request)
        let response: ApiResponse<Order> = try await send(
            method: "POST", base: config.baseURL, path: "api/v1/order/items", body: body)
        guard let order = response.data else {
            throw ApiError.invalidResponse
        }
        return order
    }

    func payOrder(_ request: PaymentRequest) async throws -> Order {
        let body = try JSONEncoder().encode(request)
        let response: ApiResponse<Order> = try await send(
            method: "PUT", base: config.baseURL, path: "api/v1/order", body: body)
        guard let order = response.data else {
            throw ApiError.invalidResponse
        }
        return order
    }

    func voidOrder(_ orderId: Int) async throws {
        let _: ApiResponse<EmptyData> = try await send(
            method: "PUT", base: config.baseURL, path: "api/v1/order/\(orderId)/void")
    }

    // MARK: - Tables

    func floors(storeId: Int) async throws -> [DiningFloor] {
        let response: ApiResponse<[DiningFloor]> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/floor/store/\(storeId)")
        return response.data ?? []
    }

    func tables(storeId: Int) async throws -> [DiningTable] {
        let response: ApiResponse<[DiningTable]> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/table/store/\(storeId)")
        return response.data ?? []
    }

    func table(id: Int) async throws -> DiningTable {
        let response: ApiResponse<DiningTable> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/table/\(id)")
        guard let table = response.data else { throw ApiError.invalidResponse }
        return table
    }

    func updateTableStatus(id: Int, status: String,
                           guestCount: Int? = nil, reason: String? = nil) async throws -> DiningTable {
        let body = try JSONEncoder().encode(
            TableStatusRequest(status: status, guestCount: guestCount, reason: reason))
        let response: ApiResponse<DiningTable> = try await send(
            method: "POST", base: config.baseURL, path: "api/v1/table/\(id)/status", body: body)
        guard let table = response.data else { throw ApiError.invalidResponse }
        return table
    }

    func updateTableLayouts(_ layouts: [TableLayoutRequest]) async throws {
        let body = try JSONEncoder().encode(layouts)
        let _: ApiResponse<Int> = try await send(
            method: "PUT", base: config.baseURL, path: "api/v1/table/layout", body: body)
    }

    // MARK: - Table orders

    func tableOrders(tableNumber: String) async throws -> TableOrdersResponse {
        let response: ApiResponse<TableOrdersResponse> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/order/table/\(tableNumber)")
        guard let data = response.data else { throw ApiError.invalidResponse }
        return data
    }

    func payTableOrders(_ request: TablePaymentRequest) async throws -> [Order] {
        let body = try JSONEncoder().encode(request)
        let response: ApiResponse<[Order]> = try await send(
            method: "PUT", base: config.baseURL, path: "api/v1/order/table/pay", body: body)
        return response.data ?? []
    }

    func applyTableDiscount(_ request: TableDiscountRequest) async throws -> [Order] {
        let body = try JSONEncoder().encode(request)
        let response: ApiResponse<[Order]> = try await send(
            method: "POST", base: config.baseURL, path: "api/v1/order/table/discount", body: body)
        return response.data ?? []
    }

    func mergeTables(sourceTableNumber: String, targetTableNumber: String) async throws -> TableMergeGroup {
        let body = try JSONEncoder().encode(
            TableMergeRequest(sourceTableNumber: sourceTableNumber, targetTableNumber: targetTableNumber))
        let response: ApiResponse<TableMergeGroup> = try await send(
            method: "POST", base: config.baseURL, path: "api/v1/order/table/merge", body: body)
        guard let data = response.data else { throw ApiError.invalidResponse }
        return data
    }

    func unmergeTable(tableNumber: String) async throws -> TableMergeGroup {
        let body = try JSONEncoder().encode(TableUnmergeRequest(tableNumber: tableNumber))
        let response: ApiResponse<TableMergeGroup> = try await send(
            method: "POST", base: config.baseURL, path: "api/v1/order/table/unmerge", body: body)
        guard let data = response.data else { throw ApiError.invalidResponse }
        return data
    }

    func mergeGroups() async throws -> [TableMergeGroup] {
        let response: ApiResponse<[TableMergeGroup]> = try await send(
            method: "GET", base: config.baseURL, path: "api/v1/order/table/merges")
        return response.data ?? []
    }

    // MARK: - Reports

    func settlement(start: String, end: String) async throws -> Settlement {
        let query = [URLQueryItem(name: "start", value: start), URLQueryItem(name: "end", value: end)]
        let response: ApiResponse<Settlement> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/reports/settlement", query: query)
        guard let data = response.data else {
            throw ApiError.invalidResponse
        }
        return data
    }

    func salesReport(start: String, end: String) async throws -> [SalesReportRow] {
        let query = [URLQueryItem(name: "start", value: start), URLQueryItem(name: "end", value: end)]
        let response: ApiResponse<[SalesReportRow]> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/reports/sales", query: query)
        return response.data ?? []
    }

    func dailyReport(start: String, end: String) async throws -> [DailyReportRow] {
        let query = [URLQueryItem(name: "start", value: start), URLQueryItem(name: "end", value: end)]
        let response: ApiResponse<[DailyReportRow]> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/reports/daily", query: query)
        return response.data ?? []
    }

    func orderVolume(start: String, end: String) async throws -> OrderVolume {
        let query = [URLQueryItem(name: "start", value: start), URLQueryItem(name: "end", value: end)]
        let response: ApiResponse<OrderVolume> = try await send(
            method: "GET", base: config.baseURL,
            path: "api/v1/reports/order-volume", query: query)
        guard let data = response.data else {
            throw ApiError.invalidResponse
        }
        return data
    }

    // MARK: - Core request

    func reset() {}

    private func send<T: Decodable>(method: String,
                                    base: String,
                                    path: String,
                                    body: Data? = nil,
                                    query: [URLQueryItem]? = nil,
                                    headers: [String: String]? = nil,
                                    authenticated: Bool = true,
                                    mayRefresh: Bool = true) async throws -> T {
        var components = URLComponents(string: base + path)
        if let query = query {
            components?.queryItems = query
        }
        guard let url = components?.url else {
            throw ApiError.invalidResponse
        }

        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body = body {
            request.httpBody = body
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        if let headers = headers {
            for (key, value) in headers {
                request.setValue(value, forHTTPHeaderField: key)
            }
        }
        if authenticated, !tokenStore.accessToken.isEmpty {
            request.setValue("Bearer \(tokenStore.accessToken)", forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw ApiError.invalidResponse
        }

        // Only 401 means the access token is stale; 403 is a genuine permission
        // failure and refreshing would not help. Treating 403 as an auth failure
        // used to sign the cashier out and discard the in-progress order.
        if http.statusCode == 401, authenticated {
            guard mayRefresh else {
                // The refreshed token was rejected too: this is a real sign-out.
                tokenStore.clearTokens()
                NotificationCenter.default.post(name: .didReceiveNotAuthenticated, object: nil)
                throw ApiError.notAuthenticated
            }
            switch await refreshGate.perform({ await self.refreshAccessToken() }) {
            case .success:
                return try await send(method: method, base: base, path: path,
                                      body: body, query: query, headers: headers,
                                      authenticated: authenticated, mayRefresh: false)
            case .rejected:
                // The refresh token itself is invalid/expired — the only case that
                // should end the session.
                tokenStore.clearTokens()
                NotificationCenter.default.post(name: .didReceiveNotAuthenticated, object: nil)
                throw ApiError.notAuthenticated
            case .transient:
                // Network blip / server hiccup: keep the session and the cart, let
                // the caller retry later instead of forcing a login.
                throw ApiError.network("Could not refresh the session")
            }
        }

        guard (200..<300).contains(http.statusCode) else {
            // The services answer failures with a stable error envelope. Surfacing
            // its message is the difference between "Phone already registered" and
            // an opaque status code at the counter.
            if let message = Self.errorMessage(from: data), !message.isEmpty {
                throw ApiError.server(code: Self.errorCode(from: data), message: message)
            }
            throw ApiError.http(http.statusCode)
        }

        return try JSONDecoder().decode(T.self, from: data)
    }

    private static func errorMessage(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let message = object["message"] as? String, !message.isEmpty {
            return message
        }
        if let error = object["error"] as? String, !error.isEmpty {
            return error
        }
        if let errors = object["error"] as? [String], !errors.isEmpty {
            return errors.joined(separator: "\n")
        }
        if let errors = object["errors"] as? [String], !errors.isEmpty {
            return errors.joined(separator: "\n")
        }
        return nil
    }

    private static func errorCode(from data: Data) -> String? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let code = object["code"] as? String {
            return code
        }
        if let code = object["code"] as? Int {
            return String(code)
        }
        if let status = object["httpStatus"] as? Int {
            return String(status)
        }
        return nil
    }

    /// Refreshes the access token and reports *why* it failed. The distinction
    /// matters: only an explicit rejection from the auth service should log the
    /// cashier out. A timeout or 5xx must leave the session (and the cart) intact.
    private func refreshAccessToken() async -> RefreshOutcome {
        let refresh = tokenStore.refreshToken
        guard !refresh.isEmpty else { return .rejected }
        let url = URL(string: config.baseURL + "api/v1/auth/refresh-token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = Data(refresh.utf8)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            // Offline / timeout / DNS: retryable, do not clear tokens.
            return .transient
        }

        guard let http = response as? HTTPURLResponse else { return .transient }
        if http.statusCode == 408 || http.statusCode == 429 { return .transient }
        if (400..<500).contains(http.statusCode) { return .rejected }
        guard (200..<300).contains(http.statusCode) else { return .transient }

        guard let auth = try? JSONDecoder().decode(AuthResponse.self, from: data),
              !auth.accessTokenValue.isEmpty else {
            // A malformed success response is a server problem, not a dead session.
            return .transient
        }
        tokenStore.setTokens(access: auth.accessTokenValue,
                             refresh: auth.refreshTokenValue.isEmpty ? refresh : auth.refreshTokenValue)
        return .success
    }
}

enum RefreshOutcome {
    case success
    case rejected
    case transient
}

/// Coalesces concurrent refreshes into one request. Every caller receives the
/// actual outcome; the previous version returned `true` to waiters without
/// knowing whether the refresh had succeeded.
private actor RefreshGate {
    private var inFlight: Task<RefreshOutcome, Never>?

    func perform(_ op: @escaping () async -> RefreshOutcome) async -> RefreshOutcome {
        if let inFlight { return await inFlight.value }
        let task = Task { await op() }
        inFlight = task
        let result = await task.value
        inFlight = nil
        return result
    }
}

struct EmptyData: Decodable {}

