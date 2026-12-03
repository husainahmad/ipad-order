import Foundation

enum ReportDateRange {
    static func fullDay(_ date: String) -> (start: String, end: String) {
        (date + "T00:00:00", date + "T23:59:59")
    }

    static func today() -> (start: String, end: String) {
        fullDay(TimeUtils.todayDate())
    }
}
