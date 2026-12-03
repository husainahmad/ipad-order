import Foundation

enum ApiErrorPresenter {

    static func message(for error: Error, httpFormat: String) -> String {
        guard let apiError = error as? ApiError else {
            return L10n.t("Network error: %@", error.localizedDescription)
        }
        if case .http(let code) = apiError {
            return L10n.t(httpFormat, code)
        }
        return apiError.localizedDescription
    }

    static func customerMessage(for error: Error) -> String {
        guard let apiError = error as? ApiError else { return error.localizedDescription }
        switch apiError {
        case .server(_, let message):
            return message
        case .http(let code):
            return L10n.t("Request failed: HTTP %d", code)
        default:
            return apiError.localizedDescription
        }
    }

    static func serverMessage(for error: Error, prefixFormat: String) -> String {
        if let apiError = error as? ApiError,
           case .server(_, let message) = apiError,
           !message.isEmpty {
            return L10n.t(prefixFormat, message)
        }
        return L10n.t(prefixFormat, error.localizedDescription)
    }

    static func message(for error: Error) -> String {
        (error as? ApiError)?.localizedDescription
            ?? L10n.t("Network error: %@", error.localizedDescription)
    }

    static func rawMessage(for error: Error) -> String {
        error.localizedDescription
    }
}
