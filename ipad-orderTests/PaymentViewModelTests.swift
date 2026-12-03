import Foundation
import Testing
@testable import ipad_order

@MainActor
struct PaymentViewModelTests {

    private func order(id: Int = 1, total: Double = 1_000) -> Order {
        Order(id: id, orderNo: "ORD-\(id)", customerName: "", remark: "",
              status: "PAID", storeServiceTypesId: 1,
              subTotal: total, discountTotal: 0, grandTotal: total,
              createdAt: "", orderPayment: nil, orderDetails: [])
    }

    @Test func cashBelowTotalIsRejectedBeforeCallingTheService() async {
        let repository = RecordingOrderRepository()
        let printer = RecordingPrinter()
        let vm = PaymentViewModel(orderRepository: repository, printer: printer)

        let result = await vm.pay(orderId: 1, paymentId: 1,
                                  cashReceived: 500, totalValue: 1_000)

        #expect(result == nil)
        #expect(repository.paymentRequests.isEmpty)
        #expect(printer.printedTexts.isEmpty)
        #expect(vm.statusMessage != nil)
    }

    @Test func successfulPaymentPrintsTheReceipt() async {
        let repository = RecordingOrderRepository()
        repository.paidOrder = order()
        let printer = RecordingPrinter()
        let vm = PaymentViewModel(orderRepository: repository, printer: printer)

        let result = await vm.pay(orderId: 1, paymentId: 2,
                                  cashReceived: 0, totalValue: 1_000)

        #expect(result?.id == 1)
        #expect(repository.paymentRequests.first?.orderId == 1)
        #expect(repository.paymentRequests.first?.paymentId == 2)
        #expect(printer.printedTexts.count == 1)
        #expect(vm.statusMessage == nil)
    }

    @Test func failedPaymentIsReported() async {
        let repository = RecordingOrderRepository()
        repository.payError = StubError.failed
        let vm = PaymentViewModel(orderRepository: repository, printer: RecordingPrinter())

        let result = await vm.pay(orderId: 1, paymentId: 3,
                                  cashReceived: 0, totalValue: 1_000)

        #expect(result == nil)
        #expect(vm.statusMessage != nil)
    }
}
