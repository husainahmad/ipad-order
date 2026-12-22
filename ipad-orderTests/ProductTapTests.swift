import Foundation
import Testing
@testable import ipad_order

@MainActor
struct ProductTapTests {

    private func product(id: Int, skuId: Int) -> Product {
        Product(id: id,
                name: "Test Product Coffee",
                categoryId: 13,
                skus: [Sku(id: skuId, name: "Reg", tierPrice: TierPrice(price: 20_000))],
                productImage: nil)
    }

    private func requiredCustomization() -> ProductCustomization {
        ProductCustomization(
            id: 1,
            productId: 114,
            customizationId: 3,
            name: "Pilih Susu",
            description: nil,
            selectionType: .single,
            brandId: 1,
            required: true,
            allowQuantity: false,
            minSelection: 1,
            maxSelection: 1,
            sortOrder: nil,
            options: [CustomizationOption(id: 5, customizationId: 3,
                                          name: "Oat Milk",
                                          tierPrices: nil, isDeleted: false)])
    }

    private func viewModel(menu: FakeMenuRepository) -> OrderFormViewModel {
        OrderFormViewModel(draftStore: InMemoryOrderDraftStore(),
                           usernameProvider: { "ada" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: menu, recommendationRepository: TestRecommendationRepository())
    }

    @Test func singleSkuWithRequiredOptionsOpensThePickerInsteadOfAdding() async {
        let menu = FakeMenuRepository()
        menu.customizations = [requiredCustomization()]
        let vm = viewModel(menu: menu)
        let tab = OrderTab(id: 1, label: "Order #001")

        let needsPicker = await vm.handleProductTap(product(id: 114, skuId: 227), in: tab)

        #expect(needsPicker)
        #expect(tab.items.isEmpty)
    }

    @Test func singleSkuWithoutOptionsAddsDirectly() async {
        let menu = FakeMenuRepository()
        let vm = viewModel(menu: menu)
        let tab = OrderTab(id: 1, label: "Order #001")

        let needsPicker = await vm.handleProductTap(product(id: 108, skuId: 221), in: tab)

        #expect(!needsPicker)
        #expect(tab.items.count == 1)
    }

    @Test func failedOptionLoadDoesNotAddTheProduct() async {
        let menu = FakeMenuRepository()
        menu.customizationsError = StubError.failed
        let vm = viewModel(menu: menu)
        let tab = OrderTab(id: 1, label: "Order #001")

        let needsPicker = await vm.handleProductTap(product(id: 114, skuId: 227), in: tab)

        #expect(!needsPicker)
        #expect(tab.items.isEmpty)
        #expect(tab.error != nil)
    }
}
