import SwiftUI

struct CPUGPUPanelView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var settings: MonitorSettings

    private var cpu: CPUMetrics { monitor.snapshot.cpu }
    private var gpu: GPUMetrics { monitor.snapshot.gpu }
    private var thermal: ThermalMetrics { monitor.snapshot.thermal }

    var body: some View {
        VStack(spacing: 9) {
            // 1. CPU Discrete Bar Graph Card
            IStatSectionBox {
                HStack(alignment: .firstTextBaseline) {
                    Text("CPU")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    HStack(spacing: 7) {
                        Text(String(format: "%.0f%%", cpu.totalPercent))
                            .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)

                        if thermal.cpuMaxCelsius > 1 {
                            Text(UnitFormatter.temperature(thermal.cpuMaxCelsius, useFahrenheit: settings.useFahrenheit))
                                .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(IStatTheme.temperatureColor(thermal.cpuMaxCelsius))
                        }
                    }
                }

                IStatVerticalBarGraph(
                    userSeries: monitor.cpuUserHistory.values,
                    systemSeries: monitor.cpuSystemHistory.values,
                    barCount: 44,
                    height: 68
                )

                HStack(spacing: 14) {
                    HStack(spacing: 5) {
                        Circle().fill(IStatTheme.cyan).frame(width: 7, height: 7)
                        Text("User")
                            .font(.system(size: 11.5))
                            .foregroundStyle(IStatTheme.textPrimary.opacity(0.88))
                        Spacer()
                        Text(String(format: "%.0f%%", cpu.userPercent))
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                    HStack(spacing: 5) {
                        Circle().fill(IStatTheme.red).frame(width: 7, height: 7)
                        Text("System")
                            .font(.system(size: 11.5))
                            .foregroundStyle(IStatTheme.textPrimary.opacity(0.88))
                        Spacer()
                        Text(String(format: "%.0f%%", cpu.systemPercent))
                            .font(.system(size: 11.5, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                }
            }

            // 2. Per-Core Single-Row GPU Liquid Rings Card
            if !cpu.cores.isEmpty {
                IStatSectionBox(paddingV: 10) {
                    let orderedCores = cpu.cores.sorted { a, b in
                        if a.kind != b.kind { return a.kind == .efficiency }
                        return a.id < b.id
                    }
                    let ringSize: CGFloat = orderedCores.count <= 10 ? 22 : (orderedCores.count <= 12 ? 19 : 16)
                    let strokeW: CGFloat = orderedCores.count <= 10 ? 3.2 : 2.8

                    HStack(spacing: 0) {
                        ForEach(Array(orderedCores.enumerated()), id: \.element.id) { idx, core in
                            let isEff = core.kind == .efficiency
                            IStatRingGauge(
                                fraction: core.totalPercent / 100.0,
                                color: isEff ? IStatTheme.pinkNS : IStatTheme.cyanNS,
                                lineWidth: strokeW,
                                size: ringSize
                            )
                            .help("\(core.label): \(String(format: "%.0f%%", core.totalPercent))")
                            if idx < orderedCores.count - 1 {
                                Spacer(minLength: 2)
                            }
                        }
                    }
                    .padding(.vertical, 1)

                    VStack(spacing: 3.5) {
                        if cpu.efficiencyCores > 0 {
                            IStatLegendRow(
                                color: IStatTheme.pink,
                                label: "Efficiency Cores (\(cpu.efficiencyCores))",
                                value: String(format: "%.0f%%", cpu.efficiencyAvgPercent)
                            )
                        }
                        if cpu.performanceCores > 0 {
                            let perfLabel = cpu.perfLevel0Name.lowercased().hasPrefix("super")
                                ? "Super Cores (\(cpu.performanceCores))"
                                : "Performance Cores (\(cpu.performanceCores))"
                            IStatLegendRow(
                                color: IStatTheme.cyan,
                                label: perfLabel,
                                value: String(format: "%.0f%%", cpu.performanceAvgPercent)
                            )
                        }
                    }
                }
            }

            // 3. GPU 4-Ring GPU Liquid Gauges Card
            IStatSectionBox {
                HStack(alignment: .firstTextBaseline) {
                    Text("GPU")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(0.4)
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text("\(gpu.modelName)\(gpu.coreCount > 0 ? " · \(gpu.coreCount) 核" : "")")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(IStatTheme.textSecondary)
                }

                let gpuTemp = thermal.gpuMaxCelsius > 1 ? thermal.gpuMaxCelsius : thermal.gpuAvgCelsius
                HStack(spacing: 6) {
                    IStatRingGauge(
                        fraction: gpu.deviceUtilization / 100.0,
                        color: IStatTheme.violetNS,
                        lineWidth: 4.8,
                        size: 62,
                        primaryText: String(format: "%.0f%%", gpu.deviceUtilization),
                        secondaryText: "GPU",
                        primaryFontSize: 15,
                        secondaryFontSize: 8.5
                    )
                    Spacer(minLength: 0)
                    IStatRingGauge(
                        fraction: gpu.memoryPercent / 100.0,
                        color: IStatTheme.cyanNS,
                        lineWidth: 4.8,
                        size: 62,
                        primaryText: String(format: "%.0f%%", gpu.memoryPercent),
                        secondaryText: "MEM",
                        primaryFontSize: 15,
                        secondaryFontSize: 8.5
                    )
                    Spacer(minLength: 0)
                    IStatRingGauge(
                        fraction: max(0, min(1, (gpuTemp - 15.0) / 85.0)),
                        color: IStatTheme.temperatureNSColor(gpuTemp),
                        lineWidth: 4.8,
                        size: 62,
                        primaryText: UnitFormatter.temperature(gpuTemp, useFahrenheit: settings.useFahrenheit),
                        secondaryText: "TMP",
                        primaryFontSize: 15,
                        secondaryFontSize: 8.5
                    )
                    Spacer(minLength: 0)
                    IStatRingGauge(
                        fraction: gpu.rendererUtilization / 100.0,
                        color: IStatTheme.pinkNS,
                        lineWidth: 4.8,
                        size: 62,
                        primaryText: String(format: "%.0f%%", gpu.rendererUtilization),
                        secondaryText: "REN",
                        primaryFontSize: 15,
                        secondaryFontSize: 8.5
                    )
                }
                .padding(.vertical, 2)

                HStack {
                    Text("显存占用 \(UnitFormatter.bytes(gpu.inUseMemoryBytes, decimals: 1))")
                        .font(.system(size: 10.5, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text("已分配 \(UnitFormatter.bytes(gpu.allocatedMemoryBytes, decimals: 1))")
                        .font(.system(size: 10.5, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(IStatTheme.textSecondary)
                }
            }

            // 4. Top CPU Processes
            IStatSectionBox {
                HStack {
                    Text("PROCESSES")
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text("CPU")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(IStatTheme.textMuted)
                }

                if monitor.snapshot.topCPUProcesses.isEmpty {
                    Text("正在采集进程…")
                        .font(.system(size: 11))
                        .foregroundStyle(IStatTheme.textSecondary)
                } else {
                    VStack(spacing: 4) {
                        ForEach(monitor.snapshot.topCPUProcesses.prefix(5)) { proc in
                            IStatProcessRow(
                                proc: proc,
                                trailingValue: String(format: "%.1f%%", proc.cpuPercent),
                                valueColor: proc.cpuPercent >= 50 ? IStatTheme.amber : IStatTheme.textPrimary
                            )
                        }
                    }
                }
            }

            // 5. Compact Load Average & Uptime
            IStatSectionBox(paddingV: 9) {
                HStack {
                    Text("平均负载")
                        .font(.system(size: 11))
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text(String(format: "%.2f, %.2f, %.2f", cpu.loadAverages.0, cpu.loadAverages.1, cpu.loadAverages.2))
                        .font(.system(size: 11, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(IStatTheme.textPrimary)
                }
                HStack {
                    Text("运行时间")
                        .font(.system(size: 11))
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text(UnitFormatter.uptime(cpu.uptimeSeconds))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(IStatTheme.textPrimary)
                }
            }
        }
    }
}
