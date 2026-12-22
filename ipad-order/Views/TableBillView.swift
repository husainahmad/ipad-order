import SwiftUI

struct TableBillView: View {
    @StateObject private var viewModel: TableBillViewModel
    let onBack: () -> Void
    let onBillPaid: () -> Void

    @Environment(\.dependencies) private var dependencies
    @EnvironmentObject var session: AppSession
    @EnvironmentObject var toastManager: ToastManager

    @State private var showPayment = false
    @State private var selectedPayment = 1
    @State private var cashText = ""
    @State private var showCustomerPicker = false
    @State private var paymentError: String?
    @State private var paymentOrderIds: [Int]?
    @State private var showSplitDialog = false
    @State private var showDiscountDialog = false
    @State private var discountText = ""
    @State private var discountError: String?

    private let denominations: [Double] = [1_000, 2_000, 5_000, 10_000, 20_000, 50_000, 100_000, 200_000, 500_000]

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
                    errorBanner(error)
                }
                if viewModel.loading {
                    Spacer()
                    ProgressView().scaleEffect(1.2)
                    Spacer()
                } else {
                    HStack(alignment: .top, spacing: 12) {
                        batchesPane
                        summaryPane
                            .frame(width: 330)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.posBgLight)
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
                Text(L10n.t("Table Bill · %@", viewModel.table?.nameValue.isEmpty == false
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
            Button {
                Task { await viewModel.load() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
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

    private var batchesPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                if !viewModel.masterTableNumber.isEmpty && !viewModel.memberTableNumbers.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "link").foregroundColor(.posBlueAction)
                        Text(L10n.t("Merged with: %@",
                                    ([viewModel.masterTableNumber] + viewModel.memberTableNumbers).joined(separator: ", ")))
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.posTextPrimary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.posBlueAction.opacity(0.1))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                if viewModel.batches.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.text").font(.system(size: 28)).foregroundColor(.posTextSecondary.opacity(0.5))
                        Text("No orders on this table yet").font(.system(size: 14)).foregroundColor(.posTextSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 50)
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
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.posTextPrimary)
                Text("· Round \(batch.round)")
                    .font(.system(size: 12))
                    .foregroundColor(.posTextSecondary)
                if !batch.time.isEmpty {
                    Text(batch.time).font(.system(size: 12)).foregroundColor(.posTextSecondary)
                }
                Spacer()
                Text(LocalizedStringKey(batch.status))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(batch.status.lowercased() == "pending" ? .posAccent : .posStatusPaid)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background((batch.status.lowercased() == "pending" ? Color.posAccent : Color.posStatusPaid).opacity(0.12))
                    .clipShape(Capsule())
            }
            ForEach(batch.items) { item in
                HStack(alignment: .top, spacing: 8) {
                    Text("\(formatQuantity(item.quantity))×")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.posAccent)
                        .frame(width: 28, alignment: .leading)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.name).font(.system(size: 13, weight: .semibold)).foregroundColor(.posTextPrimary)
                        if !item.customizations.isEmpty {
                            Text(item.customizations).font(.system(size: 11)).foregroundColor(.posTextSecondary)
                        }
                    }
                    Spacer()
                    Text(CurrencyUtils.formatRp(item.amount))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.posTextPrimary)
                }
            }
            Divider()
            HStack {
                Spacer()
                Text(CurrencyUtils.formatRp(batch.total))
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.posPrimary)
            }
        }
        .padding(14)
        .background(Color.posSurface)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.posDivider, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var summaryPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Bill Summary")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.posTextPrimary)
            summaryRow("Subtotal", viewModel.bill.subtotal)
            summaryRow("Service Charge", viewModel.bill.serviceCharge)
            summaryRow("Tax", viewModel.bill.tax)
            Divider()
            summaryRow("Total", viewModel.bill.total, bold: true)
            if let pending = viewModel.batches.first(where: { $0.status.lowercased() == "pending" }) {
                Text(L10n.t("Order round %lld is not finished yet", pending.round))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.posAccent)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.posAccent.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            Spacer()
            Button {
                selectedPayment = 1
                cashText = ""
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
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.posDivider, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func summaryRow(_ label: String, _ value: Double, bold: Bool = false) -> some View {
        HStack {
            Text(LocalizedStringKey(label))
                .font(.system(size: bold ? 16 : 13, weight: bold ? .bold : .regular))
                .foregroundColor(bold ? .posTextPrimary : .posTextSecondary)
            Spacer()
            Text(CurrencyUtils.formatRp(value))
                .font(.system(size: bold ? 18 : 13, weight: bold ? .bold : .semibold))
                .foregroundColor(bold ? .posPrimary : .posTextPrimary)
        }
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
        let cashReceived = Double(cashText.replacingOccurrences(of: ",", with: ".")) ?? 0
        return VStack(spacing: 14) {
            Text(paymentOrderIds == nil ? "Payment" : "Split Payment")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(.posTextPrimary)
            if let ids = paymentOrderIds, let order = viewModel.orders.first(where: { ids.contains($0.id) }) {
                Text(L10n.t("Order #%lld", order.id))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.posTextSecondary)
            }
            Text(L10n.t("Total %@", CurrencyUtils.formatRp(total)))
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.posAccent)
            HStack(spacing: 8) {
                paymentMethodButton(1, "Cash")
                paymentMethodButton(2, "QR")
                paymentMethodButton(3, "Card")
            }
            if selectedPayment == 1 {
                TextField("Cash received", text: $cashText)
                    .keyboardType(.decimalPad)
                    .textFieldStyle(RoundedBorderTextFieldStyle())
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(denominations, id: \.self) { amount in
                            Button {
                                let current = Double(cashText.replacingOccurrences(of: ",", with: ".")) ?? 0
                                cashText = "\(Int(current + amount))"
                            } label: {
                                Text(CurrencyUtils.formatRp(amount))
                                    .font(.system(size: 11, weight: .semibold))
                                    .padding(.horizontal, 8).frame(height: 32)
                                    .background(Color.posSurfaceContainerHigh)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }.buttonStyle(.plain)
                        }
                        Button {
                            cashText = "\(Int(total))"
                        } label: {
                            Text("Exact")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 8).frame(height: 32)
                                .background(Color.posAccentSoft)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }.buttonStyle(.plain)
                    }
                }
            }
            if let paymentError {
                Text(paymentError)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.posStatusVoid)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 10) {
                Button("Cancel") {
                    showPayment = false
                    paymentOrderIds = nil
                }
                    .buttonStyle(PosButtonStyle(filled: false))
                    .disabled(viewModel.submitting)
                Button {
                    if selectedPayment == 1 && cashReceived < total {
                        paymentError = L10n.t("Insufficient cash entered!")
                    } else {
                        paymentError = nil
                        let ids = paymentOrderIds
                        paymentOrderIds = nil
                        showPayment = false
                        Task { await viewModel.payOrders(paymentId: selectedPayment, orderIds: ids) }
                    }
                } label: {
                    if viewModel.submitting {
                        ProgressView().tint(.white)
                    } else {
                        Text("Pay").font(.system(size: 15, weight: .bold))
                    }
                }
                .buttonStyle(PosButtonStyle(filled: true))
                .disabled(viewModel.submitting)
            }
        }
        .padding(22)
        .frame(width: 420)
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.2), radius: 20, y: 8)
    }

    private var splitDialog: some View {
        let outstanding = viewModel.orders.filter { $0.isOutstanding }
        return VStack(spacing: 14) {
            Text("Split Payment")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.posTextPrimary)
            Text("Choose an order to pay separately")
                .font(.system(size: 13))
                .foregroundColor(.posTextSecondary)
            if outstanding.isEmpty {
                Text("No unpaid orders")
                    .font(.system(size: 13))
                    .foregroundColor(.posTextSecondary)
                    .padding(.vertical, 12)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(outstanding) { order in
                            Button {
                                showSplitDialog = false
                                paymentOrderIds = [order.id]
                                selectedPayment = 1
                                cashText = ""
                                paymentError = nil
                                showPayment = true
                            } label: {
                                HStack {
                                    Text(L10n.t("Order #%lld", order.id))
                                        .font(.system(size: 14, weight: .bold))
                                        .foregroundColor(.posTextPrimary)
                                    Spacer()
                                    Text(CurrencyUtils.formatRp(order.grandTotalValue))
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.posAccent)
                                }
                                .padding(12)
                                .background(Color.posSurfaceContainerHigh)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                            }.buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 260)
            }
            Button("Cancel") { showSplitDialog = false }
                .buttonStyle(PosButtonStyle(filled: false))
        }
        .padding(22)
        .frame(width: 400)
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.2), radius: 20, y: 8)
    }

    private var discountDialog: some View {
        VStack(spacing: 14) {
            Text("Discount")
                .font(.system(size: 19, weight: .bold))
                .foregroundColor(.posTextPrimary)
            Text("Discount amount")
                .font(.system(size: 13))
                .foregroundColor(.posTextSecondary)
            TextField("Discount amount", text: $discountText)
                .keyboardType(.decimalPad)
                .textFieldStyle(RoundedBorderTextFieldStyle())
            if let discountError {
                Text(discountError)
                    .font(.system(size: 12, weight: .semibold))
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
                        Text("Apply Discount").font(.system(size: 15, weight: .bold))
                    }
                }
                .buttonStyle(PosButtonStyle(filled: true))
                .disabled(viewModel.submitting)
            }
        }
        .padding(22)
        .frame(width: 400)
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .shadow(color: Color.black.opacity(0.2), radius: 20, y: 8)
    }

    private func paymentMethodButton(_ id: Int, _ title: String) -> some View {
        Button {
            selectedPayment = id
        } label: {
            Text(LocalizedStringKey(title))
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(selectedPayment == id ? .white : .posTextPrimary)
                .frame(maxWidth: .infinity, minHeight: 42)
                .background(selectedPayment == id ? Color.posPrimary : Color.posSurfaceContainerHigh)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        }.buttonStyle(.plain)
    }

    private func formatQuantity(_ value: Double) -> String {
        value.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(value)) : String(value)
    }
}
