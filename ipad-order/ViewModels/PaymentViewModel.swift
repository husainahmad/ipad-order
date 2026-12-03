import Foundation
import Combine

@MainActor
final class PaymentViewModel: ObservableObject {

    private let orderRepository: OrderRepository
    private let printer: Printing

    @Published var working = false
    @Published private(set) var statusMessage: String?

    init(orderRepository: OrderRepository, printer: Printing) {
        self.orderRepository = orderRepository
        self.printer = printer
    }

    func setStatus(_ message: String?) {
        statusMessage = message
    }

    func pay(orderId: Int, paymentId: Int,
             cashReceived: Double, totalValue: Double) async -> Order? {
        guard !working else { return nil }
        if paymentId == 1, cashReceived < totalValue {
            statusMessage = L10n.t("Insufficient cash entered!")
            return nil
        }

        working = true
        defer { working = false }
        do {
            let request = PaymentRequest(orderId: orderId, paymentId: paymentId)
            let paidOrder = try await orderRepository.payOrder(request)
            printer.print(PrintUtils.buildReceiptText(paidOrder)) { _ in }
            statusMessage = nil
            return paidOrder
        } catch {
            statusMessage = L10n.t("Payment failed: %@", error.localizedDescription)
            return nil
        }
    }
}
