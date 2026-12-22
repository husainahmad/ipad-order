import SwiftUI
import UIKit

// MARK: - ProductDetailPopup (POS customization dialog)
//
// Layout follows the POS mockup: product header, variant chips, one row of
// choice chips per single-answer group, a two-column grid of checkbox cards for
// multi-answer groups, a kitchen note, and a footer with the line quantity and a
// single "Add to order" button showing the line total.
//
// Options are still resolved client-side only for display; the order service
// re-prices the line from the option ids.

struct ProductDetailPopup: View {
    let product: Product
    let groups: [ProductCustomization]
    let isLoading: Bool
    let onLoad: () async -> Void
    let onAdd: (Product, Sku, [SelectedCustomization], [SelectedComboComponent], Int, String?) -> Void
    var onClose: () -> Void

    @State private var selectedSkuId: Int?
    @State private var selection = CustomizationSelection()
    @State private var comboSelection = ComboSelection()
    @State private var quantity = 1
    @State private var note = ""
    @State private var contentHeight: CGFloat = 0

    private var skus: [Sku] { (product.skus ?? []).filter { $0.isOrderable } }
    private var selectedSku: Sku? { skus.first { $0.id == selectedSkuId } }
    private var multipleSkus: Bool { skus.count > 1 }

    private var maxContentHeight: CGFloat {
        max(180, min(760, PosWindowMetrics.bounds.height * 0.92) - 200)
    }

    private var isCombo: Bool { product.isCombo }

    private var comboGroups: [ProductComboGroup] {
        (product.comboGroups ?? []).sorted {
            ($0.sortOrder ?? 0, $0.id) < ($1.sortOrder ?? 0, $1.id)
        }
    }

    private var pending: [SelectedCustomization] {
        isCombo ? [] : selection.resolved(from: groups)
    }

    private var pendingCombo: [SelectedComboComponent] {
        isCombo ? comboSelection.resolved(from: comboGroups) : []
    }

    private var pendingSurcharge: Double {
        pending.reduce(0) { $0 + $1.price * Double(max(1, $1.quantity)) }
    }

    private var pendingComboExtra: Double {
        pendingCombo.reduce(0) { $0 + $1.lineExtra }
    }

    private var unitTotal: Double { (selectedSku?.price ?? 0) + pendingSurcharge + pendingComboExtra }
    private var lineTotal: Double { unitTotal * Double(max(1, quantity)) }

