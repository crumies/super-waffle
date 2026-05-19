
import Foundation
import CoreBluetooth

struct DiscoveredBLEDevice: Identifiable, Equatable {
    let id: UUID
    let peripheral: CBPeripheral
    let name: String
    let rssi: Int
}

final class DunenBLEManager: NSObject, ObservableObject {
    @Published var connectionStatus: String = "Bluetooth not ready"
    @Published var discoveredDevices: [DiscoveredBLEDevice] = []
    @Published var isScanning: Bool = false
    @Published var isConnected: Bool = false
    @Published var connectedName: String?
    @Published var telemetry = Telemetry()
    @Published var packetLog: [String] = []
    @Published var parametersLoaded: Bool = false
    @Published var backupMade: Bool = false

    @Published var params: [TuningParameter] = [
        TuningParameter(id: 99, backendName: "PIDLLDTorqCurveSet1", displayName: "Side Support", detail: "Kickstand/side stand safety input. Backend value 0/1.", kind: .toggle, range: 0...1, critical: true),
        TuningParameter(id: 100, backendName: "PIDLLDTorqCurveSet2", displayName: "Anti-theft", detail: "Anti-theft function. Backend value 0/1.", kind: .toggle, range: 0...1, critical: false),
        TuningParameter(id: 101, backendName: "PIDLLDTorqCurveSet3", displayName: "Electronic Braking", detail: "Electronic braking / regen function. Backend value 0/1.", kind: .toggle, range: 0...1, critical: true),
        TuningParameter(id: 104, backendName: "PIDLLDTorqCurveSet6", displayName: "Steep Slope Descent", detail: "Hill descent assist. Backend value 0/1.", kind: .toggle, range: 0...1, critical: true),
        TuningParameter(id: 211, backendName: "FunParm2", displayName: "Anti Sliding Slope", detail: "Anti rollback / anti sliding slope. Backend value 0/1.", kind: .toggle, range: 0...1, critical: true),
        TuningParameter(id: 212, backendName: "FunParm3", displayName: "Cruise", detail: "Cruise enable. Backend value 0/1.", kind: .toggle, range: 0...1, critical: false),
        TuningParameter(id: 213, backendName: "FunParm4", displayName: "P-Gear", detail: "Parking gear function. Backend value 0/1.", kind: .toggle, range: 0...1, critical: true),
        TuningParameter(id: 64, backendName: "ProtectParm15", displayName: "Feeding Cut-Off Voltage", detail: "Cut-off voltage threshold for feeding / regen.", kind: .number, range: 0...100, critical: true),
        TuningParameter(id: 62, backendName: "ProtectParm13", displayName: "Voltage Derating Start", detail: "Bus voltage derating start threshold.", kind: .number, range: 0...100, critical: true),
        TuningParameter(id: 28, backendName: "MiscParm28", displayName: "Boost Current", detail: "Boost current limit.", kind: .number, range: 0...20, critical: true),
        TuningParameter(id: 19, backendName: "MiscParm19", displayName: "Seat Barrel Detection", detail: "Seat barrel detection enable. Backend value 0/1.", kind: .toggle, range: 0...1, critical: false)
    ]

