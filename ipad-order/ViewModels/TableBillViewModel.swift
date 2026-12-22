import Foundation
import Combine

struct TableBillItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let quantity: Double
    let price: Double
    let amount: Double
    let customizations: String
}

struct TableBillBatch: Identifiable, Hashable {
    let id: String
    let orderId: Int
    let round: Int
    let time: String
    let status: String
    let items: [TableBillItem]
    let total: Double
}

struct TableBillSummary: Hashable {
    var subtotal: Double = 0
    var serviceCharge: Double = 0
    var tax: Double = 0
    var total: Double = 0
}

@MainActor
final class TableBillViewModel: ObservableObject {

    @Published var table: DiningTable?
    @Published var orders: [Order] = []
    @Published var batches: [TableBillBatch] = []
    @Published var bill = TableBillSummary()
    @Published var customer = ""
    @Published var masterTableNumber = ""
    @Published var memberTableNumbers: [String] = []
    @Published var loading = true
    @Published var submitting = false
    @Published var paidEvent = 0
    @Published var error: String?

    private let tableId: Int
    private let tableRepository: TableRepository
    private let orderRepository: OrderRepository
    private let printer: Printing

    init(tableId: Int,
         tableRepository: TableRepository,
         orderRepository: OrderRepository,
         printer: Printing) {
        self.tableId = tableId
        self.tableRepository = tableRepository
        self.orderRepository = orderRepository
        self.printer = printer
    }

    var hasOutstandingOrders: Bool {
        orders.contains { $0.isOutstanding }
    }

    var fullyPaid: Bool {
        !orders.isEmpty && orders.allSatisfy { $0.isPaid }
    }

    func load() async {
        guard tableId > 0 else {
            loading = false
            error = L10n.t("Invalid table")
            return
        }
        loading = true
        error = nil
        defer { loading = false }
        do {
            let table = try await tableRepository.table(id: tableId)
            self.table = table
            let response = try await orderRepository.tableOrders(tableNumber: String(table.id))
            masterTableNumber = response.masterTableNumberValue
            memberTableNumbers = response.memberTableNumbersValue
            applyOrders(response.ordersValue, runningTotal: response.runningTotalValue)
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to load table bill: HTTP %d")
        }
    }

    func setCustomer(_ name: String) {
        customer = name
    }

    func setError(_ message: String?) {
        error = message
    }

    func clearError() {
        error = nil
    }

    func payOrders(paymentId: Int, orderIds: [Int]? = nil) async {        guard let table else {
            error = L10n.t("Table information is unavailable")
            return
        }
        guard !submitting else { return }
        submitting = true
        error = nil
        defer { submitting = false }
        let selectedIds = (orderIds?.isEmpty ?? true) ? nil : orderIds
        do {
            let updated = try await orderRepository.payTableOrders(
                TablePaymentRequest(tableNumber: String(table.id),
                                    paymentId: paymentId,
                                    orderIds: selectedIds))
            let allPaid = !updated.isEmpty && updated.allSatisfy { $0.isPaid }
            let clearFailure = allPaid ? await clearTablesAfterPayment() : nil
            applyOrders(updated)
            if allPaid {
                paidEvent += 1
            }
            if let clearFailure {
                error = L10n.t("Table paid but could not be cleared: %@", clearFailure)
            }
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to pay bill: HTTP %d")
        }
    }

    func applyDiscount(amount: Double) async {
        guard let table else {
            error = L10n.t("Table information is unavailable")
            return
        }
        guard amount > 0 else {
            error = L10n.t("Discount must be greater than zero")
            return
        }
        guard !submitting else { return }
        submitting = true
        error = nil
        defer { submitting = false }
        do {
            let updated = try await orderRepository.applyTableDiscount(
                TableDiscountRequest(tableNumber: String(table.id),
                                     discountTotal: amount,
                                     orderIds: nil))
            applyOrders(updated)
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to apply discount: HTTP %d")
        }
    }

    func tableReceiptText() -> String {
        let paymentName = orders.first { $0.isPaid }?.paymentName ?? "UNPAID"
        return PrintUtils.buildTableReceiptText(table: table?.nameValue ?? "",
                                                orders: orders,
                                                subtotal: bill.subtotal,
                                                serviceCharge: bill.serviceCharge,
                                                tax: bill.tax,
                                                total: bill.total,
                                                customer: customer,
                                                paymentName: paymentName)
    }

    func printTableReceipt(completion: @escaping (Result<Void, Error>) -> Void) {
        printer.print(tableReceiptText(), completion: completion)
    }

