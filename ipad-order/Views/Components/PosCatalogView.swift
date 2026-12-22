import SwiftUI

struct PosCatalogModel {
    let categories: [Category]
    let selectedCategoryId: Int?
    let products: [Product]
    let selectedCategoryName: String
    let loadingCategories: Bool
    let loadingProducts: Bool
    let loadingMore: Bool
    let error: String?
    var bestSellerIds: Set<Int> = []
    let onSelectCategory: (Category) -> Void
    let onSelectProduct: (Product) -> Void
    let onLoadMore: () -> Void
    var onRetry: (() -> Void)? = nil
}

/// Shared catalogue browser used by both QUICK_ORDER and TABLE_ORDER.
struct PosCatalogView: View {
    let model: PosCatalogModel
    @State private var query = ""

    private let columns = [GridItem(.adaptive(minimum: 115), spacing: 10)]

    var body: some View {
        GeometryReader { proxy in
            let categoryWidth = min(180, max(120, proxy.size.width * 0.24))
            HStack(spacing: 0) {
                categoryColumn
                    .frame(width: categoryWidth)
                productColumn
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
    }

    private var filteredProducts: [Product] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return model.products }
        return model.products.filter { $0.nameValue.localizedCaseInsensitiveContains(trimmed) }
    }

    private var categoryColumn: some View {
        VStack(spacing: PosSpacing.smallMedium) {
            HStack(spacing: PosSpacing.small) {
                Image(systemName: "square.grid.2x2.fill")
                    .font(PosTypography.cardTitle)
                    .foregroundColor(.posPrimary)
                Text(LocalizedStringKey("Category"))
                    .font(PosTypography.cardTitle)
                    .foregroundColor(.posTextPrimary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PosSpacing.xsmall)

            ScrollView {
                VStack(spacing: PosSpacing.small) {
                    if model.loadingCategories && model.categories.isEmpty {
                        ForEach(0..<6, id: \.self) { _ in
                            RoundedRectangle(cornerRadius: PosShape.cornerMedium)
                                .fill(Color.posDivider.opacity(0.5))
                                .frame(height: 44)
                                .redacted(reason: .placeholder)
                        }
                    } else {
                        ForEach(model.categories) { category in
                            categoryButton(category)
                        }
                    }
                }
                .padding(PosSpacing.xsmall)
            }
        }
        .padding(PosSpacing.smallMedium)
        .background(Color.posBgLight)
        .frame(maxHeight: .infinity)
    }

    private func categoryButton(_ category: Category) -> some View {
        let selected = model.selectedCategoryId == category.id
        return Button {
            model.onSelectCategory(category)
        } label: {
            HStack(spacing: PosSpacing.small) {
                Text(category.name ?? "")
                    .font(PosTypography.bodySemibold)
                    .foregroundColor(selected ? .white : .posTextPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(PosTypography.body)
                        .foregroundColor(.white)
                }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 12)
            .background(selected ? AnyShapeStyle(Color.posPrimaryGradient) : AnyShapeStyle(Color.posSurfaceContainerHigh))
            .overlay(
                RoundedRectangle(cornerRadius: PosShape.cornerMedium)
                    .stroke(selected ? Color.clear : Color.posOutlineVariant, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
            .shadow(color: selected ? Color.posPrimary.opacity(0.28) : Color.clear, radius: 6, x: 0, y: 2)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var productColumn: some View {
        VStack(spacing: 0) {
            productHeader
            searchRow
            productContent
        }
        .background(Color.posBgLight)
        .frame(maxWidth: .infinity)
    }

    private var productHeader: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.posAccent)
                .frame(width: 4, height: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(LocalizedStringKey(model.selectedCategoryName))
                    .font(PosTypography.sectionTitle)
                    .foregroundColor(.posTextPrimary)
                    .lineLimit(1)
                Text(L10n.t("%lld items", filteredProducts.count))
                    .font(PosTypography.caption)
                    .foregroundColor(.posTextSecondary)
            }
            Spacer()
            Image(systemName: "cup.and.saucer.fill")
                .font(PosTypography.cardTitle)
                .foregroundColor(.posAccent)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Color.posSurfaceContainer)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
    }

    private var searchRow: some View {
        HStack(spacing: PosSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.posTextSecondary)
            TextField("Search products", text: $query)
                .font(PosTypography.body)
                .foregroundColor(.posTextPrimary)
                .disableAutocorrection(true)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.posTextSecondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey("Clear search")))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 40)
        .background(Color.posSurfaceContainerHigh)
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .padding(.horizontal, 12)
        .padding(.vertical, PosSpacing.small)
    }

    @ViewBuilder
    private var productContent: some View {
        if model.loadingProducts || (model.loadingCategories && model.categories.isEmpty) {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(0..<8, id: \.self) { _ in SkeletonProductCard() }
                }
                .padding(10)
            }
            .redacted(reason: .placeholder)
        } else if let error = model.error, !error.isEmpty {
            VStack(spacing: PosSpacing.smallMedium) {
                PosEmptyState(icon: "exclamationmark.triangle.fill",
                              title: error,
                              message: nil)
                if let onRetry = model.onRetry {
                    Button("Retry", action: onRetry)
                        .buttonStyle(PosButtonStyle(filled: false))
                        .frame(maxWidth: 180)
                        .padding(.bottom, PosSpacing.medium)
                }
            }
        } else if filteredProducts.isEmpty {
            PosEmptyState(icon: "cup.and.saucer",
                          title: "No products found",
                          message: query.isEmpty ? "Choose another category" : "Try a different search")
        } else {
            ScrollView {
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(filteredProducts) { product in
                        ProductCard(product: product,
                                    isBestSeller: model.bestSellerIds.contains(product.id)) {
                            model.onSelectProduct(product)
                        }
                        .onAppear {
                            if product.id == filteredProducts.suffix(6).first?.id {
                                model.onLoadMore()
                            }
                        }
                    }
                }
                .padding(10)
                if model.loadingMore {
                    ProgressView()
                        .padding(.bottom, 12)
                }
            }
        }
    }
}
