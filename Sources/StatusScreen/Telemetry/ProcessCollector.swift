import Foundation
import CSMCBridge

final class ProcessCollector {
    private var prevCPUTimeNs: [Int32: UInt64] = [:]
    private var prevTimestamp: Date?
    private let maxProcs = 2048

    func collect(topLimit: Int = 10) -> (topCPU: [ProcessMetric], topMemory: [ProcessMetric]) {
        var buffer = [ProcRawSample](repeating: ProcRawSample(), count: maxProcs)
        let count = Int(proc_bridge_sample(&buffer, Int32(maxProcs)))
        guard count > 0 else { return ([], []) }

        let now = Date()
        let dtNs: Double
        if let prevT = prevTimestamp {
            dtNs = max(0.05, now.timeIntervalSince(prevT)) * 1_000_000_000.0
        } else {
            dtNs = 0
        }

        var nextMap: [Int32: UInt64] = [:]
        nextMap.reserveCapacity(count)

        var metrics: [ProcessMetric] = []
        metrics.reserveCapacity(count)

        for i in 0..<count {
            let item = buffer[i]
            let pid = item.pid
            nextMap[pid] = item.totalTimeNs

            var cpuPct: Double = 0
            if dtNs > 0, let prevNs = prevCPUTimeNs[pid], item.totalTimeNs >= prevNs {
                let deltaNs = Double(item.totalTimeNs - prevNs)
                // Activity Monitor style: 100% = 1 full core
                cpuPct = (deltaNs / dtNs) * 100.0
            }

            let name = withUnsafeBytes(of: item.name) { raw -> String in
                let bytes = raw.prefix { $0 != 0 }
                return String(decoding: bytes, as: UTF8.self)
            }

            metrics.append(ProcessMetric(
                id: pid,
                name: name.isEmpty ? "PID \(pid)" : name,
                cpuPercent: cpuPct,
                memoryBytes: item.residentBytes
            ))
        }

        prevCPUTimeNs = nextMap
        prevTimestamp = now

        let topCPU = metrics
            .sorted { a, b in
                if abs(a.cpuPercent - b.cpuPercent) > 0.05 {
                    return a.cpuPercent > b.cpuPercent
                }
                return a.memoryBytes > b.memoryBytes
            }
            .prefix(topLimit)

        let topMem = metrics
            .sorted { $0.memoryBytes > $1.memoryBytes }
            .prefix(topLimit)

        return (Array(topCPU), Array(topMem))
    }
}
