import Foundation
import Combine

final class OrderTab: ObservableObject, Identifiable {
    let id: Int
    let label: String
    @Published var items: [CartItem]
    @Published var customer: String
    /// The registered customer this order belongs to, when the cashier picked one
    /// from a search. `nil` means a walk-in and the order travels with `customerId`
    /// `-1`, which is what the order service has always used for that case.
    @Published var customerRecord: Customer?
    @Published var discount: String
    @Published var remark: String
    @Published var storeServiceTypesId: Int = 1
    @Published var categories: [Category] = []
    @Published var products: [Product] = []
    @Published var selectedCategoryId: Int?
    @Published var loadingCategories = false
    @Published var loadingProducts = false
    /// Cursor for the next product page; nil on a fresh category or the last page.
    @Published var productsNextCursor: Int?
    @Published var productsHasMore = true
    @Published var loadingMoreProducts = false
    @Published var error: String?
    @Published var confirmedOrder: Order?
    @Published var suggestions: [UpsellSuggestion] = []
    @Published var dismissedSuggestionIds: Set<Int> = []
    @Published private(set) var idempotencyKey: String

    init(id: Int, label: String) {
        self.id = id
        self.label = label
        self.items = []
        self.customer = ""
        self.customerRecord = nil
        self.discount = "0"
        self.remark = ""
        self.idempotencyKey = UUID().uuidString
    }

    /// Rebuilds a tab from a draft saved before the app was signed out or closed.
    init(draft: PersistedOrderTab) {
        self.id = draft.id
        self.label = draft.label
        self.items = draft.items
        self.customer = draft.customer
        self.customerRecord = draft.customerRecord
        self.discount = draft.discount
        self.remark = draft.remark
        self.storeServiceTypesId = draft.storeServiceTypesId
        self.idempotencyKey = draft.idempotencyKey
    }

    var draft: PersistedOrderTab {
        PersistedOrderTab(id: id,
                          label: label,
                          items: items,
                          customer: customer,
                          customerRecord: customerRecord,
                          discount: discount,
                          remark: remark,
                          storeServiceTypesId: storeServiceTypesId,
                          idempotencyKey: idempotencyKey)
    }

    func rotateIdempotencyKey() {
        idempotencyKey = UUID().uuidString
        confirmedOrder = nil
    }

    var subtotal: Double {
        items.reduce(0) { $0 + $1.lineTotal }
    }

    /// The registered customer this order can be filed under, given the name the
    /// till currently shows. Returns `nil` when the name was edited after picking
    /// someone — sending the stale id then would credit the sale to the wrong person.
    /// A customer with no name is matched by phone instead, which is what the cart
    /// displays for such a record.
    func linkedCustomer(typedName: String) -> Customer? {
        guard let record = customerRecord else { return nil }
        let typed = typedName.trimmingCharacters(in: .whitespacesAndNewlines)
        let stillNamed = !record.nameValue.isEmpty && record.nameValue == typed
        let identifiedByPhone = record.nameValue.isEmpty && record.phoneValue == typed
        return (stillNamed || identifiedByPhone) ? record : nil
    }
}

@MainActor
final class OrderFormViewModel: ObservableObject {

    @Published private(set) var tabs: [OrderTab] = []
    @Published var selectedPage: Int = 0
    @Published var submitting = false
    @Published var error: String?
    @Published var confirmedOrder: Order?
    @Published private(set) var draftError: String?

    /// Customization groups per product, held for the session. A product's
    /// customizations decide whether it can be added straight to the cart or needs
    /// the option picker, so they are resolved once on first tap and reused.
    @Published private(set) var customizationsByProductId: [Int: [ProductCustomization]] = [:]
    @Published private(set) var loadingCustomizationProductId: Int?
    @Published private(set) var bestSellerIds: Set<Int> = []

    private var sequence = 0
    private let draftStore: OrderDraftStoring
    private let usernameProvider: () -> String
    private let orderRepository: OrderRepository
    private let menuRepository: MenuRepositoryProtocol
    private let recommendationRepository: RecommendationRepositoryProtocol
    private var recommendationTasks: [Int: Task<Void, Never>] = [:]
    private var recommendationGeneration: [Int: Int] = [:]
    private var bestSellersLoaded = false

