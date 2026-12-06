import Foundation
import Combine
import CoreBluetooth

// Bluetooth-Verbindung zum Stab (ESP32, Sketch OpenLoopKulisseStab).
// STAB sendet alle 8 Plätze als Text: "E4,-,E1,-,-,-,-,E3" (P1…P7, Jetzt).
// Die erste gefundene Box wird gekoppelt und gemerkt. Danach verbindet sich die App nur noch mit ihr.
final class BoxConnection: NSObject, ObservableObject, @preconcurrency CBCentralManagerDelegate, @preconcurrency CBPeripheralDelegate {
    static let serviceUUID = CBUUID(string: "6f4c0001-7a3e-4b8e-9d4f-0c1e5a7b2d10")
    static let stabUUID = CBUUID(string: "6f4c0003-7a3e-4b8e-9d4f-0c1e5a7b2d10")
    private static let idKey = "olt.box.id"

    @Published private(set) var status = "Bluetooth startet …"
    @Published private(set) var isConnected = false
    @Published private(set) var hasKnownBox = false
    @Published private(set) var lastStab = ""

    var onStab: ((String) -> Void)?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?

    private var knownID: UUID? {
        get { UserDefaults.standard.string(forKey: Self.idKey).flatMap(UUID.init(uuidString:)) }
        set {
            UserDefaults.standard.set(newValue?.uuidString, forKey: Self.idKey)
            hasKnownBox = newValue != nil
        }
    }

    override init() {
        super.init()
        hasKnownBox = knownID != nil
        central = CBCentralManager(delegate: self, queue: .main)
    }

    // Kopplung lösen und die nächste Box suchen
    func forget() {
        knownID = nil
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        peripheral = nil
        isConnected = false
        startScan()
    }

    private func connectKnownOrScan() {
        guard central.state == .poweredOn else { return }
        if let id = knownID, let p = central.retrievePeripherals(withIdentifiers: [id]).first {
            peripheral = p
            status = "Verbinde mit deiner Box …"
            central.connect(p)      // wartet, bis die Box in Reichweite und eingeschaltet ist
        } else {
            startScan()
        }
    }

    private func startScan() {
        guard central.state == .poweredOn else { return }
        status = hasKnownBox ? "Suche deine Box …" : "Suche Box …"
        central.scanForPeripherals(withServices: [Self.serviceUUID])
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: connectKnownOrScan()
        case .poweredOff:
            isConnected = false
            status = "Bluetooth ist aus"
        case .unauthorized: status = "Bluetooth nicht erlaubt (Einstellungen → Open Loop)"
        default: status = "Bluetooth nicht bereit"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        if let id = knownID, peripheral.identifier != id { return }   // fremde Box ignorieren
        self.peripheral = peripheral
        central.stopScan()
        status = "Verbinde …"
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        knownID = peripheral.identifier
        isConnected = true
        status = "Box verbunden"
        peripheral.delegate = self
        peripheral.discoverServices([Self.serviceUUID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        connectKnownOrScan()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        isConnected = false
        status = "Box nicht verbunden"
        connectKnownOrScan()
    }

    // MARK: CBPeripheralDelegate

    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard let service = peripheral.services?.first(where: { $0.uuid == Self.serviceUUID }) else { return }
        peripheral.discoverCharacteristics([Self.stabUUID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard let c = service.characteristics?.first(where: { $0.uuid == Self.stabUUID }) else {
            status = "Box gefunden, aber alte Firmware"
            return
        }
        peripheral.setNotifyValue(true, for: c)
        peripheral.readValue(for: c)
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard characteristic.uuid == Self.stabUUID,
              let data = characteristic.value,
              let text = String(data: data, encoding: .utf8) else { return }
        lastStab = text
        onStab?(text)
    }
}
