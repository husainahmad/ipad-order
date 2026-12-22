import Foundation
import Combine

@MainActor
final class LoginViewModel: ObservableObject {

    @Published var loading = false
    @Published var error: String?
    @Published var needsDeviceAddress = false
    @Published var unsupportedMode: String?
    @Published private(set) var validatedMode: DeviceMode?

    private let authRepository: AuthRepository
    private let tokenStore: TokenStoring
    private let deviceAddressStore: DeviceAddressStoring
    private let validateDeviceMode: ValidateDeviceModeUseCase
    private let clearCache: () -> Void

    init(authRepository: AuthRepository,
         tokenStore: TokenStoring,
         deviceAddressStore: DeviceAddressStoring,
         validateDeviceMode: ValidateDeviceModeUseCase,
         clearCache: @escaping () -> Void = { JsonCache.clear() }) {
        self.authRepository = authRepository
        self.tokenStore = tokenStore
        self.deviceAddressStore = deviceAddressStore
        self.validateDeviceMode = validateDeviceMode
        self.clearCache = clearCache
    }

    func login(username: String, password: String) async -> Bool {
        let trimmed = username.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !password.isEmpty else {
            error = "Please enter username and password"
            return false
        }
        error = nil
        needsDeviceAddress = false
        unsupportedMode = nil
        validatedMode = nil
        loading = true
        defer { loading = false }

        do {
            let auth = try await authRepository.login(username: trimmed, password: password)
            guard !auth.accessTokenValue.isEmpty else {
                error = L10n.t("Login failed")
                return false
            }
            tokenStore.setTokens(access: auth.accessTokenValue, refresh: auth.refreshTokenValue)
            let user = try await authRepository.getUser(username: trimmed)
            tokenStore.saveUser(user)

            let address = deviceAddressStore.address
            guard !address.isEmpty else {
                tokenStore.clearTokens()
                needsDeviceAddress = true
                error = L10n.t("Set the device address before signing in")
                return false
            }

            do {
                switch try await validateDeviceMode.execute(address: address) {
                case .quickOrder:
                    clearCache()
                    validatedMode = .quickOrder
                    return true
                case .tableOrder:
                    clearCache()
                    validatedMode = .tableOrder
                    return true
                case .unsupported(let displayMode):
                    tokenStore.clearTokens()
                    self.error = nil
                    unsupportedMode = displayMode
                    return false
                }
            } catch {
                tokenStore.clearTokens()
                self.error = ApiErrorPresenter.serverMessage(for: error,
                                                             prefixFormat: "Device validation failed: %@")
                return false
            }
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Login failed: HTTP %d")
            return false
        }
    }
}
