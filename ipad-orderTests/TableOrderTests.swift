import Foundation
import Testing
@testable import ipad_order

@MainActor
struct TableOrderTests {

    @Test func firstTableOrderCarriesTableAndOccupiesAvailableTable() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "AVAILABLE", guests: 3))
        let orderRepo = RecordingTableOrderRepository()
        let vm = TableOrderViewModel(tableId: 5,
                                     tableRepository: tableRepo,
                                     orderRepository: orderRepo,
                                     menuRepository: StubMenuRepository())

        await vm.load()
        vm.addToCart(product: product(), sku: sku())
        let sent = await vm.sendToKitchen()

        #expect(sent)
        let request = try #require(orderRepo.confirmRequests.first?.request)
        #expect(request.tableId == 5)
        #expect(request.tableNumber == "5")
        #expect(request.storeServiceTypesId == 1)
        #expect(orderRepo.confirmRequests.first?.key != nil)
        #expect(orderRepo.appendRequests.isEmpty)
        #expect(tableRepo.updates.first?.id == 5)
        #expect(tableRepo.updates.first?.status == DiningTable.statusOccupied)
        #expect(tableRepo.updates.first?.guestCount == 3)
        #expect(vm.cart.isEmpty)
    }

    @Test func laterTableOrderAppendsToActiveOrder() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "OCCUPIED", guests: 2))
        let orderRepo = RecordingTableOrderRepository()
        orderRepo.tableOrdersResponse = try decode(TableOrdersResponse.self, """
        {"orders":[{"id":77,"orderNo":"ORD77","status":"CONFIRMED","grandTotal":10000}],
         "runningTotal":10000}
        """)
        let vm = TableOrderViewModel(tableId: 5,
                                     tableRepository: tableRepo,
                                     orderRepository: orderRepo,
                                     menuRepository: StubMenuRepository())

        await vm.load()
        #expect(vm.activeOrderId == 77)
        vm.addToCart(product: product(), sku: sku())
        let sent = await vm.sendToKitchen()

        #expect(sent)
        #expect(orderRepo.confirmRequests.isEmpty)
        #expect(orderRepo.appendRequests.first?.orderId == 77)
        #expect(orderRepo.appendRequests.first?.orderDetails.count == 1)
        #expect(tableRepo.updates.isEmpty)
    }

    @Test func editingCartRotatesIdempotencyKey() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "AVAILABLE", guests: 0))
        let orderRepo = RecordingTableOrderRepository()
        orderRepo.confirmError = StubError.failed
        let vm = TableOrderViewModel(tableId: 5,
                                     tableRepository: tableRepo,
                                     orderRepository: orderRepo,
                                     menuRepository: StubMenuRepository())

        await vm.load()
        vm.addToCart(product: product(), sku: sku())
        #expect(await vm.sendToKitchen() == false)
        let firstKey = orderRepo.confirmRequests.first?.key

        vm.increment(lineKey: vm.cart[0].lineKey)
        orderRepo.confirmError = nil
        #expect(await vm.sendToKitchen())
        #expect(orderRepo.confirmRequests.count == 2)
        #expect(orderRepo.confirmRequests.last?.key != firstKey)
    }

    @Test func payingAllOrdersClearsTableAndRaisesPaidEvent() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "OCCUPIED", guests: 2))
        let orderRepo = RecordingTableOrderRepository()
        orderRepo.tableOrdersResponse = try decode(TableOrdersResponse.self, """
        {"orders":[{"id":1,"orderNo":"A","status":"PAID","grandTotal":10000},
                   {"id":2,"orderNo":"B","status":"PAID","grandTotal":15000}],
         "runningTotal":25000}
        """)
        orderRepo.payTableResult = try decode([Order].self, """
        [{"id":1,"orderNo":"A","status":"PAID","grandTotal":10000},
         {"id":2,"orderNo":"B","status":"PAID","grandTotal":15000}]
        """)
        let vm = TableBillViewModel(tableId: 5,
                                    tableRepository: tableRepo,
                                    orderRepository: orderRepo,
                                    printer: RecordingPrinter())

        await vm.load()
        await vm.payOrders(paymentId: 1)

        #expect(tableRepo.updates.count == 1)
        #expect(tableRepo.updates.first?.status == DiningTable.statusAvailable)
        #expect(vm.paidEvent == 1)
        #expect(orderRepo.payTableRequests.first?.paymentId == 1)
        #expect(orderRepo.payTableRequests.first?.orderIds == nil)
    }

    @Test func partialPaymentKeepsTableOccupied() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "OCCUPIED", guests: 2))
        let orderRepo = RecordingTableOrderRepository()
        orderRepo.tableOrdersResponse = try decode(TableOrdersResponse.self, """
        {"orders":[{"id":1,"orderNo":"A","status":"CONFIRMED","grandTotal":10000},
                   {"id":2,"orderNo":"B","status":"CONFIRMED","grandTotal":15000}],
         "runningTotal":25000}
        """)
        orderRepo.payTableResult = try decode([Order].self, """
        [{"id":1,"orderNo":"A","status":"PAID","grandTotal":10000},
         {"id":2,"orderNo":"B","status":"CONFIRMED","grandTotal":15000}]
        """)
        let vm = TableBillViewModel(tableId: 5,
                                    tableRepository: tableRepo,
                                    orderRepository: orderRepo,
                                    printer: RecordingPrinter())

        await vm.load()
        await vm.payOrders(paymentId: 1, orderIds: [1])

        #expect(tableRepo.updates.isEmpty)
        #expect(vm.paidEvent == 0)
        #expect(orderRepo.payTableRequests.first?.orderIds == [1])
    }

    @Test func payingMergedGroupClearsMasterAndMembers() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "OCCUPIED", guests: 2))
        let orderRepo = RecordingTableOrderRepository()
        orderRepo.tableOrdersResponse = try decode(TableOrdersResponse.self, """
        {"orders":[{"id":1,"orderNo":"A","status":"CONFIRMED","grandTotal":10000}],
         "runningTotal":10000,"masterTableNumber":"5","memberTableNumbers":["2"]}
        """)
        orderRepo.payTableResult = try decode([Order].self, """
        [{"id":1,"orderNo":"A","status":"PAID","grandTotal":10000}]
        """)
        let vm = TableBillViewModel(tableId: 5,
                                    tableRepository: tableRepo,
                                    orderRepository: orderRepo,
                                    printer: RecordingPrinter())

        await vm.load()
        await vm.payOrders(paymentId: 1)

        #expect(Set(tableRepo.updates.map(\.id)) == Set([5, 2]))
        #expect(tableRepo.updates.allSatisfy { $0.status == DiningTable.statusAvailable })
        #expect(vm.paidEvent == 1)
    }

    @Test func tableDiscountSendsAmountAndAppliesUpdatedOrders() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "OCCUPIED", guests: 2))
        let orderRepo = RecordingTableOrderRepository()
        orderRepo.tableOrdersResponse = try decode(TableOrdersResponse.self, """
        {"orders":[{"id":1,"orderNo":"A","status":"CONFIRMED","subTotal":10000,"discountTotal":0,"grandTotal":10000}],
         "runningTotal":10000}
        """)
        orderRepo.applyDiscountResult = try decode([Order].self, """
        [{"id":1,"orderNo":"A","status":"CONFIRMED","subTotal":10000,"discountTotal":2000,"grandTotal":8000}]
        """)
        let vm = TableBillViewModel(tableId: 5,
                                    tableRepository: tableRepo,
                                    orderRepository: orderRepo,
                                    printer: RecordingPrinter())

        await vm.load()
        await vm.applyDiscount(amount: 2000)

        let request = try #require(orderRepo.discountRequests.first)
        #expect(request.tableNumber == "5")
        #expect(request.discountTotal == 2000)
        #expect(request.orderIds == nil)
        #expect(vm.bill.total == 8000)
    }

    @Test func savingTableLayoutSendsPercentageLayout() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "AVAILABLE", guests: 0, floorId: 1))
        let orderRepo = RecordingTableOrderRepository()
        let vm = TableSelectionViewModel(tableRepository: tableRepo,
                                         orderRepository: orderRepo,
                                         storeIdProvider: { 1 })

        await vm.refresh()
        vm.moveTable(5, posX: 20, posY: 30)
        vm.resizeTable(5, width: 25, height: 15)
        await vm.saveTableLayout(5)

        let layout = try #require(tableRepo.layoutRequests.first?.first)
        #expect(layout.id == 5)
        #expect(layout.posX == 20)
        #expect(layout.posY == 30)
        #expect(layout.width == 25)
        #expect(layout.height == 15)
    }

    @Test func tableSelectionSeatsAndClearsTable() async throws {
        let tableRepo = RecordingTableRepository(initialTable: makeTable(id: 5, status: "AVAILABLE", guests: 0, floorId: 1))
        let orderRepo = RecordingTableOrderRepository()
        let vm = TableSelectionViewModel(tableRepository: tableRepo,
                                         orderRepository: orderRepo,
                                         storeIdProvider: { 1 })

        await vm.refresh()
        #expect(vm.visibleTables.map(\.id) == [5])
        vm.selectTable(5)
        let seated = await vm.seatTable(5, guestCount: 2)
        #expect(seated)
        #expect(vm.selectedTable?.statusValue == DiningTable.statusOccupied)
        #expect(vm.selectedTable?.guestCountValue == 2)

        let cleared = await vm.clearTable(5)
        #expect(cleared)
        #expect(vm.selectedTable?.statusValue == DiningTable.statusAvailable)
    }

    @Test func mergingAndUnmergingTablesCallsRepository() async throws {
        let first = makeTable(id: 5, status: "OCCUPIED", guests: 2, floorId: 1)
        let second = makeTable(id: 2, status: "OCCUPIED", guests: 1, floorId: 1)
        let tableRepo = RecordingTableRepository(initialTable: first, extraTables: [second])
        let orderRepo = RecordingTableOrderRepository()
        let vm = TableSelectionViewModel(tableRepository: tableRepo,
                                         orderRepository: orderRepo,
                                         storeIdProvider: { 1 })

        await vm.refresh()
        await vm.mergeTables(sourceTableId: 2, targetTableId: 5)

        #expect(orderRepo.mergeRequests == ["2->5"])
        #expect(vm.selectedTableId == 5)
        #expect(tableRepo.updates.last?.id == 5)
        #expect(tableRepo.updates.last?.guestCount == 3)

        await vm.unmergeTable(2)
        #expect(orderRepo.unmergeRequests == ["2"])
    }

    @Test func tableReceiptIncludesTableOrderItemsAndTotal() throws {
        let orders = try decode([Order].self, """
        [{"id":1,"orderNo":"ORD1","status":"PAID","createdAt":"",
          "subTotal":10000,"discountTotal":0,"grandTotal":10000,
          "orderDetails":[{"productName":"Kopi","categoryId":1,"amount":10000,
            "orderDetailSkus":[{"skuName":"Regular","quantity":1,"price":10000,"amount":10000}]}]}]
        """)
        let text = PrintUtils.buildTableReceiptText(table: "T1",
                                                    orders: orders,
                                                    subtotal: 10000,
                                                    serviceCharge: 0,
                                                    tax: 0,
                                                    total: 10000,
                                                    customer: "Ada",
                                                    paymentName: "CASH")
        #expect(text.contains("T1"))
        #expect(text.contains("ORD1"))
        #expect(text.contains("Kopi"))
        #expect(text.contains("10.000"))
    }
}

