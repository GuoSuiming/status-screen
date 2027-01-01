import Foundation
import CSMCBridge

final class ProcessCollector {
    private struct PrevSample {
        let cpuNs: UInt64
        let diskRead: UInt64
        let diskWrite: UInt64
    }

    private var prevSamples: [Int32: PrevSample] = [:]
    private var prevTimestamp: Date?
    private let maxProcs = 2048

    func collect(topLimit: Int = 8) -> (topCPU: [ProcessMetric], topMemory: [ProcessMetric], topDisk: [ProcessMetric]) {
        var buffer = [ProcRawSample](repeating: ProcRawSample(), count: maxProcs)
        let count = Int(proc_bridge_sample(&buffer, Int32(maxProcs)))
        guard count > 0 else { return ([], [], []) }

        let now = Date()
        let dtSec: Double
        if let prevT = prevTimestamp {
            dtSec = max(0.05, now.timeIntervalSince(prevT))
        } else {
            dtSec = 0
        }
        let dtNs = dtSec * 1_000_000_000.0

        var nextMap: [Int32: PrevSample] = [:]
        nextMap.reserveCapacity(count)

        var metrics: [ProcessMetric] = []
        metrics.reserveCapacity(count)

        for i in 0..<count {
            let item = buffer[i]
            let pid = item.pid
            nextMap[pid] = PrevSample(
                cpuNs: item.totalTimeNs,
                diskRead: item.diskReadBytes,
                diskWrite: item.diskWriteBytes
            )

            var cpuPct: Double = 0
            var readRate: Double = 0
            var writeRate: Double = 0
            if dtSec > 0, let prev = prevSamples[pid] {
                if item.totalTimeNs >= prev.cpuNs {
                    cpuPct = (Double(item.totalTimeNs - prev.cpuNs) / dtNs) * 100.0
                }
                if item.diskReadBytes >= prev.diskRead {
                    readRate = Double(item.diskReadBytes - prev.diskRead) / dtSec
                }
                if item.diskWriteBytes >= prev.diskWrite {
                    writeRate = Double(item.diskWriteBytes - prev.diskWrite) / dtSec
                }
            }

            let name = withUnsafeBytes(of: item.name) { raw -> String in
                let bytes = raw.prefix { $0 != 0 }
                return String(decoding: bytes, as: UTF8.self)
            }

            metrics.append(ProcessMetric(
                id: pid,
                name: name.isEmpty ? "PID \(pid)" : name,
                cpuPercent: cpuPct,
                memoryBytes: item.residentBytes,
                diskReadBytesPerSec: readRate,
                diskWriteBytesPerSec: writeRate
            ))
        }

        prevSamples = nextMap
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

        let activeDisk = metrics
            .filter { ($0.diskReadBytesPerSec + $0.diskWriteBytesPerSec) >= 512 }
            .sorted { ($0.diskReadBytesPerSec + $0.diskWriteBytesPerSec) > ($1.diskReadBytesPerSec + $1.diskWriteBytesPerSec) }
            .prefix(topLimit)

        return (Array(topCPU), Array(topMem), Array(activeDisk))
    }
}
