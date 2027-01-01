import Foundation
import AppKit
import Combine
import IOKit.ps

// MARK: - User Preferences (CPU, GPU, Memory, Disk, Temp)

@MainActor
public final class MonitorSettings: ObservableObject {
    @Published public var showCPU: Bool { didSet { save() } }
    @Published public var showGPU: Bool { didSet { save() } }
    @Published public var showMemory: Bool { didSet { save() } }
    @Published public var showDisk: Bool { didSet { save() } }
    @Published public var showDiskTab: Bool { didSet { save() } }
    @Published public var showTemperature: Bool { didSet { save() } }
    @Published public var useFahrenheit: Bool { didSet { save() } }
    @Published public var refreshInterval: Double { didSet { save(); onIntervalChanged?() } }
    @Published public var batteryPowerSaver: Bool { didSet { save(); onIntervalChanged?() } }
    @Published public var launchAtLogin: Bool { didSet { applyLaunchAtLogin(launchAtLogin); save() } }

    var onIntervalChanged: (() -> Void)?
    var onVisualChanged: (() -> Void)?

    private let defaults = UserDefaults.standard

    public init() {
        defaults.register(defaults: [
            "ss.showCPU": true,
            "ss.showGPU": true,
            "ss.showMemory": true,
            "ss.showDiskIO": true,
            "ss.showDiskTab": true,
            "ss.showTemperature": true,
            "ss.useFahrenheit": false,
            "ss.refreshInterval": 2.0,
            "ss.batteryPowerSaver": true,
            "ss.launchAtLogin": false
        ])

        self.showCPU = defaults.bool(forKey: "ss.showCPU")
        self.showGPU = defaults.bool(forKey: "ss.showGPU")
        self.showMemory = defaults.bool(forKey: "ss.showMemory")
        self.showDisk = defaults.bool(forKey: "ss.showDiskIO")
        self.showDiskTab = defaults.bool(forKey: "ss.showDiskTab")
        self.showTemperature = defaults.bool(forKey: "ss.showTemperature")
        self.useFahrenheit = defaults.bool(forKey: "ss.useFahrenheit")
        let interval = defaults.double(forKey: "ss.refreshInterval")
        self.refreshInterval = interval >= 1.0 ? interval : 2.0
        self.batteryPowerSaver = defaults.bool(forKey: "ss.batteryPowerSaver")
        self.launchAtLogin = Self.isLaunchAgentInstalled()
    }

    private func save() {
        defaults.set(showCPU, forKey: "ss.showCPU")
        defaults.set(showGPU, forKey: "ss.showGPU")
        defaults.set(showMemory, forKey: "ss.showMemory")
        defaults.set(showDisk, forKey: "ss.showDiskIO")
        defaults.set(showDiskTab, forKey: "ss.showDiskTab")
        defaults.set(showTemperature, forKey: "ss.showTemperature")
        defaults.set(useFahrenheit, forKey: "ss.useFahrenheit")
        defaults.set(refreshInterval, forKey: "ss.refreshInterval")
        defaults.set(batteryPowerSaver, forKey: "ss.batteryPowerSaver")
        defaults.set(launchAtLogin, forKey: "ss.launchAtLogin")
        onVisualChanged?()
    }

    private static var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.statusscreen.app.plist")
    }

    private static func isLaunchAgentInstalled() -> Bool {
        FileManager.default.fileExists(atPath: launchAgentURL.path)
    }

    private func applyLaunchAtLogin(_ enabled: Bool) {
        let url = Self.launchAgentURL
        if !enabled {
            try? FileManager.default.removeItem(at: url)
            return
        }

        let execPath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments.first ?? ""
        guard !execPath.isEmpty else { return }

        let plist: [String: Any] = [
            "Label": "com.statusscreen.app",
            "ProgramArguments": [execPath],
            "RunAtLoad": true,
            "KeepAlive": false
        ]

        let dir = url.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let data = try? PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0) {
            try? data.write(to: url)
        }
    }
}

// MARK: - Background Telemetry Engine

private struct SamplingPlan: Sendable {
    let fullDetail: Bool
    let needCPU: Bool
    let needGPU: Bool
    let needTemp: Bool
    let needMemory: Bool
    let needDiskFull: Bool
    let needDiskQuick: Bool
}

private struct SamplingResult: Sendable {
    let cpu: CPUMetrics?
    let gpu: GPUMetrics?
    let mem: MemoryMetrics?
    let disk: DiskMetrics?
    let thermal: ThermalMetrics?
    let topCPU: [ProcessMetric]?
    let topMem: [ProcessMetric]?
    let topDisk: [ProcessMetric]?
    let fullDetail: Bool
}

