import SwiftUI

struct TableBillView: View {
    @StateObject private var viewModel: TableBillViewModel
    let onBack: () -> Void
    let onBillPaid: () -> Void

    @Environment(\.dependencies) private var dependencies
    @EnvironmentObject var session: AppSession
    @EnvironmentObject var toastManager: ToastManager

    @State private var showPayment = false
    @State private var showCustomerPicker = false
    @State private var paymentError: String?
    @State private var paymentOrderIds: [Int]?
    @State private var showSplitDialog = false
    @State private var showDiscountDialog = false
    @State private var discountText = ""
    @State private var discountError: String?

    @MainActor
    init(tableId: Int, container: DependencyContainer,
         onBack: @escaping () -> Void,
         onBillPaid: @escaping () -> Void) {
        _viewModel = StateObject(wrappedValue: container.makeTableBillViewModel(tableId: tableId))
        self.onBack = onBack
        self.onBillPaid = onBillPaid
    }

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                topBar
                if let error = viewModel.error, !error.isEmpty {
                    PosErrorBanner(message: error, onDismiss: { viewModel.clearError() })
                }
                if viewModel.loading {
                    PosLoadingState()
                } else {
                    GeometryReader { proxy in
                        let sideWidth = min(330, max(240, proxy.size.width * 0.27))
                        HStack(alignment: .top, spacing: 12) {
                            batchesPane
                            summaryPane
                                .frame(width: sideWidth)
                        }
                        .padding(12)
                        .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                        .background(Color.posBgLight)
                    }
                }
            }
            if showPayment {
                Color.black.opacity(0.45).ignoresSafeArea()
                paymentOverlay
                    .zIndex(2)
            }
            if showSplitDialog {
                Color.black.opacity(0.45).ignoresSafeArea()
                    .onTapGesture { showSplitDialog = false }
                splitDialog
                    .zIndex(2)
            }
            if showDiscountDialog {
                Color.black.opacity(0.45).ignoresSafeArea()
                    .onTapGesture { if !viewModel.submitting { showDiscountDialog = false } }
                discountDialog
                    .zIndex(2)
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
                .zIndex(3)
            }
        }
        .task { await viewModel.load() }
        .onChange(of: viewModel.paidEvent) { value in
            if value > 0 { onBillPaid() }
        }
    }

    private var topBar: some View {
        PosTopBar(icon: "chevron.left",
                  title: L10n.t("Table Bill · %@", tableTitle),
                  subtitle: tableMeta,
                  onLeadingTap: onBack) {
            PosTopBarButton(title: viewModel.customer.isEmpty ? L10n.t("Add customer") : viewModel.customer,
                            icon: "person.fill") {
                showCustomerPicker = true
            }
            PosTopBarButton(title: nil, icon: "arrow.clockwise", accessibilityLabel: "Refresh") {
                Task { await viewModel.load() }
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

    private var batchesPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !viewModel.masterTableNumber.isEmpty && !viewModel.memberTableNumbers.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "link").foregroundColor(.posBlueAction)
                        Text(L10n.t("Merged with: %@",
                                    ([viewModel.masterTableNumber] + viewModel.memberTableNumbers).joined(separator: ", ")))
                            .font(PosTypography.labelSemibold)
                            .foregroundColor(.posTextPrimary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.posBlueAction.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
                }
                if viewModel.batches.isEmpty {
                    PosEmptyState(icon: "doc.text", title: "No orders on this table yet")
                        .padding(.top, 40)
                }
                ForEach(viewModel.batches) { batch in
                    batchCard(batch)
                }
            }
        }
    }

    private func batchCard(_ batch: TableBillBatch) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(L10n.t("Order #%lld", batch.orderId))
                    .font(PosTypography.bodyBold)
                    .foregroundColor(.posTextPrimary)
                Text("· Round \(batch.round)")
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                if !batch.time.isEmpty {
                    Text(batch.time).font(PosTypography.caption).foregroundColor(.posTextSecondary)
                }
                Spacer()
                Text(LocalizedStringKey(batch.status))
                    .font(PosTypography.microBold)
                    .foregroundColor(batch.status.lowercased() == "pending" ? .posAccent : .posStatusPaid)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background((batch.status.lowercased() == "pending" ? Color.posAccent : Color.posStatusPaid).opacity(0.12))
                    .clipShape(Capsule())
            }
            ForEach(batch.items) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(formatQuantity(item.quantity))×")
                        .font(PosTypography.captionBold)
                        .foregroundColor(.posAccent)
                        .frame(width: 28, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(PosTypography.labelSemibold).foregroundColor(.posTextPrimary)
                        if !item.customizations.isEmpty {
                            Text(item.customizations).font(PosTypography.micro).foregroundColor(.posTextSecondary)
                        }
                    }
                    Spacer()
                    Text(CurrencyUtils.formatRp(item.amount))
                        .font(PosTypography.labelSemibold)
                        .foregroundColor(.posTextPrimary)
                }
            }
            Divider()
            HStack {
                Spacer()
                Text(CurrencyUtils.formatRp(batch.total))
                    .font(PosTypography.bodyBold)
                    .foregroundColor(.posPrimary)
            }
        }
        .padding(14)
        .background(Color.posSurface)
        .overlay(RoundedRectangle(cornerRadius: PosShape.cornerLarge).stroke(Color.posDivider, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerLarge))
    }

    private var summaryPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Bill Summary")
                .font(PosTypography.screenTitle)
                .foregroundColor(.posTextPrimary)
            PosSummaryRow(label: "Subtotal", value: CurrencyUtils.formatRp(viewModel.bill.subtotal))
            PosSummaryRow(label: "Service Charge", value: CurrencyUtils.formatRp(viewModel.bill.serviceCharge))
            PosSummaryRow(label: "Tax", value: CurrencyUtils.formatRp(viewModel.bill.tax))
            Divider()
            PosSummaryRow(label: "Total",
                          value: CurrencyUtils.formatRp(viewModel.bill.total),
                          emphasized: true,
                          valueColor: .posPrimary)
            if let pending = viewModel.batches.first(where: { $0.status.lowercased() == "pending" }) {
                Text(L10n.t("Order round %lld is not finished yet", pending.round))
                    .font(PosTypography.captionSemibold)
                    .foregroundColor(.posAccent)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.posAccent.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
            }
            Spacer()
            Button {
                paymentError = nil
                paymentOrderIds = nil
                showPayment = true
            } label: {
                Text(viewModel.fullyPaid
                     ? L10n.t("Paid")
                     : L10n.t("Pay %@", CurrencyUtils.formatRp(viewModel.bill.total)))
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(PosButtonStyle(filled: true))
            .disabled(viewModel.submitting || viewModel.fullyPaid || !viewModel.hasOutstandingOrders)
            .opacity(viewModel.submitting || viewModel.fullyPaid || !viewModel.hasOutstandingOrders ? 0.55 : 1)

            Button {
                viewModel.printTableReceipt { result in
                    DispatchQueue.main.async {
                        switch result {
                        case .success:
                            toastManager.show(L10n.t("Receipt sent"), style: .success)
                        case .failure(let error):
                            toastManager.show(L10n.t("Print failed: %@", error.localizedDescription), style: .error)
                        }
                    }
                }
            } label: {
                Text("Print Bill").frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(PosButtonStyle(filled: false))

            Button {
                showSplitDialog = true
            } label: {
                Text("Split payment").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(PosButtonStyle(filled: false))
            .disabled(viewModel.submitting || viewModel.fullyPaid || !viewModel.hasOutstandingOrders)
            .opacity(viewModel.submitting || viewModel.fullyPaid || !viewModel.hasOutstandingOrders ? 0.55 : 1)

            Button {
                discountText = ""
                discountError = nil
                showDiscountDialog = true
            } label: {
                Text("Discount").frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(PosButtonStyle(filled: false))
            .disabled(viewModel.submitting || viewModel.fullyPaid || !viewModel.hasOutstandingOrders)
            .opacity(viewModel.submitting || viewModel.fullyPaid || !viewModel.hasOutstandingOrders ? 0.55 : 1)
        }
        .padding(18)
        .background(Color.posSurface)
        .overlay(RoundedRectangle(cornerRadius: PosShape.cornerLarge).stroke(Color.posDivider, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerLarge))
    }

    private var paymentTotal: Double {
        if let ids = paymentOrderIds {
            return viewModel.orders
                .filter { ids.contains($0.id) }
                .reduce(0) { $0 + $1.grandTotalValue }
        }
        return viewModel.bill.total
    }

    private var paymentOverlay: some View {
        let total = paymentTotal
        let subtitle: String? = {
            if let ids = paymentOrderIds,
               let order = viewModel.orders.first(where: { ids.contains($0.id) }) {
                return L10n.t("Order #%lld", order.id)
            }
            return nil
        }()
        return PosPaymentSheet(title: paymentOrderIds == nil ? "Payment" : "Split Payment",
                               subtitle: subtitle,
                               total: total,
                               submitting: viewModel.submitting,
                               error: paymentError,
                               onCancel: {
                                   guard !viewModel.submitting else { return }
                                   showPayment = false
                                   paymentOrderIds = nil
                                   paymentError = nil
                               },
                               onPay: { paymentId, cashReceived in
                                   if paymentId == 1 && cashReceived < total {
                                       paymentError = L10n.t("Insufficient cash entered!")
                                   } else {
                                       paymentError = nil
                                       let ids = paymentOrderIds
                                       paymentOrderIds = nil
                                       showPayment = false
                                       Task { await viewModel.payOrders(paymentId: paymentId, orderIds: ids) }
                                   }
                               })
    }

    private var splitDialog: some View {
        let outstanding = viewModel.orders.filter { $0.isOutstanding }
        return PosDialog(width: 400) {
            VStack(spacing: 14) {
                Text("Split Payment")
                    .font(PosTypography.screenTitle)
                    .foregroundColor(.posTextPrimary)
                Text("Choose an order to pay separately")
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                if outstanding.isEmpty {
                    Text("No unpaid orders")
                        .font(PosTypography.caption)
                        .foregroundColor(.posTextSecondary)
                        .padding(.vertical, 12)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(outstanding) { order in
                                Button {
                                    showSplitDialog = false
                                    paymentOrderIds = [order.id]
                                    paymentError = nil
                                    showPayment = true
                                } label: {
                                    HStack {
                                        Text(L10n.t("Order #%lld", order.id))
                                            .font(PosTypography.bodyBold)
                                            .foregroundColor(.posTextPrimary)
                                        Spacer()
                                        Text(CurrencyUtils.formatRp(order.grandTotalValue))
                                            .font(PosTypography.price)
                                            .foregroundColor(.posAccent)
                                    }
                                    .padding(12)
                                    .background(Color.posSurfaceContainerHigh)
                                    .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 260)
                }
                Button("Cancel") { showSplitDialog = false }
                    .buttonStyle(PosButtonStyle(filled: false))
            }
        }
    }

    private var discountDialog: some View {
        PosDialog(width: 400) {
            VStack(spacing: 14) {
                Text("Discount")
                    .font(PosTypography.screenTitle)
                    .foregroundColor(.posTextPrimary)
                Text("Discount amount")
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                TextField("Discount amount", text: $discountText)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                if let discountError {
                    Text(discountError)
                        .font(PosTypography.captionSemibold)
                        .foregroundColor(.posStatusVoid)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 10) {
                    Button("Cancel") { showDiscountDialog = false }
                        .buttonStyle(PosButtonStyle(filled: false))
                        .disabled(viewModel.submitting)
                    Button {
                        let amount = Double(discountText.replacingOccurrences(of: ",", with: ".")) ?? 0
                        guard amount > 0 else {
                            discountError = L10n.t("Discount must be greater than zero")
                            return
                        }
                        discountError = nil
                        showDiscountDialog = false
                        Task { await viewModel.applyDiscount(amount: amount) }
                    } label: {
                        if viewModel.submitting {
                            ProgressView().tint(.white)
                        } else {
                            Text("Apply Discount").font(PosTypography.button)
                        }
                    }
                    .buttonStyle(PosButtonStyle(filled: true))
                    .disabled(viewModel.submitting)
                }
            }
        }
    }

    private func formatQuantity(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(value)
    }
}
