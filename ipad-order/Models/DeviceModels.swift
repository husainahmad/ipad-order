import Foundation

enum DeviceMode: String {
    case cashierPOS = "CASHIER_POS"
    case tableOrder = "TABLE_ORDER"
    case selfOrderKiosk = "SELF_ORDER_KIOSK"
    case quickOrder = "QUICK_ORDER"

    static func from(_ value: String?) -> DeviceMode? {
        guard let value else { return nil }
        let normalized = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return DeviceMode(rawValue: normalized)
    }
}

struct DeviceConfiguration: Decodable {
    let payments: [String]
    let orderTypes: [String]
    let tableIds: [Int]
    let label: String
    let deviceMode: String

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        payments = try container.decodeIfPresent([String].self, forKey: .payments) ?? []
        orderTypes = try container.decodeIfPresent([String].self, forKey: .orderTypes) ?? []
        tableIds = try container.decodeIfPresent([Int].self, forKey: .tableIds) ?? []
        label = try container.decodeIfPresent(String.self, forKey: .label) ?? ""
        deviceMode = try container.decodeIfPresent(String.self, forKey: .deviceMode) ?? ""
    }

    var resolvedMode: DeviceMode? {
        if let explicit = DeviceMode.from(deviceMode) {
            return explicit
        }
        if !label.isEmpty { return .quickOrder }
        if !payments.isEmpty { return .cashierPOS }
        if !tableIds.isEmpty { return .tableOrder }
        if !orderTypes.isEmpty { return .selfOrderKiosk }
        return nil
    }

    var isQuickOrder: Bool { resolvedMode == .quickOrder }

    private enum CodingKeys: String, CodingKey {
        case payments, orderTypes, tableIds, label, deviceMode
    }
}