    init(draftStore: OrderDraftStoring,
         usernameProvider: @escaping () -> String,
         orderRepository: OrderRepository,
         menuRepository: MenuRepositoryProtocol,
         recommendationRepository: RecommendationRepositoryProtocol) {
        self.draftStore = draftStore
        self.usernameProvider = usernameProvider
        self.orderRepository = orderRepository
        self.menuRepository = menuRepository
        self.recommendationRepository = recommendationRepository
    }

    var activeTab: OrderTab? {
        tabs.first { $0.id == selectedPage }
    }

    var cart: [CartItem] {
        activeTab?.items ?? []
    }

    var activeDiscount: Double {
        guard let tab = activeTab else { return 0 }
        return Double(CurrencyUtils.digitsOnly(tab.discount)) ?? 0
    }

    var subtotal: Double {
        activeTab?.subtotal ?? 0
    }

    func handlePageSelection(_ page: Int) {
        selectedPage = page
        if page > 0 {
            error = ""
        }
    }

    // MARK: - Catalogue

    func loadCategories(for tab: OrderTab) async {
        tab.loadingCategories = true
        defer { tab.loadingCategories = false }
        do {
            tab.categories = try await menuRepository.getCategories()
            if tab.selectedCategoryId == nil, let first = tab.categories.first {
                await selectCategory(first, for: tab)
            }
        } catch {
            tab.error = ApiErrorPresenter.message(for: error)
        }
    }

    func selectCategory(_ category: Category, for tab: OrderTab) async {
        tab.selectedCategoryId = category.id
        await loadProducts(for: tab, categoryId: category.id)
    }

    func loadProducts(for tab: OrderTab, categoryId: Int) async {
        tab.loadingProducts = true
        tab.productsNextCursor = nil
        tab.productsHasMore = true
        defer { tab.loadingProducts = false }
        do {
            let page = try await menuRepository.getProductsPage(categoryId: categoryId)
            guard tab.selectedCategoryId == categoryId else { return }
            tab.products = page.products
            tab.productsNextCursor = page.nextCursor
            tab.productsHasMore = page.hasMore ?? (page.nextCursor != nil)
        } catch {
            tab.error = ApiErrorPresenter.message(for: error)
        }
    }

    func loadMoreProducts(for tab: OrderTab) async {
        guard let categoryId = tab.selectedCategoryId,
              tab.productsHasMore,
              !tab.loadingMoreProducts,
              !tab.loadingProducts,
              let cursor = tab.productsNextCursor else { return }
        tab.loadingMoreProducts = true
        defer { tab.loadingMoreProducts = false }
        do {
            let page = try await menuRepository.getProductsPage(categoryId: categoryId, beforeId: cursor)
            guard tab.selectedCategoryId == categoryId else { return }
            let known = Set(tab.products.map(\.id))
            tab.products.append(contentsOf: page.products.filter { !known.contains($0.id) })
            tab.productsNextCursor = page.nextCursor
            tab.productsHasMore = page.hasMore ?? (page.nextCursor != nil)
        } catch {
            tab.error = L10n.t("Failed to load more: %@", error.localizedDescription)
        }
    }

    /// Returns true when the product must go through the option picker.
    func handleProductTap(_ product: Product, in tab: OrderTab) async -> Bool {
        // A combo always needs its components picked, even with a single SKU and
        // no customizations, because the menu service rejects a combo with a
        // required group left empty.
        if product.isCombo { return true }
        let skus = product.skus ?? []
        let groups: [ProductCustomization]
        if let cached = customizationsByProductId[product.id] {
            groups = cached
        } else if let loaded = await loadCustomizations(productId: product.id) {
            groups = loaded
        } else {
            tab.error = error ?? L10n.t("Could not load product options")
            return false
        }

        if groups.isEmpty, skus.count == 1, let sku = skus.first {
            addToCart(product: product, sku: sku, customizations: [], quantity: 1, remark: nil, to: tab)
            return false
        }
        return true
    }

    // MARK: - Draft persistence

    /// Writes the open orders to disk. Called after every order-affecting edit, so a
    /// sign-out — expected or not — never costs the cashier the cart.
    private func persistDrafts() {
        do {
            try draftStore.save(tabs.map(\.draft), for: usernameProvider())
            draftError = nil
        } catch {
            draftError = L10n.t("Could not save open orders")
        }
    }

    /// Brings back open orders saved before the last sign-out. Idempotent: it only
    /// fills an empty tab list so a live cart is never overwritten.
    func restoreDrafts() {
        guard tabs.isEmpty else { return }
        do {
            let drafts = try draftStore.load(for: usernameProvider())
            guard !drafts.isEmpty else { return }
            tabs = drafts.map(OrderTab.init(draft:))
            sequence = drafts.map(\.id).max() ?? 0
            selectedPage = 0
            draftError = nil
        } catch {
            draftError = L10n.t("Could not restore open orders")
        }
    }

