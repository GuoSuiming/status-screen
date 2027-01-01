import Foundation
import AppKit

// MARK: - History Ring Buffer

public struct HistorySeries<T> {
    private var storage: [T] = []
    public let capacity: Int

    public init(capacity: Int = 52) {
        self.capacity = max(2, capacity)
        self.storage.reserveCapacity(self.capacity)
    }

    public mutating func append(_ value: T) {
        if storage.count >= capacity {
            storage.removeFirst(storage.count - capacity + 1)
        }
        storage.append(value)
    }

    public var values: [T] { storage }
    public var last: T? { storage.last }
    public var count: Int { storage.count }
}

// MARK: - CPU

public struct CoreUsage: Identifiable, Sendable {
    public enum CoreKind: String, Sendable {
        case performance
        case efficiency
        case standard
    }

    public let id: Int
    public let label: String
    public let kind: CoreKind
    public let userPercent: Double
    public let systemPercent: Double
    public let totalPercent: Double
}

public struct CPUMetrics: Sendable {
    public var chipName: String = "Apple Silicon"
    public var totalCores: Int = 0
    public var performanceCores: Int = 0
    public var efficiencyCores: Int = 0
    public var perfLevel0Name: String = "Performance"
    public var perfLevel1Name: String = "Efficiency"

    public var userPercent: Double = 0
    public var systemPercent: Double = 0
    public var idlePercent: Double = 100
    public var totalPercent: Double = 0

    public var cores: [CoreUsage] = []
    public var loadAverages: (Double, Double, Double) = (0, 0, 0)
    public var uptimeSeconds: TimeInterval = 0

    public var efficiencyAvgPercent: Double {
        let eCores = cores.filter { $0.kind == .efficiency }
        guard !eCores.isEmpty else { return 0 }
        return eCores.reduce(0) { $0 + $1.totalPercent } / Double(eCores.count)
    }

    public var performanceAvgPercent: Double {
        let pCores = cores.filter { $0.kind == .performance }
        guard !pCores.isEmpty else { return totalPercent }
        return pCores.reduce(0) { $0 + $1.totalPercent } / Double(pCores.count)
    }
}

// MARK: - GPU

public struct GPUMetrics: Sendable {
    public var modelName: String = "Apple GPU"
    public var coreCount: Int = 0
    public var deviceUtilization: Double = 0
    public var rendererUtilization: Double = 0
    public var tilerUtilization: Double = 0
    public var inUseMemoryBytes: UInt64 = 0
    public var allocatedMemoryBytes: UInt64 = 0
    public var recommendedMaxWorkingSetBytes: UInt64 = 0

    public var memoryPercent: Double {
        guard recommendedMaxWorkingSetBytes > 0 else { return 0 }
        return min(100, max(0, Double(inUseMemoryBytes) / Double(recommendedMaxWorkingSetBytes) * 100.0))
    }
}

// MARK: - Memory

public enum MemoryPressureLevel: Int, Sendable {
    case normal = 1
    case warning = 2
    case critical = 4

    public var label: String {
        switch self {
        case .normal: return L10n.pressureNormal
        case .warning: return L10n.pressureWarning
        case .critical: return L10n.pressureCritical
        }
    }
}

public struct MemoryMetrics: Sendable {
    public var totalBytes: UInt64 = 0
    public var usedBytes: UInt64 = 0
    public var appBytes: UInt64 = 0
    public var wiredBytes: UInt64 = 0
    public var compressedBytes: UInt64 = 0
    public var cachedBytes: UInt64 = 0
    public var freeBytes: UInt64 = 0
    public var swapUsedBytes: UInt64 = 0
    public var swapTotalBytes: UInt64 = 0
    public var pressure: MemoryPressureLevel = .normal

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, max(0, Double(usedBytes) / Double(totalBytes) * 100.0))
    }

    /// Smooth 0-100 pressure percentage (combines wired + compressed + active ratio with macOS pressure level)
    public var pressurePercent: Double {
        guard totalBytes > 0 else { return 0 }
        let nonEvictable = Double(wiredBytes + compressedBytes) / Double(totalBytes)
        let activeWeight = Double(appBytes) / Double(totalBytes) * 0.45
        let swapPenalty = swapTotalBytes > 0 ? (Double(swapUsedBytes) / Double(totalBytes) * 0.35) : 0
        var score = (nonEvictable + activeWeight + swapPenalty) * 100.0
        if pressure == .warning { score = max(score, 65.0) }
        if pressure == .critical { score = max(score, 88.0) }
        return min(100, max(0, score))
    }
}

// MARK: - CPU & GPU Thermal

public enum ThermalLevel: Int, Sendable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public var label: String {
        switch self {
        case .nominal: return "正常"
        case .fair: return "温热"
        case .serious: return "偏高"
        case .critical: return "过热"
        }
    }
}

public struct ThermalMetrics: Sendable {
    public var cpuAvgCelsius: Double = 0
    public var cpuMaxCelsius: Double = 0
    public var gpuAvgCelsius: Double = 0
    public var gpuMaxCelsius: Double = 0
    public var thermalLevel: ThermalLevel = .nominal
}

// MARK: - Disk & Volumes

public struct VolumeInfo: Identifiable, Sendable {
    public let id: String
    public let name: String
    public let mountPath: String
    public let totalBytes: UInt64
    public let availableBytes: UInt64
    public let isInternal: Bool

    public var usedBytes: UInt64 {
        totalBytes >= availableBytes ? (totalBytes - availableBytes) : 0
    }

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, max(0, Double(usedBytes) / Double(totalBytes) * 100.0))
    }
}

