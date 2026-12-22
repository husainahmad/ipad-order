import Foundation

enum OrderRequestBuilder {

    private struct LineGroupKey: Hashable {
        let productId: Int
        let remark: String?
    }

    static func buildDetails(items: [CartItem]) -> [OrderDetailRequest] {
        var grouped: [LineGroupKey: [CartItem]] = [:]
        for item in items {
            let key = LineGroupKey(productId: item.productId, remark: item.remark)
            grouped[key, default: []].append(item)
        }
        let sortedGroups = grouped.values.sorted {
            let left = ($0.first?.productName ?? "", $0.first?.remark ?? "")
            let right = ($1.first?.productName ?? "", $1.first?.remark ?? "")
            return left < right
        }
        var details: [OrderDetailRequest] = []
        for group in sortedGroups {
            guard let first = group.first else { continue }
            let skus = group.map {
                OrderDetailSkuRequest(skuId: $0.skuId,
                                      skuName: $0.skuName,
                                      quantity: $0.quantity,
                                      customizations: $0.customizationRequests,
                                      comboSelections: $0.comboRequests)
            }
            details.append(OrderDetailRequest(productId: first.productId,
                                              productName: first.productName,
                                              categoryId: first.categoryId,
                                              orderDetailSkus: skus,
                                              remark: first.remark))
        }
        return details
    }

    static func buildTableOrder(table: DiningTable, customerName: String,
                                items: [CartItem]) -> OrderRequest {
        OrderRequest(storeServiceTypesId: 1,
                     customerName: customerName,
                     customerId: -1,
                     customerPhone: "",
                     remark: "",
                     orderDetails: buildDetails(items: items),
                     discount: "0",
                     tableId: table.id,
                     tableNumber: String(table.id))
    }
}
