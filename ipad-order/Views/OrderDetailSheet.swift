import SwiftUI

struct OrderDetailSheet: View {
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var ordersVM: OrdersViewModel
    @Environment(\.dependencies) private var dependencies
    let order: Order

    @State private var showPayment = false
    @State private var showVoidConfirm = false
    @State private var voiding = false
    @State private var statusMessage: String?
    @State private var previewMode: PreviewMode = .items

    enum PreviewMode: String, CaseIterable {
        case items = "Items"
        case receipt = "Receipt Preview"
        case kitchen = "Kitchen Print"
    }

    var body: some View {
        ZStack {
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 18))
                        .foregroundColor(.posPrimary)
                    Text("Order Detail")
                        .font(PosTypography.screenTitle)
                        .foregroundColor(.posTextPrimary)
                    Spacer()
                    Text(order.orderNoValue)
                        .font(PosTypography.labelBold)
                        .foregroundColor(.posPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(Color.posAccentSoft)
                        .clipShape(Capsule())
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(PosTypography.labelBold)
                            .foregroundColor(.posTextSecondary)
                            .frame(width: 30, height: 30)
                            .background(Color.posBgLight)
                            .clipShape(Circle())
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey("Close")))
                }

                if !order.customerNameValue.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "person.fill")
                            .font(PosTypography.label)
                            .foregroundColor(.posPrimary)
                        Text(order.customerNameValue)
                            .font(PosTypography.cardTitle)
                            .foregroundColor(.posTextPrimary)
                        Spacer()
                        Text(order.storeServiceName)
                            .font(PosTypography.captionBold)
                            .foregroundColor(.posPrimaryDark)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.posAccentSoft)
                            .clipShape(Capsule())
                    }
                    .padding(.horizontal, 12)
                    .frame(height: 40)
                    .background(Color.posSurfaceContainer)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posDivider, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Image(systemName: "printer")
                            .font(PosTypography.label)
                            .foregroundColor(.posPrimary)
                        Text(LocalizedStringKey(previewMode.rawValue))
                            .font(PosTypography.bodyBold)
                            .foregroundColor(.posPrimary)
                        Spacer()
                        Picker("Preview", selection: $previewMode) {
                            ForEach(PreviewMode.allCases, id: \.self) { mode in
                                Text(LocalizedStringKey(mode.rawValue)).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 320)
                    }
                    .padding(12)
                    .background(Color.posAccentSoft)

                    ScrollView {
                        if previewMode == .items {
                            itemsListView
                        } else {
                            Text(previewText)
                                .font(.system(size: 14, design: .monospaced))
                                .foregroundColor(.posTextPrimary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                        }
                    }
                }
                .background(Color.posSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.posDivider, lineWidth: 1))
                .frame(minHeight: 340)

                if let status = statusMessage {
                    Text(status)
                        .font(PosTypography.label)
                        .foregroundColor(.posTextSecondary)
                }

                HStack(spacing: 8) {
                    Button("Print") {
                        printText(PrintUtils.buildReceiptText(order))
                    }
                    .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posBlueAction))

                    Button("Kitchen Print") {
                        printKitchenTexts()
                    }
                    .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posBlueAction))

                    if order.isConfirmed {
                        Button("Pay") {
                            showPayment = true
                        }
                        .buttonStyle(PosButtonStyle(filled: true))
                    }

                    if order.isConfirmed || order.isPaid {
                        Button("Void") {
                            showVoidConfirm = true
                        }
                        .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posStatusVoid))
                    }

                    Button("Close") {
                        dismiss()
                    }
                    .buttonStyle(PosButtonStyle(filled: false))
                }
            }
            .padding(16)
            .background(Color.posBgLight)
            .frame(minWidth: 640, minHeight: 500)
        }
        .animation(.easeOut(duration: 0.2), value: showVoidConfirm)
        .alert("Void order?", isPresented: $showVoidConfirm) {
            Button("Void", role: .destructive) {
                voidOrder()
            }
            Button("Cancel", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $showPayment) {
            ZStack {
                Color.black.opacity(0.45).ignoresSafeArea()
                    .onTapGesture { showPayment = false }
                OrderConfirmPopup(
                    tab: OrderTab(id: -1, label: ""),
                    existingOrder: order,
                    formVM: nil,
                    onSuccess: {
                        Task { await ordersVM.refresh() }
                        showPayment = false
                        dismiss()
                    },
                    orderRepository: dependencies.orderRepository,
                    printer: dependencies.printer,
                    onClose: { showPayment = false }
                )
            }
        }
    }

    private var previewText: String {
        switch previewMode {
        case .items: return ""
        case .receipt: return PrintUtils.buildReceiptText(order)
        case .kitchen: return PrintUtils.buildKitchenText(order)
        }
    }

    // MARK: - Items breakdown with customizations

    /// The choices made on one line, grouped by their customization and with the
    /// surcharge each option carried.
    private func customizationView(_ groups: [(name: String, items: [OrderDetailSkuCustomization])]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                VStack(alignment: .leading, spacing: 3) {
                    if !group.name.isEmpty {
                        Text(group.name.uppercased())
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(.posTextSecondary)
                            .posTracking(0.4)
                    }
                    ForEach(Array(group.items.enumerated()), id: \.offset) { _, opt in
                        HStack(spacing: 6) {
                            Text("• \(opt.displayName)")
                                .font(PosTypography.captionMedium)
                                .foregroundColor(.posTextPrimary)
                            Spacer()
                            if opt.priceValue > 0 {
                                Text("+\(CurrencyUtils.formatRp(opt.amountValue))")
                                    .font(PosTypography.microBold)
                                    .foregroundColor(.posAccent)
                            }
                        }
                        .padding(.leading, group.name.isEmpty ? 0 : 8)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.posAccentSoft.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    /// The combo components made on one line, grouped by their combo group and
    /// with the extra charge each component carried.
    private func comboView(_ groups: [(name: String, items: [OrderDetailComboSelection])]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                VStack(alignment: .leading, spacing: 3) {
                    if !group.name.isEmpty {
                        Text(group.name.uppercased())
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundColor(.posTextSecondary)
                            .posTracking(0.4)
                    }
                    ForEach(Array(group.items.enumerated()), id: \.offset) { _, item in
                        HStack(spacing: 6) {
                            Text("• \(item.displayName)")
                                .font(PosTypography.captionMedium)
                                .foregroundColor(.posTextPrimary)
                            Spacer()
                            if item.extraChargeValue > 0 {
                                Text("+\(CurrencyUtils.formatRp(item.extraChargeValue))")
                                    .font(PosTypography.microBold)
                                    .foregroundColor(.posAccent)
                            }
                        }
                        .padding(.leading, group.name.isEmpty ? 0 : 8)
                    }
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.posAccentSoft.opacity(0.5))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
    }

    private var itemsListView: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let details = order.orderDetails, !details.isEmpty {
                ForEach(Array(details.enumerated()), id: \.offset) { _, detail in
                    VStack(alignment: .leading, spacing: 0) {
                        Text(LocalizedStringKey(detail.productName ?? "Item"))
                            .font(PosTypography.bodyBold)
                            .foregroundColor(.posPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.posRowOdd)

                        if let remark = detail.remark?.trimmingCharacters(in: .whitespacesAndNewlines),
                           !remark.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "note.text")
                                    .font(PosTypography.micro)
                                    .foregroundColor(.posTextSecondary)
                                Text("Note: \(remark)")
                                    .font(PosTypography.micro)
                                    .foregroundColor(.posTextSecondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color.posRowEven)
                        }
                        ForEach(Array((detail.orderDetailSkus ?? []).enumerated()), id: \.offset) { _, sku in
                            HStack(spacing: 8) {
                                Text(sku.skuName ?? "")
                                    .font(PosTypography.labelSemibold)
                                    .foregroundColor(.posTextPrimary)
                                Spacer()
                                Text("x\(Int(sku.quantityValue))")
                                    .font(PosTypography.captionBold)
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.posAccent)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                Text(CurrencyUtils.formatRp(sku.amountValue))
                                    .font(PosTypography.labelBold)
                                    .foregroundColor(.posTextPrimary)
                                    .frame(minWidth: 90, alignment: .trailing)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.posRowEven)
                            // The choices belong to this variant, so they sit under it.
                            let skuGroups = detail.customizations(forSku: sku)
                            if !skuGroups.isEmpty {
                                customizationView(skuGroups)
                            }
                            let skuCombos = detail.comboSelections(forSku: sku)
                            if !skuCombos.isEmpty {
                                comboView(skuCombos)
                            }
                            Divider().opacity(0.5)
                        }
                        // Choices stored before the line id was recorded have no variant
                        // to sit under; show them once for the product instead of losing them.
                        let unattached = detail.unattachedCustomizationsByGroup
                        if !unattached.isEmpty {
                            customizationView(unattached)
                        }
                        let unattachedCombos = detail.unattachedComboSelectionsByGroup
                        if !unattachedCombos.isEmpty {
                            comboView(unattachedCombos)
                        }
                    }
                    .background(Color.posRowEven)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posDivider, lineWidth: 1))
                }
            } else {
                Text("No items")
                    .font(PosTypography.label)
                    .foregroundColor(.posTextSecondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(20)
            }

            VStack(spacing: 4) {
                HStack {
                    Text("Sub Total").font(PosTypography.label).foregroundColor(.posTextSecondary)
                    Spacer()
                    Text(CurrencyUtils.formatRp(order.subTotalValue)).font(PosTypography.labelSemibold).foregroundColor(.posTextPrimary)
                }
                if order.discountTotalValue > 0 {
                    HStack {
                        Text("Discount").font(PosTypography.label).foregroundColor(.posTextSecondary)
                        Spacer()
                        Text(CurrencyUtils.formatRp(order.discountTotalValue)).font(PosTypography.labelSemibold).foregroundColor(.posStatusVoid)
                    }
                }
                Divider()
                HStack {
                    Text("Total").font(PosTypography.subTitle).foregroundColor(.posPrimary)
                    Spacer()
                    Text(CurrencyUtils.formatRp(order.grandTotalValue)).font(PosTypography.subTitle).foregroundColor(.posPrimary)
                }
                if !order.remarkValue.isEmpty {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "note.text").font(PosTypography.micro).foregroundColor(.posTextSecondary)
                        Text(order.remarkValue).font(PosTypography.caption).foregroundColor(.posTextSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.top, 4)
                }
            }
            .padding(12)
            .background(Color.posRowEven)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posDivider, lineWidth: 1))
        }
        .padding(12)
    }

    private func printText(_ text: String) {
        statusMessage = L10n.t("Printing...")
        dependencies.printer.print(text) { result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    statusMessage = L10n.t("Print sent to printer")
                case .failure(let error):
                    statusMessage = L10n.t("Print failed: %@", error.localizedDescription)
                }
            }
        }
    }

    private func printKitchenTexts() {
        let texts = PrintUtils.buildKitchenTexts(order)
        guard !texts.isEmpty else {
            statusMessage = L10n.t("Nothing to print")
            return
        }
        statusMessage = L10n.t("Printing...")
        var index = 0
        func printNext() {
            guard index < texts.count else {
                statusMessage = L10n.t("Print sent to printer")
                return
            }
            dependencies.printer.print(texts[index]) { result in
                DispatchQueue.main.async {
                    switch result {
                    case .success:
                        index += 1
                        printNext()
                    case .failure(let error):
                        statusMessage = L10n.t("Print failed: %@", error.localizedDescription)
                    }
                }
            }
        }
        printNext()
    }

    private func voidOrder() {
        voiding = true
        Task {
            defer { voiding = false }
            let success = await ordersVM.voidOrder(order.id)
            if success {
                await ordersVM.refresh()
                dismiss()
            } else {
                statusMessage = ordersVM.error ?? L10n.t("Void failed")
            }
        }
    }
}

#Preview {
    let container = DependencyContainer.live()
    return OrderDetailSheet(order: Order(id: 1, orderNo: "ORD-1", customerName: "", remark: "",
                                         status: "CONFIRMED", storeServiceTypesId: 1, subTotal: 10000, discountTotal: 0,
                                         grandTotal: 10000, createdAt: "", orderPayment: nil,
                                         orderDetails: nil))
        .environmentObject(container.makeOrdersViewModel())
        .environment(\.dependencies, container)
}
