import Foundation
import Combine

@MainActor
final class SalesReportViewModel: ObservableObject {

    @Published var loading = false
    @Published var error: String?
    @Published var rows: [SalesReportRow] = []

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
            rows = try await reportRepository.salesReport(start: start.start, end: end.end)
            error = nil
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to load report: HTTP %d")
        }
    }

    var totals: (qty: Int, gross: Double, discount: Double, net: Double) {
        var qty = 0
        var gross = 0.0
        var discount = 0.0
        var net = 0.0
        for row in rows {
            qty += row.quantityValue
            gross += row.grossSalesValue
            discount += row.discountValue
            net += row.netSalesValue
        }
        return (qty, gross, discount, net)
    }
}
