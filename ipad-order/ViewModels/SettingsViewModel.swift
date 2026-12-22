import Foundation
import Combine

@MainActor
final class SettingsViewModel: ObservableObject {

    private let appConfig: AppConfiguring
    private let tokenStore: TokenStoring
    private let deviceAddressStore: DeviceAddressStoring
    private let printer: Printing

    @Published var deviceAddress: String
    @Published var serverHost: String
    @Published var serverPort: String
    @Published var serverStatus = ""
    @Published var printerType: String
    @Published var printerAddress: String
    @Published var printerPort: String
    @Published var serverScheme: String
    @Published var printerStatus = ""
    @Published var printerStatusIsError = false

    var username: String { tokenStore.username }
    var storeName: String { tokenStore.storeName }
    var brandName: String { tokenStore.brandName }

    init(appConfig: AppConfiguring,
         tokenStore: TokenStoring,
         deviceAddressStore: DeviceAddressStoring,
         printer: Printing) {
        self.appConfig = appConfig
        self.tokenStore = tokenStore
        self.deviceAddressStore = deviceAddressStore
        self.printer = printer
        self.deviceAddress = deviceAddressStore.address
        self.serverHost = appConfig.host
        self.serverPort = String(appConfig.port)
        self.serverScheme = appConfig.scheme
        self.printerType = PrinterManager.type
        self.printerAddress = PrinterManager.address
        self.printerPort = String(PrinterManager.port)
    }

    func refreshDeviceAddress() {
        deviceAddress = deviceAddressStore.address
    }

    func refreshServer() {
        serverHost = appConfig.host
        serverPort = String(appConfig.port)
        serverScheme = appConfig.scheme
    }

    func saveServer() {
        let portText = serverPort.trimmingCharacters(in: .whitespacesAndNewlines)
        let port = Int(portText) ?? (serverScheme == "https" ? 443 : 8080)
        appConfig.save(host: serverHost, port: port, scheme: serverScheme)
        serverHost = appConfig.host
        serverPort = String(appConfig.port)
        serverScheme = appConfig.scheme
        serverStatus = L10n.t("Saved. Server: %@", appConfig.baseURL)
    }

    func setPrinterStatus(_ status: String, isError: Bool = false) {
        printerStatus = status
        printerStatusIsError = isError
    }

    func savePrinter() {
        let port = Int(printerPort) ?? 9100
        PrinterManager.save(type: printerType,
                            address: printerAddress,
                            port: port,
                            name: PrinterManager.savedPrinterName,
                            identifier: PrinterManager.savedPrinterIdentifier)
        setPrinterStatus(printerType == PrinterManager.typeBluetooth
            ? L10n.t("Bluetooth printer saved")
            : L10n.t("Printer saved: network"))
    }

    func savePrinterType() {
        PrinterManager.save(type: printerType,
                            address: PrinterManager.address,
                            port: PrinterManager.port,
                            name: PrinterManager.savedPrinterName,
                            identifier: PrinterManager.savedPrinterIdentifier)
    }

    func saveBluetoothPrinter(identifier: String, name: String) {
        PrinterManager.save(type: PrinterManager.typeBluetooth,
                            address: PrinterManager.address,
                            port: PrinterManager.port,
                            name: name,
                            identifier: identifier)
    }

    func testPrint() {
        savePrinter()
        setPrinterStatus(L10n.t("Printing..."))
        let text = "KOPI HARMONI\n"
            + "----------------------------\n"
            + "TEST PRINT\n"
            + "Printer: \(printerType)\n"
            + "----------------------------\n"
            + L10n.t("receipt.thank_you") + "\n"
        printer.print(text) { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success:
                    self.setPrinterStatus(L10n.t("Print sent successfully"))
                case .failure(let error):
                    self.setPrinterStatus(L10n.t("Print failed: %@", error.localizedDescription), isError: true)
                }
            }
        }
    }

    func testUnicode() {
        savePrinter()
        setPrinterStatus(L10n.t("Printing Unicode test..."))
        printer.printUnicodeTest { [weak self] result in
            Task { @MainActor in
                guard let self else { return }
                switch result {
                case .success:
                    self.setPrinterStatus(L10n.t("Unicode test sent (58mm raster for JP/CN/KR/AR)"))
                case .failure(let error):
                    self.setPrinterStatus(L10n.t("Unicode print failed: %@", error.localizedDescription), isError: true)
                }
            }
        }
    }
}