private final class BackgroundTelemetrySampler: @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.statusscreen.telemetry", qos: .background)
    private let cpuCollector = CPUCollector()
    private let gpuCollector = GPUCollector()
    private let memoryCollector = MemoryCollector()
    private let diskCollector = DiskCollector()
    private let thermalCollector = ThermalFanPowerCollector()
    private let processCollector = ProcessCollector()
    private var tickCounter: Int = 0
    private var isSampling = false

    func run(plan: SamplingPlan, completion: @escaping @Sendable (SamplingResult) -> Void) {
        queue.async { [weak self] in
            guard let self else { return }
            if self.isSampling { return }
            self.isSampling = true
            defer { self.isSampling = false }

            self.tickCounter += 1

            let cpu = plan.needCPU ? self.cpuCollector.collect() : nil
            let gpu = plan.needGPU ? self.gpuCollector.collect() : nil
            let mem = plan.needMemory ? self.memoryCollector.collect() : nil

            let disk: DiskMetrics?
            if plan.needDiskFull {
                disk = self.diskCollector.collect()
            } else if plan.needDiskQuick {
                disk = self.diskCollector.collectQuickIO()
            } else {
                disk = nil
            }

            let thermal: ThermalMetrics?
            if plan.fullDetail {
                thermal = self.thermalCollector.collect()
            } else if plan.needTemp {
                thermal = self.thermalCollector.collectMinimal(readTemp: true)
            } else {
                thermal = nil
            }

            // Processes (CPU / Memory / Disk R&W) are ONLY sampled when the popover/HUD window is open!
            var topCPU: [ProcessMetric]?
            var topMem: [ProcessMetric]?
            var topDisk: [ProcessMetric]?
            if plan.fullDetail && (self.tickCounter <= 2 || self.tickCounter % 2 == 0) {
                let procs = self.processCollector.collect(topLimit: 8)
                topCPU = procs.topCPU
                topMem = procs.topMemory
                topDisk = procs.topDisk
            }

            completion(SamplingResult(
                cpu: cpu,
                gpu: gpu,
                mem: mem,
                disk: disk,
                thermal: thermal,
                topCPU: topCPU,
                topMem: topMem,
                topDisk: topDisk,
                fullDetail: plan.fullDetail
            ))
        }
    }
}

// MARK: - SystemMonitor Coordinator

@MainActor
public final class SystemMonitor: ObservableObject {
    @Published public private(set) var snapshot = SystemSnapshot()
    @Published public private(set) var cpuUserHistory = HistorySeries<Double>(capacity: 52)
    @Published public private(set) var cpuSystemHistory = HistorySeries<Double>(capacity: 52)
    @Published public private(set) var gpuHistory = HistorySeries<Double>(capacity: 52)
    @Published public private(set) var diskReadHistory = HistorySeries<Double>(capacity: 52)
    @Published public private(set) var diskWriteHistory = HistorySeries<Double>(capacity: 52)

    public let settings: MonitorSettings
    public var onMenuBarUpdate: ((SystemSnapshot) -> Void)?

    private var bgUserHistory = HistorySeries<Double>(capacity: 52)
    private var bgSysHistory = HistorySeries<Double>(capacity: 52)
    private var bgGPUHistory = HistorySeries<Double>(capacity: 52)
    private var bgDiskReadHistory = HistorySeries<Double>(capacity: 52)
    private var bgDiskWriteHistory = HistorySeries<Double>(capacity: 52)
    private var peakDiskRead: Double = 0
    private var peakDiskWrite: Double = 0
    private var latestSnapshot = SystemSnapshot()

    public var isDetailVisible: Bool = false {
        didSet {
            guard isDetailVisible != oldValue else { return }
            updateTimerSchedule()
            if isDetailVisible {
                syncToPublished(latestSnapshot)
                sampleOnce(forceFull: true)
            }
        }
    }

    private var isSystemAsleep: Bool = false
    private let timerQueue = DispatchQueue(label: "com.statusscreen.timer", qos: .background)
    private let sampler = BackgroundTelemetrySampler()
    private var timer: DispatchSourceTimer?
    private var workspaceObservers: [NSObjectProtocol] = []
    private var powerModeObserver: NSObjectProtocol?

    public init(settings: MonitorSettings? = nil) {
        self.settings = settings ?? MonitorSettings()
        self.settings.onIntervalChanged = { [weak self] in
            Task { @MainActor in
                self?.updateTimerSchedule()
            }
        }
        setupPowerAndSleepObservers()
    }

