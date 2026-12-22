import Foundation

enum DeviceModeValidation {
    case quickOrder
    case tableOrder
    case unsupported(displayMode: String)
}

struct ValidateDeviceModeUseCase {
    let deviceRepository: DeviceRepository
    let deviceModeStore: DeviceModeStoring

    func execute(address: String) async throws -> DeviceModeValidation {
        let configuration = try await deviceRepository.deviceConfiguration(address: address)
        switch configuration.resolvedMode {
        case .quickOrder:
            deviceModeStore.save(DeviceMode.quickOrder.rawValue)
            return .quickOrder
        case .tableOrder:
            deviceModeStore.save(DeviceMode.tableOrder.rawValue)
            return .tableOrder
        default:
            let rawMode = configuration.resolvedMode?.rawValue ?? ""
            deviceModeStore.save(rawMode)
            let displayMode = rawMode.isEmpty ? L10n.t("Unknown") : rawMode
            return .unsupported(displayMode: displayMode)
        }
    }
}
