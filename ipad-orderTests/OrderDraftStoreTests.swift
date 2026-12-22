import Foundation
import Testing
@testable import ipad_order

@MainActor
struct OrderDraftStoreTests {

    private func draft(id: Int, label: String = "Order #001") -> PersistedOrderTab {
        PersistedOrderTab(id: id,
                          label: label,
                          items: [],
                          customer: "",
                          customerRecord: nil,
                          discount: "0",
                          remark: "",
                          storeServiceTypesId: 1,
                          idempotencyKey: "key-\(id)")
    }

    @Test func newTabIsPersistedForTheCashier() {
        let store = InMemoryOrderDraftStore()
        let vm = OrderFormViewModel(draftStore: store, usernameProvider: { "ada" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: StubMenuRepository(), recommendationRepository: TestRecommendationRepository())

        _ = vm.createNewTab()

        #expect(store.drafts["ada"]?.count == 1)
        #expect(vm.draftError == nil)
    }

    @Test func restoreBringsTheSavedTabsBack() {
        let store = InMemoryOrderDraftStore()
        store.drafts["ada"] = [draft(id: 4), draft(id: 7)]
        let vm = OrderFormViewModel(draftStore: store, usernameProvider: { "ada" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: StubMenuRepository(), recommendationRepository: TestRecommendationRepository())

        vm.restoreDrafts()

        #expect(vm.tabs.map(\.id) == [4, 7])
        #expect(vm.selectedPage == 0)
        #expect(vm.draftError == nil)
    }

    @Test func aDifferentCashierDoesNotSeeTheDraft() {
        let store = InMemoryOrderDraftStore()
        store.drafts["ada"] = [draft(id: 1)]
        let vm = OrderFormViewModel(draftStore: store, usernameProvider: { "budi" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: StubMenuRepository(), recommendationRepository: TestRecommendationRepository())

        vm.restoreDrafts()

        #expect(vm.tabs.isEmpty)
    }

    @Test func aFailedRestoreIsReported() {
        let store = InMemoryOrderDraftStore()
        store.loadError = DraftTestError.unreadable
        let vm = OrderFormViewModel(draftStore: store, usernameProvider: { "ada" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: StubMenuRepository(), recommendationRepository: TestRecommendationRepository())

        vm.restoreDrafts()

        #expect(vm.draftError != nil)
    }

    @Test func aFailedSaveIsReported() {
        let store = InMemoryOrderDraftStore()
        store.saveError = DraftTestError.unwritable
        let vm = OrderFormViewModel(draftStore: store, usernameProvider: { "ada" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: StubMenuRepository(), recommendationRepository: TestRecommendationRepository())

        _ = vm.createNewTab()

        #expect(vm.draftError != nil)
    }

    @Test func aLiveCartIsNotOverwrittenByRestore() {
        let store = InMemoryOrderDraftStore()
        store.drafts["ada"] = [draft(id: 1)]
        let vm = OrderFormViewModel(draftStore: store, usernameProvider: { "ada" },
                           orderRepository: StubOrderRepository(),
                           menuRepository: StubMenuRepository(), recommendationRepository: TestRecommendationRepository())

        _ = vm.createNewTab()
        vm.restoreDrafts()

        #expect(vm.tabs.map(\.id) == [1])
    }
}