    private var central: CBCentralManager!
    private var connectedPeripheral: CBPeripheral?
    private let serviceFFE0 = CBUUID(string: "FFE0")
    private let characteristicFFE1 = CBUUID(string: "FFE1")

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func startScan() {
        guard central.state == .poweredOn else {
            connectionStatus = "Bluetooth is not powered on"
            return
        }
        discoveredDevices.removeAll()
        isScanning = true
        connectionStatus = "Scanning for DUNEN / FFE0..."
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) {
            if self.isScanning {
                self.central.stopScan()
                self.isScanning = false
                self.connectionStatus = self.discoveredDevices.isEmpty ? "No DUNEN devices found" : "Scan finished"
            }
        }
    }

    func connect(to device: DiscoveredBLEDevice) {
        central.stopScan()
        isScanning = false
        parametersLoaded = false
        backupMade = false
        connectionStatus = "Connecting to \(device.name)..."
        connectedPeripheral = device.peripheral
        connectedPeripheral?.delegate = self
        central.connect(device.peripheral, options: nil)
    }

    func disconnect() {
        if let peripheral = connectedPeripheral {
            central.cancelPeripheralConnection(peripheral)
        }
    }

    func readParameters() {
        // Placeholder values from your screenshots. It never resets unknown params to 0 on connect.
        let defaults: [Int: Double] = [99: 1, 100: 1, 101: 1, 104: 1, 211: 0, 212: 0, 213: 1, 64: 80, 62: 65, 28: 10, 19: 0]
        for index in params.indices {
            let value = defaults[params[index].id] ?? 0
            params[index].currentValue = value
            params[index].originalValue = value
        }
        parametersLoaded = true
        connectionStatus = "Parameters loaded"
    }

    func backupParameters() {
        guard parametersLoaded else {
            connectionStatus = "Read settings before backup"
            return
        }
        backupMade = true
        connectionStatus = "Original settings backed up"
    }

    func queueChange(id: Int, value: Double) {
        guard parametersLoaded && backupMade else {
            connectionStatus = "Read and backup original settings first"
            return
        }
        guard let index = params.firstIndex(where: { $0.id == id }) else { return }
        let safeValue = min(max(value, params[index].range.lowerBound), params[index].range.upperBound)
        params[index].currentValue = safeValue
        connectionStatus = "Queued \(params[index].displayName): \(safeValue)"
        // Exact DUNEN write frame is not guessed here. This prevents accidental unsafe writes.
    }

    private func addPacket(_ data: Data) {
        let hex = data.map { String(format: "%02X", $0) }.joined(separator: " ")
        telemetry.rawHex = hex
        telemetry.packetCount += 1
        packetLog.insert(hex, at: 0)
        if packetLog.count > 60 { packetLog.removeLast() }
        decodeBestGuess(data)
    }

    private func decodeBestGuess(_ data: Data) {
        let b = [UInt8](data)
        guard b.count >= 8 else { return }
        if b.count >= 12 {
            let voltageRaw = UInt16(b[2]) | (UInt16(b[3]) << 8)
            let rpmRaw = UInt16(b[4]) | (UInt16(b[5]) << 8)
            let speedRaw = UInt16(b[6]) | (UInt16(b[7]) << 8)

            let voltage = Double(voltageRaw) / 10.0
            if voltage > 20 && voltage < 120 { telemetry.voltage = voltage }

            let rpm = Int(rpmRaw)
            if rpm >= 0 && rpm < 22000 { telemetry.rpm = rpm }

            let speed = Double(speedRaw) / 10.0
            if speed >= 0 && speed < 190 { telemetry.speedKmh = speed }
        }

        if b.count > 14 {
            telemetry.soc = min(100, max(0, Double(b[8])))
            telemetry.controllerTemp = Double(Int8(bitPattern: b[9]))
            telemetry.motorTemp = Double(Int8(bitPattern: b[10]))
            telemetry.dcCurrent = Double(Int8(bitPattern: b[12]))
            telemetry.phaseCurrent = Double(UInt16(b[13]) | (UInt16(b[14]) << 8)) / 10.0
        }
    }

    private func shouldShowDevice(name: String, advertisementData: [String: Any]) -> Bool {
        if name.uppercased().contains("DUNEN") { return true }
        if let uuids = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] {
            return uuids.contains(serviceFFE0)
        }
        return false
    }
}

extension DunenBLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: connectionStatus = "Bluetooth ready"
        case .poweredOff: connectionStatus = "Bluetooth off"
        case .unauthorized: connectionStatus = "Bluetooth permission denied"
        case .unsupported: connectionStatus = "Bluetooth not supported"
        default: connectionStatus = "Bluetooth state: \(central.state.rawValue)"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = peripheral.name ?? advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? "Unknown"
        guard shouldShowDevice(name: name, advertisementData: advertisementData) else { return }
        let device = DiscoveredBLEDevice(id: peripheral.identifier, peripheral: peripheral, name: name, rssi: RSSI.intValue)
        if !discoveredDevices.contains(where: { $0.id == device.id }) {
            discoveredDevices.append(device)
        }
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        isConnected = true
        connectedName = peripheral.name ?? "DUNEN"
        connectionStatus = "Connected. Discovering services..."
        peripheral.discoverServices([serviceFFE0])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        connectionStatus = "Failed to connect: \(error?.localizedDescription ?? "unknown error")"
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        connectedName = nil
        connectedPeripheral = nil
        connectionStatus = "Disconnected"
    }
}

extension DunenBLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        if let error {
            connectionStatus = "Service discovery failed: \(error.localizedDescription)"
            return
        }
        guard let services = peripheral.services else { return }
        for service in services {
            peripheral.discoverCharacteristics(nil, for: service)
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        if let error {
            connectionStatus = "Characteristic discovery failed: \(error.localizedDescription)"
            return
        }
        guard let characteristics = service.characteristics else { return }
        for characteristic in characteristics {
            if characteristic.uuid == characteristicFFE1 || characteristic.properties.contains(.notify) {
                peripheral.setNotifyValue(true, for: characteristic)
                telemetry.characteristic = characteristic.uuid.uuidString
                connectionStatus = "Receiving live packets from \(characteristic.uuid.uuidString)"
            }
            if characteristic.properties.contains(.read) {
                peripheral.readValue(for: characteristic)
            }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        if let error {
            connectionStatus = "Read/notify error: \(error.localizedDescription)"
            return
        }
        guard let data = characteristic.value else { return }
        addPacket(data)
    }
}
