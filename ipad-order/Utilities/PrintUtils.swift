import Foundation

enum PrintUtils {

    static let lineWidth = 32

    // MARK: - Receipt language
    // The receipt follows the app language so the ticket matches the screen the
    // cashier was just looking at. Latin transliterations only, so any ESC/POS
    // printer prints them without a raster pipeline.
    static var receiptLanguage: String { AppLanguage.resolvedCode }

    static func localized(_ key: String, lang: String) -> String {
        if let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
           let bundle = Bundle(path: path) {
            let val = bundle.localizedString(forKey: key, value: nil, table: nil)
            if val != key { return val }
        }
        return NSLocalizedString(key, comment: "")
    }

    static func localized(_ key: String) -> String {
        // Random per call would give mismatched thank_you/see_you languages → pick per receipt below
        return NSLocalizedString(key, comment: "")
    }

    static func buildReceiptText(_ order: Order) -> String {
        var sb = ""
        sb += centered("KOPI HARMONI")
        sb += separator()
        sb += row("Order", order.orderNoValue)
        sb += row("Date", TimeUtils.toJakarta(order.createdAtValue))
        sb += row("Type", order.storeServiceName)
        sb += row("Cust", order.customerNameValue)
        sb += separator()
        if let details = order.orderDetails {
            for detail in details {
                sb += "\(detail.productName ?? "")\n"
                if let skus = detail.orderDetailSkus {
                    for sku in skus {
                        let left = "  \(sku.skuName ?? "") x\(Int(sku.quantityValue))"
                        let right = CurrencyUtils.formatRp(sku.amountValue)
                        sb += twoCol(left: left, right: right)
                        // The choices belong to this variant, so they print under it.
                        for group in detail.customizations(forSku: sku) {
                            if !group.name.isEmpty {
                                sb += customizationGroupLine(group.name)
                            }
                            for opt in group.items {
                                sb += customizationOptionLine(opt, showPrice: true)
                            }
                        }
                        for group in detail.comboSelections(forSku: sku) {
                            if !group.name.isEmpty {
                                sb += customizationGroupLine(group.name)
                            }
                            for item in group.items {
                                sb += comboSelectionLine(item, showPrice: true)
                            }
                        }
                    }
                }
                // Older orders stored the choices against the product line only.
                for group in detail.unattachedCustomizationsByGroup {
                    if !group.name.isEmpty {
                        sb += customizationGroupLine(group.name)
                    }
                    for opt in group.items {
                        sb += customizationOptionLine(opt, showPrice: true)
                    }
                }
                for group in detail.unattachedComboSelectionsByGroup {
                    if !group.name.isEmpty {
                        sb += customizationGroupLine(group.name)
                    }
                    for item in group.items {
                        sb += comboSelectionLine(item, showPrice: true)
                    }
                }
            }
        }
        sb += separator()
        sb += twoCol(left: "Sub Total", right: CurrencyUtils.formatRp(order.subTotalValue))
        sb += twoCol(left: "Discount", right: CurrencyUtils.formatRp(order.discountTotalValue))
        sb += twoCol(left: "TOTAL", right: CurrencyUtils.formatRp(order.grandTotalValue))
        sb += twoCol(left: "Payment", right: order.paymentName)
        if !order.remarkValue.isEmpty {
            sb += twoCol(left: "Note", right: order.remarkValue)
        }
        sb += separator()
        // Footer follows the app language.
        let lang = AppLanguage.resolvedCode
        sb += centered(localized("receipt.thank_you", lang: lang))
        sb += centered(localized("receipt.see_you", lang: lang))
        return sb
    }

