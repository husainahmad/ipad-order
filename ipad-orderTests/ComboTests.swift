import Foundation
import Testing
@testable import ipad_order

@MainActor
struct ComboTests {

    private func item(_ id: Int, sku: Int, qty: Int = 1, productId: Int = 20) -> ProductComboGroupItem {
        ProductComboGroupItem(id: id, groupId: 100, componentProductId: 30,
                              componentSkuId: sku, defaultQty: qty, minQty: 1, maxQty: 3,
                              sortOrder: id, componentProductName: "Kentang",
                              componentSkuName: "Regular", componentSkuPrice: 5000,
                              extraCharge: 1000)
    }

    private func group(_ id: Int, required: Bool, min: Int, max: Int,
                       items: [ProductComboGroupItem]) -> ProductComboGroup {
        ProductComboGroup(id: id, productId: 20, name: "Side", required: required,
                          minSelect: min, maxSelect: max, sortOrder: 0, items: items)
    }

    @Test func decodingAComboProductCarriesItsGroupsAndType() throws {
        let json = """
        {"id":20,"name":"Paket Hemat","categoryId":1,"skus":[],\
        "type":"COMBO","comboGroups":[\
        {"id":100,"productId":20,"name":"Side","required":true,"minSelect":1,"maxSelect":2,\
        "items":[{"id":1,"groupId":100,"componentProductId":30,"componentSkuId":40,\
        "componentProductName":"Kentang","componentSkuName":"Regular","extraCharge":1000}]}]}
        """.data(using: .utf8)!

        let product = try JSONDecoder().decode(Product.self, from: json)

        #expect(product.isCombo)
        #expect(product.comboGroups?.count == 1)
        #expect(product.comboGroups?.first?.minCount == 1)
        #expect(product.comboGroups?.first?.maxCount == 2)
        #expect(product.comboGroups?.first?.sortedItems.first?.displayName == "Kentang · Regular")
    }

    @Test func aSimpleProductIsNotACombo() throws {
        let json = """
        {"id":1,"name":"Coffee","categoryId":1,"type":"SIMPLE","skus":[]}
        """.data(using: .utf8)!
        let product = try JSONDecoder().decode(Product.self, from: json)
        #expect(!product.isCombo)
    }

    @Test func comboSelectionEnforcesGroupMinimumAndMaximum() {
        let side = group(100, required: true, min: 1, max: 2,
                         items: [item(1, sku: 40), item(2, sku: 41), item(3, sku: 42)])
        var selection = ComboSelection()

        #expect(selection.unmetRequirements(in: [side]).count == 1)
        selection.toggle(side.sortedItems[0], in: side)
        #expect(selection.unmetRequirements(in: [side]).isEmpty)
        // A group allowing more than one selection accumulates distinct items.
        selection.toggle(side.sortedItems[1], in: side)
        #expect(selection.distinctCount(in: side) == 2)
        #expect(selection.isSelected(side.sortedItems[0], in: side))
        #expect(selection.isSelected(side.sortedItems[1], in: side))

        // Already at maxSelect: another unselected item is refused.
        let third = side.sortedItems[2]
        #expect(!selection.canAdd(third, in: side))
        selection.toggle(third, in: side)
        #expect(!selection.isSelected(third, in: side))
    }

    @Test func aSingleSelectComboGroupReplacesThePreviousChoice() {
        let drink = group(101, required: true, min: 1, max: 1,
                          items: [item(10, sku: 50), item(11, sku: 51)])
        var selection = ComboSelection()

        selection.toggle(drink.sortedItems[0], in: drink)
        selection.toggle(drink.sortedItems[1], in: drink)

        #expect(selection.distinctCount(in: drink) == 1)
        #expect(!selection.isSelected(drink.sortedItems[0], in: drink))
        #expect(selection.isSelected(drink.sortedItems[1], in: drink))
    }

    @Test func comboComponentQuantityStaysWithinTheItemRange() {
        let side = group(100, required: true, min: 1, max: 1, items: [item(1, sku: 40, qty: 1)])
        let option = side.sortedItems[0]
        var selection = ComboSelection()

        selection.toggle(option, in: side)
        #expect(selection.quantity(of: option, in: side) == 1)
        selection.increment(option, in: side)
        selection.increment(option, in: side)
        // maxQty is 3.
        #expect(selection.quantity(of: option, in: side) == 3)
        #expect(!selection.canIncrement(option, in: side))
        selection.increment(option, in: side)
        #expect(selection.quantity(of: option, in: side) == 3)

        selection.decrement(option, in: side)
        #expect(selection.quantity(of: option, in: side) == 2)
    }

