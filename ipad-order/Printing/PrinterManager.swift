import Foundation
import Network
import CoreBluetooth
import Combine

enum PrinterError: LocalizedError {
    case addressNotSet
    case connectionFailed(String)
    case bluetoothUnsupported
    case bluetoothNotAuthorized
    case bluetoothNotReady
    case peripheralDisconnected
    case writeFailed
    case notConfigured
    case printerBusy

    var errorDescription: String? {
        switch self {
        case .addressNotSet: return "Printer address not set"
        case .connectionFailed(let message): return message
        case .bluetoothUnsupported: return "Bluetooth is not supported on this device"
        case .bluetoothNotAuthorized: return "Bluetooth access not authorized. Go to Settings > Privacy > Bluetooth."
        case .bluetoothNotReady: return "Bluetooth is not ready. Turn it on and try again."
        case .peripheralDisconnected: return "Printer disconnected unexpectedly"
        case .writeFailed: return "Failed to send data to printer"
        case .notConfigured: return "No Bluetooth printer paired. Configure in Settings."
        case .printerBusy: return "Printer is busy. Wait for the current print to finish."
        }
    }
}

final class PrinterManager: NSObject, ObservableObject {

    static let typeNetwork = "network"
    static let typeBluetooth = "bluetooth"
    static let typeUsb = "usb"

    private static let defaults = UserDefaults.standard
    private static let keyType = "printer_type"
    private static let keyAddress = "printer_address"
    private static let keyPort = "printer_port"
    private static let keyPrinterName = "printer_name"
    private static let keyPrinterIdentifier = "printer_identifier"

    private static let defaultNetworkPort = 9100

    private static let bleLogQueue = DispatchQueue(label: "com.harmoni.pos.ble.log")
    private static let bleLogURL = URL(fileURLWithPath: NSTemporaryDirectory())
        .appendingPathComponent("ipad-order-ble.log")

