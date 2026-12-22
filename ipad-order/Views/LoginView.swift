import SwiftUI

struct LoginView: View {
    let container: DependencyContainer
    @EnvironmentObject var session: AppSession
    @StateObject private var viewModel: LoginViewModel

    @State private var username = ""
    @State private var password = ""
    @State private var showDeviceAddressDialog = false
    @FocusState private var focusedField: Field?

    private enum Field { case username, password }

    @MainActor
    init(container: DependencyContainer) {
        self.container = container
        _viewModel = StateObject(wrappedValue: container.makeLoginViewModel())
        showDeviceAddressDialogOnAppear = true
    }
    
    @State private var showDeviceAddressDialogOnAppear = false

    var body: some View {
        ZStack {
            Color.posLoginGradient.ignoresSafeArea()

            Circle()
                .fill(Color.white.opacity(0.06))
                .frame(width: 480, height: 480)
                .offset(x: -360, y: -380)

            Circle()
                .fill(Color.white.opacity(0.05))
                .frame(width: 560, height: 560)
                .offset(x: 380, y: 420)

            VStack(spacing: 0) {
                brandMark

                VStack(spacing: 0) {
                    Text("Welcome Back")
                        .font(PosTypography.largeTitle)
                        .foregroundColor(.posTextPrimary)

                    Text("Sign in to start taking orders")
                        .font(PosTypography.body)
                        .foregroundColor(.posTextSecondary)
                        .padding(.top, 4)

                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            Image(systemName: "person.fill")
                                .font(PosTypography.cardTitle)
                                .foregroundColor(.posPrimary)
                                .frame(width: 22)
                            TextField("Username", text: $username)
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .focused($focusedField, equals: .username)
                                .submitLabel(.next)
                                .onSubmit { focusedField = .password }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                        .background(Color.posBgLight)
                        .cornerRadius(PosShape.cornerMedium)
                        .overlay(
                            RoundedRectangle(cornerRadius: PosShape.cornerMedium)
                                .stroke(focusedField == .username ? Color.posPrimary : Color.posDivider, lineWidth: 1.5)
                        )

                        HStack(spacing: 12) {
                            Image(systemName: "lock.fill")
                                .font(PosTypography.cardTitle)
                                .foregroundColor(.posPrimary)
                                .frame(width: 22)
                            SecureField("Password", text: $password)
                                .focused($focusedField, equals: .password)
                                .submitLabel(.go)
                                .onSubmit { login() }
                        }
                        .padding(.horizontal, 16)
                        .frame(height: 52)
                        .background(Color.posBgLight)
                        .cornerRadius(PosShape.cornerMedium)
                        .overlay(
                            RoundedRectangle(cornerRadius: PosShape.cornerMedium)
                                .stroke(focusedField == .password ? Color.posPrimary : Color.posDivider, lineWidth: 1.5)
                        )

                        if let error = viewModel.error, !error.isEmpty {
                            HStack(spacing: 6) {
                                Image(systemName: "exclamationmark.triangle.fill")
                                    .font(PosTypography.caption)
                                Text(error)
                                    .font(PosTypography.label)
                            }
                            .foregroundColor(.posStatusVoid)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }

                        Button(action: login) {
                            ZStack {
                                if viewModel.loading {
                                    ProgressView()
                                        .tint(.white)
                                } else {
                                    Text("Login")
                                        .font(PosTypography.subTitle)
                                }
                            }
                            .foregroundColor(.white)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(Color.posPrimaryGradient)
                            .cornerRadius(12)
                            .shadow(color: Color.posPrimary.opacity(0.35), radius: 10, x: 0, y: 4)
                        }
                        .disabled(viewModel.loading)
                        .opacity(viewModel.loading ? 0.7 : 1)
                    }
                    .padding(.top, 28)
                }
                .padding(32)
                .background(Color.posSurface)
                .cornerRadius(PosShape.cornerExtraLarge)
                .shadow(color: Color.black.opacity(0.22), radius: 30, x: 0, y: 16)
                .frame(maxWidth: 440)
                .padding(.horizontal, 24)
            }
            .dismissKeyboardOnTap()

            DeviceAddressDialog(isPresented: $showDeviceAddressDialog)
        }
        .onChange(of: viewModel.needsDeviceAddress) { needs in
            if needs { showDeviceAddressDialog = true }
        }
        .onChange(of: showDeviceAddressDialog) { shown in
            if !shown { viewModel.needsDeviceAddress = false }
        }
        .onChange(of: viewModel.unsupportedMode) { mode in
            if let mode { session.rejectUnsupportedMode(mode) }
        }
        .onAppear {
            if showDeviceAddressDialogOnAppear {
                showDeviceAddressDialog = true
                showDeviceAddressDialogOnAppear = false
            }
        }
    }

    private var brandMark: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 22)
                    .fill(Color.white.opacity(0.12))
                    .frame(width: 108, height: 108)
                    .overlay(
                        RoundedRectangle(cornerRadius: 22)
                            .stroke(Color.white.opacity(0.25), lineWidth: 1)
                    )
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 46))
                    .foregroundColor(.white)
                    .onTapGesture(count: 2) {
                        showDeviceAddressDialog = true
                    }
            }

            VStack(spacing: 2) {
                Text("Kopi Harmoni")
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
                Text("Point of Sale · Tablet")
                    .font(PosTypography.body)
                    .foregroundColor(.white.opacity(0.85))
            }
        }
        .padding(.bottom, 36)
    }

    private func login() {
        Task {
            let success = await viewModel.login(username: username, password: password)
            if success {
                session.logIn(mode: viewModel.validatedMode ?? .quickOrder)
            }
        }
    }
}