// MARK: - Fakes and helpers

private func decode<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try JSONDecoder().decode(type, from: Data(json.utf8))
}

private func makeTable(id: Int, status: String, guests: Int, floorId: Int? = nil) -> DiningTable {
    let floor = floorId.map { ",\"floorId\":\($0)" } ?? ""
    return try! JSONDecoder().decode(DiningTable.self, from: Data("""
    {"id":\(id),"name":"T\(id)","status":"\(status)","capacity":4,"guestCount":\(guests)\(floor)}
    """.utf8))
}

private func product() -> Product {
    Product(id: 1, name: "Kopi", categoryId: 1,
            skus: [Sku(id: 11, name: "Regular", tierPrice: TierPrice(price: 17000))],
            productImage: nil)
}

private func sku() -> Sku {
    Sku(id: 11, name: "Regular", tierPrice: TierPrice(price: 17000))
}

private final class RecordingTableRepository: TableRepository {
    struct StatusUpdate {
        let id: Int
        let status: String
        let guestCount: Int?
    }

    var initialTable: DiningTable
    var tablesList: [DiningTable]
    var updates: [StatusUpdate] = []
    var layoutRequests: [[TableLayoutRequest]] = []

    init(initialTable: DiningTable, extraTables: [DiningTable] = []) {
        self.initialTable = initialTable
        self.tablesList = [initialTable] + extraTables
    }

