import Foundation

protocol TokenStoring {
    var accessToken: String { get }
    var refreshToken: String { get }
    var username: String { get }
    var storeName: String { get }
    var brandName: String { get }
    var isLoggedIn: Bool { get }

    func setTokens(access: String, refresh: String)
    func saveUser(_ user: User)
    func clearTokens()
}

struct DefaultTokenStore: TokenStoring {
    var accessToken: String { TokenManager.accessToken }
    var refreshToken: String { TokenManager.refreshToken }
    var username: String { TokenManager.username }
    var storeName: String { TokenManager.storeName }
    var brandName: String { TokenManager.brandName }
    var isLoggedIn: Bool { TokenManager.isLoggedIn }

    func setTokens(access: String, refresh: String) {
        TokenManager.setTokens(access: access, refresh: refresh)
    }

    func saveUser(_ user: User) {
        TokenManager.saveUser(user)
    }

    func clearTokens() {
        TokenManager.clearTokens()
    }
}
