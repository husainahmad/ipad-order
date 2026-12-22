import SwiftUI

struct OrderFormView: View {
    @EnvironmentObject var formVM: OrderFormViewModel
    @EnvironmentObject var toastManager: ToastManager
    @Environment(\.dependencies) private var dependencies
    @ObservedObject var tab: OrderTab

    @State private var selectedProduct: Product?
    @State private var showConfirm = false
    @State private var showOrderDetails = false
    @State private var showSummary = false
    @State private var showCustomerPicker = false

    var body: some View {
        ZStack {
            GeometryReader { proxy in
                let cartWidth = min(320, max(260, proxy.size.width * 0.34))
                HStack(spacing: 0) {
                    PosCatalogView(model: catalogModel)
                    cartColumn
                        .frame(width: cartWidth)
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }

            if let product = selectedProduct {
                Color.black.opacity(0.45).ignoresSafeArea().transition(.opacity)
                ProductDetailPopup(product: product,
                                   groups: formVM.customizations(for: product.id),
                                   isLoading: formVM.loadingCustomizationProductId == product.id,
                                   onLoad: {
                                       if !product.isCombo {
                                           _ = await formVM.loadCustomizations(productId: product.id)
                                       }
                                   },
                                   onAdd: { product, sku, customizations, comboSelections, quantity, remark in
                                       formVM.addToCart(product: product, sku: sku,
                                                        customizations: customizations,
                                                        comboSelections: comboSelections,
                                                        quantity: quantity, remark: remark)
                                   }) { selectedProduct = nil }
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
                    .zIndex(1)
            }

            if showSummary {
                Color.black.opacity(0.45).ignoresSafeArea().transition(.opacity)
                    .onTapGesture { showSummary = false }
                OrderSummaryPopup(tab: tab) { showSummary = false }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(2)
            }

            if showConfirm {
                Color.black.opacity(0.45).ignoresSafeArea().transition(.opacity)
                OrderConfirmPopup(tab: tab,
                                  existingOrder: nil,
                                  formVM: formVM,
                                  onSuccess: nil,
                                  orderRepository: dependencies.orderRepository,
                                  printer: dependencies.printer) {
                    showConfirm = false
                }
                .environmentObject(formVM)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                .zIndex(3)
            }

            if showCustomerPicker {
                Color.black.opacity(0.45).ignoresSafeArea().transition(.opacity)
                    .onTapGesture { showCustomerPicker = false }
                CustomerPickerPopup(tab: tab,
                                    customerRepository: dependencies.customerRepository,
                                    onSelect: { formVM.selectCustomer($0) },
                                    onClear: { formVM.clearCustomer() },
                                    onClose: { showCustomerPicker = false })
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                    .zIndex(4)
            }
        }
        .dismissKeyboardOnTap()
        .animation(.easeOut(duration: 0.2), value: selectedProduct != nil)
        .animation(.easeOut(duration: 0.2), value: showConfirm)
        .animation(.easeOut(duration: 0.2), value: showSummary)
        .animation(.easeOut(duration: 0.2), value: showCustomerPicker)
        .task {
            await formVM.loadCategories(for: tab)
            await formVM.loadBestSellersIfNeeded()
            formVM.requestRecommendations(for: tab)
        }
        .onChange(of: tab.error) { message in
            if let message, !message.isEmpty {
                toastManager.show(message, style: .error)
            }
        }
    }

    private var catalogModel: PosCatalogModel {
        PosCatalogModel(categories: tab.categories,
                        selectedCategoryId: tab.selectedCategoryId,
                        products: tab.products,
                        selectedCategoryName: selectedCategoryName,
                        loadingCategories: tab.loadingCategories,
                        loadingProducts: tab.loadingProducts,
                        loadingMore: tab.loadingMoreProducts,
                        error: tab.error,
                        bestSellerIds: formVM.bestSellerIds,
                        onSelectCategory: { category in
                            Task { await formVM.selectCategory(category, for: tab) }
                        },
                        onSelectProduct: { product in
                            Task {
                                if await formVM.handleProductTap(product, in: tab) {
                                    selectedProduct = product
                                }
                            }
                        },
                        onLoadMore: {
                            Task { await formVM.loadMoreProducts(for: tab) }
                        },
                        onRetry: {
                            tab.error = nil
                            if let id = tab.selectedCategoryId,
                               let category = tab.categories.first(where: { $0.id == id }) {
                                Task { await formVM.selectCategory(category, for: tab) }
                            } else {
                                Task { await formVM.loadCategories(for: tab) }
                            }
                        })
    }

    private var selectedCategoryName: String {
        if let id = tab.selectedCategoryId, let category = tab.categories.first(where: { $0.id == id }) {
            return category.name ?? ""
        }
        return "All Categories"
    }

    private var discountBinding: Binding<String> {
        Binding(get: { tab.discount }, set: { tab.discount = CurrencyUtils.formatWholeInput($0) })
    }
    private var discountValue: Double { Double(CurrencyUtils.digitsOnly(tab.discount)) ?? 0 }

    // MARK: - Cart column (35%)

    private var cartColumn: some View {
        VStack(spacing: 0) {
            PosCartHeader(title: "Order Summary",
                          itemCount: totalItemCount,
                          showsChevron: true) {
                guard !tab.items.isEmpty else {
                    toastManager.show(L10n.t("Cart is empty"), style: .info)
                    return
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                showSummary = true
            }

            serviceTypeSelector

            if tab.items.isEmpty {
                PosCartEmptyState(title: "Cart is empty",
                                  message: "Tap a product to start ordering")
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            } else {
                ScrollView {
                    PosCartLines(items: tab.items,
                                 grouped: true,
                                 onIncrement: { item in
                                     withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                                         formVM.increment(lineKey: item.lineKey)
                                     }
                                     UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                 },
                                 onDecrement: { item in
                                     withAnimation(.spring(response: 0.28, dampingFraction: 0.65)) {
                                         formVM.decrement(lineKey: item.lineKey)
                                     }
                                     UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                 },
                                 onDelete: { item in
                                     withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
                                         formVM.removeItem(lineKey: item.lineKey)
                                     }
                                     UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                 })
                    .padding(10)
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: groupedItems.count)
                }
            }

            upsellSection
            orderDetailsPanel
            totalsPanel
        }
        .background(Color.posBgLight)
    }

    // MARK: - Upsell suggestions

    private var upsellSection: some View {
        Group {
            if !tab.suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles")
                            .font(PosTypography.microBold)
                            .foregroundColor(.posAccent)
                        Text("Suggested for this order")
                            .font(PosTypography.microBold)
                            .foregroundColor(.posTextSecondary)
                        Spacer()
                    }

                    ForEach(tab.suggestions) { suggestion in
                        HStack(spacing: 8) {
                            AsyncImage(url: URL(string: suggestion.imageUrl ?? "")) { image in
                                image.resizable().scaledToFill()
                            } placeholder: {
                                ZStack {
                                    Color.posSurfaceVariant
                                    Image(systemName: "cup.and.saucer")
                                        .font(PosTypography.body)
                                        .foregroundColor(.posAccent.opacity(0.5))
                                }
                            }
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .background(Color.posSurfaceVariant)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 1) {
                                Text(suggestion.name)
                                    .font(PosTypography.captionSemibold)
                                    .foregroundColor(.posTextPrimary)
                                    .lineLimit(1)
                                Text(suggestion.displayCopy)
                                    .font(PosTypography.micro)
                                    .foregroundColor(.posTextSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Text(CurrencyUtils.formatRp(suggestion.price))
                                .font(PosTypography.microBold)
                                .foregroundColor(.posAccent)
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                formVM.addSuggestion(suggestion, to: tab)
                            } label: {
                                Image(systemName: "plus")
                                    .font(PosTypography.microBold)
                                    .foregroundColor(.white)
                                    .frame(width: 26, height: 26)
                                    .background(Color.posAccent)
                                    .clipShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(L10n.t("Add %@", suggestion.name)))
                            Button {
                                formVM.dismissSuggestion(suggestion, in: tab)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.posTextSecondary)
                                    .frame(width: 20, height: 20)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text("Dismiss suggestion"))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.posRowEven)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10)
                            .stroke(Color.posDivider, lineWidth: 1))
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.posBgLight)
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
    }

    // MARK: - Collapsible order details panel

    private var orderDetailsPanel: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(.spring(response: 0.30, dampingFraction: 0.8)) { showOrderDetails.toggle() }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text.fill").font(PosTypography.caption).foregroundColor(.posPrimary)
                    Text("Order Details").font(PosTypography.labelBold).foregroundColor(.posTextPrimary)
                    Spacer()
                    if !showOrderDetails {
                        HStack(spacing: 6) {
                            if !tab.customer.isEmpty { Text(tab.customer).font(PosTypography.microBold).foregroundColor(.posTextPrimary).lineLimit(1) }
                            if !tab.remark.isEmpty {
                                if !tab.customer.isEmpty { Text("•").font(PosTypography.micro).foregroundColor(.posTextSecondary) }
                                Text(tab.remark).font(PosTypography.micro).foregroundColor(.posTextSecondary).lineLimit(1)
                            }
                            if discountValue > 0 {
                                if !tab.customer.isEmpty || !tab.remark.isEmpty { Text("•").font(PosTypography.micro).foregroundColor(.posTextSecondary) }
                                Text(CurrencyUtils.formatRp(discountValue)).font(PosTypography.microBold).foregroundColor(.posStatusVoid).lineLimit(1)
                            }
                            if tab.customer.isEmpty && tab.remark.isEmpty && discountValue == 0 { Text("Tap to add").font(PosTypography.micro).foregroundColor(.posTextSecondary) }
                        }
                    }
                    Image(systemName: showOrderDetails ? "chevron.up" : "chevron.down").font(PosTypography.captionSemibold).foregroundColor(.posTextSecondary)
                }
                .padding(.horizontal, 12).frame(height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LocalizedStringKey("Order Details")))
            .accessibilityHint(showOrderDetails
                ? Text(LocalizedStringKey("Collapse"))
                : Text(LocalizedStringKey("Expand to edit customer, note, discount")))

            if showOrderDetails {
                VStack(spacing: 10) {
                    // Customer is picked, not typed: only a registered customer carries
                    // the id the order needs, so the field opens the search dialog.
                    Button {
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        showCustomerPicker = true
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: tab.customerRecord == nil ? "person.badge.plus" : "person.fill.checkmark")
                                .font(PosTypography.label)
                                .foregroundColor(tab.customerRecord == nil ? .posTextSecondary : .posAccent)
                            VStack(alignment: .leading, spacing: 1) {
                                if let record = tab.customerRecord {
                                    Text(record.displayName)
                                        .font(PosTypography.labelSemibold)
                                        .foregroundColor(.posTextPrimary)
                                        .lineLimit(1)
                                    Text(LocalizedStringKey(record.phoneValue.isEmpty ? "Registered customer" : record.phoneValue))
                                        .font(PosTypography.micro)
                                        .foregroundColor(.posTextSecondary)
                                        .lineLimit(1)
                                } else {
                                    Text("Search or register customer")
                                        .font(PosTypography.label)
                                        .foregroundColor(.posTextSecondary)
                                }
                            }
                            Spacer()
                            if tab.customerRecord != nil {
                                Button {
                                    formVM.clearCustomer()
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(PosTypography.body)
                                        .foregroundColor(.posTextSecondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(Text(LocalizedStringKey("Remove customer")))
                            }
                            Text("Walk-in")
                                .font(PosTypography.microBold)
                                .foregroundColor(.posTextSecondary)
                                .opacity(tab.customerRecord == nil ? 1 : 0)
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Color.posRowEven)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(tab.customerRecord == nil ? Color.posOutlineVariant : Color.posAccent.opacity(0.6), lineWidth: tab.customerRecord == nil ? 1 : 1.5))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey("Customer")))
                    .accessibilityHint(Text(LocalizedStringKey("Search an existing customer by phone or register a new one")))

                    HStack(spacing: 8) {
                        Image(systemName: "note.text").font(PosTypography.label).foregroundColor(.posTextSecondary)
                        TextField("Add note e.g. less sugar, no ice", text: $tab.remark)
                            .font(PosTypography.label).foregroundColor(.posTextPrimary).tint(.posAccent)
                        if !tab.remark.isEmpty { Button { tab.remark = "" } label: { Image(systemName: "xmark.circle.fill").font(PosTypography.body).foregroundColor(.posTextSecondary) }.buttonStyle(.plain) }
                    }
                    .padding(.horizontal, 12).frame(height: 44).background(Color.posRowEven)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posOutlineVariant, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 4) {
                            Image(systemName: "tag.fill").font(PosTypography.micro).foregroundColor(.posAccent)
                            Text("Discount").font(PosTypography.captionSemibold).foregroundColor(.posTextSecondary)
                            Spacer()
                            Text(LocalizedStringKey(discountValue > 0 ? CurrencyUtils.formatRp(discountValue) : "No discount")).font(PosTypography.captionBold).foregroundColor(discountValue > 0 ? .posStatusVoid : .posTextSecondary)
                        }
                        HStack(spacing: 8) {
                            Text("Rp.").font(PosTypography.labelSemibold).foregroundColor(.posTextSecondary)
                            TextField("0", text: discountBinding).font(PosTypography.labelMedium).foregroundColor(.posTextPrimary).tint(.posAccent).keyboardType(.numberPad)
                            if discountValue > 0 { Button { tab.discount = "0" } label: { Image(systemName: "xmark.circle.fill").font(PosTypography.label).foregroundColor(.posTextSecondary) }.buttonStyle(.plain) }
                        }
                        .padding(.horizontal, 12).frame(height: 44).background(Color.posRowEven)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posOutlineVariant, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(12).background(Color.posBgLight)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .background(Color.posSurface)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .top)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
        .animation(.spring(response: 0.30, dampingFraction: 0.8), value: showOrderDetails)
    }

    // MARK: - Totals + action buttons

    private var totalsPanel: some View {
        VStack(spacing: 10) {
            HStack {
                Text("Sub Total").font(PosTypography.body).foregroundColor(.posTextSecondary)
                Spacer()
                Text(CurrencyUtils.formatRp(tab.subtotal)).font(PosTypography.bodySemibold).foregroundColor(.posTextPrimary)
            }
            if discountValue > 0 {
                HStack {
                    Text("Discount").font(PosTypography.body).foregroundColor(.posTextSecondary)
                    Spacer()
                    Text(CurrencyUtils.formatRp(discountValue)).font(PosTypography.bodySemibold).foregroundColor(.posStatusVoid)
                }
            }
            HStack {
                Text("Total").font(PosTypography.screenTitle).foregroundColor(.posPrimary)
                Spacer()
                Text(CurrencyUtils.formatRp(max(0, tab.subtotal - discountValue))).font(PosTypography.screenTitle).foregroundColor(.posPrimary)
            }
            HStack(spacing: 8) {
                Button("Confirm") {
                    // Do NOT create the order here. Creating it on Confirm and then
                    // re-creating it when the cashier edits the customer/payment in the
                    // dialog produced a duplicate (an orphaned unpaid order plus the paid
                    // one). The dialog now creates the order exactly once on "Confirm & Pay",
                    // so payment always uses the same order id.
                    guard !tab.items.isEmpty else {
                        toastManager.show(L10n.t("Cart is empty"), style: .info)
                        return
                    }
                    formVM.error = nil
                    showConfirm = true
                }
                .buttonStyle(PosButtonStyle(filled: true))
                .disabled(tab.items.isEmpty)
                .opacity(tab.items.isEmpty ? 0.4 : 1)
                .animation(.easeOut(duration: 0.15), value: tab.items.isEmpty)

                Button("Print") { printKitchen() }
                    .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posBlueAction))
                    .disabled(tab.items.isEmpty)
                    .opacity(tab.items.isEmpty ? 0.4 : 1)
                    .animation(.easeOut(duration: 0.15), value: tab.items.isEmpty)
            }
            .padding(.top, 4)
        }
        .padding(16).background(Color.posSurface)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .top)
    }

    // MARK: - Service type selector

    private var serviceTypeSelector: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Order Type").font(PosTypography.labelBold).foregroundColor(.posTextSecondary)
            HStack(spacing: 8) {
                serviceTypeCard(title: "DINE IN", icon: "fork.knife", id: 1)
                serviceTypeCard(title: "TAKE AWAY", icon: "takeoutbag.and.cup.and.straw", id: 3)
            }
        }
        .padding(12).background(Color.posSurface)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
    }

    private func serviceTypeCard(title: String, icon: String, id: Int) -> some View {
        let selected = tab.storeServiceTypesId == id
        return Button { formVM.setStoreServiceType(id) } label: {
            HStack(spacing: 8) {
                Image(systemName: icon).font(PosTypography.cardTitle).foregroundColor(selected ? .posAccent : .posGrayButton)
                Text(LocalizedStringKey(title)).font(.system(size: 14, weight: selected ? .bold : .regular)).foregroundColor(selected ? .posTextPrimary : .posTextSecondary)
                Spacer()
                if selected { Image(systemName: "checkmark.circle.fill").font(PosTypography.cardTitle).foregroundColor(.posAccent) }
            }
            .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 44)
            .background(selected ? Color.posAccentSoft : Color.posBgLight)
            .overlay(RoundedRectangle(cornerRadius: PosShape.cornerMedium).stroke(selected ? Color.posAccent : Color.posDivider, lineWidth: selected ? 2 : 1))
            .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Computed

    private var totalItemCount: Int { tab.items.reduce(0) { $0 + $1.quantity } }

    private var groupedItems: [CartGroup] {
        var groups: [Int: CartGroup] = [:]
        for item in tab.items {
            if var group = groups[item.productId] {
                group.items.append(item)
                groups[item.productId] = group
            } else {
                groups[item.productId] = CartGroup(productId: item.productId, productName: item.productName, items: [item])
            }
        }
        return groups.values.sorted { $0.productName < $1.productName }
    }

    // MARK: - Actions

    private func printKitchen() {
        guard !tab.items.isEmpty else { toastManager.show(L10n.t("Cart is empty"), style: .info); return }
        let texts = PrintUtils.buildKitchenTexts(items: tab.items,
                                                 categories: tab.categories,
                                                 storeServiceTypesId: tab.storeServiceTypesId,
                                                 customer: tab.customer,
                                                 remark: tab.remark)
        guard !texts.isEmpty else { return }
        var index = 0
        func printNext() {
            guard index < texts.count else { toastManager.show(L10n.t("Kitchen ticket sent"), style: .success); return }
            dependencies.printer.print(texts[index]) { result in
                DispatchQueue.main.async {
                    switch result {
                    case .success: index += 1; printNext()
                    case .failure(let e): toastManager.show(L10n.t("Print failed: %@", e.localizedDescription), style: .error)
                    }
                }
            }
        }
        printNext()
    }

}

#Preview {
    let container = DependencyContainer.live()
    return OrderFormView(tab: OrderTab(id: 1, label: "#001"))
        .environmentObject(container.makeOrderFormViewModel())
        .environmentObject(ToastManager())
        .environment(\.dependencies, container)
}