    static func bleLog(_ message: String) {
        let line = String(format: "%.3f %@\n", Date().timeIntervalSince1970, message)
        Swift.print("[BLE] \(message)")
        bleLogQueue.async {
            guard let data = line.data(using: .utf8) else { return }
            if FileManager.default.fileExists(atPath: bleLogURL.path),
               let handle = try? FileHandle(forWritingTo: bleLogURL) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: bleLogURL)
            }
        }
    }

    private static func describeState(_ state: CBManagerState) -> String {
        switch state {
        case .poweredOn: return "poweredOn"
        case .poweredOff: return "poweredOff"
        case .unauthorized: return "unauthorized"
        case .unsupported: return "unsupported"
        case .resetting: return "resetting"
        case .unknown: return "unknown"
        @unknown default: return "other(\(state.rawValue))"
        }
    }

    private static func describeWriteType(_ type: CBCharacteristicWriteType) -> String {
        type == .withResponse ? "withResponse" : "withoutResponse"
    }

    // KT6368A dual-mode Bluetooth chip UUIDs (used by VSC TM-58D PRO and similar).
    // Android connects via SPP (Classic Bluetooth), iOS connects via BLE.
    // SM58 often advertises generic SPP or FFE0, so we support both specific and generic.
    private static let bleServiceUUID = CBUUID(string: "49535343-FE7D-4AE5-8FA9-9FAFD205E455")
    private static let bleWriteUUID = CBUUID(string: "49535343-8841-43F4-A8D4-ECBE34729BB3")
    private static let bleNotifyUUID = CBUUID(string: "49535343-1E4D-4BD9-BA61-23C647249616")

    private struct ServiceProfile {
        let service: CBUUID
        let write: CBUUID
        let notify: CBUUID?
    }

    private static let serviceProfiles: [ServiceProfile] = [
        ServiceProfile(service: bleServiceUUID, write: bleWriteUUID, notify: bleNotifyUUID),
        ServiceProfile(service: CBUUID(string: "FFE0"), write: CBUUID(string: "FFE1"), notify: CBUUID(string: "FFE1")),
        ServiceProfile(service: CBUUID(string: "FF00"), write: CBUUID(string: "FF02"), notify: CBUUID(string: "FF01")),
        ServiceProfile(service: CBUUID(string: "18F0"), write: CBUUID(string: "2AF1"), notify: CBUUID(string: "2AF0"))
    ]

    private static let knownServiceUUIDs: Set<CBUUID> = Set(serviceProfiles.map { $0.service })

    private static let ignoredServiceUUIDs: Set<CBUUID> = [
        CBUUID(string: "1800"), CBUUID(string: "1801"), CBUUID(string: "180A"), CBUUID(string: "180F"),
        CBUUID(string: "1812"), CBUUID(string: "1813"), CBUUID(string: "1814"), CBUUID(string: "181A")
    ]

    private static let printerNameKeywords = [
        "print", "prn", "pos", "thermal", "m58", "sm58", "rp58", "tm-", "vsc", "receipt", "escpos"
    ]

    // MARK: - Published state (for the Settings UI)

    @Published var bluetoothState: CBManagerState = .unknown
    @Published var discoveredPeripherals: [CBPeripheral] = []
    @Published var connectedPeripheral: CBPeripheral?
    @Published var isScanning = false
    @Published var connectionErrorMessage: String?
    @Published private(set) var isPrinterReady = false
    @Published private var likelyPrinterIdentifiers: Set<UUID> = []
    @Published private var peripheralRSSI: [UUID: Int] = [:]

    // MARK: - BLE internals

    private var centralManager: CBCentralManager?
    private var writeCharacteristic: CBCharacteristic?
    private var notifyCharacteristic: CBCharacteristic?
    private var writeCharacteristicPriority = 0
    private var pendingCharacteristicDiscoveries = 0
    private var connectingPeripheral: CBPeripheral?
    private var pendingPrintData: Data?
    private var currentPrintCompletion: ((Result<Void, Error>) -> Void)?
    private var waitingForBluetooth = false
    private var isAutoConnectScan = false
    private var autoConnectTargetName = ""

    private var scanTimeout: DispatchWorkItem?
    private var scanGeneration = 0
    private var connectionTimeout: DispatchWorkItem?
    private var connectionGeneration = 0
    private var activeWrite: WriteSession?

    private final class WriteSession {
        let data: Data
        let peripheral: CBPeripheral
        let characteristic: CBCharacteristic
        let writeType: CBCharacteristicWriteType
        let chunkSize: Int
        let chunkDelay: TimeInterval
        let completion: (Result<Void, Error>) -> Void
        var offset = 0
        var awaitingResponse = false
        var waitingForReady = false

        init(data: Data,
             peripheral: CBPeripheral,
             characteristic: CBCharacteristic,
             writeType: CBCharacteristicWriteType,
             chunkSize: Int,
             chunkDelay: TimeInterval,
             completion: @escaping (Result<Void, Error>) -> Void) {
            self.data = data
            self.peripheral = peripheral
            self.characteristic = characteristic
            self.writeType = writeType
            self.chunkSize = chunkSize
            self.chunkDelay = chunkDelay
            self.completion = completion
        }
    }

    // MARK: - Singleton

    static let shared = PrinterManager()

    private override init() {
        super.init()
        centralManager = CBCentralManager(delegate: self, queue: .main)
    }

    // MARK: - Configuration (UserDefaults)

    static var type: String {
        defaults.string(forKey: keyType) ?? typeNetwork
    }

    static var address: String {
        defaults.string(forKey: keyAddress) ?? ""
    }

    static var port: Int {
        let p = defaults.integer(forKey: keyPort)
        return p > 0 ? p : defaultNetworkPort
    }

    static var savedPrinterName: String {
        defaults.string(forKey: keyPrinterName) ?? ""
    }

    static var savedPrinterIdentifier: String {
        defaults.string(forKey: keyPrinterIdentifier) ?? ""
    }

    static func save(type: String,
                     address: String,
                     port: Int,
                     name: String = "",
                     identifier: String? = nil) {
        defaults.set(type, forKey: keyType)
        defaults.set(address, forKey: keyAddress)
        defaults.set(port <= 0 ? defaultNetworkPort : port, forKey: keyPort)
        defaults.set(name, forKey: keyPrinterName)
        defaults.set(identifier ?? savedPrinterIdentifier, forKey: keyPrinterIdentifier)
    }

    // MARK: - Public print dispatch (hybrid ESC/POS)

    /// Print text using the currently configured printer type (network or Bluetooth LE).
    /// Hybrid: ASCII/Latin → ESC/POS text, Unicode → raster via iPad rendering
    static func print(_ text: String, completion: @escaping (Result<Void, Error>) -> Void) {
        let data = encodeForPrinter(text)
        printData(data, completion: completion)
    }

    /// Direct Data print (already ESC/POS encoded)
    static func printData(_ data: Data, completion: @escaping (Result<Void, Error>) -> Void) {
        if type == typeBluetooth {
            shared.printViaBLEData(data, completion: completion)
        } else {
            printViaNetworkData(data, completion: completion)
        }
    }

    /// Hybrid encoder — keeps public String API but internally converts to ESC/POS Data
    static func encodeForPrinter(_ text: String) -> Data {
        let config = PrinterConfiguration.default
        let encoder = ESCPosEncoder(configuration: config)
        ESCPosEncoder.debugLog(receipt: text, configuration: config)
        return encoder.encodeReceipt(text)
    }

    /// Unicode test (58mm) — prints multilingual sample for SM58
    static func printUnicodeTest(completion: @escaping (Result<Void, Error>) -> Void = { _ in }) {
        var sb = ""
        sb += "HARMONI POS - UNICODE TEST\n"
        sb += "--------------------------------\n"
        sb += "1. English: Hello World\n"
        sb += "2. Indonesian: Terima kasih\n"
        sb += "3. Japanese: こんにちは / ありがとうございます / コーヒー\n"
        sb += "4. Chinese: 你好 / 谢谢 / 咖啡\n"
        sb += "5. Korean: 안녕하세요 / 감사합니다 / 커피\n"
        sb += "6. Arabic: مرحبا / شكراً\n"
        sb += "7. Mixed: Coffee / コーヒー / 咖啡 / 커피\n"
        sb += "8. Currency: Rp 17.000 / Rp 125.000\n"
        sb += "9. Symbols: ★ ☆ ✓ ×\n"
        sb += "--------------------------------\n"
        sb += "Receipt demo:\n"
        sb += "Coffee Latte              18.000\n"
        sb += "Kopi Gula Aren            17.000\n"
        sb += "商品名: コーヒー\n"
        sb += "数量: 2\n"
        sb += "商品名称: 咖啡\n"
        sb += "수량: 2\n"
        sb += "شكراً\n"
        sb += "--------------------------------\n"
        print(sb, completion: completion)
    }

    // MARK: - Network printing (hybrid: Data already ESC/POS encoded)

    private static func printViaNetwork(_ text: String, completion: @escaping (Result<Void, Error>) -> Void) {
        printViaNetworkData(encodeForPrinter(text), completion: completion)
    }

    private static func printViaNetworkData(_ data: Data, completion: @escaping (Result<Void, Error>) -> Void) {
        let targetAddress = address
        guard !targetAddress.trimmingCharacters(in: .whitespaces).isEmpty else {
            completion(.failure(PrinterError.addressNotSet))
            return
        }
        let host = NWEndpoint.Host(targetAddress)
        guard let portValue = NWEndpoint.Port(rawValue: UInt16(port)) else {
            completion(.failure(PrinterError.connectionFailed("Invalid port \(port)")))
            return
        }

        let connection = NWConnection(host: host, port: portValue, using: .tcp)
        connection.stateUpdateHandler = { state in
            switch state {
            case .ready:
                connection.send(content: data, completion: .contentProcessed { error in
                    if let error = error {
                        completion(.failure(PrinterError.connectionFailed(error.localizedDescription)))
                    } else {
                        completion(.success(()))
                    }
                    connection.cancel()
                })
            case .failed(let error):
                completion(.failure(PrinterError.connectionFailed(error.localizedDescription)))
                connection.cancel()
            default:
                break
            }
        }
        connection.start(queue: .global(qos: .userInitiated))
    }

    // MARK: - Bluetooth LE scanning and connection

    func startScan() {
        guard let cm = centralManager else { return }
        connectionErrorMessage = nil
        Self.bleLog("startScan state=\(Self.describeState(cm.state)) auth=\(CBManager.authorization.rawValue) isScanning=\(cm.isScanning)")
        guard cm.state == .poweredOn else {
            connectionErrorMessage = Self.bluetoothStateError(cm.state)?.localizedDescription
            return
        }
        stopScan()
        discoveredPeripherals.removeAll()
        likelyPrinterIdentifiers = []
        peripheralRSSI = [:]
        isAutoConnectScan = false
        cm.scanForPeripherals(withServices: nil,
                              options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        isScanning = true
        scheduleManualScanTimeout()
    }

    func stopScan() {
        if isScanning { Self.bleLog("stopScan") }
        scanTimeout?.cancel()
        scanTimeout = nil
        scanGeneration += 1
        centralManager?.stopScan()
        isScanning = false
        isAutoConnectScan = false
        autoConnectTargetName = ""
    }

    /// Connect to a specific peripheral discovered by the scan.
    func connect(to peripheral: CBPeripheral) {
        guard centralManager != nil else { return }
        Self.bleLog("connect(to: name=\(peripheral.name ?? "nil") id=\(peripheral.identifier.uuidString) state=\(peripheral.state.rawValue))")
        connectionErrorMessage = nil
        stopScan()
        cancelConnectionTimeout()
        waitingForBluetooth = false
        if let session = activeWrite {
            activeWrite = nil
            session.completion(.failure(PrinterError.peripheralDisconnected))
        }
        cancelPending(with: PrinterError.peripheralDisconnected)
        connectToPeripheral(peripheral)
    }

    /// Disconnect from the currently connected printer.
    func disconnect() {
        Self.bleLog("disconnect()")
        stopScan()
        cancelConnectionTimeout()
        waitingForBluetooth = false
        if let session = activeWrite {
            activeWrite = nil
            session.completion(.failure(PrinterError.peripheralDisconnected))
        }
        cancelPending(with: PrinterError.peripheralDisconnected)
        let target = connectedPeripheral ?? connectingPeripheral
        clearPeripheralState()
        connectionErrorMessage = nil
        if let target, target.state != .disconnected {
            centralManager?.cancelPeripheralConnection(target)
        }
    }

    func isLikelyPrinter(_ peripheral: CBPeripheral) -> Bool {
        likelyPrinterIdentifiers.contains(peripheral.identifier)
    }

    func signalStrength(for peripheral: CBPeripheral) -> Int? {
        peripheralRSSI[peripheral.identifier]
    }

    var sortedDiscoveredPeripherals: [CBPeripheral] {
        discoveredPeripherals.sorted { lhs, rhs in
            let lhsLikely = likelyPrinterIdentifiers.contains(lhs.identifier)
            let rhsLikely = likelyPrinterIdentifiers.contains(rhs.identifier)
            if lhsLikely != rhsLikely { return lhsLikely }
            let lhsName = lhs.name ?? ""
            let rhsName = rhs.name ?? ""
            if lhsName.isEmpty != rhsName.isEmpty { return !lhsName.isEmpty }
            if lhsName.lowercased() != rhsName.lowercased() {
                return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
            }
            return (peripheralRSSI[lhs.identifier] ?? Int.min) > (peripheralRSSI[rhs.identifier] ?? Int.min)
        }
    }

    private func scheduleManualScanTimeout() {
        scanTimeout?.cancel()
        scanGeneration += 1
        let generation = scanGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.scanGeneration == generation, self.isScanning, !self.isAutoConnectScan else { return }
            self.stopScan()
            let message = "Scan timed out after 30s. Make sure printer is on and in pairing mode."
            self.failPending(PrinterError.connectionFailed(message))
        }
        scanTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 30, execute: work)
    }

    private func printViaBLEData(_ data: Data, completion: @escaping (Result<Void, Error>) -> Void) {
        guard let cm = centralManager else {
            completion(.failure(PrinterError.bluetoothNotReady))
            return
        }
        Self.bleLog("printViaBLEData bytes=\(data.count) state=\(Self.describeState(cm.state)) ready=\(isPrinterReady) connected=\(connectedPeripheral?.name ?? "nil") savedId=\(Self.savedPrinterIdentifier) savedName=\(Self.savedPrinterName)")
        switch cm.state {
        case .unsupported:
            completion(.failure(PrinterError.bluetoothUnsupported))
            return
        case .unauthorized:
            completion(.failure(PrinterError.bluetoothNotAuthorized))
            return
        case .poweredOff:
            completion(.failure(PrinterError.bluetoothNotReady))
            return
        default:
            break
        }

        if isPrinterReady, let peripheral = connectedPeripheral, let writeChar = writeCharacteristic {
            startWrite(data, to: writeChar, peripheral: peripheral, completion: completion)
            return
        }

        guard currentPrintCompletion == nil && pendingPrintData == nil && activeWrite == nil else {
            completion(.failure(PrinterError.printerBusy))
            return
        }

        if let peripheral = connectedPeripheral ?? connectingPeripheral {
            pendingPrintData = data
            currentPrintCompletion = completion
            if connectionTimeout == nil {
                scheduleConnectionTimeout(for: peripheral)
            }
            return
        }

        let savedIdentifier = Self.savedPrinterIdentifier
        let savedName = Self.savedPrinterName
        guard !savedIdentifier.isEmpty || !savedName.isEmpty else {
            completion(.failure(PrinterError.notConfigured))
            return
        }
        pendingPrintData = data
        currentPrintCompletion = completion
        autoConnectToSavedPrinter()
    }

    private func autoConnectToSavedPrinter() {
        guard let cm = centralManager else {
            failPending(PrinterError.bluetoothNotReady)
            return
        }
        Self.bleLog("autoConnectToSavedPrinter state=\(Self.describeState(cm.state)) savedId=\(Self.savedPrinterIdentifier) savedName=\(Self.savedPrinterName)")
        switch cm.state {
        case .poweredOn:
            waitingForBluetooth = false
            if let uuid = UUID(uuidString: Self.savedPrinterIdentifier),
               let peripheral = cm.retrievePeripherals(withIdentifiers: [uuid]).first {
                connectToPeripheral(peripheral)
            } else if !Self.savedPrinterName.isEmpty {
                startAutoConnectScan(name: Self.savedPrinterName)
            } else {
                failPending(PrinterError.connectionFailed("Saved printer not found. Pair it again in Settings."))
            }
        case .unsupported:
            failPending(PrinterError.bluetoothUnsupported)
        case .unauthorized:
            failPending(PrinterError.bluetoothNotAuthorized)
        case .poweredOff:
            failPending(PrinterError.bluetoothNotReady)
        default:
            waitingForBluetooth = true
        }
    }

    private func startAutoConnectScan(name: String) {
        guard let cm = centralManager, cm.state == .poweredOn else {
            waitingForBluetooth = true
            return
        }
        Self.bleLog("startAutoConnectScan name=\(name)")
        waitingForBluetooth = false
        cancelConnectionTimeout()
        discoveredPeripherals.removeAll()
        likelyPrinterIdentifiers = []
        peripheralRSSI = [:]
        autoConnectTargetName = name
        isAutoConnectScan = true
        isScanning = true
        cm.scanForPeripherals(withServices: nil,
                              options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        scanTimeout?.cancel()
        scanGeneration += 1
        let generation = scanGeneration
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.scanGeneration == generation, self.isScanning, self.isAutoConnectScan else { return }
            self.stopScan()
            self.failPending(PrinterError.connectionFailed(
                "Printer '\(name)' not found. Make sure it is turned on and in pairing mode. For SM58 hold power + feed."
            ))
        }
        scanTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    private func connectToPeripheral(_ peripheral: CBPeripheral) {
        guard let cm = centralManager else {
            failPending(PrinterError.bluetoothNotReady)
            return
        }
        stopScan()
        cancelConnectionTimeout()
        if let old = connectedPeripheral, old.identifier != peripheral.identifier {
            cm.cancelPeripheralConnection(old)
        }
        if let old = connectingPeripheral, old.identifier != peripheral.identifier {
            cm.cancelPeripheralConnection(old)
        }
        connectedPeripheral = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        writeCharacteristicPriority = 0
        pendingCharacteristicDiscoveries = 0
        isPrinterReady = false
        connectingPeripheral = peripheral
        Self.bleLog("connectToPeripheral name=\(displayName(for: peripheral)) id=\(peripheral.identifier.uuidString) state=\(peripheral.state.rawValue)")
        scheduleConnectionTimeout(for: peripheral)
        if peripheral.state == .connected {
            handleConnected(peripheral)
        } else {
            cm.connect(peripheral, options: nil)
        }
    }

    private func scheduleConnectionTimeout(for peripheral: CBPeripheral) {
        connectionTimeout?.cancel()
        connectionGeneration += 1
        let generation = connectionGeneration
        let name = displayName(for: peripheral)
        let work = DispatchWorkItem { [weak self, weak peripheral] in
            guard let self, let peripheral, self.connectionGeneration == generation else { return }
            guard !(self.connectedPeripheral?.identifier == peripheral.identifier && self.isPrinterReady) else { return }
            self.connectionTimeout = nil
            let message = "Connection to '\(name)' timed out. Make sure it is on and in pairing mode."
            self.abortConnection(PrinterError.connectionFailed(message), peripheral: peripheral)
        }
        connectionTimeout = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 10, execute: work)
    }

    private func cancelConnectionTimeout() {
        connectionTimeout?.cancel()
        connectionTimeout = nil
        connectionGeneration += 1
    }

    private func failPending(_ error: Error) {
        Self.bleLog("failPending error=\(error.localizedDescription)")
        cancelConnectionTimeout()
        waitingForBluetooth = false
        let completion = currentPrintCompletion
        currentPrintCompletion = nil
        pendingPrintData = nil
        connectionErrorMessage = error.localizedDescription
        completion?(.failure(error))
    }

    private func cancelPending(with error: Error) {
        cancelConnectionTimeout()
        waitingForBluetooth = false
        let completion = currentPrintCompletion
        currentPrintCompletion = nil
        pendingPrintData = nil
        completion?(.failure(error))
    }

    private func handleConnected(_ peripheral: CBPeripheral) {
        Self.bleLog("handleConnected name=\(displayName(for: peripheral)) id=\(peripheral.identifier.uuidString)")
        connectingPeripheral = nil
        connectedPeripheral = peripheral
        connectionErrorMessage = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        writeCharacteristicPriority = 0
        pendingCharacteristicDiscoveries = 0
        isPrinterReady = false
        peripheral.delegate = self
        cancelConnectionTimeout()
        scheduleConnectionTimeout(for: peripheral)
        peripheral.discoverServices(nil)
    }

    private func completeCharacteristicDiscovery(for peripheral: CBPeripheral) {
        guard peripheral.identifier == connectedPeripheral?.identifier else { return }
        Self.bleLog("completeCharacteristicDiscovery write=\(writeCharacteristic?.uuid.uuidString ?? "nil") notify=\(notifyCharacteristic?.uuid.uuidString ?? "nil")")
        guard let writeChar = writeCharacteristic else {
            abortConnection(
                PrinterError.connectionFailed(
                    "Printer '\(displayName(for: peripheral))' does not expose a writable BLE characteristic"
                ),
                peripheral: peripheral
            )
            return
        }
        stopScan()
        cancelConnectionTimeout()
        waitingForBluetooth = false
        connectionErrorMessage = nil
        isPrinterReady = true
        if let notifyChar = notifyCharacteristic, notifyChar.properties.contains(.notify), !notifyChar.isNotifying {
            peripheral.setNotifyValue(true, for: notifyChar)
        }
        if let data = pendingPrintData {
            pendingPrintData = nil
            let completion = currentPrintCompletion
            currentPrintCompletion = nil
            startWrite(data, to: writeChar, peripheral: peripheral) { result in
                completion?(result)
            }
        }
    }

    private func abortConnection(_ error: Error, peripheral: CBPeripheral?) {
        Self.bleLog("abortConnection error=\(error.localizedDescription) peripheral=\(peripheral?.name ?? "nil")")
        cancelConnectionTimeout()
        if let session = activeWrite {
            activeWrite = nil
            session.completion(.failure(error))
        }
        failPending(error)
        connectingPeripheral = nil
        connectedPeripheral = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        writeCharacteristicPriority = 0
        pendingCharacteristicDiscoveries = 0
        isPrinterReady = false
        if let peripheral, peripheral.state == .connecting || peripheral.state == .connected {
            centralManager?.cancelPeripheralConnection(peripheral)
        }
    }

    private func clearPeripheralState() {
        connectedPeripheral = nil
        connectingPeripheral = nil
        writeCharacteristic = nil
        notifyCharacteristic = nil
        writeCharacteristicPriority = 0
        pendingCharacteristicDiscoveries = 0
        isPrinterReady = false
    }

    // MARK: - BLE writes

    private func startWrite(_ data: Data,
                            to characteristic: CBCharacteristic,
                            peripheral: CBPeripheral,
                            completion: @escaping (Result<Void, Error>) -> Void) {
        guard activeWrite == nil else {
            completion(.failure(PrinterError.printerBusy))
            return
        }
        guard !data.isEmpty else {
            completion(.success(()))
            return
        }
        guard peripheral.state == .connected else {
            completion(.failure(PrinterError.peripheralDisconnected))
            return
        }
        let writeType: CBCharacteristicWriteType = characteristic.properties.contains(.write) ? .withResponse : .withoutResponse
        let maxLength = peripheral.maximumWriteValueLength(for: writeType)
        let chunkSize = max(20, maxLength)
        let chunkDelay: TimeInterval = data.count > 2048 ? 0.04 : 0.03
        Self.bleLog("startWrite bytes=\(data.count) writeType=\(Self.describeWriteType(writeType)) maxLength=\(maxLength) chunkSize=\(chunkSize) char=\(characteristic.uuid.uuidString)")
        let session = WriteSession(
            data: data,
            peripheral: peripheral,
            characteristic: characteristic,
            writeType: writeType,
            chunkSize: chunkSize,
            chunkDelay: chunkDelay,
            completion: completion
        )
        activeWrite = session
        sendNextChunk(for: session)
    }

    private func sendNextChunk(for session: WriteSession) {
        guard activeWrite === session else { return }
        guard session.peripheral.state == .connected else {
            finishWrite(.failure(PrinterError.peripheralDisconnected))
            return
        }
        if session.offset >= session.data.count {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                guard let self, self.activeWrite === session else { return }
                self.finishWrite(.success(()))
            }
            return
        }
        if session.writeType == .withoutResponse && !session.peripheral.canSendWriteWithoutResponse {
            session.waitingForReady = true
            return
        }
        let remaining = session.data.count - session.offset
        let chunkLength = min(session.chunkSize, remaining)
        let start = session.data.index(session.data.startIndex, offsetBy: session.offset)
        let end = session.data.index(start, offsetBy: chunkLength)
        let chunk = Data(session.data[start..<end])
        session.offset += chunkLength
        Self.bleLog("write chunk offset=\(session.offset - chunkLength) len=\(chunkLength) total=\(session.data.count) awaitingResponse=\(session.writeType == .withResponse)")
        session.waitingForReady = false
        session.awaitingResponse = session.writeType == .withResponse
        session.peripheral.writeValue(chunk, for: session.characteristic, type: session.writeType)
        if session.writeType == .withoutResponse {
            scheduleNextChunk(for: session)
        }
    }

    private func scheduleNextChunk(for session: WriteSession) {
        DispatchQueue.main.asyncAfter(deadline: .now() + session.chunkDelay) { [weak self] in
            guard let self, self.activeWrite === session else { return }
            self.sendNextChunk(for: session)
        }
    }

    private func finishWrite(_ result: Result<Void, Error>) {
        guard let session = activeWrite else { return }
        activeWrite = nil
        switch result {
        case .success:
            Self.bleLog("finishWrite success")
        case .failure(let error):
            Self.bleLog("finishWrite failure=\(error.localizedDescription)")
        }
        session.completion(result)
    }

    // MARK: - ESC/POS bytes

    static func buildBytes(_ text: String) -> Data {
        var data = Data()
        data.append(contentsOf: [0x1B, 0x40])                 // initialize
        if let textData = text.data(using: .utf8) {
            data.append(textData)
        }
        data.append(contentsOf: [0x1B, 0x64, 0x04])           // feed 4 lines
        data.append(contentsOf: [0x1D, 0x56, 0x42])           // cut
        return data
    }

    private static func bluetoothStateError(_ state: CBManagerState) -> PrinterError? {
        switch state {
        case .unsupported: return .bluetoothUnsupported
        case .unauthorized: return .bluetoothNotAuthorized
        case .poweredOff: return .bluetoothNotReady
        case .unknown, .resetting: return .bluetoothNotReady
        default: return nil
        }
    }

    private static func profile(for uuid: CBUUID) -> ServiceProfile? {
        serviceProfiles.first { $0.service == uuid }
    }

    private static func isWritable(_ characteristic: CBCharacteristic) -> Bool {
        characteristic.properties.contains(.write) || characteristic.properties.contains(.writeWithoutResponse)
    }

    private static func looksLikePrinter(name: String) -> Bool {
        let lower = name.lowercased()
        return printerNameKeywords.contains { lower.contains($0) }
    }

    private static func nameMatches(_ savedName: String,
                                    peripheral: CBPeripheral,
                                    advertisedName: String?) -> Bool {
        let target = savedName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !target.isEmpty else { return false }
        let candidates = [advertisedName, peripheral.name]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
        if candidates.contains(target) { return true }
        guard target.count >= 4 else { return false }
        return candidates.contains { $0.contains(target) }
    }

    private func displayName(for peripheral: CBPeripheral) -> String {
        if let name = peripheral.name, !name.isEmpty { return name }
        if !Self.savedPrinterName.isEmpty { return Self.savedPrinterName }
        return "Printer"
    }
}

