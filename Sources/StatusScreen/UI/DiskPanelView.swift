import SwiftUI

struct DiskPanelView: View {
    @ObservedObject var monitor: SystemMonitor

    private var disk: DiskMetrics { monitor.snapshot.disk }

    var body: some View {
        VStack(spacing: 9) {
            // 1. Volumes Card (exact iStat Menus 7 top Disks card: ring % + Macintosh HD + available GB!)
            IStatSectionBox(paddingV: 11) {
                if disk.volumes.isEmpty {
                    Text("Macintosh HD")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(IStatTheme.textPrimary)
                } else {
                    VStack(spacing: 9) {
                        ForEach(disk.volumes.prefix(3)) { vol in
                            let ringColor: NSColor = vol.usedPercent >= 92
                                ? IStatTheme.redNS
                                : (vol.usedPercent >= 82 ? IStatTheme.amberNS : IStatTheme.cyanNS)
                            HStack(spacing: 11) {
                                IStatRingGauge(
                                    fraction: vol.usedPercent / 100.0,
                                    color: ringColor,
                                    lineWidth: 3.4,
                                    size: 34,
                                    primaryText: String(format: "%.0f", vol.usedPercent),
                                    primaryFontSize: 11
                                )

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(vol.name)
                                        .font(.system(size: 12.5, weight: .semibold))
                                        .foregroundStyle(IStatTheme.textPrimary)
                                        .lineLimit(1)
                                    Text("\(UnitFormatter.bytes(vol.availableBytes, decimals: 1)) \(L10n.diskAvailableSuffix)")
                                        .font(.system(size: 11, design: .rounded))
                                        .monospacedDigit()
                                        .foregroundStyle(IStatTheme.textSecondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 4) {
                                    Circle()
                                        .fill(disk.readBytesPerSec > 1024 ? IStatTheme.cyan : Color.white.opacity(0.18))
                                        .frame(width: 6, height: 6)
                                    Circle()
                                        .fill(disk.writeBytesPerSec > 1024 ? IStatTheme.red : Color.white.opacity(0.18))
                                        .frame(width: 6, height: 6)
                                }
                            }
                        }
                    }
                }
            }

            // 2. Bipolar Disk Activity Card (exact iStat Menus 7 Read UP / Write DOWN bar chart!)
            IStatSectionBox(paddingV: 12) {
                HStack(alignment: .top) {
                    VStack(spacing: 3) {
                        Text(UnitFormatter.speed(disk.readBytesPerSec))
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                        HStack(spacing: 5) {
                            Circle().fill(IStatTheme.cyan).frame(width: 7, height: 7)
                            Text(L10n.diskRead)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(IStatTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(spacing: 3) {
                        Text(UnitFormatter.speed(disk.writeBytesPerSec))
                            .font(.system(size: 17, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                        HStack(spacing: 5) {
                            Circle().fill(IStatTheme.red).frame(width: 7, height: 7)
                            Text(L10n.diskWrite)
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(IStatTheme.textSecondary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }

                IStatBipolarBarGraph(
                    topSeries: monitor.diskReadHistory.values,
                    bottomSeries: monitor.diskWriteHistory.values,
                    barCount: 44,
                    height: 82
                )
                .padding(.vertical, 2)

                HStack {
                    Text("\(L10n.diskRead) \(UnitFormatter.speed(disk.peakReadBytesPerSec))")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text("\(L10n.diskWrite) \(UnitFormatter.speed(disk.peakWriteBytesPerSec))")
                        .font(.system(size: 10.5, weight: .medium, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(IStatTheme.textSecondary)
                }
            }

            // 3. Disk Processes Card (exact iStat Menus 7 PROCESSES | R | W table!)
            IStatSectionBox {
                HStack(spacing: 6) {
                    Text(L10n.processesHeader)
                        .font(.system(size: 10.5, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(IStatTheme.textSecondary)
                    Spacer()
                    Text("R")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(IStatTheme.cyan.opacity(0.9))
                        .frame(width: 44, alignment: .trailing)
                    Text("W")
                        .font(.system(size: 10, weight: .semibold, design: .rounded))
                        .foregroundStyle(IStatTheme.red.opacity(0.9))
                        .frame(width: 44, alignment: .trailing)
                }

                if monitor.snapshot.topDiskProcesses.isEmpty {
                    Text(L10n.diskNoActivity)
                        .font(.system(size: 11))
                        .foregroundStyle(IStatTheme.textSecondary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 4) {
                        ForEach(monitor.snapshot.topDiskProcesses.prefix(6)) { proc in
                            DiskProcessRow(proc: proc)
                        }
                    }
                }
            }

            // 4. Primary Volume Total Breakdown Footer
            if let root = disk.volumes.first {
                IStatSectionBox(paddingV: 9) {
                    HStack {
                        Text(L10n.diskTotalCapacity)
                            .font(.system(size: 11))
                            .foregroundStyle(IStatTheme.textSecondary)
                        Spacer()
                        Text("\(UnitFormatter.bytes(root.usedBytes, decimals: 1)) / \(UnitFormatter.bytes(root.totalBytes, decimals: 0))")
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                    }
                }
            }
        }
    }
}

private struct DiskProcessRow: View {
    let proc: ProcessMetric
    @ObservedObject private var iconCache = ProcessIconCache.shared

    var body: some View {
        let _ = iconCache.revision
        HStack(spacing: 6) {
            Image(nsImage: iconCache.icon(for: proc.id))
                .resizable()
                .interpolation(.high)
                .frame(width: 16, height: 16)
                .clipShape(RoundedRectangle(cornerRadius: 3.5, style: .continuous))

            Text(proc.name)
                .font(.system(size: 11.5, weight: .regular))
                .foregroundStyle(IStatTheme.textPrimary.opacity(0.92))
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: 4)

            Text(UnitFormatter.compactSpeed(proc.diskReadBytesPerSec))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(proc.diskReadBytesPerSec >= 512 ? IStatTheme.textPrimary : IStatTheme.textMuted)
                .frame(width: 44, alignment: .trailing)

            Text(UnitFormatter.compactSpeed(proc.diskWriteBytesPerSec))
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(proc.diskWriteBytesPerSec >= 512 ? IStatTheme.textPrimary : IStatTheme.textMuted)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.025))
        )
    }
}
