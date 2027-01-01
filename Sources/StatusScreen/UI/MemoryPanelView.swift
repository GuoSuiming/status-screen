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
                        secondaryText: L10n.pressureLabel,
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
                        secondaryText: L10n.memoryLabel
                    )
                    Spacer(minLength: 0)
                }
            }

            // 2. Memory Breakdown Table
            IStatSectionBox {
                VStack(spacing: 6) {
                    IStatLegendRow(color: IStatTheme.cyan, label: L10n.memApp, value: UnitFormatter.bytes(mem.appBytes, decimals: 1))
                    IStatLegendRow(color: IStatTheme.red, label: L10n.memWired, value: UnitFormatter.bytes(mem.wiredBytes, decimals: 1))
                    IStatLegendRow(color: IStatTheme.pink, label: L10n.memCompressed, value: UnitFormatter.bytes(mem.compressedBytes, decimals: 1))
                    IStatLegendRow(color: IStatTheme.gray, label: L10n.memFree, value: UnitFormatter.bytes(mem.freeBytes, decimals: 1))
                }

                Divider()
                    .overlay(IStatTheme.divider)
                    .padding(.vertical, 1)

                VStack(spacing: 5) {
                    HStack {
                        Text(L10n.memUsedTotal)
                            .font(.system(size: 11))
                            .foregroundStyle(IStatTheme.textSecondary)
                        Spacer()
                        Text("\(UnitFormatter.bytes(mem.usedBytes, decimals: 1)) / \(UnitFormatter.bytes(mem.totalBytes, decimals: 0))")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                    HStack {
                        Text(L10n.memCached)
                            .font(.system(size: 11))
                            .foregroundStyle(IStatTheme.textSecondary)
                        Spacer()
                        Text(UnitFormatter.bytes(mem.cachedBytes, decimals: 1))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                    HStack {
                        Text(L10n.memSwap)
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
                    Text(L10n.processesHeader)
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text(L10n.memoryLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(IStatTheme.textMuted)
                }

                if monitor.snapshot.topMemoryProcesses.isEmpty {
                    Text(L10n.samplingProcesses)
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