public struct DiskMetrics: Sendable {
    public var readBytesPerSec: Double = 0
    public var writeBytesPerSec: Double = 0
    public var peakReadBytesPerSec: Double = 0
    public var peakWriteBytesPerSec: Double = 0
    public var volumes: [VolumeInfo] = []

    public var primaryUsedPercent: Double {
        volumes.first?.usedPercent ?? 0
    }
}

// MARK: - Processes

public struct ProcessMetric: Identifiable, Sendable {
    public let id: Int32
    public let name: String
    public let cpuPercent: Double
    public let memoryBytes: UInt64
    public let diskReadBytesPerSec: Double
    public let diskWriteBytesPerSec: Double
}

@MainActor
final class ProcessIconCache: ObservableObject {
    static let shared = ProcessIconCache()
    @Published private(set) var revision: Int = 0

    private var cache: [Int32: NSImage] = [:]
    private var inFlight = Set<Int32>()
    private let bgQueue = DispatchQueue(label: "com.statusscreen.icons", qos: .utility)

    private let fallbackIcon: NSImage = {
        let cfg = NSImage.SymbolConfiguration(pointSize: 12, weight: .medium)
        let img = NSImage(systemSymbolName: "terminal.fill", accessibilityDescription: nil)?
            .withSymbolConfiguration(cfg) ?? NSImage(size: NSSize(width: 16, height: 16))
        return img
    }()

    /// Non-blocking icon lookup: returns cached 16pt icon immediately, or resolves off the main thread.
    func icon(for pid: Int32) -> NSImage {
        if let hit = cache[pid] { return hit }
        if !inFlight.contains(pid) {
            inFlight.insert(pid)
            bgQueue.async {
                let rawIcon = NSRunningApplication(processIdentifier: pid)?.icon
                let smallIcon: NSImage? = rawIcon.map { Self.downsample($0, to: NSSize(width: 18, height: 18)) }
                Task { @MainActor in
                    let store = ProcessIconCache.shared
                    store.inFlight.remove(pid)
                    if store.cache.count > 160 { store.cache.removeAll(keepingCapacity: true) }
                    if let smallIcon {
                        store.cache[pid] = smallIcon
                        store.revision &+= 1
                    } else {
                        store.cache[pid] = store.fallbackIcon
                    }
                }
            }
        }
        return fallbackIcon
    }

    /// Pre-warm icons for a batch of PIDs off the main thread so tab switches are instant.
    func prewarm(pids: [Int32]) {
        for pid in pids {
            _ = icon(for: pid)
        }
    }

    nonisolated private static func downsample(_ image: NSImage, to size: NSSize) -> NSImage {
        let out = NSImage(size: size)
        out.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .copy, fraction: 1.0)
        out.unlockFocus()
        return out
    }
}

// MARK: - Master Snapshot

public struct SystemSnapshot: Sendable {
    public var timestamp: Date = Date()
    public var cpu = CPUMetrics()
    public var gpu = GPUMetrics()
    public var memory = MemoryMetrics()
    public var disk = DiskMetrics()
    public var thermal = ThermalMetrics()
    public var topCPUProcesses: [ProcessMetric] = []
    public var topMemoryProcesses: [ProcessMetric] = []
    public var topDiskProcesses: [ProcessMetric] = []
}

// MARK: - Formatters

public enum UnitFormatter {
    public static func temperature(_ celsius: Double, useFahrenheit: Bool, decimals: Int = 0) -> String {
        let unit = useFahrenheit ? "°F" : "°C"
        guard celsius > 1 else { return "--\(unit)" }
        let val = useFahrenheit ? (celsius * 9.0 / 5.0 + 32.0) : celsius
        if decimals == 0 {
            return String(format: "%.0f%@", val, unit)
        }
        return String(format: "%.\(decimals)f%@", val, unit)
    }

    public static func bytes(_ bytes: UInt64, decimals: Int = 1) -> String {
        let d = Double(bytes)
        let gb = 1024.0 * 1024.0 * 1024.0
        let mb = 1024.0 * 1024.0
        let kb = 1024.0
        if d >= 1024.0 * gb {
            return String(format: "%.\(decimals)f TB", d / (1024.0 * gb))
        } else if d >= gb {
            return String(format: "%.\(decimals)f GB", d / gb)
        } else if d >= mb {
            return String(format: "%.0f MB", d / mb)
        } else if d >= kb {
            return String(format: "%.0f KB", d / kb)
        }
        return "\(bytes) B"
    }

    public static func speed(_ bytesPerSec: Double) -> String {
        let v = max(0, bytesPerSec)
        let gb = 1024.0 * 1024.0 * 1024.0
        let mb = 1024.0 * 1024.0
        let kb = 1024.0
        if v >= gb {
            return String(format: "%.1f GB/s", v / gb)
        } else if v >= mb {
            return String(format: "%.1f MB/s", v / mb)
        } else if v >= kb {
            return String(format: "%.0f KB/s", v / kb)
        }
        return String(format: "%.0f B/s", v)
    }

    public static func compactSpeed(_ bytesPerSec: Double) -> String {
        let v = max(0, bytesPerSec)
        if v < 512 { return "-" }
        let gb = 1024.0 * 1024.0 * 1024.0
        let mb = 1024.0 * 1024.0
        let kb = 1024.0
        if v >= gb {
            return String(format: "%.1fG", v / gb)
        } else if v >= mb {
            return String(format: "%.1fM", v / mb)
        } else {
            return String(format: "%.0fK", v / kb)
        }
    }

    public static func uptime(_ seconds: TimeInterval) -> String {
        L10n.uptimeString(seconds)
    }
}
