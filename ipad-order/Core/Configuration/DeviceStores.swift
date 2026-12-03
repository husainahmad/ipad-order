import Foundation

protocol DeviceAddressStoring {
    var address: String { get }
    var hasAddress: Bool { get }

    func save(address: String)
    func clear()
}

struct DefaultDeviceAddressStore: DeviceAddressStoring {
    var address: String { DeviceAddressManager.address }
    var hasAddress: Bool { DeviceAddressManager.hasAddress }

    func save(address: String) {
        DeviceAddressManager.save(address: address)
    }

    func clear() {
        DeviceAddressManager.clear()
    }
}

protocol DeviceModeStoring {
    var mode: String { get }

    func save(_ mode: String?)
    func clear()
}

struct DefaultDeviceModeStore: DeviceModeStoring {
    var mode: String { DeviceModeManager.mode }

    func save(_ mode: String?) {
        DeviceModeManager.save(mode)
    }

    func clear() {
        DeviceModeManager.clear()
    }
}
