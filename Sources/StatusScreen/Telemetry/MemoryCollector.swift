import Foundation
import Darwin

final class MemoryCollector {
    private let totalPhysicalBytes: UInt64
    private let pageSize: UInt64

    init() {
        self.totalPhysicalBytes = ProcessInfo.processInfo.physicalMemory
        var ps: vm_size_t = 0
        host_page_size(mach_host_self(), &ps)
        self.pageSize = UInt64(ps > 0 ? ps : 16384)
    }

    func collect() -> MemoryMetrics {
        var m = MemoryMetrics()
        m.totalBytes = totalPhysicalBytes

        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }

        if kr == KERN_SUCCESS {
            let internalPages = UInt64(stats.internal_page_count)
            let purgeablePages = UInt64(stats.purgeable_count)
            let externalPages = UInt64(stats.external_page_count)
            let wiredPages = UInt64(stats.wire_count)
            let compressedPages = UInt64(stats.compressor_page_count)

            let appPages = internalPages >= purgeablePages ? (internalPages - purgeablePages) : 0
            let cachedPages = externalPages + purgeablePages

            m.appBytes = appPages * pageSize
            m.wiredBytes = wiredPages * pageSize
            m.compressedBytes = compressedPages * pageSize
            m.cachedBytes = cachedPages * pageSize
            m.usedBytes = min(totalPhysicalBytes, m.appBytes + m.wiredBytes + m.compressedBytes)
            m.freeBytes = totalPhysicalBytes >= m.usedBytes ? (totalPhysicalBytes - m.usedBytes) : 0
        }

        // Swap usage
        var swap = xsw_usage()
        var swapSize = MemoryLayout<xsw_usage>.stride
        if sysctlbyname("vm.swapusage", &swap, &swapSize, nil, 0) == 0 {
            m.swapTotalBytes = swap.xsu_total
            m.swapUsedBytes = swap.xsu_used
        }

        // Memory pressure level (1 = normal, 2 = warn, 4 = critical)
        var pressureRaw: Int32 = 1
        var pSize = MemoryLayout<Int32>.stride
        if sysctlbyname("kern.memorystatus_vm_pressure_level", &pressureRaw, &pSize, nil, 0) == 0 {
            m.pressure = MemoryPressureLevel(rawValue: Int(pressureRaw)) ?? .normal
        }

        return m
    }
}
