import Foundation

struct DiningFloor: Codable, Identifiable, Hashable {
    let id: Int
    let name: String?

    var nameValue: String { name ?? "" }
}

struct DiningTable: Codable, Identifiable, Hashable {
    static let statusAvailable = "AVAILABLE"
    static let statusOccupied = "OCCUPIED"
    static let statusReserved = "RESERVED"
    static let statusBillRequested = "BILL_REQUESTED"

    let id: Int
    let name: String?
    let zone: String?
    let floorId: Int?
    let floorName: String?
    let floor: DiningFloor?
    let capacity: Int?
    let shape: String?
    var posX: Int?
    var posY: Int?
    var width: Int?
    var height: Int?
    let status: String?
    let openedAt: String?
    let guestCount: Int?
    let runningTotal: Double?
    let activeOrderId: Int?

    var nameValue: String { name ?? "" }
    var zoneValue: String { zone ?? "" }
    var floorNameValue: String { floorName ?? "" }
    var shapeValue: String { shape ?? "SQUARE" }
    var statusValue: String { status ?? Self.statusAvailable }
    var openedAtValue: String { openedAt ?? "" }
    var guestCountValue: Int { guestCount ?? 0 }
    var runningTotalValue: Double { runningTotal ?? 0 }
    var capacityValue: Int { capacity ?? 0 }

    var isAvailable: Bool {
        statusValue.uppercased() == Self.statusAvailable
    }

    var isReserved: Bool {
        statusValue.uppercased() == Self.statusReserved
    }

    var isOccupied: Bool {
        let value = statusValue.uppercased()
        return value == Self.statusOccupied || value == Self.statusBillRequested
    }

    var isBillRequested: Bool {
        statusValue.uppercased() == Self.statusBillRequested
    }

    func belongs(to floor: DiningFloor) -> Bool {
        if let nested = self.floor, nested.id > 0, floor.id > 0 {
            return nested.id == floor.id
        }
        if let floorId, floorId > 0, floor.id > 0 {
            return floorId == floor.id
        }
        let name = floorNameValue.isEmpty ? (self.floor?.nameValue ?? "") : floorNameValue
        if !name.isEmpty, !floor.nameValue.isEmpty {
            return name == floor.nameValue
        }
        return !floor.nameValue.isEmpty && zoneValue == floor.nameValue
    }
}

struct TableStatusRequest: Codable {
    let status: String
    let guestCount: Int?
    let reason: String?

    init(status: String, guestCount: Int? = nil, reason: String? = nil) {
        self.status = status
        self.guestCount = guestCount
        self.reason = reason
    }
}

struct TableLayoutRequest: Codable {
    let id: Int
    let posX: Int?
    let posY: Int?
    let width: Int?
    let height: Int?

    init(id: Int, posX: Int?, posY: Int?, width: Int?, height: Int?) {
        self.id = id
        self.posX = posX
        self.posY = posY
        self.width = width
        self.height = height
    }
}

struct TableOrdersResponse: Codable {
    let orders: [Order]?
    let runningTotal: Double?
    let masterTableNumber: String?
    let memberTableNumbers: [String]?

    var ordersValue: [Order] { orders ?? [] }
    var runningTotalValue: Double { runningTotal ?? 0 }
    var masterTableNumberValue: String { masterTableNumber ?? "" }
    var memberTableNumbersValue: [String] { memberTableNumbers ?? [] }
}

struct TablePaymentRequest: Codable {
    let tableNumber: String
    let paymentId: Int
    let orderIds: [Int]?

    init(tableNumber: String, paymentId: Int, orderIds: [Int]? = nil) {
        self.tableNumber = tableNumber
        self.paymentId = paymentId
        self.orderIds = orderIds
    }
}

struct TableDiscountRequest: Codable {
    let tableNumber: String
    let discountTotal: Double
    let orderIds: [Int]?

    init(tableNumber: String, discountTotal: Double, orderIds: [Int]? = nil) {
        self.tableNumber = tableNumber
        self.discountTotal = discountTotal
        self.orderIds = orderIds
    }
}

struct TableMergeRequest: Codable {
    let sourceTableNumber: String
    let targetTableNumber: String
}

struct TableUnmergeRequest: Codable {
    let tableNumber: String
}

struct TableMergeGroup: Codable, Hashable {
    let masterTableNumber: String?
    let memberTableNumbers: [String]?

    var masterTableNumberValue: String { masterTableNumber ?? "" }
    var memberTableNumbersValue: [String] { memberTableNumbers ?? [] }
}

struct OrderItemsRequest: Codable {
    let orderId: Int
    let orderDetails: [OrderDetailRequest]
}
