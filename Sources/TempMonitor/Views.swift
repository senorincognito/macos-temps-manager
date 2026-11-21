import SwiftUI
import Charts

func tempColor(_ t: Double) -> Color { TempLevel.of(t).color }

func format(_ v: Double, _ kind: SensorKind) -> String {
    switch kind {
    case .temperature: String(format: "%.1f °C", v)
    case .voltage: String(format: "%.3f V", v)
    case .power: String(format: "%.2f W", v)
    }
}

/// Plain ObservableObject instead of @State (the @State macro needs full Xcode).
enum ViewTab: String, CaseIterable, Identifiable {
    case temperature = "Temperatures", voltage = "Voltages", power = "Power", processes = "Processes"
    var id: String { rawValue }
    var kind: SensorKind? {
        switch self {
        case .temperature: .temperature
        case .voltage: .voltage
        case .power: .power
        case .processes: nil
        }
    }
}

final class UIState: ObservableObject {
    @Published var tab: ViewTab = .temperature
    @Published var search = ""
}

struct ContentView: View {
    @EnvironmentObject var monitor: Monitor
    @Environment(\.openWindow) private var openWindow
    @StateObject private var ui = UIState()

    var body: some View {
        VStack(spacing: 0) {
            SummaryBar().padding()
            Divider()
            Picker("", selection: $ui.tab) {
                ForEach(ViewTab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .padding([.horizontal, .top])
            if ui.tab == .temperature {
                LevelLegend(items: TempLevel.allCases.map { ($0.name, $0.range, $0.color) })
            } else if ui.tab == .power {
                LevelLegend(items: PowerLevel.allCases.map { ($0.name, $0.range, $0.color) })
            }
            if let kind = ui.tab.kind {
                SensorList(kind: kind, search: ui.search)
            } else {
                ProcessList(search: ui.search)
            }
        }
        .searchable(text: $ui.search, prompt: "Filter sensors")
        .toolbar {
            ToolbarItemGroup {
                Picker("Refresh", selection: $monitor.interval) {
                    Text("1 s").tag(1.0); Text("2 s").tag(2.0); Text("5 s").tag(5.0)
                }
                .help("Refresh interval")
                Button("Reset Min/Max", systemImage: "arrow.counterclockwise") { monitor.resetMinMax() }
            }
        }
        .frame(minWidth: 720, minHeight: 500)
        .onAppear { AppDelegate.openMainWindow = { openWindow(id: "main") } }
    }
}

struct LevelLegend: View {
    let items: [(name: String, range: String, color: Color)]
    var body: some View {
        HStack(spacing: 14) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 5) {
                    Circle().fill(items[i].color).frame(width: 9, height: 9)
                    Text("\(items[i].name) \(items[i].range)").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal).padding(.top, 8)
    }
}

struct SummaryBar: View {
    @EnvironmentObject var monitor: Monitor

