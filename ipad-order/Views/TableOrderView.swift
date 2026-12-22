import SwiftUI

struct TableOrderView: View {
    @StateObject private var viewModel: TableOrderViewModel
    let initialCustomer: String
    let onBack: () -> Void
    let onOrderSent: () -> Void

    @Environment(\.dependencies) private var dependencies
    @EnvironmentObject var session: AppSession

    @State private var selectedProduct: Product?
    @State private var showCustomerPicker = false

    @MainActor
    init(tableId: Int, container: DependencyContainer,
         initialCustomer: String,
         onBack: @escaping () -> Void,
         onOrderSent: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: container.makeTableOrderViewModel(tableId: tableId))
        self.initialCustomer = initialCustomer
        self.onBack = onBack
        self.onOrderSent = onOrderSent
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topBar
                if let error = viewModel.error, !error.isEmpty,
                   !(viewModel.products.isEmpty && viewModel.categories.isEmpty) {
                    PosErrorBanner(message: error, onDismiss: { viewModel.clearError() })
                }
                GeometryReader { proxy in
                    let cartWidth = min(320, max(260, proxy.size.width * 0.34))
                    HStack(spacing: 0) {
                        PosCatalogView(model: catalogModel)
                        cartColumn
                            .frame(width: cartWidth)
                    }
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                }
            }
            if let product = selectedProduct {
                Color.black.opacity(0.45).ignoresSafeArea()
                ProductDetailPopup(product: product,
                                   groups: viewModel.customizations(for: product.id),
                                   isLoading: viewModel.loadingCustomizationProductId == product.id,
                                   onLoad: {
                                       if !product.isCombo {
                                           _ = await viewModel.loadCustomizations(productId: product.id)
                                       }
                                   },
                                   onAdd: { product, sku, customizations, comboSelections, quantity, remark in
                                       viewModel.addToCart(product: product, sku: sku,
                                                           customizations: customizations,
                                                           comboSelections: comboSelections,
                                                           quantity: quantity, remark: remark)
                                   }) { selectedProduct = nil }
                    .zIndex(1)
            }
            if showCustomerPicker {
                Color.black.opacity(0.4).ignoresSafeArea()
                    .onTapGesture { showCustomerPicker = false }
                CustomerPickerPopup(
                    linkedCustomer: nil,
                    customerRepository: dependencies.customerRepository,
                    onSelect: { customer in
                        viewModel.setCustomer(customer.displayName)
                        showCustomerPicker = false
                    },
                    onClear: {
                        viewModel.setCustomer("")
                        showCustomerPicker = false
                    },
                    onClose: { showCustomerPicker = false }
                )
                .environment(\.dependencies, dependencies)
                .zIndex(2)
            }
        }
        .dismissKeyboardOnTap()
        .task {
            if viewModel.customer.isEmpty { viewModel.setCustomer(initialCustomer) }
            await viewModel.load()
            await viewModel.loadCategories()
            await viewModel.loadBestSellersIfNeeded()
        }
    }

    private var topBar: some View {
        PosTopBar(icon: "chevron.left",
                  title: L10n.t("Add Order · %@", tableTitle),
                  subtitle: tableMeta,
                  onLeadingTap: onBack) {
            PosTopBarButton(title: viewModel.customer.isEmpty ? L10n.t("Add customer") : viewModel.customer,
                            icon: "person.fill") {
                showCustomerPicker = true
            }
        }
    }

    private var tableTitle: String {
        viewModel.table?.nameValue.isEmpty == false ? viewModel.table!.nameValue : "#\(viewModel.table?.id ?? 0)"
    }

    private var tableMeta: String {
        let guests = viewModel.table?.guestCountValue ?? 0
        return [viewModel.table?.floor?.nameValue ?? viewModel.table?.zoneValue ?? "",
                guests > 0 ? L10n.t("%lld guests", guests) : ""]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var catalogModel: PosCatalogModel {
        let catalogError = viewModel.products.isEmpty && viewModel.categories.isEmpty ? viewModel.error : nil
        return PosCatalogModel(categories: viewModel.categories,
                               selectedCategoryId: viewModel.selectedCategoryId,
                               products: viewModel.products,
                               selectedCategoryName: selectedCategoryName,
                               loadingCategories: viewModel.loadingCategories,
                               loadingProducts: viewModel.loadingProducts,
                               loadingMore: viewModel.loadingMoreProducts,
                               error: catalogError,
                               bestSellerIds: viewModel.bestSellerIds,
                               onSelectCategory: { category in
                                   Task { await viewModel.selectCategory(category) }
                               },
                               onSelectProduct: { product in
                                   Task {
                                       if await viewModel.requiresCustomizationPicker(for: product) {
                                           selectedProduct = product
                                       } else {
                                           viewModel.applySingleSkuProduct(product)
                                       }
                                   }
                               },
                               onLoadMore: {
                                   Task { await viewModel.loadMoreProducts() }
                               },
                               onRetry: {
                                   viewModel.clearError()
                                   Task {
                                       await viewModel.load()
                                       await viewModel.loadCategories()
                                   }
                               })
    }

    private var selectedCategoryName: String {
        if let id = viewModel.selectedCategoryId,
           let category = viewModel.categories.first(where: { $0.id == id }) {
            return category.name ?? ""
        }
        return "All Categories"
    }

    private var cartColumn: some View {
        VStack(spacing: 0) {
            PosCartHeader(title: "New Items",
                          itemCount: viewModel.cart.reduce(0) { $0 + $1.quantity })

            if viewModel.cart.isEmpty {
                PosCartEmptyState()
            } else {
                ScrollView {
                    PosCartLines(items: viewModel.cart,
                                 grouped: false,
                                 onIncrement: { item in
                                     withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                                         viewModel.increment(lineKey: item.lineKey)
                                     }
                                     UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                 },
                                 onDecrement: { item in
                                     withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                                         viewModel.decrement(lineKey: item.lineKey)
                                     }
                                     UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                 },
                                 onDelete: { item in
                                     withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
                                         viewModel.removeLine(lineKey: item.lineKey)
                                     }
                                     UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                 })
                    .padding(10)
                }
            }

            VStack(spacing: 6) {
                PosSummaryRow(label: "Previous total", value: CurrencyUtils.formatRp(viewModel.runningTotal))
                PosSummaryRow(label: "New items", value: CurrencyUtils.formatRp(viewModel.newItemsTotal))
                Divider()
                PosSummaryRow(label: "Table total",
                              value: CurrencyUtils.formatRp(viewModel.tableTotal),
                              emphasized: true,
                              valueColor: .posAccent)
                Button {
                    Task {
                        if await viewModel.sendToKitchen() { onOrderSent() }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.submitting {
                            ProgressView().tint(.white)
                        } else {
                            Text(LocalizedStringKey("Send to Kitchen")).font(PosTypography.button)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(PosButtonStyle(filled: true))
                .disabled(viewModel.cart.isEmpty || viewModel.submitting)
                .opacity(viewModel.cart.isEmpty || viewModel.submitting ? 0.55 : 1)
                Button {
                    viewModel.clearNewItems()
                } label: {
                    Text(LocalizedStringKey("Cancel New Items")).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(PosButtonStyle(filled: false))
                .disabled(viewModel.cart.isEmpty || viewModel.submitting)
            }
            .padding(12)
            .background(Color.posBgLight)
        }
        .background(Color.posBgLight)
    }

}