    deinit {
        for obs in workspaceObservers {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        if let pObs = powerModeObserver {
            NotificationCenter.default.removeObserver(pObs)
        }
    }

    private func setupPowerAndSleepObservers() {
        let wsCenter = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification] {
            let obs = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemAsleep = true
                    self?.timer?.cancel()
                    self?.timer = nil
                }
            }
            workspaceObservers.append(obs)
        }

        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification] {
            let obs = wsCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in
                    self?.isSystemAsleep = false
                    self?.updateTimerSchedule()
                    self?.sampleOnce(forceFull: self?.isDetailVisible ?? false)
                }
            }
            workspaceObservers.append(obs)
        }

        powerModeObserver = NotificationCenter.default.addObserver(
            forName: NSNotification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.updateTimerSchedule()
            }
        }
    }

    public func start() {
        updateTimerSchedule()
        sampleOnce(forceFull: true)
    }

    public func stop() {
        timer?.cancel()
        timer = nil
    }

    private func isOnBatteryPower() -> Bool {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue() else { return false }
        let type = IOPSGetProvidingPowerSourceType(blob)?.takeUnretainedValue() as String?
        return type == kIOPSBatteryPowerValue
    }

    public var effectiveRefreshInterval: Double {
        let base = max(1.0, min(10.0, settings.refreshInterval))
        if isDetailVisible {
            return min(base, 1.1)
        }
        let macLowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        let onBattery = settings.batteryPowerSaver && isOnBatteryPower()
        if macLowPower || onBattery {
            return max(3.0, base * 2.0)
        }
        return base
    }

    private func updateTimerSchedule() {
        timer?.cancel()
        timer = nil
        guard !isSystemAsleep else { return }

        let interval = effectiveRefreshInterval
        let leewayMs = isDetailVisible ? 150 : 400
        let t = DispatchSource.makeTimerSource(queue: timerQueue)
        t.schedule(deadline: .now() + interval, repeating: interval, leeway: .milliseconds(leewayMs))
        t.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.triggerScheduledSample()
            }
        }
        t.resume()
        self.timer = t
    }

    private func makeSamplingPlan(forceFull: Bool) -> SamplingPlan {
        let full = forceFull || isDetailVisible
        return SamplingPlan(
            fullDetail: full,
            needCPU: full || settings.showCPU,
            needGPU: full || settings.showGPU,
            needTemp: full || settings.showTemperature,
            needMemory: full || settings.showMemory,
            needDiskFull: full && settings.showDiskTab,
            needDiskQuick: (!full || !settings.showDiskTab) && settings.showDisk
        )
    }

    private func triggerScheduledSample() {
        guard !isSystemAsleep else { return }
        sampleOnce(forceFull: false)
    }

    public func sampleOnce(forceFull: Bool = false) {
        let plan = makeSamplingPlan(forceFull: forceFull)
        sampler.run(plan: plan) { [weak self] result in
            Task { @MainActor [weak self] in
                self?.applySamplingResult(result)
            }
        }
    }

    private func applySamplingResult(_ result: SamplingResult) {
        var snap = self.latestSnapshot
        snap.timestamp = Date()
        if let cpu = result.cpu { snap.cpu = cpu }
        if let gpu = result.gpu { snap.gpu = gpu }
        if let mem = result.mem { snap.memory = mem }
        if var disk = result.disk {
            if disk.readBytesPerSec > peakDiskRead { peakDiskRead = disk.readBytesPerSec }
            if disk.writeBytesPerSec > peakDiskWrite { peakDiskWrite = disk.writeBytesPerSec }
            disk.peakReadBytesPerSec = peakDiskRead
            disk.peakWriteBytesPerSec = peakDiskWrite
            snap.disk = disk
            if result.fullDetail {
                self.bgDiskReadHistory.append(disk.readBytesPerSec)
                self.bgDiskWriteHistory.append(disk.writeBytesPerSec)
            }
        }
        if let thermal = result.thermal { snap.thermal = thermal }
        if let topCPU = result.topCPU { snap.topCPUProcesses = topCPU }
        if let topMem = result.topMem { snap.topMemoryProcesses = topMem }
        if let topDisk = result.topDisk { snap.topDiskProcesses = topDisk }

        self.latestSnapshot = snap
        if let cpu = result.cpu {
            self.bgUserHistory.append(cpu.userPercent)
            self.bgSysHistory.append(cpu.systemPercent)
        }
        if let gpu = result.gpu {
            self.bgGPUHistory.append(gpu.deviceUtilization)
        }

        self.onMenuBarUpdate?(snap)

        if self.isDetailVisible || result.fullDetail {
            self.syncToPublished(snap)
        }
    }

    private func syncToPublished(_ snap: SystemSnapshot) {
        self.snapshot = snap
        self.cpuUserHistory = self.bgUserHistory
        self.cpuSystemHistory = self.bgSysHistory
        self.gpuHistory = self.bgGPUHistory
        self.diskReadHistory = self.bgDiskReadHistory
        self.diskWriteHistory = self.bgDiskWriteHistory

        let pids = snap.topCPUProcesses.prefix(5).map(\.id)
            + snap.topMemoryProcesses.prefix(8).map(\.id)
            + snap.topDiskProcesses.prefix(6).map(\.id)
        if !pids.isEmpty {
            ProcessIconCache.shared.prewarm(pids: pids)
        }
    }
}
