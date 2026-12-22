import Foundation

protocol AppConfiguring {
    var host: String { get }
    var port: Int { get }
    var scheme: String { get }
    var baseURL: String { get }

    func save(host: String, port: Int, scheme: String)
}

struct DefaultAppConfig: AppConfiguring {
    var host: String { ConfigManager.host }
    var port: Int { ConfigManager.port }
    var scheme: String { ConfigManager.scheme }
    var baseURL: String { "\(scheme)://\(host):\(port)/" }

    func save(host: String, port: Int, scheme: String) {
        ConfigManager.save(host: host, port: port, scheme: scheme)
    }
}