    @Test func resolvedDropsGroupsShortOfMinimumAndKeepsComponentNames() {
        let side = group(100, required: true, min: 1, max: 1, items: [item(1, sku: 40)])
        var selection = ComboSelection()
        #expect(selection.resolved(from: [side]).isEmpty)

        selection.toggle(side.sortedItems[0], in: side)
        let resolved = selection.resolved(from: [side])

        #expect(resolved.count == 1)
        #expect(resolved[0].groupId == 100)
        #expect(resolved[0].componentProductId == 30)
        #expect(resolved[0].componentSkuId == 40)
        #expect(resolved[0].componentProductName == "Kentang")
        #expect(resolved[0].componentSkuName == "Regular")
        #expect(resolved[0].extraCharge == 1000)
        #expect(resolved[0].groupedDisplayName == "Side: Kentang Regular")
    }

    @Test func aCartItemRoundTripsThroughTheDraftStoreWithItsComboSelections() throws {
        let original = CartItem(productId: 20, productName: "Paket", categoryId: 1,
                                skuId: 200, skuName: "Paket", price: 20000, quantity: 1,
                                comboSelections: [
                                    SelectedComboComponent(groupId: 100, groupName: "Side",
                                                           componentProductId: 30,
                                                           componentProductName: "Kentang",
                                                           componentSkuId: 40,
                                                           componentSkuName: "Regular",
                                                           quantity: 2, extraCharge: 1000)
                                ], remark: "no sauce")
        let decoded = try JSONDecoder().decode(CartItem.self, from: JSONEncoder().encode(original))

        #expect(decoded == original)
        #expect(decoded.comboSelections.count == 1)
        #expect(decoded.comboSelections[0].quantity == 2)
        #expect(decoded.isCombo)
    }

    @Test func cartItemsWithDifferentComboSelectionsAreDifferentLines() {
        let a = CartItem(productId: 20, productName: "Paket", categoryId: 1,
                         skuId: 200, skuName: "Paket", price: 20000, quantity: 1,
                         comboSelections: [
                            SelectedComboComponent(groupId: 100, groupName: "Side",
                                                   componentProductId: 30,
                                                   componentProductName: "Kentang",
                                                   componentSkuId: 40,
                                                   componentSkuName: "Regular",
                                                   quantity: 1, extraCharge: 1000)
                         ])
        let b = CartItem(productId: 20, productName: "Paket", categoryId: 1,
                         skuId: 200, skuName: "Paket", price: 20000, quantity: 1,
                         comboSelections: [
                            SelectedComboComponent(groupId: 100, groupName: "Side",
                                                   componentProductId: 31,
                                                   componentProductName: "Nasi",
                                                   componentSkuId: 41,
                                                   componentSkuName: "Putih",
                                                   quantity: 1, extraCharge: 0)
                         ])
        let aAgain = CartItem(productId: 20, productName: "Paket", categoryId: 1,
                              skuId: 200, skuName: "Paket", price: 20000, quantity: 1,
                              comboSelections: a.comboSelections)

        #expect(a.lineKey != b.lineKey)
        #expect(a.lineKey == aAgain.lineKey)
        #expect(a.unitPrice == 21000)
    }

    @Test func orderRequestCarriesComboSelectionsAndOmitsThemForSimpleLines() throws {
        let combo = CartItem(productId: 20, productName: "Paket", categoryId: 1,
                             skuId: 200, skuName: "Paket", price: 20000, quantity: 1,
                             comboSelections: [
                                SelectedComboComponent(groupId: 100, groupName: "Side",
                                                       componentProductId: 30,
                                                       componentProductName: "Kentang",
                                                       componentSkuId: 40,
                                                       componentSkuName: "Regular",
                                                       quantity: 2, extraCharge: 1000)
                             ])
        let plain = CartItem(productId: 10, productName: "Coffee", categoryId: 3,
                             skuId: 101, skuName: "Large", price: 50, quantity: 1)

        let details = OrderRequestBuilder.buildDetails(items: [combo, plain])
        let body = try JSONEncoder().encode(details)
        let json = String(data: body, encoding: .utf8) ?? ""

        struct DecodedSku: Decodable {
            let skuId: Int
            let comboSelections: [OrderComboGroupRequest]?
        }
        struct DecodedDetail: Decodable { let orderDetailSkus: [DecodedSku] }

        let decoded = try JSONDecoder().decode([DecodedDetail].self, from: body)
        let skus = decoded.flatMap(\.orderDetailSkus)
        let comboPayload = try #require(skus.first(where: { $0.skuId == 200 })?.comboSelections)
        #expect(comboPayload.count == 1)
        #expect(comboPayload[0].groupId == 100)
        #expect(comboPayload[0].items[0].componentProductId == 30)
        #expect(comboPayload[0].items[0].componentSkuId == 40)
        #expect(comboPayload[0].items[0].quantity == 2)
        #expect(json.contains("\"comboSelections\""))
        // The simple line keeps its original payload without comboSelections.
        let simpleSku = try #require(skus.first(where: { $0.skuId == 101 }))
        #expect(simpleSku.comboSelections == nil)
        #expect(plain.comboRequests.isEmpty)
    }