    private var unmet: [ProductCustomization] { selection.unmetRequirements(in: groups) }
    private var unmetCombo: [ProductComboGroup] {
        comboSelection.unmetRequirements(in: comboGroups)
    }
    private var canAdd: Bool {
        selectedSku != nil && (isCombo ? unmetCombo.isEmpty : unmet.isEmpty)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().overlay(Color.posDivider)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if multipleSkus { variantSection }
                    if isCombo {
                        ForEach(comboGroups) { group in
                            comboGroupSection(group)
                        }
                    } else {
                        if isLoading {
                            HStack(spacing: 8) {
                                ProgressView().scaleEffect(0.7)
                                Text("Loading options...").font(PosTypography.caption).foregroundColor(.posTextSecondary)
                            }
                        }
                        ForEach(groups) { group in
                            groupSection(group)
                        }
                    }

                    noteSection
                }
                .padding(20)
                .background(
                    GeometryReader { proxy in
                        Color.clear.preference(key: ProductDetailContentHeightKey.self,
                                               value: proxy.size.height)
                    }
                )
            }
            .frame(height: min(contentHeight, maxContentHeight))
            .onPreferenceChange(ProductDetailContentHeightKey.self) { contentHeight = $0 }

            Divider().overlay(Color.posDivider)
            footer
        }
        .frame(width: min(560, PosWindowMetrics.bounds.width - 40))
        .background(Color.posSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: Color.black.opacity(0.18), radius: 24, x: 0, y: 10)
        .onAppear {
            // This note belongs to the line being added, not to the whole order.
            // The order-level note lives in the Order Details panel.
            note = ""
            if skus.count == 1 { selectedSkuId = skus.first?.id }
        }
        .task(id: product.id) { await onLoad() }
        .dismissKeyboardOnTap()
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(product.nameValue)
                    .font(PosTypography.largeTitle)
                    .foregroundColor(.posTextPrimary)
                Text(subtitle)
                    .font(PosTypography.cardTitle)
                    .foregroundColor(.posTextSecondary)
            }
            Spacer()
            Button { onClose() } label: {
                Image(systemName: "xmark")
                    .font(PosTypography.cardTitleBold)
                    .foregroundColor(.posTextPrimary)
                    .frame(width: 40, height: 40)
                    .background(Color.posBgLight)
                    .clipShape(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
    }

    private var subtitle: String {
        let price = selectedSku?.price ?? (skus.first?.price ?? 0)
        var text = CurrencyUtils.formatRp(price)
        if let sku = selectedSku, multipleSkus { text += " · \(sku.name ?? "")" }
        return text
    }

    // MARK: - Variant chips

    private var variantSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            groupHeader(title: "Select Variant", hint: nil)
            chipRow {
                ForEach(skus) { sku in
                    ChoiceChip(text: "\(sku.name ?? "") · \(CurrencyUtils.formatRp(sku.price))",
                               selected: sku.id == selectedSkuId) {
                        UISelectionFeedbackGenerator().selectionChanged()
                        if selectedSkuId == sku.id {
                            selectedSkuId = nil
                        } else {
                            selectedSkuId = sku.id
                            selection = CustomizationSelection()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Groups

    @ViewBuilder
    private func groupSection(_ group: ProductCustomization) -> some View {
        // Options are chosen for a specific SKU; lock them until one is picked.
        let locked = multipleSkus && selectedSku == nil
        VStack(alignment: .leading, spacing: 8) {
            groupHeader(title: group.nameValue, hint: groupHint(group))

            if locked {
                Text("Select a variant above to choose options")
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .background(Color.posBgLight)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else if group.allowsMultiple {
                optionGrid(group)
            } else {
                chipRow {
                    ForEach(group.sortedOptions) { option in
                        ChoiceChip(text: chipLabel(option),
                                   selected: selection.isSelected(option.id, in: group.customizationId)) {
                            selection.select(option.id, in: group)
                        }
                    }
                }
            }
        }
        .opacity(locked ? 0.5 : 1)
    }

    private func optionGrid(_ group: ProductCustomization) -> some View {
        let columns = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return LazyVGrid(columns: columns, spacing: 8) {
            ForEach(group.sortedOptions) { option in
                OptionCard(
                    name: option.nameValue,
                    priceText: option.price > 0 ? "+\(CurrencyUtils.formatRp(option.price))" : L10n.t("Free"),
                    selected: selection.isSelected(option.id, in: group.customizationId),
                    quantity: group.allowsQuantity ? selection.count(of: option.id, in: group.customizationId) : 0,
                    allowsQuantity: group.allowsQuantity,
                    canIncrement: selection.canIncrement(option.id, in: group),
                    onToggle: { selection.select(option.id, in: group) },
                    onIncrement: { selection.increment(option.id, in: group) },
                    onDecrement: { selection.decrement(option.id, in: group) }
                )
            }
        }
    }

    private func groupHeader(title: String, hint: String?) -> some View {
        HStack(spacing: 8) {
            Text(LocalizedStringKey(title))
                .font(PosTypography.subTitle)
                .foregroundColor(.posTextPrimary)
            Spacer()
            if let hint {
                Text(hint)
                    .font(PosTypography.label)
                    .foregroundColor(.posTextSecondary)
            }
        }
    }

    private func groupHint(_ group: ProductCustomization) -> String {
        let min = group.minCount
        let max = group.maxCount
        if min > 0, group.allowsMultiple, max > min { return L10n.t("Choose %d-%d", min, max) }
        if min > 0 { return L10n.t("Choose 1") }
        if group.allowsMultiple, max > 1 { return L10n.t("Choose max %d", max) }
        return L10n.t("Optional")
    }

    private func chipRow<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) { content() }
                .padding(.vertical, 2)
        }
    }

    private func chipLabel(_ option: CustomizationOption) -> String {
        option.price > 0
            ? "\(option.nameValue) · +\(CurrencyUtils.formatRp(option.price))"
            : option.nameValue
    }

    // MARK: - Combo groups

    @ViewBuilder
    private func comboGroupSection(_ group: ProductComboGroup) -> some View {
        let locked = multipleSkus && selectedSku == nil
        VStack(alignment: .leading, spacing: 8) {
            groupHeader(title: group.nameValue, hint: comboGroupHint(group))

            if locked {
                Text("Select a variant above to choose components")
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
                    .padding(.horizontal, 12).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                    .background(Color.posBgLight)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                VStack(spacing: 8) {
                    ForEach(group.sortedItems) { item in
                        comboItemRow(item, in: group)
                    }
                }
            }
        }
        .opacity(locked ? 0.5 : 1)
    }

    private func comboGroupHint(_ group: ProductComboGroup) -> String {
        let min = group.minCount
        let max = group.maxCount
        if min > 0, max > min { return L10n.t("Choose %d-%d", min, max) }
        if min > 0 { return L10n.t("Choose 1") }
        if max > 1 { return L10n.t("Optional · up to %d", max) }
        return L10n.t("Optional")
    }

    private func comboItemRow(_ item: ProductComboGroupItem, in group: ProductComboGroup) -> some View {
        let selected = comboSelection.isSelected(item, in: group)
        let canSelect = selected || comboSelection.canAdd(item, in: group)
        let current = comboSelection.quantity(of: item, in: group)
        let supportsQuantity = item.maxQuantity > 1
        return HStack(spacing: 10) {
            Button {
                UISelectionFeedbackGenerator().selectionChanged()
                comboSelection.toggle(item, in: group)
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20))
                        .foregroundColor(selected ? .posPrimary : .posTextSecondary.opacity(0.5))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.displayName)
                            .font(PosTypography.body)
                            .foregroundColor(.posTextPrimary)
                            .lineLimit(1)
                        if item.extraChargeValue > 0 {
                            Text("+\(CurrencyUtils.formatRp(item.extraChargeValue))")
                                .font(PosTypography.microBold)
                                .foregroundColor(.posAccent)
                        }
                    }
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canSelect)
            .opacity(canSelect ? 1 : 0.4)

            if supportsQuantity && selected {
                HStack(spacing: 4) {
                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        comboSelection.decrement(item, in: group)
                    } label: {
                        Image(systemName: "minus.circle.fill").foregroundColor(.posTextSecondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L10n.t("Decrease %@", item.displayName)))

                    Text("\(current)")
                        .font(PosTypography.labelBold)
                        .foregroundColor(.posPrimary)
                        .frame(minWidth: 14)

                    Button {
                        UISelectionFeedbackGenerator().selectionChanged()
                        comboSelection.increment(item, in: group)
                    } label: {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(comboSelection.canIncrement(item, in: group)
                                ? .posPrimary : .posPrimary.opacity(0.3))
                    }
                    .buttonStyle(.plain)
                    .disabled(!comboSelection.canIncrement(item, in: group))
                    .accessibilityLabel(Text(L10n.t("Increase %@", item.displayName)))
                }
            } else if item.extraChargeValue > 0 {
                Text("+\(CurrencyUtils.formatRp(item.extraChargeValue))")
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 52)
        .background(selected ? Color.posAccentSoft : Color.posRowEven)
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(selected ? Color.posPrimary : Color.posDivider, lineWidth: selected ? 1.5 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Kitchen note

    private var noteSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            groupHeader(title: "Item note", hint: nil)
            Group {
                if #available(iOS 16.0, *) {
                    TextEditor(text: $note).scrollContentBackground(.hidden)
                } else {
                    TextEditor(text: $note)
                }
            }
                .font(PosTypography.body)
                .foregroundColor(.posTextPrimary)
                .frame(minHeight: 64)
                .padding(8)
                .background(Color.posRowEven)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.posDivider, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(alignment: .topLeading) {
                    if note.isEmpty {
                        Text("mis. ayam jangan terlalu gosong")
                            .font(PosTypography.body)
                            .foregroundColor(.posTextSecondary.opacity(0.6))
                            .padding(.horizontal, 12).padding(.vertical, 16)
                            .allowsHitTesting(false)
                    }
                }
        }
    }

    // MARK: - Footer

    private var footer: some View {
        HStack(spacing: 12) {
            HStack(spacing: 4) {
                Button {
                    if quantity > 1 { quantity -= 1; UISelectionFeedbackGenerator().selectionChanged() }
                } label: {
                    Image(systemName: "minus")
                        .font(PosTypography.subTitle)
                        .foregroundColor(quantity > 1 ? .posTextPrimary : .posTextSecondary.opacity(0.4))
                        .frame(width: 44, height: 44)
                        .background(Color.posBgLight)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
                .disabled(quantity <= 1)

                Text("\(quantity)")
                    .font(PosTypography.topBarTitle)
                    .foregroundColor(.posTextPrimary)
                    .frame(width: 36)

                Button {
                    quantity += 1; UISelectionFeedbackGenerator().selectionChanged()
                } label: {
                    Image(systemName: "plus")
                        .font(PosTypography.subTitle)
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .background(Color.posAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }

            Button {
                addToCart()
            } label: {
                Text(canAdd
                     ? L10n.t("Add to Order · %@", CurrencyUtils.formatRp(lineTotal))
                     : L10n.t("Add to Order"))
                    .font(PosTypography.subTitle)
                    .frame(maxWidth: .infinity, minHeight: 52)
            }
            .buttonStyle(PosButtonStyle(filled: true))
            .disabled(!canAdd)
            .opacity(canAdd ? 1 : 0.4)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }

    private func addToCart() {
        guard let sku = selectedSku else { return }
        onAdd(product, sku, pending, pendingCombo, quantity, note)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onClose()
    }
}

// MARK: - Chips + cards

private struct ChoiceChip: View {
    let text: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.system(size: 14, weight: selected ? .bold : .regular))
                .foregroundColor(selected ? .white : .posTextPrimary)
                .padding(.horizontal, 16)
                .frame(height: 44)
                .background(selected ? Color.posPrimary : Color.posRowEven)
                .overlay(RoundedRectangle(cornerRadius: 22)
                    .stroke(selected ? Color.posPrimary : Color.posDivider, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 22))
        }
        .buttonStyle(.plain)
    }
}

