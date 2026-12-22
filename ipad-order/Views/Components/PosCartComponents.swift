import SwiftUI

struct PosCartHeader: View {
    let title: String
    let itemCount: Int
    var icon: String = "cart.fill"
    var showsChevron: Bool = false
    var action: (() -> Void)? = nil

    var body: some View {
        Group {
            if let action {
                Button(action: action) {
                    content
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey(title)))
                .accessibilityValue(Text(L10n.t("%lld items", itemCount)))
            } else {
                content
            }
        }
    }

    private var content: some View {
        HStack(spacing: PosSpacing.small) {
            Image(systemName: icon)
                .font(PosTypography.cardTitle)
                .foregroundColor(.posPrimary)
            Text(LocalizedStringKey(title))
                .font(PosTypography.cardTitle)
                .foregroundColor(.posTextPrimary)
            Spacer()
            if itemCount > 0 {
                Text("\(itemCount)")
                    .font(PosTypography.captionBold)
                    .foregroundColor(.white)
                    .frame(minWidth: 26, minHeight: 26)
                    .background(Color.posPrimary)
                    .clipShape(Circle())
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(PosTypography.microBold)
                    .foregroundColor(.posTextSecondary)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Color.posSurfaceContainer)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
    }
}

struct PosCartEmptyState: View {
    var title: String = "Cart is empty"
    var message: String = "Tap a product to add items"

    var body: some View {
        PosEmptyState(icon: "cart.badge.plus", title: title, message: message)
    }
}

struct PosCartLines: View {
    let items: [CartItem]
    var grouped: Bool = false
    let onIncrement: (CartItem) -> Void
    let onDecrement: (CartItem) -> Void
    let onDelete: (CartItem) -> Void

    private var groups: [CartGroup] {
        var groups: [Int: CartGroup] = [:]
        for item in items {
            if var group = groups[item.productId] {
                group.items.append(item)
                groups[item.productId] = group
            } else {
                groups[item.productId] = CartGroup(productId: item.productId,
                                                   productName: item.productName,
                                                   items: [item])
            }
        }
        return groups.values.sorted { $0.productName < $1.productName }
    }

    var body: some View {
        if grouped {
            VStack(spacing: 10) {
                ForEach(groups, id: \.productId) { group in
                    VStack(spacing: 0) {
                        HStack(spacing: 6) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 6))
                                .foregroundColor(.posAccent)
                            Text(group.productName)
                                .font(PosTypography.bodyBold)
                                .foregroundColor(.posTextPrimary)
                                .lineLimit(1)
                            Spacer()
                            Text(L10n.t("%lld items", group.items.reduce(0) { $0 + $1.quantity }))
                                .font(PosTypography.micro)
                                .foregroundColor(.posTextSecondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.posAccentSoft)

                        ForEach(group.items) { item in
                            CartRow(item: item,
                                    onDecrement: { onDecrement(item) },
                                    onIncrement: { onIncrement(item) },
                                    onDelete: { onDelete(item) })
                        }
                    }
                    .background(Color.posRowEven)
                    .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
                    .overlay(RoundedRectangle(cornerRadius: PosShape.cornerMedium).stroke(Color.posDivider, lineWidth: 1))
                    .shadow(color: Color.black.opacity(0.08), radius: 4, x: 0, y: 2)
                }
            }
        } else {
            VStack(spacing: PosSpacing.small) {
                ForEach(items) { item in
                    CartRow(item: item,
                            onDecrement: { onDecrement(item) },
                            onIncrement: { onIncrement(item) },
                            onDelete: { onDelete(item) })
                }
            }
        }
    }
}

struct PosSummaryRow: View {
    let label: String
    let value: String
    var emphasized: Bool = false
    var valueColor: Color = .posTextPrimary

    var body: some View {
        HStack {
            Text(LocalizedStringKey(label))
                .font(emphasized ? PosTypography.bodyBold : PosTypography.caption)
                .foregroundColor(emphasized ? .posTextPrimary : .posTextSecondary)
            Spacer()
            Text(value)
                .font(emphasized ? PosTypography.priceLarge : PosTypography.price)
                .foregroundColor(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
    }
}
