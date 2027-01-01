import Foundation
import IOKit
import Metal

final class GPUCollector {
    private let metalDevice: MTLDevice?
    private let cachedModelName: String
    private let cachedCoreCount: Int
    private let cachedMaxWorkingSet: UInt64

    init() {
        let dev = MTLCreateSystemDefaultDevice()
        self.metalDevice = dev
        self.cachedMaxWorkingSet = dev?.recommendedMaxWorkingSetSize ?? 0

        var model = dev?.name ?? "Apple GPU"
        var cores = 0
        var iterator: io_iterator_t = 0
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }
                if let mRef = IORegistryEntryCreateCFProperty(service, "model" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String,
                   !mRef.isEmpty {
                    model = mRef
                }
                if let cRef = IORegistryEntryCreateCFProperty(service, "gpu-core-count" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? Int {
                    cores = cRef
                }
                if cores > 0 { break }
            }
        }
        self.cachedModelName = model
        self.cachedCoreCount = cores
    }

    func collect() -> GPUMetrics {
        var m = GPUMetrics()
        m.modelName = cachedModelName
        m.coreCount = cachedCoreCount
        m.recommendedMaxWorkingSetBytes = cachedMaxWorkingSet

        var iterator: io_iterator_t = 0
        let kr = IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOAccelerator"), &iterator)
        guard kr == KERN_SUCCESS else { return m }
        defer { IOObjectRelease(iterator) }

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }

            // Only fetch "PerformanceStatistics" (~300B) instead of copying all ~140KB of IOAccelerator properties!
            guard let statsRef = IORegistryEntryCreateCFProperty(service, "PerformanceStatistics" as CFString, kCFAllocatorDefault, 0),
                  let stats = statsRef.takeRetainedValue() as? [String: Any] else {
                continue
            }

            if let devUtil = stats["Device Utilization %"] as? NSNumber {
                m.deviceUtilization = min(100, max(0, devUtil.doubleValue))
            }
            if let renUtil = stats["Renderer Utilization %"] as? NSNumber {
                m.rendererUtilization = min(100, max(0, renUtil.doubleValue))
            }
            if let tilUtil = stats["Tiler Utilization %"] as? NSNumber {
                m.tilerUtilization = min(100, max(0, tilUtil.doubleValue))
            }
            if let inUse = stats["In use system memory"] as? NSNumber {
                m.inUseMemoryBytes = inUse.uint64Value
            }
            if let alloc = stats["Alloc system memory"] as? NSNumber {
                m.allocatedMemoryBytes = alloc.uint64Value
            }
            break
        }

        return m
    }
}
