import Foundation

protocol AppConfiguring {
    var host: String { get }
    var port: Int { get }
    var baseURL: String { get }

    func save(host: String, port: Int)
}

struct DefaultAppConfig: AppConfiguring {
    var host: String { ConfigManager.host }
    var port: Int { ConfigManager.port }
    var baseURL: String { "http://\(host):\(port)/" }

    func save(host: String, port: Int) {
        ConfigManager.save(host: host, port: port)
    }
}