    static func buildTableReceiptText(table: String, orders: [Order],
                                      subtotal: Double, serviceCharge: Double,
                                      tax: Double, total: Double,
                                      customer: String, paymentName: String) -> String {
        var sb = ""
        sb += centered("KOPI HARMONI")
        sb += separator()
        sb += row("Table", table)
        sb += row("Date", TimeUtils.toJakarta(orders.first?.createdAtValue ?? ""))
        sb += row("Cust", customer)
        sb += row("Payment", paymentName)
        sb += separator()
        for order in orders {
            sb += row("Order", order.orderNoValue)
            guard let details = order.orderDetails else { continue }
            for detail in details {
                sb += "\(detail.productName ?? "")\n"
                if let skus = detail.orderDetailSkus {
                    for sku in skus {
                        let left = "  \(sku.skuName ?? "") x\(Int(sku.quantityValue))"
                        let right = CurrencyUtils.formatRp(sku.amountValue)
                        sb += twoCol(left: left, right: right)
                        for group in detail.customizations(forSku: sku) {
                            if !group.name.isEmpty { sb += customizationGroupLine(group.name) }
                            for opt in group.items {
                                sb += customizationOptionLine(opt, showPrice: true)
                            }
                        }
                        for group in detail.comboSelections(forSku: sku) {
                            if !group.name.isEmpty { sb += customizationGroupLine(group.name) }
                            for item in group.items {
                                sb += comboSelectionLine(item, showPrice: true)
                            }
                        }
                    }
                }
                for group in detail.unattachedCustomizationsByGroup {
                    if !group.name.isEmpty { sb += customizationGroupLine(group.name) }
                    for opt in group.items {
                        sb += customizationOptionLine(opt, showPrice: true)
                    }
                }
                for group in detail.unattachedComboSelectionsByGroup {
                    if !group.name.isEmpty { sb += customizationGroupLine(group.name) }
                    for item in group.items {
                        sb += comboSelectionLine(item, showPrice: true)
                    }
                }
            }
            sb += separator()
        }
        sb += twoCol(left: "Sub Total", right: CurrencyUtils.formatRp(subtotal))
        let discount = orders.reduce(0) { $0 + $1.discountTotalValue }
        if discount > 0 {
            sb += twoCol(left: "Discount", right: "-\(CurrencyUtils.formatRp(discount))")
        }
        if serviceCharge > 0 {
            sb += twoCol(left: "Service", right: CurrencyUtils.formatRp(serviceCharge))
        }
        if tax > 0 {
            sb += twoCol(left: "Tax", right: CurrencyUtils.formatRp(tax))
        }
        sb += separator()
        sb += twoCol(left: "TOTAL", right: CurrencyUtils.formatRp(total))
        sb += separator()
        let lang = AppLanguage.resolvedCode
        sb += centered(localized("receipt.thank_you", lang: lang))
        sb += centered(localized("receipt.see_you", lang: lang))
        return sb
    }

    static func buildKitchenTexts(items: [CartItem], categories: [Category],
                                  storeServiceTypesId: Int, customer: String,
                                  remark: String) -> [String] {
        guard !items.isEmpty else { return [] }

        var productGroups: [Int: (name: String, categoryId: Int, items: [CartItem])] = [:]
        for item in items {
            if var group = productGroups[item.productId] {
                group.items.append(item)
                productGroups[item.productId] = group
            } else {
                productGroups[item.productId] = (item.productName, item.categoryId, [item])
            }
        }

        let sortedGroups = productGroups.values.sorted { $0.name < $1.name }
        let groupsByCategory = Dictionary(grouping: sortedGroups, by: { $0.categoryId })
        let trimmedRemark = remark.trimmingCharacters(in: .whitespacesAndNewlines)

        return groupsByCategory.keys.sorted().map { categoryId in
            var sb = ""
            sb += "KOPI HARMONI - KP\n----------------------------\n"
            sb += "Type   : \(storeServiceTypesId == 3 ? "TAKE AWAY" : "DINE IN")\n"
            sb += "Cust : \(customer)\n"
            if !trimmedRemark.isEmpty { sb += "Note : \(trimmedRemark)\n" }
            sb += "\n"
            let name = categories.first(where: { $0.id == categoryId })?.name ?? "CATEGORY \(categoryId)"
            sb += "== \(name) ==\n"
            for group in groupsByCategory[categoryId] ?? [] {
                sb += group.name + "\n"
                for item in group.items {
                    sb += "  \(item.skuName) x \(item.quantity)\n"
                    for customization in item.customizations {
                        sb += "    - \(customization.displayName)\n"
                    }
                    for combo in item.comboSelections {
                        sb += "    - \(combo.groupedDisplayName)\n"
                    }
                }
            }
            sb += "----------------------------\n"
            return sb
        }
    }