    @discardableResult
    func createNewTab() -> Int {
        sequence += 1
        let tab = OrderTab(id: sequence, label: String(format: "Order #%03d", sequence))
        tabs.append(tab)
        error = nil
        selectedPage = tab.id
        persistDrafts()
        return tab.id
    }

    func tab(_ id: Int) -> OrderTab? {
        tabs.first { $0.id == id }
    }

    func setCustomer(_ value: String) {
        guard let tab = activeTab, tab.customer != value else { return }
        tab.customer = value
        // Typing a name by hand detaches the order from a registered customer: the
        // id would otherwise point at someone the cashier just renamed over.
        if tab.customerRecord?.nameValue != value {
            tab.customerRecord = nil
        }
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    /// Binds a registered customer to the order. The name travels with the id so a
    /// receipt and the order row stay readable without a second lookup.
    func selectCustomer(_ customer: Customer) {
        guard let tab = activeTab else { return }
        tab.customerRecord = customer
        tab.customer = customer.nameValue.isEmpty ? customer.phoneValue : customer.nameValue
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    /// Returns the order to a walk-in: no id, no name.
    func clearCustomer() {
        guard let tab = activeTab else { return }
        tab.customerRecord = nil
        tab.customer = ""
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    func setDiscount(_ value: String) {
        guard let tab = activeTab, tab.discount != value else { return }
        tab.discount = value
        invalidatePendingOrder(tab)
        persistDrafts()
    }

    func setRemark(_ value: String) {
        guard let tab = activeTab, tab.remark != value else { return }
        tab.remark = value
        invalidatePendingOrder(tab)
        persistDrafts()
    }

    func setStoreServiceType(_ id: Int) {
        guard let tab = activeTab, tab.storeServiceTypesId != id else { return }
        tab.storeServiceTypesId = id
        invalidatePendingOrder(tab)
        persistDrafts()
    }

    func customizations(for productId: Int) -> [ProductCustomization] {
        customizationsByProductId[productId] ?? []
    }

    /// Resolves and memoises a product's customizations. Returns the groups so the
    /// caller can decide the tap behaviour without a second lookup.
    @discardableResult
    func loadCustomizations(productId: Int) async -> [ProductCustomization]? {
        if let cached = customizationsByProductId[productId] { return cached }
        loadingCustomizationProductId = productId
        defer { if loadingCustomizationProductId == productId { loadingCustomizationProductId = nil } }
        do {
            let groups = try await menuRepository.getCustomizations(productId: productId)
            customizationsByProductId[productId] = groups
            return groups
        } catch {
            self.error = ApiErrorPresenter.message(for: error)
            return nil
        }
    }

    func addToCart(product: Product, sku: Sku, customizations: [SelectedCustomization] = [],
                   comboSelections: [SelectedComboComponent] = [],
                   quantity: Int = 1, remark: String? = nil) {
        guard let tab = activeTab else { return }
        addToCart(product: product, sku: sku, customizations: customizations,
                  comboSelections: comboSelections,
                  quantity: quantity, remark: remark, to: tab)
    }

    private func addToCart(product: Product, sku: Sku, customizations: [SelectedCustomization],
                           comboSelections: [SelectedComboComponent] = [],
                           quantity: Int, remark: String?, to tab: OrderTab) {
        let qty = max(1, quantity)
        let note = normalizedRemark(remark)
        let key = CartItem.lineKey(productId: product.id, skuId: sku.id,
                                   optionIds: customizations.flatOptionIds,
                                   comboKeys: comboSelections.comboKeys,
                                   remark: note)
        if let index = tab.items.firstIndex(where: { $0.lineKey == key }) {
            tab.items[index].addQuantity(qty)
        } else {
            tab.items.append(CartItem(productId: product.id,
                                      productName: product.nameValue,
                                      categoryId: product.categoryId ?? 0,
                                      skuId: sku.id,
                                      skuName: sku.name ?? "",
                                      price: sku.price,
                                      quantity: qty,
                                      customizations: customizations,
                                      comboSelections: comboSelections,
                                      remark: note))
        }
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    /// Trims a kitchen note and treats whitespace-only input as no note, so the
    /// line key does not grow a separator for a note that will not print.
    private func normalizedRemark(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else { return nil }
        return trimmed
    }

    func increment(lineKey: String) {
        guard let tab = activeTab,
              let index = tab.items.firstIndex(where: { $0.lineKey == lineKey }) else { return }
        tab.items[index].addQuantity(1)
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    func decrement(lineKey: String) {
        guard let tab = activeTab,
              let index = tab.items.firstIndex(where: { $0.lineKey == lineKey }) else { return }
        tab.items[index].addQuantity(-1)
        if tab.items[index].quantity <= 0 {
            tab.items.remove(at: index)
        }
        invalidatePendingOrder(tab)
        persistDrafts()
    }

    func removeItem(lineKey: String) {
        guard let tab = activeTab,
              let index = tab.items.firstIndex(where: { $0.lineKey == lineKey }) else { return }
        tab.items.remove(at: index)
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    // MARK: - Best sellers

    func loadBestSellersIfNeeded() async {
        guard !bestSellersLoaded else { return }
        bestSellersLoaded = true
        do {
            let response = try await recommendationRepository.bestSellers(limit: 20)
            bestSellerIds = Set(response.products.map(\.productId))
        } catch {
            bestSellersLoaded = false
        }
    }

    // MARK: - Recommendations

    func dismissSuggestion(_ suggestion: UpsellSuggestion, in tab: OrderTab) {
        tab.dismissedSuggestionIds.insert(suggestion.productId)
        tab.suggestions.removeAll { $0.productId == suggestion.productId }
    }

    func addSuggestion(_ suggestion: UpsellSuggestion, to tab: OrderTab) {
        let key = CartItem.lineKey(productId: suggestion.productId, skuId: suggestion.skuId,
                                   optionIds: [], remark: nil)
        if let index = tab.items.firstIndex(where: { $0.lineKey == key }) {
            tab.items[index].addQuantity(1)
        } else {
            tab.items.append(CartItem(productId: suggestion.productId,
                                      productName: suggestion.name,
                                      categoryId: suggestion.categoryId ?? 0,
                                      skuId: suggestion.skuId,
                                      skuName: suggestion.skuName ?? "",
                                      price: suggestion.price,
                                      quantity: 1,
                                      customizations: [],
                                      remark: nil))
        }
        tab.dismissedSuggestionIds.insert(suggestion.productId)
        tab.suggestions.removeAll { $0.productId == suggestion.productId }
        invalidatePendingOrder(tab)
        persistDrafts()
        scheduleRecommendations(for: tab)
    }

    func requestRecommendations(for tab: OrderTab) {
        scheduleRecommendations(for: tab)
    }

    private func scheduleRecommendations(for tab: OrderTab) {
        recommendationTasks[tab.id]?.cancel()
        let generation = (recommendationGeneration[tab.id] ?? 0) + 1
        recommendationGeneration[tab.id] = generation
        recommendationTasks[tab.id] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled, let self else { return }
            await self.loadRecommendations(for: tab, generation: generation)
        }
    }

    private func loadRecommendations(for tab: OrderTab, generation: Int) async {
        guard !tab.items.isEmpty else {
            tab.suggestions = []
            return
        }
        let customerId = tab.linkedCustomer(typedName: tab.customer)?.id
        let items = tab.items.map {
            RecommendationItem(productId: $0.productId, categoryId: $0.categoryId,
                               skuId: $0.skuId, quantity: $0.quantity)
        }
        let request = RecommendationRequest(customerId: customerId, orderType: nil,
                                            language: AppLanguage.resolvedCode, limit: 3,
                                            items: items)
        do {
            let response = try await recommendationRepository.suggestions(request)
            guard generation == recommendationGeneration[tab.id] else { return }
            tab.suggestions = response.suggestions.filter {
                !tab.dismissedSuggestionIds.contains($0.productId)
            }
            await loadSuggestionCopy(for: tab, generation: generation)
        } catch {
            guard generation == recommendationGeneration[tab.id] else { return }
            tab.suggestions = []
        }
    }

    private func loadSuggestionCopy(for tab: OrderTab, generation: Int) async {
        guard !tab.suggestions.isEmpty else { return }
        let candidates = tab.suggestions.map {
            RecommendationCopyRequest.Candidate(productId: $0.productId,
                                                name: $0.name, reason: $0.reason)
        }
        let request = RecommendationCopyRequest(language: AppLanguage.resolvedCode,
                                                cartNames: tab.items.map(\.productName),
                                                maxCharacters: 60,
                                                candidates: candidates)
        do {
            let response = try await recommendationRepository.copy(request)
            guard generation == recommendationGeneration[tab.id] else { return }
            let byId = Dictionary(uniqueKeysWithValues: response.copies.map { ($0.productId, $0.copy) })
            for index in tab.suggestions.indices {
                if let copy = byId[tab.suggestions[index].productId] {
                    tab.suggestions[index].copy = copy
                }
            }
        } catch {
            // Template copy stays visible.
        }
    }

    /// Called whenever any order-affecting input changes. Clears the known
    /// confirmed order and rotates the idempotency key so a re-confirm with
    /// a changed cart is treated as a brand-new request.
    private func invalidatePendingOrder(_ tab: OrderTab) {
        tab.rotateIdempotencyKey()
        // The payment dialog reads `confirmedOrder` to decide which order to pay. An
        // edit leaves the old order stale on the server, so it is dropped here too —
        // otherwise a cashier who changes the customer and taps Pay would pay the
        // order as it was before the edit.
        if tab.id == activeTab?.id {
            confirmedOrder = nil
        }
    }

    @discardableResult
    func removeActiveTab() -> Int {
        removeTab(selectedPage)
    }

    @discardableResult
    func removeTab(_ id: Int) -> Int {
        guard let index = tabs.firstIndex(where: { $0.id == id }) else { return -1 }
        tabs.remove(at: index)
        confirmedOrder = nil
        error = nil
        persistDrafts()
        if tabs.isEmpty {
            selectedPage = 0
            return -1
        }
        let nextIndex = min(index, tabs.count - 1)
        let nextId = tabs[nextIndex].id
        selectedPage = nextId
        return nextId
    }

    

    func reset() {
        tabs.removeAll()
        selectedPage = 0
        submitting = false
        error = nil
        confirmedOrder = nil
        customizationsByProductId = [:]
        loadingCustomizationProductId = nil
        bestSellerIds = []
        bestSellersLoaded = false
        recommendationTasks.values.forEach { $0.cancel() }
        recommendationTasks.removeAll()
        recommendationGeneration.removeAll()
        draftError = nil
        sequence = 0
    }

    func confirmOrder(customerName: String, discount: String, remark: String) async -> Bool {
        guard let tab = activeTab, !tab.items.isEmpty else {
            error = "Cart is empty"
            return false
        }
        error = nil

        // Idempotency: this cart was already confirmed (user closed the payment
        // screen without paying). Reuse the existing order instead of creating
        // a duplicate. invalidatePendingOrder() clears this on any cart change.
        if let existing = tab.confirmedOrder {
            confirmedOrder = existing
            return true
        }

        submitting = true
        defer { submitting = false }

        let request = buildRequest(tab: tab, customerName: customerName,
                                   discount: discount, remark: remark)
        do {
            let order = try await orderRepository.confirmOrder(request, idempotencyKey: tab.idempotencyKey)
            tab.confirmedOrder = order
            confirmedOrder = order
            return true
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Confirm order failed: HTTP %d")
            return false
        }
    }

    /// Groups cart lines by product and line note. The order service stores the
    /// note on `order_details`, one row per group, so two SKUs of the same product
    /// with different notes must travel as two groups or one note would be lost.
    private func buildRequest(tab: OrderTab, customerName: String,
                              discount: String, remark: String) -> OrderRequest {
        let details = OrderRequestBuilder.buildDetails(items: tab.items)
        // Only a customer whose identity still matches the till input counts as
        // linked. The cashier may have renamed the order after picking someone;
        // sending the stale id then would credit the sale to the wrong person.
        let linked = tab.linkedCustomer(typedName: customerName)
        return OrderRequest(storeServiceTypesId: tab.storeServiceTypesId,
                            customerName: customerName,
                            customerId: linked?.id ?? -1,
                            customerPhone: linked?.phoneValue ?? "",
                            remark: remark,
                            orderDetails: details, discount: discount)
    }
}

/// The part of an open order that survives a sign-out or an app restart. The
/// server-side confirmed order is deliberately not stored: the idempotency key is,
/// so confirming again returns the same order instead of creating a duplicate.
struct PersistedOrderTab: Codable {
    let id: Int
    let label: String
    let items: [CartItem]
    let customer: String
    let customerRecord: Customer?
    let discount: String
    let remark: String
    let storeServiceTypesId: Int
    let idempotencyKey: String
}