    func floors(storeId: Int) async throws -> [DiningFloor] {
        [DiningFloor(id: 1, name: "Main")]
    }

    func tables(storeId: Int) async throws -> [DiningTable] {
        tablesList
    }

    func table(id: Int) async throws -> DiningTable {
        tablesList.first { $0.id == id } ?? initialTable
    }

    func updateTableStatus(id: Int, status: String, guestCount: Int?,
                           reason: String?) async throws -> DiningTable {
        updates.append(StatusUpdate(id: id, status: status, guestCount: guestCount))
        let current = tablesList.first { $0.id == id } ?? initialTable
        let updated = makeTable(id: id, status: status,
                                guests: guestCount ?? current.guestCountValue,
                                floorId: current.floorId)
        if let index = tablesList.firstIndex(where: { $0.id == id }) {
            tablesList[index] = updated
        }
        if initialTable.id == id { initialTable = updated }
        return updated
    }

    func updateTableLayouts(_ layouts: [TableLayoutRequest]) async throws {
        layoutRequests.append(layouts)
    }
}

private final class RecordingTableOrderRepository: OrderRepository {
    struct ConfirmRequest {
        let request: OrderRequest
        let key: String?
    }

    var tableOrdersResponse = try! JSONDecoder().decode(TableOrdersResponse.self, from: Data("""
    {"orders":[],"runningTotal":0}
    """.utf8))
    var confirmResult = Order(id: 99, orderNo: "ORD99", status: "CONFIRMED", grandTotal: 17000)
    var confirmError: Error?
    var appendResult = Order(id: 77, orderNo: "ORD77", status: "CONFIRMED", grandTotal: 10000)
    var payTableResult: [Order] = []
    var applyDiscountResult: [Order] = []
    var mergeGroupsResult: [TableMergeGroup] = []

