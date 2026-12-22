import Foundation
import Combine

final class AppSession: ObservableObject {
    private let tokenStore: TokenStoring
    @Published var isLoggedIn: Bool
    @Published var unsupportedMode: String?
    var username: String { tokenStore.username }
    @Published var activeMode: DeviceMode?

    init(tokenStore: TokenStoring = DefaultTokenStore(),
         deviceModeStore: DeviceModeStoring = DefaultDeviceModeStore()) {
        self.tokenStore = tokenStore
        self.isLoggedIn = tokenStore.isLoggedIn
        self.activeMode = DeviceMode.from(deviceModeStore.mode)
        FontLoader.registerFonts()
        NotificationCenter.default.addObserver(forName: .didReceiveNotAuthenticated, object: nil, queue: .main) { [weak self] _ in
            self?.isLoggedIn = false
        }
    }

    func logIn(mode: DeviceMode = .quickOrder) {
        activeMode = mode
        isLoggedIn = true
    }

    func activate(_ mode: DeviceMode) {
        activeMode = mode
    }

    func logOut() {
        tokenStore.clearTokens()
        isLoggedIn = false
        unsupportedMode = nil
        activeMode = nil
    }

    func rejectUnsupportedMode(_ mode: String) {
        tokenStore.clearTokens()
        isLoggedIn = false
        activeMode = nil
        unsupportedMode = mode
    }

    func clearUnsupportedMode() {
        unsupportedMode = nil
    }
}

extension Notification.Name {
    static let didReceiveNotAuthenticated = Notification.Name("didReceiveNotAuthenticated")
}
