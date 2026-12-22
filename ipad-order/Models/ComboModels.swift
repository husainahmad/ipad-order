import Foundation

// MARK: - Catalogue combo definition

/// One selectable group of a combo product, for example "Side" or "Drink".
struct ProductComboGroup: Codable, Identifiable, Hashable {
    let id: Int
    let productId: Int?
    let name: String?
    let required: Bool?
    let minSelect: Int?
    let maxSelect: Int?
    let sortOrder: Int?
    let items: [ProductComboGroupItem]?

    var nameValue: String { name ?? "" }

    var sortedItems: [ProductComboGroupItem] {
        (items ?? []).sorted {
            ($0.sortOrder ?? 0, $0.id) < ($1.sortOrder ?? 0, $1.id)
        }
    }

    /// The fewest distinct components the customer must pick from this group.
    /// A required group always needs at least one, matching the menu service.
    var minCount: Int {
        max(0, minSelect ?? 0, required == true ? 1 : 0)
    }

    /// The most distinct components the customer may pick.
    var maxCount: Int {
        max(1, maxSelect ?? sortedItems.count)
    }

    var allowsMultiple: Bool { maxCount > 1 }
}

/// One component product/SKU offered inside a combo group, with the catalogue's
/// names and the extra charge it adds to one combo unit.
struct ProductComboGroupItem: Codable, Identifiable, Hashable {
    let id: Int
    let groupId: Int?
    let componentProductId: Int
    let componentSkuId: Int
    let defaultQty: Int?
    let minQty: Int?
    let maxQty: Int?
    let sortOrder: Int?
    let componentProductName: String?
    let componentSkuName: String?
    let componentSkuPrice: Double?
    let extraCharge: Double?

    var componentProductNameValue: String { componentProductName ?? "" }
    var componentSkuNameValue: String { componentSkuName ?? "" }

    /// Name shown on the picker and receipt, e.g. "Kentang · Regular".
    var displayName: String {
        switch (componentProductNameValue.isEmpty, componentSkuNameValue.isEmpty) {
        case (false, false): return "\(componentProductNameValue) · \(componentSkuNameValue)"
        case (false, true): return componentProductNameValue
        case (true, false): return componentSkuNameValue
        default: return "Item \(componentSkuId)"
        }
    }

    var extraChargeValue: Double { extraCharge ?? 0 }
    var minQuantity: Int { Swift.max(1, minQty ?? 1) }
    var maxQuantity: Int { Swift.max(minQuantity, maxQty ?? minQuantity) }
    var defaultQuantity: Int {
        let value = defaultQty ?? minQuantity
        return Swift.min(maxQuantity, Swift.max(minQuantity, value))
    }
}

// MARK: - Cart-side selection

/// One combo component the cashier picked, stored on the cart line so the cart,
/// summary and kitchen ticket can name it. Only the ids and quantity travel to
/// the order service; names and extra charges are resolved from the catalogue.
struct SelectedComboComponent: Codable, Hashable, Identifiable {
    let groupId: Int
    let groupName: String
    let componentProductId: Int
    let componentProductName: String
    let componentSkuId: Int
    let componentSkuName: String
    var quantity: Int
    let extraCharge: Double

    var id: String { "\(groupId)-\(componentSkuId)" }

    /// Estimate only: the order service re-resolves the real extra charge from
    /// the catalogue at the operator's tier.
    var lineExtra: Double { extraCharge * Double(max(1, quantity)) }

    var displayName: String {
        let base: String
        if componentProductName.isEmpty {
            base = componentSkuName
        } else if componentSkuName.isEmpty {
            base = componentProductName
        } else {
            base = "\(componentProductName) \(componentSkuName)"
        }
        return quantity > 1 ? "\(base) ×\(quantity)" : base
    }

    var groupedDisplayName: String {
        guard !groupName.isEmpty else { return displayName }
        return "\(groupName): \(displayName)"
    }
}

// MARK: - Wire request shapes

/// One combo group as the order service expects it on `OrderDetailSkuRequest`.
struct OrderComboComponentRequest: Codable, Hashable {
    let componentProductId: Int
    let componentSkuId: Int
    let quantity: Int
}

struct OrderComboGroupRequest: Codable, Hashable {
    let groupId: Int
    let items: [OrderComboComponentRequest]
}

extension Array where Element == SelectedComboComponent {
    /// Grouped by combo group, in the order service's request shape.
    var comboRequests: [OrderComboGroupRequest] {
        Dictionary(grouping: self, by: { $0.groupId })
            .sorted(by: { $0.key < $1.key })
            .map { groupId, choices in
                OrderComboGroupRequest(
                    groupId: groupId,
                    items: choices
                        .sorted(by: { $0.componentSkuId < $1.componentSkuId })
                        .map {
                            OrderComboComponentRequest(componentProductId: $0.componentProductId,
                                                       componentSkuId: $0.componentSkuId,
                                                       quantity: Swift.max(1, $0.quantity))
                        })
            }
    }

