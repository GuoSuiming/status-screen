import SwiftUI

struct MemoryPanelView: View {
    @ObservedObject var monitor: SystemMonitor

    private var mem: MemoryMetrics { monitor.snapshot.memory }

    var body: some View {
        VStack(spacing: 9) {
            // 1. Dual Large GPU-Animated U-Tube Liquid Circular Gauges
            IStatSectionBox(paddingV: 15) {
                let total = max(1.0, Double(mem.totalBytes))
                let appF = Double(mem.appBytes) / total
                let wiredF = Double(mem.wiredBytes) / total
                let compF = Double(mem.compressedBytes) / total

                HStack(spacing: 18) {
                    Spacer(minLength: 0)
                    IStatRingGauge(
                        fraction: mem.pressurePercent / 100.0,
                        color: IStatTheme.pressureNSColor(mem.pressure, percent: mem.pressurePercent),
                        lineWidth: 7.5,
                        size: 114,
                        primaryText: String(format: "%.0f%%", mem.pressurePercent),
                        secondaryText: "PRESSURE",
                        primaryFontSize: 26,
                        secondaryFontSize: 9.5
                    )

                    IStatMultiRingGauge(
                        appFraction: appF,
                        wiredFraction: wiredF,
                        compressedFraction: compF,
                        lineWidth: 7.5,
                        size: 114,
                        primaryText: String(format: "%.0f%%", mem.usedPercent),
                        secondaryText: "MEMORY"
                    )
                    Spacer(minLength: 0)
                }
            }

            // 2. Memory Breakdown Table
            IStatSectionBox {
                VStack(spacing: 6) {
                    IStatLegendRow(color: IStatTheme.cyan, label: "App", value: UnitFormatter.bytes(mem.appBytes, decimals: 1))
                    IStatLegendRow(color: IStatTheme.red, label: "Wired", value: UnitFormatter.bytes(mem.wiredBytes, decimals: 1))
                    IStatLegendRow(color: IStatTheme.pink, label: "Compressed", value: UnitFormatter.bytes(mem.compressedBytes, decimals: 1))
                    IStatLegendRow(color: IStatTheme.gray, label: "Free", value: UnitFormatter.bytes(mem.freeBytes, decimals: 1))
                }

                Divider()
                    .overlay(IStatTheme.divider)
                    .padding(.vertical, 1)

                VStack(spacing: 5) {
                    HStack {
                        Text("已使用 / 总内存")
                            .font(.system(size: 11))
                            .foregroundStyle(IStatTheme.textSecondary)
                        Spacer()
                        Text("\(UnitFormatter.bytes(mem.usedBytes, decimals: 1)) / \(UnitFormatter.bytes(mem.totalBytes, decimals: 0))")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                    HStack {
                        Text("缓存文件 (Cached)")
                            .font(.system(size: 11))
                            .foregroundStyle(IStatTheme.textSecondary)
                        Spacer()
                        Text(UnitFormatter.bytes(mem.cachedBytes, decimals: 1))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                    HStack {
                        Text("交换空间 (Swap)")
                            .font(.system(size: 11))
                            .foregroundStyle(IStatTheme.textSecondary)
                        Spacer()
                        Text("\(UnitFormatter.bytes(mem.swapUsedBytes, decimals: 1)) / \(UnitFormatter.bytes(mem.swapTotalBytes, decimals: 1))")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(mem.swapUsedBytes > 2_000_000_000 ? IStatTheme.amber : IStatTheme.textPrimary)
                    }
                }
            }

            // 3. Top Memory Processes
            IStatSectionBox {
                HStack {
                    Text("PROCESSES")
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text("MEMORY")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(IStatTheme.textMuted)
                }

                if monitor.snapshot.topMemoryProcesses.isEmpty {
                    Text("正在采集进程…")
                        .font(.system(size: 11))
                        .foregroundStyle(IStatTheme.textSecondary)
                } else {
                    VStack(spacing: 4) {
                        ForEach(monitor.snapshot.topMemoryProcesses.prefix(8)) { proc in
                            IStatProcessRow(
                                proc: proc,
                                trailingValue: UnitFormatter.bytes(proc.memoryBytes, decimals: 1),
                                valueColor: IStatTheme.textPrimary
                            )
                        }
                    }
                }
            }
        }
    }
}