    private(set) var confirmRequests: [ConfirmRequest] = []
    private(set) var appendRequests: [OrderItemsRequest] = []
    private(set) var payTableRequests: [TablePaymentRequest] = []
    private(set) var discountRequests: [TableDiscountRequest] = []
    private(set) var mergeRequests: [String] = []
    private(set) var unmergeRequests: [String] = []

    func dailyOrdersPage(limit: Int, beforeId: Int?) async throws -> OrderPageResponse {
        throw StubError.failed
    }

    func confirmOrder(_ request: OrderRequest, idempotencyKey: String?) async throws -> Order {
        confirmRequests.append(ConfirmRequest(request: request, key: idempotencyKey))
        if let confirmError { throw confirmError }
        return confirmResult
    }

    func appendOrderItems(_ request: OrderItemsRequest) async throws -> Order {
        appendRequests.append(request)
        return appendResult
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
        tableOrdersResponse
    }

    func payTableOrders(_ request: TablePaymentRequest) async throws -> [Order] {
        payTableRequests.append(request)
        return payTableResult
    }

    func applyTableDiscount(_ request: TableDiscountRequest) async throws -> [Order] {
        discountRequests.append(request)
        return applyDiscountResult
    }

    func mergeTables(sourceTableNumber: String, targetTableNumber: String) async throws -> TableMergeGroup {
        mergeRequests.append("\(sourceTableNumber)->\(targetTableNumber)")
        return TableMergeGroup(masterTableNumber: targetTableNumber,
                               memberTableNumbers: [sourceTableNumber])
    }

    func unmergeTable(tableNumber: String) async throws -> TableMergeGroup {
        unmergeRequests.append(tableNumber)
        return TableMergeGroup(masterTableNumber: tableNumber, memberTableNumbers: [])
    }

    func mergeGroups() async throws -> [TableMergeGroup] {
        mergeGroupsResult
    }
}
