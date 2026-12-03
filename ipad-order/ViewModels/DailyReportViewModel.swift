import Foundation
import Combine

@MainActor
final class DailyReportViewModel: ObservableObject {

    struct Row: Identifiable {
        let id = UUID()
        let date: String
        let productName: String
        let quantity: Int
        let netSales: Double
        let discount: Double
    }

    @Published var loading = false
    @Published var error: String?
    @Published var rows: [Row] = []
    @Published var volume: OrderVolume?

    private let reportRepository: ReportRepository

    init(reportRepository: ReportRepository) {
        self.reportRepository = reportRepository
    }

    func load(startDate: String, endDate: String) async {
        loading = true
        defer { loading = false }
        let start = ReportDateRange.fullDay(startDate)
        let end = ReportDateRange.fullDay(endDate)
        do {
            let data = try await reportRepository.dailyReport(start: start.start, end: end.end)
            rows = Self.flatten(data)
            error = nil
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to load report: HTTP %d")
        }

        do {
            self.volume = try await reportRepository.orderVolume(start: start.start, end: end.end)
        } catch {
            if self.error == nil {
                self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to load report: HTTP %d")
            }
        }
    }

    private static func flatten(_ data: [DailyReportRow]) -> [Row] {
        var result: [Row] = []
        for row in data {
            if let products = row.products {
                for product in products {
                    result.append(Row(date: row.date ?? "",
                                      productName: product.productName ?? "",
                                      quantity: product.quantity ?? 0,
                                      netSales: product.netSales ?? 0,
                                      discount: product.discount ?? 0))
                }
            }
        }
        return result
    }

    var totals: (qty: Int, net: Double, discount: Double) {
        var qty = 0
        var net = 0.0
        var discount = 0.0
        for row in rows {
            qty += row.quantity
            net += row.netSales
            discount += row.discount
        }
        return (qty, net, discount)
    }
}