// MARK: - CBCentralManagerDelegate

extension PrinterManager: CBCentralManagerDelegate {

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        Self.bleLog("centralManagerDidUpdateState state=\(Self.describeState(central.state)) auth=\(CBManager.authorization.rawValue)")
        bluetoothState = central.state
        switch central.state {
        case .poweredOn:
            if waitingForBluetooth {
                waitingForBluetooth = false
                autoConnectToSavedPrinter()
            }
        case .poweredOff:
            handleBluetoothUnavailable(PrinterError.bluetoothNotReady)
        case .unauthorized:
            handleBluetoothUnavailable(PrinterError.bluetoothNotAuthorized)
        case .unsupported:
            handleBluetoothUnavailable(PrinterError.bluetoothUnsupported)
        default:
            break
        }
    }

    private func handleBluetoothUnavailable(_ error: PrinterError) {
        stopScan()
        cancelConnectionTimeout()
        waitingForBluetooth = false
        if let session = activeWrite {
            activeWrite = nil
            session.completion(.failure(error))
        }
        clearPeripheralState()
        failPending(error)
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let advertisedName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let advertisedServices = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
        let name = peripheral.name ?? advertisedName
        let savedIdentifier = UUID(uuidString: Self.savedPrinterIdentifier)
        let isLikely = advertisedServices.contains { Self.knownServiceUUIDs.contains($0) }
            || (name.map { Self.looksLikePrinter(name: $0) } ?? false)
            || savedIdentifier == peripheral.identifier
        Self.bleLog("didDiscover name=\(name ?? "nil") advName=\(advertisedName ?? "nil") id=\(peripheral.identifier.uuidString) rssi=\(RSSI.intValue) services=\(advertisedServices.map { $0.uuidString }.joined(separator: ",")) likely=\(isLikely) auto=\(isAutoConnectScan)")

        if !discoveredPeripherals.contains(where: { $0.identifier == peripheral.identifier }) {
            discoveredPeripherals.append(peripheral)
        }
        if isLikely && !likelyPrinterIdentifiers.contains(peripheral.identifier) {
            var updated = likelyPrinterIdentifiers
            updated.insert(peripheral.identifier)
            likelyPrinterIdentifiers = updated
        }
        var updatedRSSI = peripheralRSSI
        updatedRSSI[peripheral.identifier] = RSSI.intValue
        peripheralRSSI = updatedRSSI

        guard isAutoConnectScan,
              connectingPeripheral == nil,
              connectedPeripheral == nil,
              writeCharacteristic == nil else { return }
        let targetName = autoConnectTargetName.isEmpty ? Self.savedPrinterName : autoConnectTargetName
        let matchesIdentifier = savedIdentifier == peripheral.identifier
        let matchesName = Self.nameMatches(targetName, peripheral: peripheral, advertisedName: advertisedName)
        if matchesIdentifier || matchesName {
            connectToPeripheral(peripheral)
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didConnect peripheral: CBPeripheral) {
        Self.bleLog("didConnect name=\(peripheral.name ?? "nil") id=\(peripheral.identifier.uuidString) expected=\(connectingPeripheral?.identifier.uuidString ?? "nil")")
        guard connectingPeripheral?.identifier == peripheral.identifier else {
            central.cancelPeripheralConnection(peripheral)
            return
        }
        handleConnected(peripheral)
    }

    func centralManager(_ central: CBCentralManager,
                        didFailToConnect peripheral: CBPeripheral,
                        error: Error?) {
        Self.bleLog("didFailToConnect name=\(peripheral.name ?? "nil") id=\(peripheral.identifier.uuidString) error=\(error?.localizedDescription ?? "nil")")
        guard let connecting = connectingPeripheral, connecting.identifier == peripheral.identifier else { return }
        cancelConnectionTimeout()
        connectingPeripheral = nil
        isPrinterReady = false
        let failure = PrinterError.connectionFailed(
            error?.localizedDescription ?? "Failed to connect to printer '\(displayName(for: peripheral))'"
        )
        failPending(failure)
    }

    func centralManager(_ central: CBCentralManager,
                        didDisconnectPeripheral peripheral: CBPeripheral,
                        error: Error?) {
        Self.bleLog("didDisconnectPeripheral name=\(peripheral.name ?? "nil") id=\(peripheral.identifier.uuidString) error=\(error?.localizedDescription ?? "nil")")
        let wasConnected = connectedPeripheral?.identifier == peripheral.identifier
        let wasConnecting = connectingPeripheral?.identifier == peripheral.identifier
        guard wasConnected || wasConnecting else { return }
        cancelConnectionTimeout()
        let hadActiveWrite = activeWrite?.peripheral.identifier == peripheral.identifier
        if let session = activeWrite, hadActiveWrite {
            activeWrite = nil
            session.completion(.failure(PrinterError.peripheralDisconnected))
        }
        clearPeripheralState()
        if currentPrintCompletion != nil || pendingPrintData != nil {
            failPending(PrinterError.peripheralDisconnected)
        } else if hadActiveWrite {
            connectionErrorMessage = PrinterError.peripheralDisconnected.localizedDescription
        } else if let error = error {
            connectionErrorMessage = "Printer disconnected: \(error.localizedDescription)"
        }
    }
}