struct UnsupportedDeviceModeView: View {
    @EnvironmentObject var session: AppSession
    @Environment(\.dependencies) private var dependencies

    let mode: String

    @State private var showDeviceAddressDialog = false

    var body: some View {
        ZStack {
            Color.posLoginGradient.ignoresSafeArea()

            VStack(spacing: 16) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 42))
                    .foregroundColor(.white.opacity(0.9))

                Text("Device mode not supported")
                    .font(PosTypography.largeTitle)
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)

                Text(L10n.t("This device is configured as %@. This app only supports Quick Order and Table Order devices.", modeLabel(mode)))
                    .font(PosTypography.cardTitle)
                    .foregroundColor(.white.opacity(0.9))
                    .multilineTextAlignment(.center)

                VStack(alignment: .leading, spacing: 8) {
                    Text(L10n.t("Current mode: %@", modeLabel(mode)))
                    Text(L10n.t("Device address: %@", dependencies.deviceAddressStore.address))
                }
                .font(PosTypography.label)
                .foregroundColor(.white.opacity(0.8))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Color.white.opacity(0.12))
                .cornerRadius(12)

                HStack(spacing: 12) {
                    Button {
                        showDeviceAddressDialog = true
                    } label: {
                        Text("Change device address")
                    }
                    .buttonStyle(PosButtonStyle(filled: true))

                    Button {
                        session.clearUnsupportedMode()
                    } label: {
                        Text("Back to sign in")
                    }
                    .buttonStyle(PosButtonStyle(filled: false))
                }
                .padding(.top, 8)
            }
            .padding(32)
            .frame(width: min(520, PosWindowMetrics.bounds.width - 64))
        }
        .overlay(DeviceAddressDialog(isPresented: $showDeviceAddressDialog))
        .onChange(of: showDeviceAddressDialog) { shown in
            if !shown { session.clearUnsupportedMode() }
        }
    }

    private func modeLabel(_ mode: String) -> String {
        switch DeviceMode.from(mode) {
        case .cashierPOS?: return L10n.t("Device mode Cashier POS")
        case .tableOrder?: return L10n.t("Device mode Table Order")
        case .selfOrderKiosk?: return L10n.t("Device mode Self Order Kiosk")
        case .quickOrder?: return L10n.t("Device mode Quick Order")
        default: return mode.isEmpty ? L10n.t("Unknown") : mode
        }
    }
}

#Preview {
    let container = DependencyContainer.live()
    return LoginView(container: container)
        .environmentObject(AppSession(tokenStore: container.tokenStore))
        .environment(\.dependencies, container)
}
