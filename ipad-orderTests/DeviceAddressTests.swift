import Testing
@testable import ipad_order

@Suite(.serialized)
struct DeviceAddressTests {

    @Test func saveTrimsAndPersistsLocally() {
        defer { DeviceAddressManager.clear() }

        DeviceAddressManager.save(address: "  35 123456 789012 3  ")

        #expect(DeviceAddressManager.address == "35 123456 789012 3")
        #expect(DeviceAddressManager.hasAddress)
    }

    @Test func saveEmptyClearsTheStoredAddress() {
        DeviceAddressManager.save(address: "35 123456 789012 3")
        DeviceAddressManager.save(address: "   ")

        #expect(DeviceAddressManager.address.isEmpty)
        #expect(!DeviceAddressManager.hasAddress)
    }

    @Test func deviceModeSaveTrimsAndUppercases() {
        defer { DeviceModeManager.clear() }

        DeviceModeManager.save(" quick_order ")

        #expect(DeviceModeManager.mode == "QUICK_ORDER")
    }

    @Test func savingAddressClearsCachedMode() {
        defer { DeviceAddressManager.clear() }

        DeviceModeManager.save("QUICK_ORDER")
        DeviceAddressManager.save(address: "POS-01")

        #expect(DeviceModeManager.mode.isEmpty)
    }
}
