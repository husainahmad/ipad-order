import Foundation

protocol OrderDraftStoring {
    func load(for username: String) throws -> [PersistedOrderTab]
    func save(_ drafts: [PersistedOrderTab], for username: String) throws
}

struct UserDefaultsOrderDraftStore: OrderDraftStoring {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    func load(for username: String) throws -> [PersistedOrderTab] {
        guard let data = defaults.data(forKey: Self.key(for: username)) else {
            return []
        }
        do {
            return try JSONDecoder().decode([PersistedOrderTab].self, from: data)
        } catch {
            defaults.removeObject(forKey: Self.key(for: username))
            throw error
        }
    }

    func save(_ drafts: [PersistedOrderTab], for username: String) throws {
        let data = try JSONEncoder().encode(drafts)
        defaults.set(data, forKey: Self.key(for: username))
    }

    private static func key(for username: String) -> String {
        let user = username.trimmingCharacters(in: .whitespacesAndNewlines)
        return "pos_order_drafts_v1_" + (user.isEmpty ? "default" : user)
    }
}
