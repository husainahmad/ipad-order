import Foundation

enum DeviceAddressManager {

    private static let defaults = UserDefaults.standard
    private static let keyAddress = "pos_device_address"

    static var address: String {
        defaults.string(forKey: keyAddress) ?? ""
    }

    static var hasAddress: Bool { !address.isEmpty }

    static func save(address: String) {
        let trimmed = address.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            defaults.removeObject(forKey: keyAddress)
        } else {
            defaults.set(trimmed, forKey: keyAddress)
        }
        DeviceModeManager.clear()
    }

    static func clear() {
        defaults.removeObject(forKey: keyAddress)
        DeviceModeManager.clear()
    }
}

enum DeviceModeManager {

    private static let defaults = UserDefaults.standard
    private static let keyMode = "pos_device_mode"

    static var mode: String {
        defaults.string(forKey: keyMode) ?? ""
    }

    static func save(_ mode: String?) {
        let trimmed = mode?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() ?? ""
        if trimmed.isEmpty {
            defaults.removeObject(forKey: keyMode)
        } else {
            defaults.set(trimmed, forKey: keyMode)
        }
    }

    static func clear() {
        defaults.removeObject(forKey: keyMode)
    }
}