// MARK: - CBPeripheralDelegate

extension PrinterManager: CBPeripheralDelegate {

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverServices error: Error?) {
        guard peripheral.identifier == connectedPeripheral?.identifier else { return }
        Self.bleLog("didDiscoverServices services=\((peripheral.services ?? []).map { $0.uuid.uuidString }.joined(separator: ",")) error=\(error?.localizedDescription ?? "nil")")
        guard error == nil else {
            let message = error?.localizedDescription ?? "Failed to discover printer services"
            abortConnection(PrinterError.connectionFailed(message), peripheral: peripheral)
            return
        }
        let services = (peripheral.services ?? []).filter { !Self.ignoredServiceUUIDs.contains($0.uuid) }
        guard !services.isEmpty else {
            abortConnection(
                PrinterError.connectionFailed("Printer '\(displayName(for: peripheral))' exposes no usable BLE services"),
                peripheral: peripheral
            )
            return
        }
        pendingCharacteristicDiscoveries = services.count
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard peripheral.identifier == connectedPeripheral?.identifier,
              pendingCharacteristicDiscoveries > 0 else { return }
        Self.bleLog("didDiscoverCharacteristics service=\(service.uuid.uuidString) chars=\((service.characteristics ?? []).map { "\($0.uuid.uuidString):\($0.properties.rawValue)" }.joined(separator: ",")) error=\(error?.localizedDescription ?? "nil")")
        if error == nil {
            let profile = Self.profile(for: service.uuid)
            let characteristics = service.characteristics ?? []
            let serviceWrite: CBCharacteristic?
            let priority: Int
            if let profile,
               let exact = characteristics.first(where: { $0.uuid == profile.write && Self.isWritable($0) }) {
                serviceWrite = exact
                priority = 3
            } else {
                serviceWrite = characteristics.first(where: Self.isWritable)
                priority = profile == nil ? 1 : 2
            }
            let serviceNotify: CBCharacteristic?
            if let profile {
                serviceNotify = characteristics.first { $0.uuid == profile.notify && $0.properties.contains(.notify) }
            } else {
                serviceNotify = characteristics.first { $0.properties.contains(.notify) }
            }
            if let serviceWrite, priority > writeCharacteristicPriority {
                writeCharacteristicPriority = priority
                writeCharacteristic = serviceWrite
                notifyCharacteristic = serviceNotify
            }
        }
        pendingCharacteristicDiscoveries -= 1
        if pendingCharacteristicDiscoveries == 0 {
            completeCharacteristicDiscovery(for: peripheral)
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard let session = activeWrite,
              session.peripheral.identifier == peripheral.identifier,
              session.characteristic === characteristic,
              session.awaitingResponse else {
            Self.bleLog("didWriteValue ignored char=\(characteristic.uuid.uuidString) error=\(error?.localizedDescription ?? "nil") active=\(activeWrite == nil ? "nil" : "yes")")
            return
        }
        Self.bleLog("didWriteValue char=\(characteristic.uuid.uuidString) error=\(error?.localizedDescription ?? "nil") offset=\(session.offset)")
        if let error = error {
            finishWrite(.failure(PrinterError.connectionFailed(error.localizedDescription)))
            return
        }
        session.awaitingResponse = false
        scheduleNextChunk(for: session)
    }

    func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        Self.bleLog("peripheralIsReady name=\(peripheral.name ?? "nil") waiting=\(activeWrite?.waitingForReady ?? false)")
        guard let session = activeWrite,
              session.peripheral.identifier == peripheral.identifier,
              session.writeType == .withoutResponse,
              session.waitingForReady else { return }
        session.waitingForReady = false
        sendNextChunk(for: session)
    }
}
