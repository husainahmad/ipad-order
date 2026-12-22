import SwiftUI

struct ContentView: View {
    let container: DependencyContainer
    @StateObject private var session: AppSession
    @StateObject private var orderFormVM: OrderFormViewModel
    @StateObject private var ordersVM: OrdersViewModel
    @StateObject private var themeManager = ThemeManager()
    @StateObject private var toastManager = ToastManager()
    @AppStorage("app_language") private var appLanguage = AppLanguage.system
    @State private var didValidateLaunchMode = false

    @MainActor
    init(container: DependencyContainer) {
        self.container = container
        _session = StateObject(wrappedValue: AppSession(tokenStore: container.tokenStore,
                                                        deviceModeStore: container.deviceModeStore))
        _orderFormVM = StateObject(wrappedValue: container.makeOrderFormViewModel())
        _ordersVM = StateObject(wrappedValue: container.makeOrdersViewModel())
    }

    var body: some View {
        Group {
            if let mode = session.unsupportedMode {
                UnsupportedDeviceModeView(mode: mode)
                    .environmentObject(session)
                    .environmentObject(themeManager)
            } else if session.isLoggedIn {
                if session.activeMode == .tableOrder {
                    TableFlowView(container: container)
                        .environmentObject(session)
                        .environmentObject(themeManager)
                } else {
                    OrderPagerView()
                        .environmentObject(orderFormVM)
                        .environmentObject(ordersVM)
                        .environmentObject(session)
                        .environmentObject(themeManager)
                }
            } else {
                LoginView(container: container)
                    .environmentObject(session)
                    .environmentObject(themeManager)
            }
        }
        .toast(manager: toastManager)
        .dismissKeyboardOnTap()
        .preferredColorScheme(themeManager.colorScheme)
        .environment(\.locale, contentLocale)
        .id(contentLocale.identifier)
        .environmentObject(themeManager)
        .environmentObject(toastManager)
        .environment(\.dependencies, container)
        .onAppear {
            // Already signed in at launch: bring back the open orders left on disk.
            if session.isLoggedIn && session.activeMode != .tableOrder { orderFormVM.restoreDrafts() }
        }
        .onChange(of: session.isLoggedIn) { loggedIn in
            if loggedIn {
                // Restore any open orders saved before the last sign-out.
                if session.activeMode != .tableOrder { orderFormVM.restoreDrafts() }
            } else {
                // Keep the drafts on disk; only the in-memory cart is cleared so a
                // stale cart is not shown while logged out.
                orderFormVM.reset()
            }
        }
        .onChange(of: orderFormVM.draftError) { message in
            if let message {
                toastManager.show(message, style: .error)
            }
        }
        .task {
            await validateLaunchMode()
        }
    }

    private func validateLaunchMode() async {
        guard !didValidateLaunchMode, session.isLoggedIn, session.unsupportedMode == nil else { return }
        didValidateLaunchMode = true
        let address = container.deviceAddressStore.address
        guard !address.isEmpty else { return }
        do {
            switch try await container.validateDeviceMode.execute(address: address) {
            case .quickOrder:
                await MainActor.run {
                    session.activate(.quickOrder)
                }
            case .tableOrder:
                await MainActor.run {
                    session.activate(.tableOrder)
                }
            case .unsupported(let displayMode):
                await MainActor.run {
                    session.rejectUnsupportedMode(displayMode)
                }
            }
        } catch {
            didValidateLaunchMode = false
        }
    }

    private var contentLocale: Locale {
        if appLanguage == AppLanguage.system { return AppLanguage.locale }
        return Locale(identifier: appLanguage)
    }
}

#Preview {
    ContentView(container: .live())
}