    @Test func orderRequestBuilderGroupsByProductAndRemarkAndKeepsComboRequests() throws {
        let combo = CartItem(productId: 20, productName: "Paket", categoryId: 1,
                             skuId: 200, skuName: "Paket", price: 20000, quantity: 1,
                             comboSelections: [
                                SelectedComboComponent(groupId: 100, groupName: "Side",
                                                       componentProductId: 30,
                                                       componentProductName: "Kentang",
                                                       componentSkuId: 40,
                                                       componentSkuName: "Regular",
                                                       quantity: 1, extraCharge: 1000)
                             ])
        let details = OrderRequestBuilder.buildDetails(items: [combo])

        #expect(details.count == 1)
        #expect(details[0].orderDetailSkus[0].comboSelections.count == 1)
        #expect(details[0].orderDetailSkus[0].comboSelections[0].groupId == 100)
        #expect(details[0].orderDetailSkus[0].comboSelections[0].items[0].componentSkuId == 40)
    }

    @Test func orderReadBackExposesComboSelectionsUnderTheirSkuLine() throws {
        let json = """
        {"productName":"Paket Hemat","categoryId":1,\
        "orderDetailSkus":[{"id":9001,"skuId":200,"skuName":"Paket","quantity":1,"price":22000,"amount":22000}],\
        "comboSelections":[{"orderDetailSkuId":9001,"groupId":100,"groupName":"Side",\
        "componentProductId":30,"componentProductName":"Kentang",\
        "componentSkuId":40,"componentSkuName":"Regular","quantity":2,"extraCharge":1000}]}
        """.data(using: .utf8)!
        let detail = try JSONDecoder().decode(OrderDetail.self, from: json)
        let sku = try #require(detail.orderDetailSkus?.first)
        let groups = detail.comboSelections(forSku: sku)

        #expect(groups.count == 1)
        #expect(groups[0].name == "Side")
        #expect(groups[0].items[0].displayName == "Kentang Regular ×2")
        #expect(groups[0].items[0].groupedDisplayName == "Side: Kentang Regular ×2")
        #expect(detail.hasComboSelections)
        #expect(detail.unattachedComboSelectionsByGroup.isEmpty)
    }

    @Test func receiptAndKitchenTicketPrintComboComponents() throws {
        let order = try JSONDecoder().decode(Order.self, from: Data("""
        {"id":1,"orderNo":"ORD-1","customerName":"Ada","remark":"","status":"PAID",\
        "storeServiceTypesId":1,"subTotal":22000,"discountTotal":0,"grandTotal":22000,"createdAt":"",\
        "orderDetails":[{"productName":"Paket Hemat","categoryId":1,\
        "orderDetailSkus":[{"id":9001,"skuId":200,"skuName":"Paket","quantity":1,"price":22000,"amount":22000}],\
        "comboSelections":[{"orderDetailSkuId":9001,"groupId":100,"groupName":"Side",\
        "componentProductId":30,"componentProductName":"Kentang",\
        "componentSkuId":40,"componentSkuName":"Regular","quantity":2,"extraCharge":1000}]}]}
        """.utf8))

        let receipt = PrintUtils.buildReceiptText(order)
        let kitchen = PrintUtils.buildKitchenText(order)

        #expect(receipt.contains("Side"), "RECEIPT:\n\(receipt)")
        #expect(receipt.contains("Kentang Regular x2"), "RECEIPT:\n\(receipt)")
        #expect(receipt.contains("+Rp.1.000"), "RECEIPT:\n\(receipt)")
        #expect(kitchen.contains("Side"), "KITCHEN:\n\(kitchen)")
        #expect(kitchen.contains("Kentang Regular x2"), "KITCHEN:\n\(kitchen)")
    }

    @Test func aComboProductAlwaysOpensThePickerEvenWithOneSkuAndNoCustomizations() async {
        let menu = FakeMenuRepository()
        let vm = OrderFormViewModel(draftStore: InMemoryOrderDraftStore(),
                                    usernameProvider: { "ada" },
                                    orderRepository: StubOrderRepository(),
                                    menuRepository: menu,
                                    recommendationRepository: TestRecommendationRepository())
        let tab = OrderTab(id: 1, label: "Order #001")
        let combo = Product(id: 20, name: "Paket", categoryId: 1,
                            skus: [Sku(id: 200, name: "Paket", tierPrice: TierPrice(price: 20000))],
                            productImage: nil, type: "COMBO",
                            comboGroups: [ProductComboGroup(id: 100, productId: 20, name: "Side",
                                                            required: true, minSelect: 1, maxSelect: 1,
                                                            sortOrder: 0,
                                                            items: [item(1, sku: 40)])])

        let needsPicker = await vm.handleProductTap(combo, in: tab)

        #expect(needsPicker)
        #expect(tab.items.isEmpty)
    }
}
