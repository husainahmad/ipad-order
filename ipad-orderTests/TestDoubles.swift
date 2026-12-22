import Foundation
@testable import ipad_order

final class InMemoryOrderDraftStore: OrderDraftStoring {
    var drafts: [String: [PersistedOrderTab]] = [:]
    var loadError: Error?
    var saveError: Error?

    func load(for username: String) throws -> [PersistedOrderTab] {
        if let loadError { throw loadError }
        return drafts[username] ?? []
    }

    func save(_ drafts: [PersistedOrderTab], for username: String) throws {
        if let saveError { throw saveError }
        self.drafts[username] = drafts
    }
}

enum DraftTestError: Error {
    case unreadable
    case unwritable
}

enum StubError: Error {
    case failed
}

struct StubOrderRepository: OrderRepository {
    func dailyOrdersPage(limit: Int, beforeId: Int?) async throws -> OrderPageResponse {
        throw StubError.failed
    }

    func confirmOrder(_ request: OrderRequest, idempotencyKey: String?) async throws -> Order {
        throw StubError.failed
    }

    func appendOrderItems(_ request: OrderItemsRequest) async throws -> Order {
        throw StubError.failed
    }

    func payOrder(_ request: PaymentRequest) async throws -> Order {
        throw StubError.failed
    }

    func voidOrder(_ orderId: Int) async throws {
        throw StubError.failed
    }

    func settlement(start: String, end: String) async throws -> Settlement {
        throw StubError.failed
    }

    func tableOrders(tableNumber: String) async throws -> TableOrdersResponse {
        throw StubError.failed
    }

    func payTableOrders(_ request: TablePaymentRequest) async throws -> [Order] {
        throw StubError.failed
    }

    func applyTableDiscount(_ request: TableDiscountRequest) async throws -> [Order] {
        throw StubError.failed
    }

    func mergeTables(sourceTableNumber: String, targetTableNumber: String) async throws -> TableMergeGroup {
        throw StubError.failed
    }

    func unmergeTable(tableNumber: String) async throws -> TableMergeGroup {
        throw StubError.failed
    }

    func mergeGroups() async throws -> [TableMergeGroup] {
        throw StubError.failed
    }
}

final class InMemoryDeviceModeStore: DeviceModeStoring {
    var mode = ""

    func save(_ mode: String?) {
        self.mode = mode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
    }

    func clear() {
        mode = ""
    }
}

struct StubDeviceRepository: DeviceRepository {
    let configuration: DeviceConfiguration

    func deviceConfiguration(address: String) async throws -> DeviceConfiguration {
        configuration
    }
}

final class RecordingOrderRepository: OrderRepository {
    var paidOrder: Order?
    var payError: Error?
    private(set) var paymentRequests: [PaymentRequest] = []

    func dailyOrdersPage(limit: Int, beforeId: Int?) async throws -> OrderPageResponse {
        throw StubError.failed
    }

    func confirmOrder(_ request: OrderRequest, idempotencyKey: String?) async throws -> Order {
        throw StubError.failed
    }

    func appendOrderItems(_ request: OrderItemsRequest) async throws -> Order {
        throw StubError.failed
    }

    func payOrder(_ request: PaymentRequest) async throws -> Order {
        paymentRequests.append(request)
        if let payError { throw payError }
        guard let paidOrder else { throw StubError.failed }
        return paidOrder
    }

    func voidOrder(_ orderId: Int) async throws {
        throw StubError.failed
    }

    func settlement(start: String, end: String) async throws -> Settlement {
        throw StubError.failed
    }

    func tableOrders(tableNumber: String) async throws -> TableOrdersResponse {
        throw StubError.failed
    }

    func payTableOrders(_ request: TablePaymentRequest) async throws -> [Order] {
        throw StubError.failed
    }

    func applyTableDiscount(_ request: TableDiscountRequest) async throws -> [Order] {
        throw StubError.failed
    }

    func mergeTables(sourceTableNumber: String, targetTableNumber: String) async throws -> TableMergeGroup {
        throw StubError.failed
    }

    func unmergeTable(tableNumber: String) async throws -> TableMergeGroup {
        throw StubError.failed
    }

    func mergeGroups() async throws -> [TableMergeGroup] {
        throw StubError.failed
    }
}

final class RecordingPrinter: Printing {
    private(set) var printedTexts: [String] = []

    func print(_ text: String, completion: @escaping (Result<Void, Error>) -> Void) {
        printedTexts.append(text)
        completion(.success(()))
    }

    func printUnicodeTest(completion: @escaping (Result<Void, Error>) -> Void) {
        completion(.success(()))
    }
}

final class FakeMenuRepository: MenuRepositoryProtocol {
    var customizations: [ProductCustomization] = []
    var customizationsError: Error?

    func getCategories() async throws -> [ipad_order.Category] {
        []
    }

    func getProductsPage(categoryId: Int, beforeId: Int?, limit: Int) async throws -> ProductPageResponse {
        throw StubError.failed
    }

    func getCustomizations(productId: Int) async throws -> [ProductCustomization] {
        if let customizationsError { throw customizationsError }
        return customizations
    }
}

struct StubMenuRepository: MenuRepositoryProtocol {
    func getCategories() async throws -> [ipad_order.Category] {
        throw StubError.failed
    }

    func getProductsPage(categoryId: Int, beforeId: Int?, limit: Int) async throws -> ProductPageResponse {
        throw StubError.failed
    }

    func getCustomizations(productId: Int) async throws -> [ProductCustomization] {
        throw StubError.failed
    }
}
