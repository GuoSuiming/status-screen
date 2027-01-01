import Foundation
import IOKit

final class DiskCollector {
    private var prevReadBytes: UInt64?
    private var prevWriteBytes: UInt64?
    private var prevTimestamp: Date?
    private var cachedVolumes: [VolumeInfo] = []
    private var volumeTick: Int = 0

    /// Ultra-lightweight root volume usage check (only used when menu bar SSD toggle is enabled while closed).
    func collectQuickRootVolume() -> DiskMetrics {
        var m = DiskMetrics()
        let url = URL(fileURLWithPath: "/")
        let keys: Set<URLResourceKey> = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey
        ]
        if let vals = try? url.resourceValues(forKeys: keys),
           let total = vals.volumeTotalCapacity, total > 0 {
            let avail: UInt64
            if let imp = vals.volumeAvailableCapacityForImportantUsage, imp >= 0 {
                avail = UInt64(imp)
            } else if let std = vals.volumeAvailableCapacity, std >= 0 {
                avail = UInt64(std)
            } else {
                avail = 0
            }
            let name = vals.volumeName ?? "Macintosh HD"
            m.volumes = [VolumeInfo(id: "/", name: name, mountPath: "/", totalBytes: UInt64(total), availableBytes: avail, isInternal: true)]
        }
        return m
    }

    func collect() -> DiskMetrics {
        var m = DiskMetrics()

        // 1. Lean IOBlockStorageDriver Statistics lookup (only fetches "Statistics" property, not full registry!)
        var totalRead: UInt64 = 0
        var totalWrite: UInt64 = 0

        var iterator: io_iterator_t = 0
        if IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOBlockStorageDriver"), &iterator) == KERN_SUCCESS {
            defer { IOObjectRelease(iterator) }
            var service = IOIteratorNext(iterator)
            while service != 0 {
                defer {
                    IOObjectRelease(service)
                    service = IOIteratorNext(iterator)
                }
                if let statsRef = IORegistryEntryCreateCFProperty(service, "Statistics" as CFString, kCFAllocatorDefault, 0),
                   let stats = statsRef.takeRetainedValue() as? [String: Any] {
                    if let r = stats["Bytes (Read)"] as? NSNumber {
                        totalRead &+= r.uint64Value
                    }
                    if let w = stats["Bytes (Write)"] as? NSNumber {
                        totalWrite &+= w.uint64Value
                    }
                }
            }
        }

        let now = Date()
        if let prevR = prevReadBytes, let prevW = prevWriteBytes, let prevT = prevTimestamp {
            let dt = now.timeIntervalSince(prevT)
            if dt > 0.05 {
                let dr = totalRead >= prevR ? Double(totalRead - prevR) : 0
                let dw = totalWrite >= prevW ? Double(totalWrite - prevW) : 0
                m.readBytesPerSec = dr / dt
                m.writeBytesPerSec = dw / dt
            }
        }
        prevReadBytes = totalRead
        prevWriteBytes = totalWrite
        prevTimestamp = now

        // 2. Refresh mounted volumes every 5 ticks (or first tick) to keep filesystem overhead minimal
        volumeTick += 1
        if cachedVolumes.isEmpty || volumeTick % 5 == 0 {
            cachedVolumes = readMountedVolumes()
        }
        m.volumes = cachedVolumes
        return m
    }

    private func readMountedVolumes() -> [VolumeInfo] {
        let keys: [URLResourceKey] = [
            .volumeNameKey,
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityKey,
            .volumeIsInternalKey,
            .volumeIsLocalKey,
            .volumeIsReadOnlyKey
        ]
        guard let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: [.skipHiddenVolumes]) else {
            return []
        }

        var result: [VolumeInfo] = []
        var seen = Set<String>()
        for url in urls {
            let path = url.path
            guard !seen.contains(path) else { continue }
            seen.insert(path)
            guard let vals = try? url.resourceValues(forKeys: Set(keys)),
                  let total = vals.volumeTotalCapacity, total > 0 else { continue }
            // Skip read-only mounted DMG disk images (except root volume "/")
            if path != "/" && (vals.volumeIsReadOnly == true) { continue }

            let avail: UInt64
            if let imp = vals.volumeAvailableCapacityForImportantUsage, imp >= 0 {
                avail = UInt64(imp)
            } else if let std = vals.volumeAvailableCapacity, std >= 0 {
                avail = UInt64(std)
            } else {
                avail = 0
            }

            let name = vals.volumeName ?? (path == "/" ? "Macintosh HD" : url.lastPathComponent)
            let isInternal = vals.volumeIsInternal ?? (path == "/")
            result.append(VolumeInfo(
                id: path,
                name: name,
                mountPath: path,
                totalBytes: UInt64(total),
                availableBytes: avail,
                isInternal: isInternal
            ))
        }

        result.sort { a, b in
            if a.mountPath == "/" { return true }
            if b.mountPath == "/" { return false }
            if a.isInternal != b.isInternal { return a.isInternal }
            return a.totalBytes > b.totalBytes
        }
        return result
    }
}
