import Foundation

enum DeviceModeValidation {
    case quickOrder
    case unsupported(displayMode: String)
}

struct ValidateDeviceModeUseCase {
    let deviceRepository: DeviceRepository
    let deviceModeStore: DeviceModeStoring

    func execute(address: String) async throws -> DeviceModeValidation {
        let configuration = try await deviceRepository.deviceConfiguration(address: address)
        if configuration.isQuickOrder {
            deviceModeStore.save(configuration.resolvedMode?.rawValue ?? DeviceMode.quickOrder.rawValue)
            return .quickOrder
        }
        let rawMode = configuration.resolvedMode?.rawValue ?? ""
        deviceModeStore.save(rawMode)
        let displayMode = rawMode.isEmpty ? L10n.t("Unknown") : rawMode
        return .unsupported(displayMode: displayMode)
    }
}
