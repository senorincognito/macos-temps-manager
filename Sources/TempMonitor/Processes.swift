import Foundation
import IOKit
import Darwin

struct ProcInfo: Identifiable {
    let pid: Int32
    var name: String
    var path: String
    var cpu: Double = 0          // % of one core (100 = one full core)
    var gpu: Double = 0          // % of the whole GPU
    var memoryMB: Double = 0
    var cpuHistory: [Double] = []
    var highCPUStreak = 0
    var highGPUStreak = 0
    var suspicion: String?       // non-nil => flagged
    var id: Int32 { pid }
}

/// Rules for flagging a process. Tweak here.
enum SuspicionRules {
    static let sustainedCPU = 80.0      // % of one core ...
    static let sustainedGPU = 50.0      // % of the GPU ...
    static let sustainedSamples = 5     // ... for this many consecutive samples
    static let extremeCPU = 400.0       // flagged immediately above this
}

@MainActor
final class ProcessMonitor: ObservableObject {
    @Published private(set) var processes: [ProcInfo] = []
    @Published private(set) var unreadable = 0

    private var timer: Timer?
    private var prevCPUTicks: [Int32: UInt64] = [:]
    private var prevGPUNanos: [Int32: UInt64] = [:]
    private var prevTime: UInt64 = 0
    private var table: [Int32: ProcInfo] = [:]
    private let timebase: mach_timebase_info_data_t = {
        var t = mach_timebase_info_data_t(); mach_timebase_info(&t); return t
    }()

    var suspicious: [ProcInfo] { processes.filter { $0.suspicion != nil } }

    func start(interval: Double = 2) {
        timer?.invalidate()
        sample()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.sample() }
        }
    }

    private func ticksToNanos(_ t: UInt64) -> Double {
        Double(t) * Double(timebase.numer) / Double(timebase.denom)
    }

    private func sample() {
        let now = DispatchTime.now().uptimeNanoseconds
        let wall = prevTime == 0 ? 0 : Double(now - prevTime)
        prevTime = now

        let gpu = Self.gpuNanosByPID()
        var seen = Set<Int32>()
        var failed = 0

        for pid in Self.allPIDs() where pid > 0 {
            var ti = proc_taskinfo()
            let r = proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &ti, Int32(MemoryLayout<proc_taskinfo>.size))
            guard r == Int32(MemoryLayout<proc_taskinfo>.size) else { failed += 1; continue }
            seen.insert(pid)

            var p = table[pid] ?? ProcInfo(pid: pid, name: Self.name(of: pid), path: Self.path(of: pid))
            let ticks = ti.pti_total_user + ti.pti_total_system
            if wall > 0, let prev = prevCPUTicks[pid], ticks >= prev {
                p.cpu = ticksToNanos(ticks - prev) / wall * 100
            } else { p.cpu = 0 }
            prevCPUTicks[pid] = ticks

            let g = gpu[pid] ?? 0
            if wall > 0, let prev = prevGPUNanos[pid], g >= prev {
                p.gpu = min(100, Double(g - prev) / wall * 100)
            } else { p.gpu = 0 }
            prevGPUNanos[pid] = g

            p.memoryMB = Double(ti.pti_resident_size) / 1_048_576
            p.cpuHistory.append(p.cpu)
            if p.cpuHistory.count > 30 { p.cpuHistory.removeFirst() }

            p.highCPUStreak = p.cpu >= SuspicionRules.sustainedCPU ? p.highCPUStreak + 1 : 0
            p.highGPUStreak = p.gpu >= SuspicionRules.sustainedGPU ? p.highGPUStreak + 1 : 0
            if p.cpu >= SuspicionRules.extremeCPU {
                p.suspicion = String(format: "Very high CPU (%.0f%%)", p.cpu)
            } else if p.highCPUStreak >= SuspicionRules.sustainedSamples {
                p.suspicion = "Sustained high CPU (\(p.highCPUStreak) samples ≥ \(Int(SuspicionRules.sustainedCPU))%)"
            } else if p.highGPUStreak >= SuspicionRules.sustainedSamples {
                p.suspicion = "Sustained high GPU (\(p.highGPUStreak) samples ≥ \(Int(SuspicionRules.sustainedGPU))%)"
            } else { p.suspicion = nil }
            table[pid] = p
        }

        for pid in table.keys where !seen.contains(pid) {
            table[pid] = nil; prevCPUTicks[pid] = nil; prevGPUNanos[pid] = nil
        }
        unreadable = failed
        processes = table.values.sorted { $0.cpu > $1.cpu }
    }

    // MARK: libproc helpers

    nonisolated private static func allPIDs() -> [Int32] {
        let n = proc_listallpids(nil, 0)
        guard n > 0 else { return [] }
        var pids = [Int32](repeating: 0, count: Int(n) + 32)
        let got = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        return Array(pids.prefix(Int(max(got, 0))))
    }

    nonisolated private static func name(of pid: Int32) -> String {
        var buf = [CChar](repeating: 0, count: 256)
        proc_name(pid, &buf, UInt32(buf.count))
        let s = String(cString: buf)
        return s.isEmpty ? "pid \(pid)" : s
    }

    nonisolated private static func path(of pid: Int32) -> String {
        var buf = [CChar](repeating: 0, count: 4096)
        return proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : ""
    }

    /// Cumulative GPU time (ns) per PID, from the GPU driver's per-client usage counters.
    nonisolated private static func gpuNanosByPID() -> [Int32: UInt64] {
        var result: [Int32: UInt64] = [:]
        var accels: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &accels) == KERN_SUCCESS
        else { return result }
        defer { IOObjectRelease(accels) }

        while case let accel = IOIteratorNext(accels), accel != 0 {
            var children: io_iterator_t = 0
            if IORegistryEntryGetChildIterator(accel, kIOServicePlane, &children) == KERN_SUCCESS {
                while case let client = IOIteratorNext(children), client != 0 {
                    var props: Unmanaged<CFMutableDictionary>?
                    if IORegistryEntryCreateCFProperties(client, &props, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                       let d = props?.takeRetainedValue() as? [String: Any],
                       let creator = d["IOUserClientCreator"] as? String,       // "pid 510, WindowServer"
                       creator.hasPrefix("pid "),
                       let pid = Int32(creator.dropFirst(4).prefix { $0.isNumber }),
                       let usage = d["AppUsage"] as? [[String: Any]] {
                        let total = usage.reduce(UInt64(0)) { $0 + (($1["accumulatedGPUTime"] as? NSNumber)?.uint64Value ?? 0) }
                        result[pid, default: 0] += total
                    }
                    IOObjectRelease(client)
                }
                IOObjectRelease(children)
            }
            IOObjectRelease(accel)
        }
        return result
    }
}