    /// Stable keys for the cart line identity.
    var comboKeys: [String] {
        map { "\($0.groupId)_\($0.componentSkuId)_\(Swift.max(1, $0.quantity))" }.sorted()
    }

    /// Display summary for the cart and confirm screens.
    var displaySummary: String {
        Dictionary(grouping: self, by: { $0.groupId })
            .sorted(by: { $0.key < $1.key })
            .map { _, choices in
                let groupName = choices.first?.groupName ?? ""
                let names = choices
                    .sorted(by: { $0.componentSkuId < $1.componentSkuId })
                    .map(\.displayName)
                    .joined(separator: ", ")
                return groupName.isEmpty ? names : "\(groupName): \(names)"
            }
            .joined(separator: " • ")
    }
}

// MARK: - Picker selection state

/// In-progress combo answers for one product. Keyed by group id and the
/// component SKU id, holding how many units of that component one combo carries.
/// Counts distinct selected items against min/max, matching the menu service.
struct ComboSelection: Equatable {
    private(set) var selected: [Int: [Int: Int]] = [:]

    func quantity(of item: ProductComboGroupItem, in group: ProductComboGroup) -> Int {
        selected[group.id]?[item.componentSkuId] ?? 0
    }

    func isSelected(_ item: ProductComboGroupItem, in group: ProductComboGroup) -> Bool {
        quantity(of: item, in: group) > 0
    }

    /// How many distinct components are chosen in a group.
    func distinctCount(in group: ProductComboGroup) -> Int {
        (selected[group.id] ?? [:]).values.filter { $0 > 0 }.count
    }

    /// Whether a tap on an unselected item would be accepted.
    func canAdd(_ item: ProductComboGroupItem, in group: ProductComboGroup) -> Bool {
        if isSelected(item, in: group) { return true }
        if group.allowsMultiple { return distinctCount(in: group) < group.maxCount }
        return true
    }

    func canIncrement(_ item: ProductComboGroupItem, in group: ProductComboGroup) -> Bool {
        isSelected(item, in: group) && quantity(of: item, in: group) < item.maxQuantity
    }

    mutating func toggle(_ item: ProductComboGroupItem, in group: ProductComboGroup) {
        if isSelected(item, in: group) {
            selected[group.id]?[item.componentSkuId] = nil
            if selected[group.id]?.isEmpty == true { selected.removeValue(forKey: group.id) }
            return
        }
        if !group.allowsMultiple {
            selected[group.id] = [item.componentSkuId: item.defaultQuantity]
            return
        }
        guard distinctCount(in: group) < group.maxCount else { return }
        selected[group.id, default: [:]][item.componentSkuId] = item.defaultQuantity
    }

    mutating func increment(_ item: ProductComboGroupItem, in group: ProductComboGroup) {
        guard isSelected(item, in: group) else {
            toggle(item, in: group)
            return
        }
        let current = quantity(of: item, in: group)
        guard current < item.maxQuantity else { return }
        selected[group.id]?[item.componentSkuId] = current + 1
    }

    mutating func decrement(_ item: ProductComboGroupItem, in group: ProductComboGroup) {
        guard let current = selected[group.id]?[item.componentSkuId], current > 0 else { return }
        if current > item.minQuantity {
            selected[group.id]?[item.componentSkuId] = current - 1
        } else {
            selected[group.id]?[item.componentSkuId] = nil
            if selected[group.id]?.isEmpty == true { selected.removeValue(forKey: group.id) }
        }
    }

    /// Resolves the selection into cart-ready values. Groups short of their
    /// minimum distinct count are dropped so the operator is warned before
    /// sending a line the menu service would reject.
    func resolved(from groups: [ProductComboGroup]) -> [SelectedComboComponent] {
        var result: [SelectedComboComponent] = []
        for group in groups {
            let picks = selected[group.id] ?? [:]
            guard picks.values.filter({ $0 > 0 }).count >= group.minCount else { continue }
            for item in group.sortedItems {
                let qty = picks[item.componentSkuId] ?? 0
                guard qty > 0 else { continue }
                result.append(SelectedComboComponent(groupId: group.id,
                                                     groupName: group.nameValue,
                                                     componentProductId: item.componentProductId,
                                                     componentProductName: item.componentProductNameValue,
                                                     componentSkuId: item.componentSkuId,
                                                     componentSkuName: item.componentSkuNameValue,
                                                     quantity: qty,
                                                     extraCharge: item.extraChargeValue))
            }
        }
        return result
    }

    /// Groups the operator must still resolve before the line can be added.
    func unmetRequirements(in groups: [ProductComboGroup]) -> [ProductComboGroup] {
        groups.filter { distinctCount(in: $0) < $0.minCount }
    }
}