private struct OptionCard: View {
    let name: String
    let priceText: String
    let selected: Bool
    let quantity: Int
    let allowsQuantity: Bool
    let canIncrement: Bool
    let onToggle: () -> Void
    let onIncrement: () -> Void
    let onDecrement: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onToggle) {
                HStack(spacing: 10) {
                    Image(systemName: selected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20))
                        .foregroundColor(selected ? .posPrimary : .posTextSecondary.opacity(0.5))
                    Text(name)
                        .font(PosTypography.body)
                        .foregroundColor(.posTextPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if allowsQuantity && selected {
                HStack(spacing: 4) {
                    Button(action: onDecrement) {
                        Image(systemName: "minus.circle.fill").foregroundColor(.posTextSecondary)
                    }.buttonStyle(.plain)
                    Text("\(quantity)")
                        .font(PosTypography.labelBold)
                        .foregroundColor(.posPrimary)
                        .frame(minWidth: 14)
                    Button(action: onIncrement) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundColor(canIncrement ? .posPrimary : .posPrimary.opacity(0.3))
                    }.buttonStyle(.plain).disabled(!canIncrement)
                }
            } else {
                Text(priceText)
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(selected ? Color.posAccentSoft : Color.posRowEven)
        .overlay(RoundedRectangle(cornerRadius: 12)
            .stroke(selected ? Color.posPrimary : Color.posDivider, lineWidth: selected ? 1.5 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

private struct ProductDetailContentHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0

    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

