import Foundation
import Testing
@testable import ipad_order

struct ValidateDeviceModeUseCaseTests {

    private func configuration(_ deviceMode: String) throws -> DeviceConfiguration {
        let json = """
        {"deviceMode":"\(deviceMode)","payments":[],"orderTypes":[],"tableIds":[],"label":""}
        """.data(using: .utf8)!
        return try JSONDecoder().decode(DeviceConfiguration.self, from: json)
    }

    @Test func quickOrderIsAcceptedAndSaved() async throws {
        let store = InMemoryDeviceModeStore()
        let useCase = ValidateDeviceModeUseCase(
            deviceRepository: StubDeviceRepository(configuration: try configuration("QUICK_ORDER")),
            deviceModeStore: store)

        let result = try await useCase.execute(address: "POS-01")

        #expect(store.mode == "QUICK_ORDER")
        guard case .quickOrder = result else {
            Issue.record("Expected quick order")
            return
        }
    }

    @Test func tableOrderIsAcceptedAndSaved() async throws {
        let store = InMemoryDeviceModeStore()
        let useCase = ValidateDeviceModeUseCase(
            deviceRepository: StubDeviceRepository(configuration: try configuration("TABLE_ORDER")),
            deviceModeStore: store)

        let result = try await useCase.execute(address: "TABLE-01")

        #expect(store.mode == "TABLE_ORDER")
        guard case .tableOrder = result else {
            Issue.record("Expected table order")
            return
        }
    }

    @Test func unsupportedModeIsReportedAndSaved() async throws {
        let store = InMemoryDeviceModeStore()
        let useCase = ValidateDeviceModeUseCase(
            deviceRepository: StubDeviceRepository(configuration: try configuration("CASHIER_POS")),
            deviceModeStore: store)

        let result = try await useCase.execute(address: "POS-01")

        #expect(store.mode == "CASHIER_POS")
        guard case .unsupported(let displayMode) = result else {
            Issue.record("Expected unsupported mode")
            return
        }
        #expect(displayMode == "CASHIER_POS")
    }
}
