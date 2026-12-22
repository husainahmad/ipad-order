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
    @State private var query = ""

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 8), count: 4)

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
                if let error = viewModel.error, !error.isEmpty {
                    errorBanner(error)
                }
                HStack(spacing: 0) {
                    categoryColumn
                    productColumn
                    cartColumn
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
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Button(action: onBack) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.16))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 2) {
                Text(L10n.t("Add Order · %@", viewModel.table?.nameValue.isEmpty == false
                           ? viewModel.table!.nameValue : "#\(viewModel.table?.id ?? 0)"))
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(.white)
                let guests = viewModel.table?.guestCountValue ?? 0
                let meta = [viewModel.table?.floor?.nameValue ?? viewModel.table?.zoneValue ?? "",
                            guests > 0 ? L10n.t("%lld guests", guests) : ""]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta).font(.system(size: 12)).foregroundColor(.white.opacity(0.85))
                }
            }
            Spacer()
            Button {
                showCustomerPicker = true
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "person.fill").font(.system(size: 12, weight: .bold))
                    Text(viewModel.customer.isEmpty ? L10n.t("Add customer") : viewModel.customer)
                        .font(.system(size: 13, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundColor(.white)
                .padding(.horizontal, 12).frame(height: 36)
                .background(Color.white.opacity(0.16))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .frame(height: 56)
        .background(Color.posPrimaryGradient)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.posStatusVoid)
            Text(message).font(.system(size: 13, weight: .medium)).foregroundColor(.posStatusVoid)
                .lineLimit(2)
            Spacer()
            Button { viewModel.clearError() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundColor(.posStatusVoid)
            }.buttonStyle(.plain)
        }
        .padding(.horizontal, 12).frame(minHeight: 40)
        .background(Color.posStatusVoid.opacity(0.08))
    }

    private var filteredProducts: [Product] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return viewModel.products }
        return viewModel.products.filter { $0.nameValue.localizedCaseInsensitiveContains(trimmed) }
    }

    private var categoryColumn: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Category")
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(.posTextPrimary)
                .padding(.horizontal, 4)
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(viewModel.categories) { category in
                        Button {
                            Task { await viewModel.selectCategory(category) }
                        } label: {
                            Text(category.name ?? "")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(viewModel.selectedCategoryId == category.id ? .white : .posTextPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 12).padding(.horizontal, 12)
                                .background(viewModel.selectedCategoryId == category.id
                                            ? AnyShapeStyle(Color.posPrimaryGradient)
                                            : AnyShapeStyle(Color.posSurfaceContainerHigh))
                                .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(12)
        .background(Color.posBgLight)
        .frame(width: 170)
    }

    private var productColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundColor(.posTextSecondary)
                TextField("Search products", text: $query)
                    .font(.system(size: 14))
                    .disableAutocorrection(true)
            }
            .padding(.horizontal, 12)
            .frame(height: 40)
            .background(Color.posSurfaceContainerHigh)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .padding(12)

            if viewModel.loadingProducts || viewModel.loadingCategories {
                Spacer()
                ProgressView().scaleEffect(1.2)
                Spacer()
            } else {
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(filteredProducts) { product in
                            ProductCard(product: product, isBestSeller: false) {
                                Task {
                                    if await viewModel.requiresCustomizationPicker(for: product) {
                                        selectedProduct = product
                                    } else {
                                        viewModel.applySingleSkuProduct(product)
                                    }
                                }
                            }
                            .onAppear {
                                if product.id == filteredProducts.suffix(6).first?.id {
                                    Task { await viewModel.loadMoreProducts() }
                                }
                            }
                        }
                    }.padding(10)
                    if viewModel.loadingMoreProducts {
                        ProgressView().padding(.bottom, 12)
                    }
                }
            }
        }
        .background(Color.posSurface)
        .frame(maxWidth: .infinity)
    }

    private var cartColumn: some View {
        VStack(spacing: 0) {
            HStack {
                Image(systemName: "cart.fill").foregroundColor(.posPrimary)
                Text("New Items").font(.system(size: 16, weight: .bold)).foregroundColor(.posTextPrimary)
                Spacer()
                if !viewModel.cart.isEmpty {
                    Text("\(viewModel.cart.reduce(0) { $0 + $1.quantity })")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 24, height: 24)
                        .background(Color.posPrimary)
                        .clipShape(Circle())
                }
            }
            .padding(.horizontal, 12).frame(height: 48)
            .background(Color.posSurfaceContainer)
            .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)

            if viewModel.cart.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "cart.badge.plus").font(.system(size: 28)).foregroundColor(.posAccent)
                    Text("Cart is empty").font(.system(size: 14, weight: .semibold)).foregroundColor(.posTextPrimary)
                    Text("Tap a product to add items").font(.system(size: 12)).foregroundColor(.posTextSecondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(viewModel.cart) { item in
                            CartRow(item: item,
                                    onDecrement: { viewModel.decrement(lineKey: item.lineKey) },
                                    onIncrement: { viewModel.increment(lineKey: item.lineKey) },
                                    onDelete: { viewModel.removeLine(lineKey: item.lineKey) })
                        }
                    }.padding(10)
                }
            }

            VStack(spacing: 6) {
                summaryLine("Previous total", CurrencyUtils.formatRp(viewModel.runningTotal))
                summaryLine("New items", CurrencyUtils.formatRp(viewModel.newItemsTotal))
                Divider()
                summaryLine("Table total", CurrencyUtils.formatRp(viewModel.tableTotal), bold: true)
                Button {
                    Task {
                        if await viewModel.sendToKitchen() { onOrderSent() }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if viewModel.submitting {
                            ProgressView().tint(.white)
                        } else {
                            Text("Send to Kitchen").font(.system(size: 15, weight: .bold))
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
                    Text("Cancel New Items").frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(PosButtonStyle(filled: false))
                .disabled(viewModel.cart.isEmpty || viewModel.submitting)
            }
            .padding(12)
            .background(Color.posBgLight)
        }
        .frame(width: 310)
        .background(Color.posBgLight)
    }

    private func summaryLine(_ label: String, _ value: String, bold: Bool = false) -> some View {
        HStack {
            Text(LocalizedStringKey(label))
                .font(.system(size: 12, weight: bold ? .bold : .regular))
                .foregroundColor(.posTextSecondary)
            Spacer()
            Text(value)
                .font(.system(size: 13, weight: bold ? .bold : .semibold))
                .foregroundColor(bold ? .posAccent : .posTextPrimary)
        }
    }
}
