import Foundation
import Darwin

final class CPUCollector {
    private struct CoreTicks {
        let user: UInt32
        let system: UInt32
        let idle: UInt32
        let nice: UInt32
    }

    private var prevTicks: [CoreTicks] = []
    private let chipName: String
    private let totalCores: Int
    private let perfCores: Int
    private let effCores: Int
    private let perfLevel0Name: String
    private let perfLevel1Name: String

    init() {
        self.chipName = Self.sysctlString("machdep.cpu.brand_string") ?? "Apple Silicon"
        self.totalCores = Self.sysctlInt("hw.logicalcpu").map { Int($0) } ?? ProcessInfo.processInfo.processorCount
        self.perfCores = Int(Self.sysctlInt("hw.perflevel0.physicalcpu") ?? 0)
        self.effCores = Int(Self.sysctlInt("hw.perflevel1.physicalcpu") ?? 0)
        self.perfLevel0Name = Self.sysctlString("hw.perflevel0.name") ?? "Performance"
        self.perfLevel1Name = Self.sysctlString("hw.perflevel1.name") ?? "Efficiency"
        // Prime initial baseline
        _ = readCoreTicks()
    }

    func collect() -> CPUMetrics {
        var m = CPUMetrics()
        m.chipName = chipName
        m.totalCores = totalCores
        m.performanceCores = perfCores
        m.efficiencyCores = effCores
        m.perfLevel0Name = perfLevel0Name
        m.perfLevel1Name = perfLevel1Name

        // Load averages
        var loads = [Double](repeating: 0, count: 3)
        if getloadavg(&loads, 3) == 3 {
            m.loadAverages = (loads[0], loads[1], loads[2])
        }

        // Uptime
        var boottime = timeval()
        var btSize = MemoryLayout<timeval>.stride
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        if sysctl(&mib, 2, &boottime, &btSize, nil, 0) == 0 {
            let boot = Date(timeIntervalSince1970: Double(boottime.tv_sec) + Double(boottime.tv_usec) / 1_000_000.0)
            m.uptimeSeconds = max(0, Date().timeIntervalSince(boot))
        }

        // Per-core CPU usage via host_processor_info
        let currentTicks = readCoreTicks()
        guard !currentTicks.isEmpty else { return m }

        if prevTicks.count == currentTicks.count {
            var sumUser: Double = 0
            var sumSys: Double = 0
            var sumIdle: Double = 0
            var coreList: [CoreUsage] = []
            coreList.reserveCapacity(currentTicks.count)

            let hasHybrid = (effCores > 0 && perfCores > 0 && (effCores + perfCores) == currentTicks.count)

            for i in 0..<currentTicks.count {
                let prev = prevTicks[i]
                let cur = currentTicks[i]

                let dUser = Double(cur.user &- prev.user) + Double(cur.nice &- prev.nice)
                let dSys = Double(cur.system &- prev.system)
                let dIdle = Double(cur.idle &- prev.idle)
                let total = dUser + dSys + dIdle

                let uPct = total > 0 ? (dUser / total * 100.0) : 0
                let sPct = total > 0 ? (dSys / total * 100.0) : 0
                let totPct = min(100, max(0, uPct + sPct))

                sumUser += dUser
                sumSys += dSys
                sumIdle += dIdle

                // On Apple Silicon macOS, host_processor_info orders E-cores first, P/Super cores second
                let kind: CoreUsage.CoreKind
                let label: String
                if hasHybrid {
                    if i < effCores {
                        kind = .efficiency
                        label = "E\(i + 1)"
                    } else {
                        kind = .performance
                        let pPrefix = perfLevel0Name.lowercased().hasPrefix("super") ? "S" : "P"
                        label = "\(pPrefix)\(i - effCores + 1)"
                    }
                } else {
                    kind = .standard
                    label = "C\(i + 1)"
                }

                coreList.append(CoreUsage(
                    id: i,
                    label: label,
                    kind: kind,
                    userPercent: uPct,
                    systemPercent: sPct,
                    totalPercent: totPct
                ))
            }

            let grandTotal = sumUser + sumSys + sumIdle
            if grandTotal > 0 {
                m.userPercent = sumUser / grandTotal * 100.0
                m.systemPercent = sumSys / grandTotal * 100.0
                m.idlePercent = sumIdle / grandTotal * 100.0
                m.totalPercent = min(100, max(0, m.userPercent + m.systemPercent))
            }

            // Display Performance/Super cores first, then Efficiency cores for intuitive reading
            if hasHybrid {
                let pCores = coreList.filter { $0.kind == .performance }
                let eCores = coreList.filter { $0.kind == .efficiency }
                m.cores = pCores + eCores
            } else {
                m.cores = coreList
            }
        }

        prevTicks = currentTicks
        return m
    }

    private func readCoreTicks() -> [CoreTicks] {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0

        let kr = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCpuInfo
        )
        guard kr == KERN_SUCCESS, let info = cpuInfo else { return [] }
        defer {
            let size = vm_size_t(Int(numCpuInfo) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var result: [CoreTicks] = []
        result.reserveCapacity(Int(numCPUs))
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPUs) {
            let base = i * stride
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let sys = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            result.append(CoreTicks(user: user, system: sys, idle: idle, nice: nice))
        }
        return result
    }

    private static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buf = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buf, &size, nil, 0) == 0 else { return nil }
        return String(cString: buf)
    }

    private static func sysctlInt(_ name: String) -> Int64? {
        var val: Int64 = 0
        var size = MemoryLayout<Int64>.size
        if sysctlbyname(name, &val, &size, nil, 0) == 0 {
            return val
        }
        var val32: Int32 = 0
        var size32 = MemoryLayout<Int32>.size
        if sysctlbyname(name, &val32, &size32, nil, 0) == 0 {
            return Int64(val32)
        }
        return nil
    }
}