    var body: some View {
        HStack(spacing: 12) {
            Card(title: "Hottest",
                 value: monitor.hottest.map { format($0.value, .temperature) } ?? "–",
                 detail: monitor.hottest.map { "\(SensorCatalog.name(for: $0.key)) · \(TempLevel.of($0.value).name)" } ?? monitor.status,
                 color: monitor.hottest.map { tempColor($0.value) } ?? .secondary)
            Card(title: "Average",
                 value: monitor.averageTemperature.map { format($0, .temperature) } ?? "–",
                 detail: monitor.averageTemperature.map { "\(TempLevel.of($0).name) · \(monitor.temperatures.count) sensors" } ?? "",
                 color: monitor.averageTemperature.map(tempColor) ?? .secondary)
            Card(title: "System Power",
                 value: monitor.systemPower.map { format($0.value, .power) } ?? "–",
                 detail: monitor.systemPower.map { "\(PowerLevel.of($0.value).name) · \(monitor.sensors.filter { $0.kind == .power }.count) sensors" } ?? "",
                 color: monitor.systemPower.map { PowerLevel.of($0.value).color } ?? .secondary)
            Card(title: "DC In",
                 value: monitor.dcIn.map { format($0.value, .voltage) } ?? "–",
                 detail: "\(monitor.voltages.count) voltage sensors",
                 color: .blue)
        }
    }
}

struct Card: View {
    let title: String, value: String, detail: String, color: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.title2.monospacedDigit().weight(.semibold)).foregroundStyle(color)
            Text(detail).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct SensorList: View {
    @EnvironmentObject var monitor: Monitor
    let kind: SensorKind
    let search: String

    var body: some View {
        let items = monitor.sensors.filter {
            $0.kind == kind && (search.isEmpty
                || $0.key.localizedCaseInsensitiveContains(search)
                || SensorCatalog.name(for: $0.key).localizedCaseInsensitiveContains(search)
                || $0.group.localizedCaseInsensitiveContains(search))
        }
        let groups = Dictionary(grouping: items, by: \.group).sorted { $0.key < $1.key }

        List {
            ForEach(groups, id: \.key) { group, sensors in
                Section("\(group) (\(sensors.count))") {
                    ForEach(sensors.sorted { $0.key < $1.key }) { SensorRow(sensor: $0) }
                }
            }
            Text("Groupings are best-effort: Apple doesn't document SMC sensor names.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .overlay {
            if monitor.sensors.isEmpty { ProgressView(monitor.status) }
        }
    }
}

struct SensorRow: View {
    let sensor: Sensor

    var body: some View {
        let color: Color = switch sensor.kind {
        case .temperature: tempColor(sensor.value)
        case .voltage: .blue
        case .power: PowerLevel.systemKeys.contains(sensor.key) ? PowerLevel.of(sensor.value).color : .purple
        }
        HStack {
            VStack(alignment: .leading) {
                Text(SensorCatalog.name(for: sensor.key)).font(.body.monospaced())
                if sensor.min.isFinite {
                    Text("min \(format(sensor.min, sensor.kind))  max \(format(sensor.max, sensor.kind))")
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Chart(Array(sensor.history.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("t", i), y: .value("v", v))
                    .foregroundStyle(color)
                    .interpolationMethod(.monotone)
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .chartXScale(domain: 0...(Monitor.historyLength - 1))
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(width: 110, height: 26)
            Text(format(sensor.value, sensor.kind))
                .font(.body.monospacedDigit().weight(.medium))
                .foregroundStyle(color)
                .frame(width: 80, alignment: .trailing)
        }
    }
}

struct ProcessList: View {
    @EnvironmentObject var procs: ProcessMonitor
    let search: String

    var body: some View {
        let all = procs.processes.filter {
            search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) || String($0.pid) == search
        }
        let flagged = all.filter { $0.suspicion != nil }
        let rest = all.filter { $0.suspicion == nil }.prefix(150)

        List {
            if !flagged.isEmpty {
                Section("⚠︎ Suspicious (\(flagged.count))") {
                    ForEach(flagged) { ProcessRow(proc: $0) }
                }
            }
            Section("Top by CPU") {
                ForEach(Array(rest)) { ProcessRow(proc: $0) }
            }
            Text("Flagged when CPU ≥ \(Int(SuspicionRules.sustainedCPU))% or GPU ≥ \(Int(SuspicionRules.sustainedGPU))% for \(SuspicionRules.sustainedSamples) samples in a row, or CPU ≥ \(Int(SuspicionRules.extremeCPU))% at once. CPU 100% = one core. High load is often legitimate (builds, video) – \"suspicious\" means worth a look, not malware. \(procs.unreadable) system processes can't be read without root.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct ProcessRow: View {
    let proc: ProcInfo

    var body: some View {
        let flagged = proc.suspicion != nil
        HStack {
            Image(systemName: flagged ? "exclamationmark.triangle.fill" : "circle.fill")
                .foregroundStyle(flagged ? .orange : .clear)
                .frame(width: 18)
            VStack(alignment: .leading) {
                Text(proc.name).font(.body.weight(flagged ? .semibold : .regular)).lineLimit(1)
                Text(proc.suspicion ?? "pid \(proc.pid)")
                    .font(.caption2).foregroundStyle(flagged ? .orange : .secondary).lineLimit(1)
            }
            .help(proc.path)
            Spacer()
            Chart(Array(proc.cpuHistory.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("t", i), y: .value("v", v)).foregroundStyle(flagged ? .orange : .blue)
            }
            .chartXAxis(.hidden).chartYAxis(.hidden)
            .chartXScale(domain: 0...29)
            .chartYScale(domain: 0...max(100, proc.cpuHistory.max() ?? 100))
            .frame(width: 80, height: 22)
            column("CPU", String(format: "%.1f%%", proc.cpu), proc.cpu >= SuspicionRules.sustainedCPU ? .orange : .primary)
            column("GPU", String(format: "%.1f%%", proc.gpu), proc.gpu >= SuspicionRules.sustainedGPU ? .orange : .primary)
            column("Mem", proc.memoryMB >= 1024 ? String(format: "%.1f GB", proc.memoryMB / 1024) : String(format: "%.0f MB", proc.memoryMB), .primary)
        }
        .padding(.vertical, 1)
        .listRowBackground(flagged ? Color.orange.opacity(0.12) : nil)
    }

    private func column(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .trailing) {
            Text(value).font(.body.monospacedDigit()).foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(width: 62, alignment: .trailing)
    }
}

struct MenuBarView: View {
    @EnvironmentObject var monitor: Monitor
    @EnvironmentObject var procs: ProcessMonitor
    @EnvironmentObject var login: LoginItem
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        if let h = monitor.hottest { Text("Hottest: \(format(h.value, .temperature)) (\(SensorCatalog.name(for: h.key)))") }
        if let a = monitor.averageTemperature { Text("Average: \(format(a, .temperature))") }
        if let p = monitor.systemPower { Text("System Power: \(format(p.value, .power)) – \(PowerLevel.of(p.value).name)") }
        if let d = monitor.dcIn { Text("DC In: \(format(d.value, .voltage))") }
        if !procs.suspicious.isEmpty {
            Divider()
            Text("⚠︎ \(procs.suspicious.count) suspicious process(es)")
            ForEach(procs.suspicious.prefix(5)) { Text("\($0.name) – \(String(format: "%.0f%%", $0.cpu)) CPU") }
        }
        Divider()
        Button("Open Monitor") {
            AppDelegate.showMainWindow()
        }
        Toggle("Launch at Login", isOn: Binding(get: { login.isEnabled }, set: { login.set($0) }))
        if let e = login.error { Text(e) }
        Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