    static func buildKitchenTexts(_ order: Order) -> [String] {
        guard let details = order.orderDetails, !details.isEmpty else { return [] }
        let grouped = Dictionary(grouping: details, by: { $0.categoryId ?? 0 })
        let sortedGroups = grouped.sorted(by: { $0.key < $1.key })
        let categories = JsonCache.readCategories() ?? []
        return sortedGroups.map { group in
            var sb = ""
            sb += centered("KOPI HARMONI - KP")
            sb += separator()
            sb += row("Order", order.orderNoValue)
            sb += row("Type", order.storeServiceName)
            sb += row("Cust", order.customerNameValue)
            if !order.remarkValue.isEmpty {
                sb += row("Note", order.remarkValue)
            }
            sb += separator()
            let name = categories.first(where: { $0.id == group.key })?.name ?? "CATEGORY \(group.key)"
            sb += centered("== \(name) ==")
            for detail in group.value {
                sb += "\(detail.productName ?? "")\n"
                if let remark = detail.remark?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !remark.isEmpty {
                    sb += row("  Note", remark)
                }
                if let skus = detail.orderDetailSkus {
                    for sku in skus {
                        sb += twoCol(left: "  \(sku.skuName ?? "") x\(Int(sku.quantityValue))", right: "")
                        for cGroup in detail.customizations(forSku: sku) {
                            if !cGroup.name.isEmpty {
                                sb += customizationGroupLine(cGroup.name)
                            }
                            for opt in cGroup.items {
                                sb += customizationOptionLine(opt, showPrice: false)
                            }
                        }
                        for cGroup in detail.comboSelections(forSku: sku) {
                            if !cGroup.name.isEmpty {
                                sb += customizationGroupLine(cGroup.name)
                            }
                            for item in cGroup.items {
                                sb += comboSelectionLine(item, showPrice: false)
                            }
                        }
                    }
                }
                for cGroup in detail.unattachedCustomizationsByGroup {
                    if !cGroup.name.isEmpty {
                        sb += customizationGroupLine(cGroup.name)
                    }
                    for opt in cGroup.items {
                        sb += customizationOptionLine(opt, showPrice: false)
                    }
                }
                for cGroup in detail.unattachedComboSelectionsByGroup {
                    if !cGroup.name.isEmpty {
                        sb += customizationGroupLine(cGroup.name)
                    }
                    for item in cGroup.items {
                        sb += comboSelectionLine(item, showPrice: false)
                    }
                }
            }
            sb += separator()
            return sb
        }
    }

    /// Combined kitchen text for preview (all category tickets joined).
    static func buildKitchenText(_ order: Order) -> String {
        let tickets = buildKitchenTexts(order)
        guard !tickets.isEmpty else {
            var sb = ""
            sb += centered("KOPI HARMONI - KP")
            sb += separator()
            sb += row("Order", order.orderNoValue)
            sb += row("Type", order.storeServiceName)
            sb += separator()
            return sb
        }
        return tickets.joined(separator: separator())
    }

    static func buildSettlementText(_ settlement: Settlement) -> String {
        var sb = ""
        sb += "KOPI HARMONI\n"
        sb += "SETTLEMENT\n"
        sb += "----------------------------\n"
        sb += "Total Orders   : \(settlement.totalOrdersValue)\n"
        sb += "Total Sales    : \(CurrencyUtils.formatRp2(settlement.totalSalesValue))\n"
        sb += "Total Discount : \(CurrencyUtils.formatRp2(settlement.totalDiscountsValue))\n"
        sb += "Total Tax      : \(CurrencyUtils.formatRp2(settlement.totalTaxValue))\n"
        sb += "Net Sales      : \(CurrencyUtils.formatRp2(settlement.totalNetSalesValue))\n"
        if let breakdown = settlement.paymentBreakdown {
            for (key, value) in breakdown.sorted(by: { $0.key < $1.key }) {
                sb += "\(key) : \(CurrencyUtils.formatRp2(value))\n"
            }
        }
        sb += "----------------------------\n"
        return sb
    }

    static func buildSettlementDialogText(_ settlement: Settlement) -> String {
        var sb = ""
        sb += "Total Orders : \(settlement.totalOrdersValue)\n"
        sb += "Total Sales : \(CurrencyUtils.formatRp2(settlement.totalSalesValue))\n"
        sb += "Total Discounts : \(CurrencyUtils.formatRp2(settlement.totalDiscountsValue))\n"
        sb += "Total Tax : \(CurrencyUtils.formatRp2(settlement.totalTaxValue))\n"
        sb += "Total Net Sales : \(CurrencyUtils.formatRp2(settlement.totalNetSalesValue))\n\n"
        if let breakdown = settlement.paymentBreakdown {
            for (key, value) in breakdown.sorted(by: { $0.key < $1.key }) {
                sb += "\(key) : \(CurrencyUtils.formatRp2(value))\n"
            }
        }
        return sb
    }

    static func buildSettlementPrintText(_ settlement: Settlement) -> String {
        var sb = "== SETTLEMENT REPORT =="
        sb += "\nTotal Orders : \(settlement.totalOrdersValue)"
        sb += "\nTotal Sales : \(CurrencyUtils.formatRp2(settlement.totalSalesValue))"
        sb += "\nTotal Discounts : \(CurrencyUtils.formatRp2(settlement.totalDiscountsValue))"
        sb += "\nTotal Tax : \(CurrencyUtils.formatRp2(settlement.totalTaxValue))"
        sb += "\nTotal Net Sales : \(CurrencyUtils.formatRp2(settlement.totalNetSalesValue))"
        sb += "\n\nPayment Breakdown:"
        if let breakdown = settlement.paymentBreakdown {
            for (key, value) in breakdown.sorted(by: { $0.key < $1.key }) {
                sb += "\n\(key) : \(CurrencyUtils.formatRp2(value))"
            }
        }
        return sb
    }