    private func clearTablesAfterPayment() async -> String? {
        var targets = Set<Int>()
        targets.insert(tableId)
        if let master = Int(masterTableNumber), master > 0 {
            targets.insert(master)
        }
        for member in memberTableNumbers {
            if let id = Int(member), id > 0 { targets.insert(id) }
        }
        for id in targets {
            do {
                _ = try await tableRepository.updateTableStatus(
                    id: id, status: DiningTable.statusAvailable, guestCount: nil, reason: nil)
            } catch {
                return ApiErrorPresenter.message(for: error)
            }
        }
        return nil
    }

    private func applyOrders(_ orders: [Order], runningTotal: Double? = nil) {
        let sorted = orders.sorted { $0.id < $1.id }
        self.orders = sorted
        batches = buildBatches(sorted)
        bill = buildBill(sorted, runningTotal: runningTotal)
        error = nil
    }

    private func buildBatches(_ orders: [Order]) -> [TableBillBatch] {
        var batches: [TableBillBatch] = []
        for order in orders {
            let details = order.orderDetails ?? []
            let orderBatches = order.orderBatchesValue.sorted { $0.batchNumberValue < $1.batchNumberValue }
            if orderBatches.isEmpty {
                batches.append(buildBatch(order: order, batch: nil, details: details))
                continue
            }
            var assignedDetailIds = Set<Int>()
            for batch in orderBatches {
                let batchDetails = details.filter { detail in
                    guard let batchId = batch.id, let detailBatchId = detail.orderBatchId else { return false }
                    return detailBatchId == batchId
                }
                assignedDetailIds.formUnion(batchDetails.compactMap { $0.id })
                batches.append(buildBatch(order: order, batch: batch, details: batchDetails))
            }
            let unassigned = details.filter { detail in
                guard let id = detail.id else { return true }
                return !assignedDetailIds.contains(id)
            }
            if !unassigned.isEmpty {
                if let index = batches.firstIndex(where: { $0.orderId == order.id }) {
                    let existing = batches[index]
                    let merged = existing.items + mapItems(unassigned)
                    batches[index] = TableBillBatch(id: existing.id,
                                                    orderId: existing.orderId,
                                                    round: existing.round,
                                                    time: existing.time,
                                                    status: existing.status,
                                                    items: merged,
                                                    total: merged.reduce(0) { $0 + $1.amount })
                } else {
                    batches.append(buildBatch(order: order, batch: nil, details: unassigned))
                }
            }
        }
        return batches
    }

    private func buildBatch(order: Order, batch: OrderBatch?, details: [OrderDetail]) -> TableBillBatch {
        let items = mapItems(details)
        let batchKey = batch?.id.map { "\(order.id)-\($0)" } ?? "order-\(order.id)"
        let batchTime = batch?.createdAtValue.isEmpty == false ? batch?.createdAtValue : nil
        let batchStatus = batch?.statusValue.isEmpty == false ? batch?.statusValue : nil
        return TableBillBatch(id: batchKey,
                              orderId: order.id,
                              round: batch?.batchNumberValue ?? 1,
                              time: TimeUtils.formatClock(batchTime ?? order.createdAtValue),
                              status: batchStatus ?? order.statusValue,
                              items: items,
                              total: items.reduce(0) { $0 + $1.amount })
    }

    private func mapItems(_ details: [OrderDetail]) -> [TableBillItem] {
        details.map { detail in
            let quantity = detail.quantityValue
            let amount = detail.amountValue
            let unitPrice = quantity > 0 ? amount / quantity : amount
            return TableBillItem(name: detail.productName ?? "",
                                 quantity: quantity,
                                 price: unitPrice,
                                 amount: amount,
                                 customizations: detail.groupedCustomizationNames)
        }
    }

    private func buildBill(_ orders: [Order], runningTotal: Double?) -> TableBillSummary {
        let subtotal = orders.reduce(0) { total, order in
            let gross = order.subTotalValue > 0
                ? order.subTotalValue
                : (order.orderDetails ?? []).reduce(0) { $0 + $1.amountValue }
            return total + max(0, gross - order.discountTotalValue)
        }
        let serviceCharge = orders.reduce(0) { $0 + $1.serviceChargeTotalValue }
        let tax = orders.reduce(0) { $0 + $1.taxTotalValue }
        let orderTotal = orders.reduce(0) { $0 + $1.grandTotalValue }
        let total: Double
        if let runningTotal, runningTotal > 0 {
            total = runningTotal
        } else if orderTotal > 0 {
            total = orderTotal
        } else {
            total = subtotal + serviceCharge + tax
        }
        return TableBillSummary(subtotal: subtotal,
                                serviceCharge: serviceCharge,
                                tax: tax,
                                total: total)
    }
}
