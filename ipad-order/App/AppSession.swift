import Foundation
import Combine

final class AppSession: ObservableObject {
    private let tokenStore: TokenStoring
    @Published var isLoggedIn: Bool
    @Published var unsupportedMode: String?

    init(tokenStore: TokenStoring = DefaultTokenStore()) {
        self.tokenStore = tokenStore
        self.isLoggedIn = tokenStore.isLoggedIn
        FontLoader.registerFonts()
        NotificationCenter.default.addObserver(forName: .didReceiveNotAuthenticated, object: nil, queue: .main) { [weak self] _ in
            self?.isLoggedIn = false
        }
    }

    func logIn() {
        isLoggedIn = true
    }

    func logOut() {
        tokenStore.clearTokens()
        isLoggedIn = false
        unsupportedMode = nil
    }

    func rejectUnsupportedMode(_ mode: String) {
        tokenStore.clearTokens()
        isLoggedIn = false
        unsupportedMode = mode
    }

    func clearUnsupportedMode() {
        unsupportedMode = nil
    }
}

extension Notification.Name {
    static let didReceiveNotAuthenticated = Notification.Name("didReceiveNotAuthenticated")
}
