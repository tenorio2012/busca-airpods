import SwiftUI
import CoreBluetooth

// RADAR BLUETOOTH (experimental). Es independiente del sonido:
// si da problemas se puede borrar este archivo y la pestaña "Radar" de ContentView.swift.

struct NearbyDevice: Identifiable {
    let id: UUID
    var name: String
    var kind: String?
    var isApple: Bool
    var rssi: Double
    var lastSeen: Date

    var title: String {
        if !name.isEmpty { return name }
        if let kind = kind { return kind }
        return isApple ? "Dispositivo Apple" : "Dispositivo Bluetooth"
    }

    /// 0 = muy lejos, 1 = pegado (aproximado a partir de la intensidad de señal).
    var proximity: Double {
        max(0, min(1, (rssi + 95) / 55))
    }
}

final class BLEScanner: NSObject, ObservableObject, CBCentralManagerDelegate {
    @Published var devices: [NearbyDevice] = []
    @Published var statusText = "Parado"
    @Published var trackedID: UUID?

    private var central: CBCentralManager?
    private var table: [UUID: NearbyDevice] = [:]
    private var publishTimer: Timer?
    private var wantsScan = false

    func start() {
        wantsScan = true
        if central == nil {
            central = CBCentralManager(delegate: self, queue: .main)
        } else {
            beginScanIfReady()
        }
        publishTimer?.invalidate()
        publishTimer = Timer.scheduledTimer(withTimeInterval: 0.6, repeats: true) { [weak self] _ in
            self?.publish()
        }
    }

    func stop() {
        wantsScan = false
        central?.stopScan()
        publishTimer?.invalidate()
        publishTimer = nil
        statusText = "Parado"
    }

    private func beginScanIfReady() {
        guard wantsScan, let central = central, central.state == .poweredOn else { return }
        central.scanForPeripherals(
            withServices: nil,
            options: [CBCentralManagerScanOptionAllowDuplicatesKey: true]
        )
        statusText = "Buscando…"
    }

    // MARK: CBCentralManagerDelegate

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn:
            beginScanIfReady()
        case .poweredOff:
            statusText = "Bluetooth apagado"
        case .unauthorized:
            statusText = "Sin permiso: Ajustes → Busca AirPods → Bluetooth"
        case .unsupported:
            statusText = "Este dispositivo no admite Bluetooth LE"
        default:
            statusText = "Preparando…"
        }
    }

    func centralManager(_ central: CBCentralManager,
                        didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any],
                        rssi RSSI: NSNumber) {
        let value = RSSI.doubleValue
        if value >= 0 { return } // 127 = lectura no disponible

        var isApple = false
        var kind: String? = nil
        if let manufacturer = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data {
            let parsed = BLEScanner.parse(manufacturer)
            isApple = parsed.isApple
            kind = parsed.kind
        }
        let name = peripheral.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? ""

        let id = peripheral.identifier
        var device = table[id] ?? NearbyDevice(id: id, name: name, kind: kind,
                                               isApple: isApple, rssi: value, lastSeen: Date())
        if table[id] != nil {
            device.rssi = device.rssi * 0.7 + value * 0.3 // suavizado
        }
        if !name.isEmpty { device.name = name }
        if kind != nil { device.kind = kind }
        if isApple { device.isApple = true }
        device.lastSeen = Date()
        table[id] = device
    }

    private func publish() {
        let cutoff = Date().addingTimeInterval(-12)
        table = table.filter { $0.value.lastSeen > cutoff }
        devices = table.values.sorted { first, second in
            let a = first.kind != nil
            let b = second.kind != nil
            if a != b { return a }
            return first.rssi > second.rssi
        }
    }

    // MARK: Interpretación de los anuncios de Apple

    static func parse(_ data: Data) -> (isApple: Bool, kind: String?) {
        let b = [UInt8](data)
        guard b.count >= 2, b[0] == 0x4C, b[1] == 0x00 else { return (false, nil) }

        var kind: String? = nil
        var i = 2
        while i + 1 < b.count {
            let type = b[i]
            let length = Int(b[i + 1])
            if type == 0x07, i + 4 < b.count {
                // Mensaje de emparejamiento de auriculares (AirPods fuera del estuche / tapa abierta)
                let model = (UInt16(b[i + 3]) << 8) | UInt16(b[i + 4])
                kind = modelName(model)
            } else if type == 0x12, kind == nil {
                // Anuncio de la red Buscar (accesorio separado de su dueño)
                kind = "Accesorio de Buscar (¿AirPods o AirTag?)"
            }
            i += 2 + length
        }
        return (true, kind)
    }

    private static func modelName(_ model: UInt16) -> String {
        switch model {
        case 0x0220: return "AirPods (1.ª gen)"
        case 0x0F20: return "AirPods (2.ª gen)"
        case 0x1320: return "AirPods (3.ª gen)"
        case 0x0E20: return "AirPods Pro"
        case 0x1420: return "AirPods Pro (2.ª gen)"
        case 0x0A20: return "AirPods Max"
        default: return String(format: "Auriculares Apple (0x%04X)", model)
        }
    }
}

struct RadarView: View {
    @ObservedObject var scanner: BLEScanner
    @State private var onlyApple = false

    private var visible: [NearbyDevice] {
        onlyApple ? scanner.devices.filter { $0.isApple } : scanner.devices
    }

    private var target: NearbyDevice? {
        if let id = scanner.trackedID, let tracked = scanner.devices.first(where: { $0.id == id }) {
            return tracked
        }
        return scanner.devices.first(where: { $0.kind != nil })
    }

    var body: some View {
        VStack(spacing: 12) {
            Text("Radar Bluetooth")
                .font(.title.bold())
            Text("Experimental · toca un dispositivo para seguirlo")
                .font(.caption)
                .foregroundColor(.secondary)

            meter(for: target)

            Toggle("Solo dispositivos Apple", isOn: $onlyApple)

            Text(scanner.statusText)
                .font(.footnote)
                .foregroundColor(.secondary)

            List(visible) { device in
                row(device)
            }
            .listStyle(.plain)

            Text("iOS no siempre muestra los AirPods. Suelen aparecer con la tapa del estuche abierta o fuera del estuche; el modelo es una estimación. Si no salen, usa «Sonar».")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding()
        .onAppear { scanner.start() }
        .onDisappear { scanner.stop() }
    }

    private func meter(for device: NearbyDevice?) -> some View {
        let p = device?.proximity ?? 0
        let color = Color(hue: 0.6 - 0.6 * p, saturation: 0.8, brightness: 0.95)
        return ZStack {
            Circle()
                .fill(color.opacity(0.3))
                .frame(width: 190, height: 190)
            Circle()
                .fill(color)
                .frame(width: 60 + 120 * p, height: 60 + 120 * p)
                .animation(.easeOut(duration: 0.4), value: p)
            Text(device == nil ? "Sin señal" : label(for: p))
                .font(.headline)
                .foregroundColor(.white)
        }
        .frame(height: 200)
    }

    private func label(for p: Double) -> String {
        if p > 0.82 { return "¡Muy cerca!" }
        if p > 0.6 { return "Cerca" }
        if p > 0.35 { return "Medio" }
        return "Lejos"
    }

    private func row(_ device: NearbyDevice) -> some View {
        Button {
            scanner.trackedID = device.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(device.title).font(.headline)
                    Text(device.kind ?? (device.isApple ? "Apple" : "Otro"))
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Text("\(Int(device.rssi)) dBm")
                    .font(.caption.monospacedDigit())
                if scanner.trackedID == device.id {
                    Image(systemName: "scope")
                }
            }
        }
        .buttonStyle(.plain)
    }
}