    // MARK: - Customization lines (receipt + kitchen share the same hierarchy)

    /// Group header, e.g. `    * Sugar`. Keeps the customization (group) name
    /// visible above its options so both print on receipt and kitchen tickets.
    static func customizationGroupLine(_ name: String, width: Int = lineWidth) -> String {
        let prefix = "    * "
        let clipped = String(name.prefix(max(4, width - prefix.count)))
        return prefix + clipped + "\n"
    }

    /// One option under its group, e.g. `      - Less Sugar ×2 +Rp.5.000`.
    /// Receipts show the surcharge; kitchen tickets omit it (qty is what matters).
    /// Long names wrap onto continuation lines instead of being truncated.
    static func customizationOptionLine(_ opt: OrderDetailSkuCustomization,
                                        showPrice: Bool,
                                        width: Int = lineWidth) -> String {
        let indent = "      - "
        if showPrice, opt.priceValue > 0 {
            let price = "+\(CurrencyUtils.formatRp(opt.amountValue))"
            return twoCol(left: indent + opt.displayName, right: price, width: width)
        }
        let line = indent + opt.displayName
        guard line.count > width else { return line + "\n" }
        var out = ""
        var remainder = opt.displayName
        var first = true
        while !remainder.isEmpty {
            let pref = first ? indent : "        "
            first = false
            let room = max(4, width - pref.count)
            let chunk = String(remainder.prefix(room))
            remainder = String(remainder.dropFirst(chunk.count))
            out += pref + chunk + "\n"
        }
        return out
    }

    /// One combo component under its group, e.g. `      - Kentang Regular x2 +Rp.5.000`.
    /// Receipts show the extra charge; kitchen tickets omit it.
    static func comboSelectionLine(_ selection: OrderDetailComboSelection,
                                   showPrice: Bool,
                                   width: Int = lineWidth) -> String {
        let indent = "      - "
        let label = "\(selection.componentProductNameValue.isEmpty ? "" : selection.componentProductNameValue + " ")\(selection.componentSkuNameValue)"
        let name = selection.quantityValue > 1 ? "\(label) x\(selection.quantityValue)" : label
        let priceText = showPrice && selection.extraChargeValue > 0
            ? "+\(CurrencyUtils.formatRp(selection.extraChargeValue))" : ""
        if !priceText.isEmpty,
           indent.count + name.count + 1 + priceText.count <= width {
            return twoCol(left: indent + name, right: priceText, width: width)
        }
        var out = ""
        var remainder = name
        var first = true
        while !remainder.isEmpty {
            let pref = first ? indent : "        "
            first = false
            let room = max(4, width - pref.count)
            let chunk = String(remainder.prefix(room))
            remainder = String(remainder.dropFirst(chunk.count))
            out += pref + chunk + "\n"
        }
        if !priceText.isEmpty {
            // Surcharge did not fit beside the name; give it its own right-aligned
            // continuation line rather than truncating the component name.
            out += twoCol(left: "", right: priceText, width: width)
        }
        return out
    }

    // MARK: - Layout helpers

    static func separator() -> String {
        String(repeating: "-", count: lineWidth) + "\n"
    }

    static func centered(_ text: String, width: Int = lineWidth) -> String {
        let count = text.count
        if count >= width { return text + "\n" }
        let totalPad = width - count
        let leftPad = totalPad / 2
        let rightPad = totalPad - leftPad
        return String(repeating: " ", count: leftPad) + text
            + String(repeating: " ", count: rightPad) + "\n"
    }

    static func row(_ label: String, _ value: String, width: Int = lineWidth) -> String {
        twoCol(left: "\(label):", right: value, width: width)
    }

    static func twoCol(left: String, right: String, width: Int = lineWidth) -> String {
        var leftText = left
        var rightText = right
        let spaceNeeded = width - leftText.count - rightText.count
        if spaceNeeded < 1 {
            if rightText.isEmpty {
                leftText = String(leftText.prefix(width))
            } else {
                let maxLeft = max(4, width - rightText.count - 1)
                leftText = String(leftText.prefix(maxLeft))
            }
            return leftText + " " + rightText + "\n"
        }
        let padding = String(repeating: " ", count: spaceNeeded)
        return leftText + padding + rightText + "\n"
    }
}
