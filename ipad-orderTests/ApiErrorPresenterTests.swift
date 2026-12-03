import Foundation
import Testing
@testable import ipad_order

struct ApiErrorPresenterTests {

    @Test func anHTTPStatusUsesTheScreenFormat() {
        let message = ApiErrorPresenter.message(for: ApiError.http(500),
                                                httpFormat: "Login failed: HTTP %d")
        #expect(message == L10n.t("Login failed: HTTP %d", 500))
    }

    @Test func aServerMessageIsShownAsWritten() {
        let message = ApiErrorPresenter.customerMessage(
            for: ApiError.server(code: "DUPLICATE_CUSTOMER", message: "Phone already registered"))
        #expect(message == "Phone already registered")
    }

    @Test func aDeviceValidationFailureWrapsTheServerMessage() {
        let message = ApiErrorPresenter.serverMessage(
            for: ApiError.server(code: nil, message: "Unknown device"),
            prefixFormat: "Device validation failed: %@")
        #expect(message == L10n.t("Device validation failed: %@", "Unknown device"))
    }

    @Test func aNonApiErrorFallsBackToTheNetworkMessage() {
        let error = StubError.failed
        let message = ApiErrorPresenter.message(for: error, httpFormat: "Login failed: HTTP %d")
        #expect(message == L10n.t("Network error: %@", error.localizedDescription))
    }
}
