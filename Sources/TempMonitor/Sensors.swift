import Foundation
import AppKit
import SwiftUI
import SMC

/// Temperature bands (°C). Typical for Apple Silicon; edit `upperBound`s to taste.
enum TempLevel: CaseIterable {
    case low, average, high, critical

    static func of(_ t: Double) -> TempLevel {
        switch t {
        case ..<45: .low
        case ..<70: .average
        case ..<90: .high
        default: .critical
        }
    }

    var name: String {
        switch self { case .low: "Low"; case .average: "Average"; case .high: "High"; case .critical: "Critical" }
    }
    var range: String {
        switch self { case .low: "< 45°"; case .average: "45–70°"; case .high: "70–90°"; case .critical: "≥ 90°" }
    }
    var nsColor: NSColor {
        switch self {
        case .low: NSColor(srgbRed: 0.20, green: 0.55, blue: 0.95, alpha: 1)
        case .average: NSColor(srgbRed: 0.20, green: 0.68, blue: 0.35, alpha: 1)
        case .high: NSColor(srgbRed: 0.96, green: 0.58, blue: 0.10, alpha: 1)
        case .critical: NSColor(srgbRed: 0.88, green: 0.18, blue: 0.20, alpha: 1)
        }
    }
    var color: Color { Color(nsColor: nsColor) }
}

/// System power bands (W), calibrated on a Mac mini M5 Pro (18-core CPU, 20-core GPU):
/// idle ≈ 16 W, all CPU cores ≈ 42 W, GPU only ≈ 59 W, CPU+GPU ≈ 86 W.
enum PowerLevel: CaseIterable {
    case low, average, high, critical

    static func of(_ w: Double) -> PowerLevel {
        switch w {
        case ..<25: .low
        case ..<50: .average
        case ..<90: .high
        default: .critical
        }
    }
    var name: String {
        switch self { case .low: "Low"; case .average: "Average"; case .high: "High"; case .critical: "Critical" }
    }
    var range: String {
        switch self { case .low: "< 25 W"; case .average: "25–50 W"; case .high: "50–90 W"; case .critical: "≥ 90 W" }
    }
    var nsColor: NSColor {
        switch self {
        case .low: TempLevel.low.nsColor
        case .average: TempLevel.average.nsColor
        case .high: TempLevel.high.nsColor
        case .critical: TempLevel.critical.nsColor
        }
    }
    var color: Color { Color(nsColor: nsColor) }
    /// Keys that report whole-system power; only these are banded.
    static let systemKeys: Set<String> = ["PSTR", "PDTR", "PD0R"]
}

enum SensorKind: String, CaseIterable, Identifiable {
    case temperature = "Temperatures"
    case voltage = "Voltages"
    case power = "Power"
    var id: String { rawValue }
    var unit: String {
        switch self { case .temperature: "°C"; case .voltage: "V"; case .power: "W" }
    }
}

struct Sensor: Identifiable {
    let key: String
    let kind: SensorKind
    let group: String
    var id: String { key }
    var value: Double = 0
    var min: Double = .infinity
    var max: Double = -.infinity
    var history: [Double] = []
}

/// Low-level access to the Apple System Management Controller.
enum SMCReader {
    static func open() -> Bool { smc_open() }

    /// Reads a key and decodes it as a number, or nil if the type is unsupported.
    static func read(_ key: String) -> Double? {
        var type = [CChar](repeating: 0, count: 5)
        var bytes = [UInt8](repeating: 0, count: 32)
        var size: UInt32 = 0
        guard smc_read_key(key, &type, &bytes, &size), size > 0 else { return nil }
        return decode(type: String(cString: type), bytes: bytes, size: Int(size))
    }

    static func allKeys() -> [String] {
        let n = smc_key_count()
        var keys: [String] = []
        keys.reserveCapacity(Int(n))
        var buf = [CChar](repeating: 0, count: 5)
        for i in 0..<n where smc_key_at_index(i, &buf) {
            keys.append(String(cString: buf))
        }
        return keys
    }

    static func decode(type: String, bytes: [UInt8], size: Int) -> Double? {
        let be16 = { Int16(bitPattern: UInt16(bytes[0]) << 8 | UInt16(bytes[1])) }
        let ube16 = { UInt16(bytes[0]) << 8 | UInt16(bytes[1]) }
        switch type {
        case "flt ":
            guard size >= 4 else { return nil }
            // Apple Silicon stores floats little-endian.
            let bits = UInt32(bytes[0]) | UInt32(bytes[1]) << 8 | UInt32(bytes[2]) << 16 | UInt32(bytes[3]) << 24
            let v = Double(Float(bitPattern: bits))
            return v.isFinite ? v : nil
        // Signed fixed-point: spXY = X integer bits, Y fractional bits.
        case "sp78": return Double(be16()) / 256
        case "sp87": return Double(be16()) / 128
        case "sp96": return Double(be16()) / 64
        case "sp5a": return Double(be16()) / 1024
        case "sp4b": return Double(be16()) / 2048
        case "sp3c": return Double(be16()) / 4096
        case "sp1e": return Double(be16()) / 16384
        // Unsigned fixed-point.
        case "fpe2": return Double(ube16()) / 4
        case "fp88": return Double(ube16()) / 256
        case "fp4c": return Double(ube16()) / 4096
        case "fp2e": return Double(ube16()) / 16384
        default: return nil
        }
    }
}

/// Best-effort labels. Apple doesn't document SMC key names, so these are heuristics.
enum SensorCatalog {
    static func temperatureGroup(_ key: String) -> String {
        let p2 = String(key.prefix(2)), p1 = key.dropFirst().prefix(1)
        switch p2 {
        case "Tp", "Te", "TC", "TP", "Tf": return "CPU"
        case "Tg", "TG": return "GPU"
        case "TH": return "Storage (SSD)"
        case "Tm", "TM": return "Memory"
        case "TB": return "Battery"
        case "TW": return "Wireless"
        case "Ta", "TA": return "Ambient / Airflow"
        case "Ts", "TS": return "SoC / Chassis"
        default: return p1.isEmpty ? "Other" : "Other"
        }
    }

    static func powerGroup(_ key: String) -> String {
        switch key {
        case "PSTR", "PDTR", "PD0R": return "System"
        default:
            // Per-rail keys end in b/l (e.g. PP2b); the rest are component totals.
            return key.hasSuffix("b") || key.hasSuffix("l") ? "Rails" : "Components"
        }
    }

    static func voltageGroup(_ key: String) -> String {
        switch key {
        case "VD0R", "Vb0f", "Vb1f": return "Power Input"
        default:
            switch key.prefix(2) {
            case "VP": return "Rails (VP)"
            case "VR": return "Rails (VR)"
            case "VT": return "Rails (VT)"
            default: return "Other"
            }
        }
    }

    static let friendlyNames: [String: String] = [
        "VD0R": "DC In",
        "PSTR": "System Total",
        "PDTR": "DC In (power)",
        "Vb0f": "Power Bus 0",
        "Vb1f": "Power Bus 1",
        "VRTC": "RTC",
        "TW0P": "Wi-Fi Module",
        "TB0T": "Battery",
        "TH0x": "SSD (max)",
        "TPDX": "CPU Die (max)",
        "TRDX": "R-Cluster Die (max)",
        "TTDX": "T-Cluster Die (max)",
    ]

    static func name(for key: String) -> String { friendlyNames[key] ?? key }
}
