import Foundation
import Combine

@MainActor
final class TableOrderViewModel: ObservableObject {

    @Published var table: DiningTable?
    @Published var activeOrderId: Int?
    @Published var activeOrderResolved = false
    @Published var previousOrders: [Order] = []
    @Published var runningTotal = 0.0
    @Published var cart: [CartItem] = []
    @Published var customer = ""
    @Published var submitting = false
    @Published var error: String?
    @Published var lastSentOrder: Order?

    @Published var categories: [Category] = []
    @Published var products: [Product] = []
    @Published var selectedCategoryId: Int?
    @Published var loadingCategories = false
    @Published var loadingProducts = false
    @Published var productsNextCursor: Int?
    @Published var productsHasMore = true
    @Published var loadingMoreProducts = false
    @Published private(set) var customizationsByProductId: [Int: [ProductCustomization]] = [:]
    @Published private(set) var loadingCustomizationProductId: Int?
    @Published private(set) var bestSellerIds: Set<Int> = []

    private let tableId: Int
    private let tableRepository: TableRepository
    private let orderRepository: OrderRepository
    private let menuRepository: MenuRepositoryProtocol
    private let recommendationRepository: RecommendationRepositoryProtocol
    private var bestSellersLoaded = false
    private var idempotencyKey = UUID().uuidString

    init(tableId: Int,
         tableRepository: TableRepository,
         orderRepository: OrderRepository,
         menuRepository: MenuRepositoryProtocol,
         recommendationRepository: RecommendationRepositoryProtocol = RecommendationRepository()) {
        self.tableId = tableId
        self.tableRepository = tableRepository
        self.orderRepository = orderRepository
        self.menuRepository = menuRepository
        self.recommendationRepository = recommendationRepository
    }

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

    var newItemsTotal: Double {
        cart.reduce(0) { $0 + $1.lineTotal }
    }

    var tableTotal: Double {
        runningTotal + newItemsTotal
    }

    func load() async {
        guard tableId > 0 else {
            error = L10n.t("Invalid table")
            return
        }
        error = nil
        activeOrderResolved = false
        do {
            let table = try await tableRepository.table(id: tableId)
            self.table = table
            do {
                let response = try await orderRepository.tableOrders(tableNumber: String(table.id))
                let active = response.ordersValue
                    .filter { $0.isOutstanding }
                    .max(by: { $0.id < $1.id })?.id
                activeOrderId = active
                activeOrderResolved = true
                previousOrders = response.ordersValue
                runningTotal = response.runningTotalValue
            } catch {
                activeOrderId = table.activeOrderId
                activeOrderResolved = table.activeOrderId != nil
                previousOrders = []
                runningTotal = table.runningTotalValue
                let detail = ApiErrorPresenter.message(for: error)
                self.error = activeOrderId == nil
                    ? L10n.t("%@; cannot tell whether this is a new order", detail)
                    : L10n.t("%@; using the active order from the table", detail)
            }
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to load table: HTTP %d")
        }
    }

    // MARK: - Catalogue

    func loadCategories() async {
        guard categories.isEmpty else { return }
        loadingCategories = true
        defer { loadingCategories = false }
        do {
            let categories = try await menuRepository.getCategories()
            self.categories = categories
            if selectedCategoryId == nil, let first = categories.first {
                await selectCategory(first)
            }
        } catch {
            self.error = ApiErrorPresenter.message(for: error)
        }
    }

    func selectCategory(_ category: Category) async {
        selectedCategoryId = category.id
        await loadProducts(categoryId: category.id)
    }

    private func loadProducts(categoryId: Int) async {
        loadingProducts = true
        productsNextCursor = nil
        productsHasMore = true
        defer { loadingProducts = false }
        do {
            let page = try await menuRepository.getProductsPage(categoryId: categoryId)
            guard selectedCategoryId == categoryId else { return }
            products = page.products
            productsNextCursor = page.nextCursor
            productsHasMore = page.hasMore ?? (page.nextCursor != nil)
        } catch {
            products = []
            self.error = ApiErrorPresenter.message(for: error)
        }
    }

    func loadMoreProducts() async {
        guard let categoryId = selectedCategoryId,
              productsHasMore,
              !loadingMoreProducts,
              !loadingProducts,
              let cursor = productsNextCursor else { return }
        loadingMoreProducts = true
        defer { loadingMoreProducts = false }
        do {
            let page = try await menuRepository.getProductsPage(categoryId: categoryId, beforeId: cursor)
            guard selectedCategoryId == categoryId else { return }
            let known = Set(products.map(\.id))
            products.append(contentsOf: page.products.filter { !known.contains($0.id) })
            productsNextCursor = page.nextCursor
            productsHasMore = page.hasMore ?? (page.nextCursor != nil)
        } catch {
            self.error = L10n.t("Failed to load more: %@", error.localizedDescription)
        }
    }

