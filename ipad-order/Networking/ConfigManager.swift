import Foundation

enum ConfigManager {

    private static let defaults = UserDefaults.standard
    private static let keyHost = "server_host"
    private static let keyPort = "server_port"
    private static let keyScheme = "server_scheme"

    private static let defaultHost = "pos-harmoni.my.id"
    private static let defaultPort = 443
    private static let defaultScheme = "https"

    static var host: String {
        defaults.string(forKey: keyHost) ?? defaultHost
    }

    static var port: Int {
        let p = defaults.integer(forKey: keyPort)
        return p > 0 ? p : defaultPort
    }

    static var scheme: String {
        defaults.string(forKey: keyScheme) ?? defaultScheme
    }

    static func save(host: String, port: Int, scheme: String) {
        var trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedScheme = scheme.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let range = trimmed.range(of: "://") {
            resolvedScheme = String(trimmed[..<range.lowerBound]).lowercased()
            trimmed = String(trimmed[range.upperBound...])
        }
        if let slash = trimmed.firstIndex(of: "/") {
            trimmed = String(trimmed[..<slash])
        }
        if resolvedScheme != "http" && resolvedScheme != "https" {
            resolvedScheme = defaultScheme
        }
        defaults.set(trimmed.isEmpty ? defaultHost : trimmed, forKey: keyHost)
        defaults.set(port <= 0 ? defaultPort : port, forKey: keyPort)
        defaults.set(resolvedScheme, forKey: keyScheme)
    }

    static var baseAuth: String { "\(scheme)://\(host):\(port)/" }
    static var baseMenu: String { "\(scheme)://\(host):\(port)/" }
    static var baseOrder: String { "\(scheme)://\(host):\(port)/" }
    static var baseCustomer: String { "\(scheme)://\(host):\(port)/" }
}
