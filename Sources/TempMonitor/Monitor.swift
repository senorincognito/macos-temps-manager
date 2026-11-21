import Foundation
import Combine

@MainActor
final class Monitor: ObservableObject {
    @Published private(set) var sensors: [Sensor] = []
    @Published private(set) var status = "Scanning sensors…"
    @Published var interval: Double = 2 { didSet { schedule() } }

    static let historyLength = 90
    private var timer: Timer?

    init() {
        guard SMCReader.open() else {
            status = "Could not open the AppleSMC driver."
            return
        }
        // Enumerating ~2,500 SMC keys takes a moment; do it off the main thread.
        Task.detached(priority: .userInitiated) {
            let found = Self.discover()
            await MainActor.run {
                self.sensors = found
                self.status = "\(found.count) sensors"
                self.refresh()
                self.schedule()
            }
        }
    }

    nonisolated private static func discover() -> [Sensor] {
        SMCReader.allKeys().compactMap { key in
            guard let first = key.first, first == "T" || first == "V" || first == "P",
                  let v = SMCReader.read(key) else { return nil }
            if first == "T", (10...130).contains(v) {
                return Sensor(key: key, kind: .temperature, group: SensorCatalog.temperatureGroup(key))
            }
            if first == "V", v > 0.05, v < 30 {
                return Sensor(key: key, kind: .voltage, group: SensorCatalog.voltageGroup(key))
            }
            if first == "P", v >= 0, v < 500 {
                return Sensor(key: key, kind: .power, group: SensorCatalog.powerGroup(key))
            }
            return nil
        }
    }

    private func schedule() {
        timer?.invalidate()
        guard !sensors.isEmpty else { return }
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
    }

    func refresh() {
        for i in sensors.indices {
            guard let v = SMCReader.read(sensors[i].key) else { continue }
            sensors[i].value = v
            sensors[i].min = Swift.min(sensors[i].min, v)
            sensors[i].max = Swift.max(sensors[i].max, v)
            sensors[i].history.append(v)
            if sensors[i].history.count > Self.historyLength {
                sensors[i].history.removeFirst(sensors[i].history.count - Self.historyLength)
            }
        }
    }

    func resetMinMax() {
        for i in sensors.indices {
            sensors[i].min = sensors[i].value
            sensors[i].max = sensors[i].value
        }
    }

    // MARK: Summary values

    var temperatures: [Sensor] { sensors.filter { $0.kind == .temperature } }
    var voltages: [Sensor] { sensors.filter { $0.kind == .voltage } }
    var hottest: Sensor? { temperatures.max { $0.value < $1.value } }
    var averageTemperature: Double? {
        let t = temperatures
        return t.isEmpty ? nil : t.map(\.value).reduce(0, +) / Double(t.count)
    }
    var systemPower: Sensor? { sensors.first { $0.key == "PSTR" } }
    var dcIn: Sensor? { sensors.first { $0.key == "VD0R" } }
}