    func customizations(for productId: Int) -> [ProductCustomization] {
        customizationsByProductId[productId] ?? []
    }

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

    func requiresCustomizationPicker(for product: Product) async -> Bool {
        if product.isCombo { return true }
        let skus = product.skus ?? []
        let groups: [ProductCustomization]
        if let cached = customizationsByProductId[product.id] {
            groups = cached
        } else if let loaded = await loadCustomizations(productId: product.id) {
            groups = loaded
        } else {
            return false
        }
        return !(groups.isEmpty && skus.count == 1)
    }

    // MARK: - Cart

    func addToCart(product: Product, sku: Sku, customizations: [SelectedCustomization] = [],
                   comboSelections: [SelectedComboComponent] = [],
                   quantity: Int = 1, remark: String? = nil) {
        let qty = max(1, quantity)
        let trimmed = remark?.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = (trimmed?.isEmpty ?? true) ? nil : trimmed
        let key = CartItem.lineKey(productId: product.id, skuId: sku.id,
                                   optionIds: customizations.flatOptionIds,
                                   comboKeys: comboSelections.comboKeys,
                                   remark: note)
        if let index = cart.firstIndex(where: { $0.lineKey == key }) {
            cart[index].addQuantity(qty)
        } else {
            cart.append(CartItem(productId: product.id,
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
        invalidatePendingOrder()
    }

    func applySingleSkuProduct(_ product: Product) {
        guard let sku = product.skus?.first(where: { $0.isOrderable }) else { return }
        addToCart(product: product, sku: sku)
    }

    func increment(lineKey: String) {
        guard let index = cart.firstIndex(where: { $0.lineKey == lineKey }) else { return }
        cart[index].addQuantity(1)
        invalidatePendingOrder()
    }

    func decrement(lineKey: String) {
        guard let index = cart.firstIndex(where: { $0.lineKey == lineKey }) else { return }
        cart[index].addQuantity(-1)
        if cart[index].quantity <= 0 {
            cart.remove(at: index)
        }
        invalidatePendingOrder()
    }

    func removeLine(lineKey: String) {
        cart.removeAll { $0.lineKey == lineKey }
        invalidatePendingOrder()
    }

    func clearNewItems() {
        cart.removeAll()
        invalidatePendingOrder()
    }

    func setCustomer(_ value: String) {
        customer = value
    }

    func clearError() {
        error = nil
    }

    private func invalidatePendingOrder() {
        idempotencyKey = UUID().uuidString
        lastSentOrder = nil
        error = nil
    }

    // MARK: - Send

    @discardableResult
    func sendToKitchen() async -> Bool {
        guard !submitting else { return false }
        guard let table else {
            error = L10n.t("Table is not loaded")
            return false
        }
        guard activeOrderResolved else {
            error = L10n.t("Could not load table orders; retry before sending items")
            return false
        }
        guard !cart.isEmpty else {
            error = L10n.t("Cart is empty")
            return false
        }
        submitting = true
        error = nil
        defer { submitting = false }

        do {
            let order: Order
            if let activeOrderId {
                let details = OrderRequestBuilder.buildDetails(items: cart)
                order = try await orderRepository.appendOrderItems(
                    OrderItemsRequest(orderId: activeOrderId, orderDetails: details))
            } else {
                let request = OrderRequestBuilder.buildTableOrder(
                    table: table, customerName: customer, items: cart)
                order = try await orderRepository.confirmOrder(request, idempotencyKey: idempotencyKey)
            }

            idempotencyKey = UUID().uuidString
            cart.removeAll()
            lastSentOrder = order
            activeOrderId = order.id > 0 ? order.id : activeOrderId
            activeOrderResolved = true
            if let index = previousOrders.firstIndex(where: { $0.id == order.id }) {
                previousOrders[index] = order
            } else {
                previousOrders.append(order)
            }
            let response = try? await orderRepository.tableOrders(tableNumber: String(table.id))
            runningTotal = response?.runningTotalValue ?? runningTotal

            let status = table.statusValue.uppercased()
            if status == DiningTable.statusAvailable || status == DiningTable.statusReserved {
                let guests = table.guestCountValue > 0 ? table.guestCountValue : nil
                if let updated = try? await tableRepository.updateTableStatus(
                    id: table.id, status: DiningTable.statusOccupied,
                    guestCount: guests, reason: nil) {
                    self.table = updated
                }
            }
            return true
        } catch {
            self.error = ApiErrorPresenter.message(for: error, httpFormat: "Failed to send order: HTTP %d")
            return false
        }
    }
}
