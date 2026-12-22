import SwiftUI

struct OrderPagerView: View {
    @EnvironmentObject var formVM: OrderFormViewModel
    @EnvironmentObject var ordersVM: OrdersViewModel
    @EnvironmentObject var session: AppSession
    @Environment(\.dependencies) private var dependencies
    @State private var showSettings = false

    var body: some View {
        VStack(spacing: 0) {
            appBar
            tabHeader
            TabView(selection: pageBinding) {
                OrdersView()
                    .tag(0)
                ForEach(formVM.tabs) { tab in
                    OrderFormView(tab: tab)
                        .tag(tab.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .onChange(of: formVM.selectedPage) { newValue in
                if newValue == 0 {
                    Task { await ordersVM.refresh() }
                }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsView(container: dependencies)
                .environmentObject(session)
        }
        .alert(isPresented: $showRemoveConfirm) {
            Alert(title: Text("Close order"),
                  message: Text("Close this order? This will remove the order."),
                  primaryButton: .destructive(Text("Close")) {
                    if let id = confirmRemoveOrderId {
                        _ = formVM.removeTab(id)
                    }
                  },
                  secondaryButton: .cancel(Text("Cancel")))
        }
    }

    private var appBar: some View {
        PosTopBar(icon: "cart.fill",
                  title: L10n.t("Quick Order"),
                  subtitle: L10n.t("Cashier: %@", session.username)) {
            PosTopBarButton(title: nil, icon: "gearshape.fill", accessibilityLabel: "Settings") {
                showSettings = true
            }
            PosTopBarButton(title: "Logout",
                            icon: "rectangle.portrait.and.arrow.right",
                            role: .destructive) {
                session.logOut()
            }
        }
    }

    private var pageBinding: Binding<Int> {
        Binding(get: { formVM.selectedPage },
                set: { formVM.handlePageSelection($0) })
    }

    private var tabHeader: some View {
        ZStack {
            Color.posSurfaceContainer
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        tabChip(title: "Orders",
                                icon: "list.bullet.rectangle",
                                isSelected: formVM.selectedPage == 0) {
                            formVM.handlePageSelection(0)
                        }
                        .id(0)

                        ForEach(formVM.tabs) { tab in
                            tabChip(title: tab.label,
                                    icon: "note.text",
                                    isSelected: formVM.selectedPage == tab.id,
                                    isCloseable: true) {
                                formVM.handlePageSelection(tab.id)
                            } onClose: {
                                confirmAndRemove(tab.id)
                            }
                            .id(tab.id)
                        }

                        tabChip(title: "NEW ORDER",
                                icon: "plus",
                                isSelected: false,
                                highlighted: true) {
                            _ = formVM.createNewTab()
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .onChange(of: formVM.selectedPage) { target in
                    proxy.scrollTo(target, anchor: .center)
                }
            }
        }
        .frame(height: 60)
        .overlay(Rectangle().fill(Color.posDivider).frame(height: 1), alignment: .bottom)
        .shadow(color: Color.black.opacity(0.06), radius: 4, x: 0, y: 2)
    }

    private func tabChip(title: String,
                         icon: String,
                         isSelected: Bool,
                         isCloseable: Bool = false,
                         highlighted: Bool = false,
                         action: @escaping () -> Void,
                         onClose: (() -> Void)? = nil) -> some View {
        HStack(spacing: 4) {
            Button(action: action) {
                HStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(PosTypography.labelSemibold)
                        .foregroundColor(highlighted ? .white : (isSelected ? .white : .posTextSecondary))

                    Text(LocalizedStringKey(title))
                        .font(PosTypography.labelBold)
                        .foregroundColor(highlighted ? .white : (isSelected ? .white : .posTextPrimary))
                        .lineLimit(1)
                }
                .padding(.leading, 14)
                .padding(.trailing, isCloseable ? 4 : 14)
                .frame(height: 40)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isSelected ? .isSelected : [])

            if isCloseable {
                Button(action: { onClose?() }) {
                    Image(systemName: "xmark")
                        .font(PosTypography.microBold)
                        .foregroundColor(isSelected ? .white : .posGrayButton)
                        .frame(width: 26, height: 26)
                        .background(isSelected ? Color.white.opacity(0.2) : Color.posSurfaceContainerHigh)
                        .clipShape(Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(LocalizedStringKey("Close order")))
                .padding(.trailing, 2)
            }
        }
        .background(highlighted
                    ? AnyShapeStyle(Color.posAccentGradient)
                    : (isSelected ? AnyShapeStyle(Color.posPrimary) : AnyShapeStyle(Color.posSurfaceContainerHigh)))
        .overlay(
            RoundedRectangle(cornerRadius: PosShape.cornerMedium)
                .stroke(highlighted ? Color.clear : (isSelected ? Color.clear : Color.posOutlineVariant), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: PosShape.cornerMedium))
        .shadow(color: (isSelected || highlighted) ? Color.black.opacity(0.2) : Color.clear, radius: 6, x: 0, y: 2)
        .animation(nil, value: isSelected)
    }

    private func confirmAndRemove(_ id: Int) {
        confirmRemoveOrderId = id
        showRemoveConfirm = true
    }

    @State private var showRemoveConfirm = false
    @State private var confirmRemoveOrderId: Int?
}

#Preview {
    let container = DependencyContainer.live()
    return OrderPagerView()
        .environmentObject(container.makeOrderFormViewModel())
        .environmentObject(container.makeOrdersViewModel())
        .environmentObject(AppSession())
        .environment(\.dependencies, container)
}
