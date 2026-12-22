import SwiftUI
import UIKit

struct PosDialog<Content: View>: View {
    let width: CGFloat
    let content: Content

    init(width: CGFloat = 460, @ViewBuilder content: () -> Content) {
        self.width = width
        self.content = content()
    }

    var body: some View {
        GeometryReader { proxy in
            content
                .padding(20)
                .frame(width: min(width, proxy.size.width - 32))
                .background(Color.posSurface)
                .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerLarge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: PosShape.cornerLarge, style: .continuous)
                        .stroke(Color.posDivider, lineWidth: 1)
                )
                .shadow(color: Color.black.opacity(0.18), radius: 20, x: 0, y: 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Shared payment method selector + cash panel used by quick-order confirm and table bill.
struct PosPaymentControls: View {
    @Binding var selectedPayment: Int
    @Binding var cashReceived: Double
    let total: Double

    private let denominations: [Double] = [
        1_000, 2_000, 5_000, 10_000, 20_000,
        50_000, 100_000, 200_000, 500_000
    ]

    private var change: Double { max(0, cashReceived - total) }

    var body: some View {
        VStack(alignment: .leading, spacing: PosSpacing.smallMedium) {
            paymentSelector
            Group {
                if selectedPayment == 1 {
                    cashPanel
                } else {
                    Color.clear
                        .frame(minHeight: 160)
                        .overlay(
                            Text(LocalizedStringKey(selectedPayment == 2 ? "Scan QR Code" : "Tap card on reader"))
                                .font(PosTypography.caption)
                                .foregroundColor(.posTextSecondary)
                        )
                }
            }
            .animation(.easeInOut(duration: 0.15), value: selectedPayment)
        }
    }

    private var paymentSelector: some View {
        HStack(spacing: PosSpacing.smallMedium) {
            paymentCard(title: "Scan QR Code", icon: "qrcode", id: 2)
            paymentCard(title: "Pay by Card", icon: "creditcard", id: 3)
            paymentCard(title: "Cash", icon: "banknote", id: 1)
        }
    }

    private func paymentCard(title: String, icon: String, id: Int) -> some View {
        let selected = selectedPayment == id
        return Button {
            selectedPayment = id
            if id == 1 { cashReceived = 0 }
        } label: {
            VStack(spacing: PosSpacing.small) {
                ZStack {
                    Circle()
                        .fill(selected ? Color.posAccentSoft : Color.posBgLight)
                        .frame(width: 52, height: 52)
                    Image(systemName: icon)
                        .font(.system(size: 24))
                        .foregroundColor(selected ? .posAccent : .posGrayButton)
                }
                Text(LocalizedStringKey(title))
                    .font(PosTypography.captionSemibold)
                    .fontWeight(selected ? .bold : .regular)
                    .foregroundColor(selected ? .posPrimaryDark : .posTextSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(PosTypography.body)
                        .foregroundColor(.posAccent)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(selected ? Color.posRowEven : Color.posBgLight)
            .overlay(
                RoundedRectangle(cornerRadius: PosShape.cornerMedium)
                    .stroke(selected ? Color.posAccent : Color.posDivider, lineWidth: selected ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
            .shadow(color: selected ? Color.posAccent.opacity(0.2) : Color.clear, radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var cashPanel: some View {
        HStack(alignment: .top, spacing: PosSpacing.smallMedium) {
            denominationGrid
                .frame(maxWidth: .infinity)
            cashSummary
                .frame(width: 96, alignment: .leading)
        }
        .padding(10)
        .background(Color.posRowOdd)
        .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerSmall))
    }

    private var denominationGrid: some View {
        VStack(alignment: .leading, spacing: PosSpacing.xsmall) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                ForEach(denominations, id: \.self) { amount in
                    Button {
                        cashReceived += amount
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    } label: {
                        Text(CurrencyUtils.formatRp(amount).replacingOccurrences(of: "Rp.", with: "").trimmingCharacters(in: .whitespaces))
                            .font(PosTypography.captionBold)
                            .foregroundColor(.posTextPrimary)
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(Color.posRowEven)
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posDivider, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .shadow(color: Color.black.opacity(0.04), radius: 3, x: 0, y: 1)
                    }
                    .buttonStyle(.plain)
                }
            }
            HStack(spacing: PosSpacing.xsmall) {
                Button("CLEAR") { cashReceived = 0 }
                    .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posStatusVoid))
                Button("EXACT") { cashReceived = total }
                    .buttonStyle(PosButtonStyle(filled: true))
            }
            .padding(.top, PosSpacing.small)
        }
    }

    private var cashSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Cash Received")
                .font(PosTypography.micro)
                .foregroundColor(.posTextSecondary)
            Text(CurrencyUtils.formatRp(cashReceived))
                .font(PosTypography.price)
                .foregroundColor(.posTextPrimary)
            Text("Change")
                .font(PosTypography.micro)
                .foregroundColor(.posTextSecondary)
                .padding(.top, PosSpacing.small)
            Text(CurrencyUtils.formatRp(change))
                .font(PosTypography.price)
                .foregroundColor(.posAccent)
        }
    }
}

/// Compact payment dialog for table bills (full or split payment).
struct PosPaymentSheet: View {
    let title: String
    let subtitle: String?
    let total: Double
    let submitting: Bool
    let error: String?
    let onCancel: () -> Void
    let onPay: (Int, Double) -> Void

    @State private var selectedPayment = 1
    @State private var cashReceived = 0.0

    var body: some View {
        PosDialog(width: 520) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(LocalizedStringKey(title))
                            .font(PosTypography.screenTitle)
                            .foregroundColor(.posPrimary)
                        if let subtitle, !subtitle.isEmpty {
                            Text(subtitle)
                                .font(PosTypography.captionSemibold)
                                .foregroundColor(.posTextSecondary)
                        }
                    }
                    Spacer()
                    Text(L10n.t("Total : %@", CurrencyUtils.formatRp(total)))
                        .font(PosTypography.captionBold)
                        .foregroundColor(.posTextSecondary)
                }
                PosPaymentControls(selectedPayment: $selectedPayment,
                                   cashReceived: $cashReceived,
                                   total: total)
                    .disabled(submitting)
                    .opacity(submitting ? 0.55 : 1)
                if let error, !error.isEmpty {
                    Text(error)
                        .font(PosTypography.captionSemibold)
                        .foregroundColor(.posStatusVoid)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: PosSpacing.small) {
                    Button("Cancel", action: onCancel)
                        .buttonStyle(PosButtonStyle(filled: false))
                        .disabled(submitting)
                    Button {
                        onPay(selectedPayment, cashReceived)
                    } label: {
                        if submitting {
                            ProgressView().tint(.white)
                        } else {
                            Text(LocalizedStringKey("Pay")).font(PosTypography.button)
                        }
                    }
                    .buttonStyle(PosButtonStyle(filled: true))
                    .disabled(submitting)
                }
            }
        }
    }
}
