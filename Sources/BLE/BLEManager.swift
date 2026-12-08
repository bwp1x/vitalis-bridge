import Foundation
import CoreBluetooth
import Combine

struct DiscoveredRing: Identifiable, Equatable {
    let id: UUID
    var name: String
    var rssi: Int
}

final class BLEManager: NSObject, ObservableObject {
    static let serviceUUID = CBUUID(string: "BE940000-7333-BE46-B7AE-689E71722BD5")
    static let commandUUID = CBUUID(string: "BE940001-7333-BE46-B7AE-689E71722BD5")
    static let streamUUID = CBUUID(string: "BE940003-7333-BE46-B7AE-689E71722BD5")
    private static let restoreIdentifier = "app.vitalis.bridge.central"

    @Published private(set) var bluetoothState: CBManagerState = .unknown
    @Published private(set) var isScanning = false
    @Published private(set) var discovered: [DiscoveredRing] = []
    @Published private(set) var isConnected = false
    @Published private(set) var isReady = false
    @Published private(set) var connectedName: String?
    @Published var errorMessage: String?

    var onFrames: (([RingFrame]) -> Void)?
    var onReady: (() -> Void)?
    var onDisconnected: (() -> Void)?
    var onLog: ((String) -> Void)?

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var connected: CBPeripheral?
    private var commandChar: CBCharacteristic?
    private var streamChar: CBCharacteristic?
    private var buffer: [UInt8] = []
    private var pendingWrites: [Data] = []
    private var writing = false
    private var lastWriteAt = Date.distantPast
    private var watchdog: Timer?
    private var shouldReconnect = false

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self,
            queue: .main,
            options: [
                CBCentralManagerOptionRestoreIdentifierKey: Self.restoreIdentifier,
                CBCentralManagerOptionShowPowerAlertKey: true
            ]
        )
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.checkWriteWatchdog()
        }
    }

    // MARK: Ações

    func startScan() {
        guard central.state == .poweredOn else {
            errorMessage = "Bluetooth desligado ou sem permissão."
            return
        }
        discovered = []
        isScanning = true
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    }

    func stopScan() {
        central.stopScan()
        isScanning = false
    }

    func connect(_ id: UUID) {
        guard let peripheral = peripherals[id] else { return }
        stopScan()
        shouldReconnect = true
        errorMessage = nil
        central.connect(peripheral, options: nil)
    }

    func disconnect() {
        shouldReconnect = false
        if let connected {
            central.cancelPeripheralConnection(connected)
        }
    }

    func send(_ data: Data) {
        guard let peripheral = connected, let commandChar else { return }
        let maxChunk = max(20, min(peripheral.maximumWriteValueLength(for: .withResponse), 512))
        var offset = 0
        while offset < data.count {
            let end = min(offset + maxChunk, data.count)
            pendingWrites.append(data.subdata(in: offset..<end))
            offset = end
        }
        drain()
    }

    private func drain() {
        guard !writing,
              let peripheral = connected,
              let commandChar,
              !pendingWrites.isEmpty else { return }
        writing = true
        lastWriteAt = Date()
        let chunk = pendingWrites.removeFirst()
        peripheral.writeValue(chunk, for: commandChar, type: .withResponse)
    }

    private func checkWriteWatchdog() {
        guard writing, Date().timeIntervalSince(lastWriteAt) > 3 else { return }
        onLog?("Aviso: escrita travada, liberando fila.")
        writing = false
        drain()
    }

    private func attach(_ peripheral: CBPeripheral) {
        peripheral.delegate = self
        peripherals[peripheral.identifier] = peripheral
    }

    private func resetConnectionState() {
        isConnected = false
        isReady = false
        connected = nil
        commandChar = nil
        streamChar = nil
        buffer = []
        pendingWrites = []
        writing = false
    }
}

extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        bluetoothState = central.state
        if central.state == .poweredOn, shouldReconnect, let connected {
            central.connect(connected, options: nil)
        }
    }

    func centralManager(_ central: CBCentralManager, willRestoreState dict: [String: Any]) {
        guard let restored = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral] else { return }
        for peripheral in restored {
            attach(peripheral)
            connected = peripheral
            isConnected = true
            connectedName = peripheral.name
            shouldReconnect = true
            peripheral.discoverServices(nil)
            onLog?("Sessão restaurada em segundo plano.")
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let rssi = RSSI.intValue
        guard rssi != 0, rssi > -100 else { return }
        let name = peripheral.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? "Dispositivo sem nome"
        peripherals[peripheral.identifier] = peripheral
        if let index = discovered.firstIndex(where: { $0.id == peripheral.identifier }) {
            discovered[index].rssi = rssi
            discovered[index].name = name
        } else {
            discovered.append(DiscoveredRing(id: peripheral.identifier, name: name, rssi: rssi))
        }
        discovered.sort { $0.rssi > $1.rssi }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        stopScan()
        connected = peripheral
        isConnected = true
        connectedName = peripheral.name
        attach(peripheral)
        peripheral.discoverServices(nil)
        onLog?("Conectado a \(peripheral.name ?? "anel").")
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        errorMessage = "Não foi possível conectar: \(error?.localizedDescription ?? "erro desconhecido")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        resetConnectionState()
        onDisconnected?()
        onLog?("Anel desconectado\(error.map { ": \($0.localizedDescription)" } ?? ".")")
        if shouldReconnect, central.state == .poweredOn {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self, self.shouldReconnect, let peripheral = self.peripherals[peripheral.identifier] else { return }
                central.connect(peripheral, options: nil)
            }
        }
    }
}

extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let services = peripheral.services else { return }
        guard let service = services.first(where: { $0.uuid == Self.serviceUUID }) else {
            errorMessage = "Serviço do anel (be9400) não encontrado neste dispositivo."
            return
        }
        peripheral.discoverCharacteristics(nil, for: service)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didDiscoverCharacteristicsFor service: CBService,
                    error: Error?) {
        guard error == nil, service.uuid == Self.serviceUUID, let characteristics = service.characteristics else { return }
        commandChar = characteristics.first { $0.uuid == Self.commandUUID }
        streamChar = characteristics.first { $0.uuid == Self.streamUUID }

        if let streamChar, streamChar.properties.contains(.notify) || streamChar.properties.contains(.indicate) {
            peripheral.setNotifyValue(true, for: streamChar)
        }
        if let commandChar, commandChar.properties.contains(.notify) || commandChar.properties.contains(.indicate) {
            peripheral.setNotifyValue(true, for: commandChar)
        }
        if commandChar == nil || streamChar == nil {
            errorMessage = "Características do anel não encontradas."
        }
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateNotificationStateFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard error == nil else {
            errorMessage = "Falha ao ativar notificações: \(error!.localizedDescription)"
            return
        }
        guard characteristic.uuid == Self.streamUUID, characteristic.isNotifying, commandChar != nil else { return }
        guard !isReady else { return }
        isReady = true
        onReady?()
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didUpdateValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        guard error == nil, let data = characteristic.value else { return }
        buffer.append(contentsOf: data)
        let frames = FrameCodec.decode(from: &buffer)
        guard !frames.isEmpty else { return }
        for frame in frames where frame.type == 0x04 {
            send(RingCommand.ack(frame))
        }
        onFrames?(frames)
    }

    func peripheral(_ peripheral: CBPeripheral,
                    didWriteValueFor characteristic: CBCharacteristic,
                    error: Error?) {
        writing = false
        if let error {
            onLog?("Falha de escrita: \(error.localizedDescription)")
        }
        drain()
    }
}
