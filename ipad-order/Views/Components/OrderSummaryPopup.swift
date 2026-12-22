import SwiftUI

struct OrderSummaryPopup: View {
    @ObservedObject var tab: OrderTab
    var onClose: () -> Void

    private var grouped: [CartGroup] {
        var groups: [Int: CartGroup] = [:]
        for item in tab.items {
            if var g = groups[item.productId] {
                g.items.append(item)
                groups[item.productId] = g
            } else {
                groups[item.productId] = CartGroup(productId: item.productId, productName: item.productName, items: [item])
            }
        }
        return groups.values.sorted { $0.productName < $1.productName }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Image(systemName: "cart.fill").font(PosTypography.body).foregroundColor(.white)
                Text("Order Summary").font(PosTypography.subTitle).foregroundColor(.white)
                Spacer()
                Text(L10n.t("%lld items", tab.items.reduce(0){$0+$1.quantity})).font(PosTypography.captionBold).foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 10).padding(.vertical, 5).background(Color.white.opacity(0.15)).clipShape(Capsule())
                Button { onClose() } label: {
                    Image(systemName: "xmark").font(PosTypography.captionBold).foregroundColor(.white)
                        .frame(width: 32, height: 32).background(Color.white.opacity(0.15)).clipShape(Circle())
                }.buttonStyle(.plain)
            }
            .padding(.horizontal, 16).frame(height: 52).background(Color.posPrimaryGradient)

            ScrollView {
                VStack(spacing: 10) {
                    ForEach(grouped, id: \.productId) { group in
                        VStack(spacing: 0) {
                            HStack(spacing: 6) {
                                Image(systemName: "circle.fill").font(.system(size: 6)).foregroundColor(.posAccent)
                                Text(group.productName).font(PosTypography.labelBold).foregroundColor(.posTextPrimary)
                                Spacer()
                                Text(L10n.t("%lld items", group.items.reduce(0){$0+$1.quantity})).font(PosTypography.micro).foregroundColor(.posTextSecondary)
                            }
                            .padding(.horizontal, 12).padding(.vertical, 8).background(Color.posAccentSoft)
                            ForEach(group.items) { item in
                                HStack(spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.skuName).font(PosTypography.labelSemibold).foregroundColor(.posTextPrimary).lineLimit(2)
                                        if !item.customizations.isEmpty {
                                            Text(item.customizations.map { $0.displayName }.joined(separator: " • "))
                                                .font(PosTypography.micro).foregroundColor(.posAccent).lineLimit(2)
                                        }
                                        if !item.comboSelections.isEmpty {
                                            Text(item.comboSelections.displaySummary)
                                                .font(PosTypography.micro).foregroundColor(.posAccent).lineLimit(2)
                                        }
                                        Text("\(CurrencyUtils.formatRp(item.unitPrice)) × \(item.quantity)")
                                            .font(PosTypography.micro).foregroundColor(.posTextSecondary)
                                    }
                                    Spacer()
                                    Text(CurrencyUtils.formatRp(item.lineTotal)).font(PosTypography.labelBold).foregroundColor(.posTextPrimary)
                                }
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Color.posRowEven)
                                Divider().opacity(0.5)
                            }
                        }
                        .background(Color.posRowEven)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.posDivider, lineWidth: 1))
                        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
                    }
                }
                .padding(12)
            }
            .background(Color.posBgLight)
            VStack(spacing: 6) {
                HStack { Text("Sub Total").font(PosTypography.label).foregroundColor(.posTextSecondary); Spacer(); Text(CurrencyUtils.formatRp(tab.subtotal)).font(PosTypography.labelSemibold).foregroundColor(.posTextPrimary) }
                let d = Double(CurrencyUtils.digitsOnly(tab.discount)) ?? 0
                if d > 0 { HStack { Text("Discount").font(PosTypography.label).foregroundColor(.posTextSecondary); Spacer(); Text(CurrencyUtils.formatRp(d)).font(PosTypography.labelSemibold).foregroundColor(.posStatusVoid) } }
                Divider()
                HStack { Text("Total").font(PosTypography.topBarTitle).foregroundColor(.posPrimary); Spacer(); Text(CurrencyUtils.formatRp(max(0, tab.subtotal - d))).font(PosTypography.topBarTitle).foregroundColor(.posPrimary) }
                if !tab.customer.isEmpty || !tab.remark.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        if !tab.customer.isEmpty { HStack(spacing: 6) { Image(systemName: "person.fill").font(PosTypography.micro).foregroundColor(.posTextSecondary); Text(tab.customer).font(PosTypography.caption).foregroundColor(.posTextPrimary).lineLimit(1) } }
                        if !tab.remark.isEmpty { HStack(spacing: 6) { Image(systemName: "note.text").font(PosTypography.micro).foregroundColor(.posTextSecondary); Text(tab.remark).font(PosTypography.caption).foregroundColor(.posTextSecondary).lineLimit(2) } }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8).background(Color.posAccentSoft.opacity(0.5)).clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(14)
            .background(Color.posSurface)
            .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .top)

            Button("Close") { onClose() }
                .buttonStyle(PosButtonStyle(filled: true))
                .padding(12)
                .background(Color.posSurface)
        }
        .frame(width: min(520, PosWindowMetrics.bounds.width - 32))
        .frame(maxHeight: min(620, PosWindowMetrics.bounds.height * 0.82))
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 24, x: 0, y: 10)
    }
}