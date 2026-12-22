import SwiftUI
import CoreBluetooth

struct SettingsView: View {
    let container: DependencyContainer
    @Environment(\.dismiss) var dismiss
    @EnvironmentObject var session: AppSession
    @EnvironmentObject var themeManager: ThemeManager

    @State private var showDeviceAddressDialog = false
    @State private var showAllBluetoothDevices = false
    @StateObject private var viewModel: SettingsViewModel

    @ObservedObject private var printerManager = PrinterManager.shared
    @AppStorage("app_language") private var appLanguage = AppLanguage.system
    private let appLanguages: [(code: String, name: String)] = [
        (AppLanguage.system, "System"),
        (AppLanguage.english, "English"),
        (AppLanguage.indonesian, "Bahasa Indonesia")
    ]

    @MainActor
    init(container: DependencyContainer) {
        self.container = container
        _viewModel = StateObject(wrappedValue: SettingsViewModel(appConfig: container.appConfig,
                                                                tokenStore: container.tokenStore,
                                                                deviceAddressStore: container.deviceAddressStore,
                                                                printer: container.printer))
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    userInfo

                    themeCard

                    appLanguageCard

                    deviceCard
                    serverCard
                    printerCard

                    Button {
                        session.logOut()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: "rectangle.portrait.and.arrow.right")
                            Text("Logout")
                        }
                        .font(PosTypography.cardTitle)
                    }
                    .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posStatusVoid))
                }
                .padding(16)
            }
        }
        .background(Color.posBgLight)
        .dismissKeyboardOnTap()
        .overlay(DeviceAddressDialog(isPresented: $showDeviceAddressDialog))
    }

    private var header: some View {
        HStack {
            HStack(spacing: 10) {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.white.opacity(0.9))
                Text("Settings")
                    .font(PosTypography.screenTitle)
                    .foregroundColor(.white)
            }
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(PosTypography.cardTitleBold)
                    .foregroundColor(.white)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.15))
                    .clipShape(Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LocalizedStringKey("Close")))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .background(Color.posPrimaryGradient)
    }

    private var userInfo: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(Color.posPrimaryGradient)
                    .frame(width: 52, height: 52)
                Text(String(viewModel.username.prefix(1)).uppercased())
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.username)
                    .font(PosTypography.topBarTitle)
                    .foregroundColor(.posTextPrimary)
                Text("Store : \(viewModel.storeName)")
                    .font(PosTypography.body)
                    .foregroundColor(.posTextSecondary)
                Text("Brand : \(viewModel.brandName)")
                    .font(PosTypography.body)
                    .foregroundColor(.posTextSecondary)
            }
            Spacer()
        }
        .posCard()
    }

    private var themeCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "paintbrush.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.posPrimary)
                Text("Appearance")
                    .font(PosTypography.subTitle)
                    .foregroundColor(.posPrimary)
                Spacer()
                Image(systemName: themeManager.theme.icon)
                    .font(PosTypography.bodySemibold)
                    .foregroundColor(.posAccent)
                Text(LocalizedStringKey(themeManager.theme.displayName))
                    .font(PosTypography.labelBold)
                    .foregroundColor(.posAccent)
            }

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(AppTheme.allCases) { mode in
                    Button {
                        themeManager.theme = mode
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: mode.icon)
                                .font(.system(size: 18))
                                .foregroundColor(themeManager.theme == mode ? .white : .posTextSecondary)
                            Text(LocalizedStringKey(mode.displayName))
                                .font(PosTypography.captionSemibold)
                                .foregroundColor(themeManager.theme == mode ? .white : .posTextPrimary)
                            if mode == .cafe {
                                Text(LocalizedStringKey(mode.description))
                                    .font(PosTypography.micro)
                                    .foregroundColor(themeManager.theme == mode ? .white.opacity(0.85) : .posTextSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(themeManager.theme == mode ? AnyShapeStyle(Color.posPrimaryGradient) : AnyShapeStyle(Color.posBgLight))
                        .overlay(
                            RoundedRectangle(cornerRadius: 10)
                                .stroke(themeManager.theme == mode ? Color.clear : Color.posDivider, lineWidth: 1)
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .shadow(color: themeManager.theme == mode ? Color.posPrimary.opacity(0.25) : Color.clear, radius: 6, x: 0, y: 2)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "info.circle")
                    .font(PosTypography.caption)
                Text("Café: Warm Harmoni palette for Coffee & Restaurant POS. Light is default.")
                    .font(PosTypography.caption)
            }
            .foregroundColor(.posTextSecondary)
        }
        .posCard()
    }

    /// App language drives both the UI and the receipt, so the ticket and the screen
    /// the cashier just used are always in the same language.
    private var appLanguageCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "globe")
                    .font(.system(size: 16))
                    .foregroundColor(.posPrimary)
                Text("Language")
                    .font(PosTypography.subTitle)
                    .foregroundColor(.posPrimary)
            }

            Text("The app and printed receipts use this language.")
                .font(PosTypography.caption)
                .foregroundColor(.posTextSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Language", selection: $appLanguage) {
                ForEach(appLanguages, id: \.code) { language in
                    Text(LocalizedStringKey(language.name)).tag(language.code)
                }
            }
            .pickerStyle(.segmented)
        }
        .posCard()
    }

    private var deviceCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "iphone")
                    .font(.system(size: 16))
                    .foregroundColor(.posPrimary)
                Text("Device Address")
                    .font(PosTypography.subTitle)
                    .foregroundColor(.posPrimary)
            }

            HStack(spacing: 10) {
                Text(viewModel.deviceAddress.isEmpty ? L10n.t("Not set") : viewModel.deviceAddress)
                    .font(PosTypography.body)
                    .foregroundColor(viewModel.deviceAddress.isEmpty ? .posTextSecondary : .posTextPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button("Edit") {
                    showDeviceAddressDialog = true
                }
                .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posPrimary))
                .frame(width: 96)
            }
        }
        .posCard()
        .onAppear {
            viewModel.refreshDeviceAddress()
        }
        .onChange(of: showDeviceAddressDialog) { shown in
            if !shown {
                viewModel.refreshDeviceAddress()
                viewModel.refreshServer()
            }
        }
    }

    private var serverCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "server.rack")
                    .font(.system(size: 16))
                    .foregroundColor(.posPrimary)
                Text("Server")
                    .font(PosTypography.subTitle)
                    .foregroundColor(.posPrimary)
            }

            HStack(spacing: 10) {
                Image(systemName: "network")
                    .font(PosTypography.body)
                    .foregroundColor(.posTextSecondary)
                TextField("Host (e.g. pos-harmoni.my.id)", text: $viewModel.serverHost)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Color.posBgLight)
            .cornerRadius(10)

            HStack(spacing: 10) {
                Image(systemName: "number")
                    .font(PosTypography.body)
                    .foregroundColor(.posTextSecondary)
                TextField("Port (default 443)", text: $viewModel.serverPort)
                    .keyboardType(.numberPad)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Color.posBgLight)
            .cornerRadius(10)

            HStack(spacing: 10) {
                Image(systemName: "square.stack.2down.fill")
                    .font(PosTypography.body)
                    .foregroundColor(.posTextSecondary)
                Picker("Scheme", selection: $viewModel.serverScheme) {
                    Text("HTTP").tag("http")
                    Text("HTTPS").tag("https")
                }
                .pickerStyle(.segmented)
            }
            .padding(.horizontal, 14)
            .frame(height: 48)
            .background(Color.posBgLight)
            .cornerRadius(10)

            Button("Save Server") {
                viewModel.saveServer()
            }
            .buttonStyle(PosButtonStyle(filled: true))

            if !viewModel.serverStatus.isEmpty {
                Text(viewModel.serverStatus)
                    .font(PosTypography.label)
                    .foregroundColor(.posStatusPaid)
            }
        }
        .posCard()
    }

    private var printerCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "printer.fill")
                    .font(.system(size: 16))
                    .foregroundColor(.posPrimary)
                Text("Printer")
                    .font(PosTypography.subTitle)
                    .foregroundColor(.posPrimary)
                Spacer()
                Picker("", selection: $viewModel.printerType) {
                    Text("Network").tag(PrinterManager.typeNetwork)
                    Text("Bluetooth").tag(PrinterManager.typeBluetooth)
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
            }

            if viewModel.printerType == PrinterManager.typeBluetooth {
                bluetoothPrinterContent
            } else {
                networkPrinterContent
            }
        }
        .posCard()
        .onChange(of: viewModel.printerType) { _ in
            viewModel.savePrinterType()
        }
        .onChange(of: printerManager.connectionErrorMessage) { message in
            if let message = message, !message.isEmpty {
                viewModel.setPrinterStatus(message, isError: true)
            }
        }
        .onChange(of: printerManager.isPrinterReady) { ready in
            guard ready, let peripheral = printerManager.connectedPeripheral else { return }
            let name = peripheral.name ?? L10n.t("Printer")
            viewModel.saveBluetoothPrinter(identifier: peripheral.identifier.uuidString, name: name)
            viewModel.setPrinterStatus(L10n.t("Connected to %@", name))
        }
    }

    @ViewBuilder
    private var bluetoothPrinterContent: some View {
        // Bluetooth state / status row
        HStack(spacing: 8) {
            Circle()
                .fill(bluetoothStateColor)
                .frame(width: 10, height: 10)
            Text(bluetoothStateText)
                .font(PosTypography.label)
                .foregroundColor(.posTextSecondary)
            Spacer()
        }

        if let peripheral = printerManager.connectedPeripheral {
            HStack(spacing: 10) {
                Image(systemName: "checkmark.circle.fill")
                    .font(PosTypography.body)
                    .foregroundColor(.posStatusPaid)
                Text(LocalizedStringKey(peripheral.name ?? "Printer"))
                    .font(PosTypography.bodySemibold)
                    .foregroundColor(.posTextPrimary)
                Spacer()
                Button("Disconnect") {
                    printerManager.disconnect()
                    viewModel.setPrinterStatus(L10n.t("Disconnected"))
                }
                .font(PosTypography.labelSemibold)
                .foregroundColor(.posStatusVoid)
                .buttonStyle(.plain)
            }
            .padding(12)
            .background(Color.posBgLight)
            .cornerRadius(10)
        }

        if printerManager.isScanning {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text("Scanning for printers...")
                    .font(PosTypography.label)
                    .foregroundColor(.posTextSecondary)
            }
        }

        if !printerManager.discoveredPeripherals.isEmpty {
            VStack(spacing: 8) {
                ForEach(displayedBluetoothPeripherals, id: \.identifier) { peripheral in
                    Button {
                        connectBluetooth(to: peripheral)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "printer.fill")
                                .font(PosTypography.body)
                                .foregroundColor(.posPrimary)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(LocalizedStringKey(peripheral.name ?? "Unknown printer"))
                                    .font(PosTypography.bodySemibold)
                                    .foregroundColor(.posTextPrimary)
                                Text(bluetoothSubtitle(for: peripheral))
                                    .font(PosTypography.micro)
                                    .foregroundColor(.posTextSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if printerManager.connectedPeripheral?.identifier == peripheral.identifier {
                                Image(systemName: "link")
                                    .font(PosTypography.label)
                                    .foregroundColor(.posStatusPaid)
                            }
                        }
                        .padding(12)
                        .background(Color.posBgLight)
                        .cornerRadius(10)
                    }
                    .buttonStyle(.plain)
                }
            }
            if hiddenBluetoothPeripheralCount > 0 {
                Button {
                    showAllBluetoothDevices.toggle()
                } label: {
                    Text(showAllBluetoothDevices
                         ? L10n.t("Show printers only")
                         : L10n.t("Show all Bluetooth devices (%d)", hiddenBluetoothPeripheralCount))
                }
                .font(PosTypography.labelSemibold)
                .foregroundColor(.posPrimary)
                .buttonStyle(.plain)
            }
        }

        HStack(spacing: 10) {
            Button {
                if printerManager.isScanning {
                    printerManager.stopScan()
                } else {
                    showAllBluetoothDevices = false
                    viewModel.setPrinterStatus("")
                    printerManager.startScan()
                }
            } label: {
                Text(LocalizedStringKey(printerManager.isScanning ? "Stop Scan" : "Scan for Printers"))
            }
            .buttonStyle(PosButtonStyle(filled: true))

            Button("Test Print") {
                viewModel.testPrint()
            }
            .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posBlueAction))
        }

        Button("Test Unicode (58mm) — JP/CN/KR/AR") {
            viewModel.testUnicode()
        }
        .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posPrimary))

        if !viewModel.printerStatus.isEmpty {
            Text(viewModel.printerStatus)
                .font(PosTypography.label)
                .foregroundColor(viewModel.printerStatusIsError ? .posStatusVoid : .posStatusPaid)
        }

        Label("Bluetooth mode works with ESC/POS thermal printers that expose a BLE service (e.g. VSC TM-58D PRO). SM58 prints Unicode via iPad raster (GS v 0).",
              systemImage: "info.circle")
            .font(PosTypography.caption)
            .foregroundColor(.posTextSecondary)
    }

    @ViewBuilder
    private var networkPrinterContent: some View {
        HStack(spacing: 10) {
            Image(systemName: "globe")
                .font(PosTypography.body)
                .foregroundColor(.posTextSecondary)
            TextField("Address (IP)", text: $viewModel.printerAddress)
                .keyboardType(.numbersAndPunctuation)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Color.posBgLight)
        .cornerRadius(10)

        HStack(spacing: 10) {
            Image(systemName: "number")
                .font(PosTypography.body)
                .foregroundColor(.posTextSecondary)
            TextField("Port (network, default 9100)", text: $viewModel.printerPort)
                .keyboardType(.numberPad)
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(Color.posBgLight)
        .cornerRadius(10)

        HStack(spacing: 10) {
            Button("Save Printer") {
                viewModel.savePrinter()
            }
            .buttonStyle(PosButtonStyle(filled: true))

            Button("Test Print") {
                viewModel.testPrint()
            }
            .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posBlueAction))
        }

        Button("Test Unicode (58mm) — JP/CN/KR/AR") {
            viewModel.testUnicode()
        }
        .buttonStyle(PosButtonStyle(filled: false, outlineColor: .posPrimary))

        if !viewModel.printerStatus.isEmpty {
            Text(viewModel.printerStatus)
                .font(PosTypography.label)
                .foregroundColor(viewModel.printerStatusIsError ? .posStatusVoid : .posStatusPaid)
        }

        Label("On iPad, only network (TCP/IP) ESC/POS thermal printers are supported. Unicode via hybrid raster works for 58mm SM58.",
              systemImage: "info.circle")
            .font(PosTypography.caption)
            .foregroundColor(.posTextSecondary)
    }

    private var bluetoothStateColor: Color {
        switch printerManager.bluetoothState {
        case .poweredOn: return .posStatusPaid
        case .poweredOff, .unsupported: return .posStatusVoid
        default: return .posStatusConfirmed
        }
    }

    private var bluetoothStateText: String {
        switch printerManager.bluetoothState {
        case .poweredOn:
            return L10n.t(printerManager.connectedPeripheral != nil
                ? "Bluetooth ready"
                : "Bluetooth ready - scan to pair")
        case .poweredOff:
            return L10n.t("Bluetooth is off. Turn it on in Settings.")
        case .unauthorized:
            return L10n.t("Bluetooth access denied. Allow in Settings > Privacy.")
        case .unsupported:
            return L10n.t("Bluetooth is not supported on this device.")
        default:
            return L10n.t("Bluetooth unavailable")
        }
    }

    private func connectBluetooth(to peripheral: CBPeripheral) {
        viewModel.setPrinterStatus(L10n.t("Connecting to %@...", peripheral.name ?? L10n.t("Printer")))
        printerManager.connect(to: peripheral)
    }

    private var displayedBluetoothPeripherals: [CBPeripheral] {
        let all = printerManager.sortedDiscoveredPeripherals
        guard !showAllBluetoothDevices else { return all }
        let likely = all.filter { printerManager.isLikelyPrinter($0) }
        return likely.isEmpty ? all : likely
    }

    private var hiddenBluetoothPeripheralCount: Int {
        let all = printerManager.sortedDiscoveredPeripherals
        let likelyCount = all.filter { printerManager.isLikelyPrinter($0) }.count
        guard likelyCount > 0 else { return 0 }
        return max(0, all.count - likelyCount)
    }

    private func bluetoothSubtitle(for peripheral: CBPeripheral) -> String {
        if let rssi = printerManager.signalStrength(for: peripheral) {
            return "\(peripheral.identifier.uuidString) · \(rssi) dBm"
        }
        return peripheral.identifier.uuidString
    }
}

#Preview {
    let container = DependencyContainer.live()
    return SettingsView(container: container)
        .environmentObject(AppSession(tokenStore: container.tokenStore))
        .environmentObject(ThemeManager())
        .environment(\.dependencies, container)
}
