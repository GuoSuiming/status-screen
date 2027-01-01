import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: MonitorSettings
    @ObservedObject var monitor: SystemMonitor
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("设置")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(IStatTheme.textPrimary)
                Spacer()
                Button("完成", action: onClose)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            IStatSectionBox {
                Text("菜单栏显示项")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(IStatTheme.textSecondary)

                VStack(spacing: 7) {
                    Toggle("CPU 占用百分比", isOn: $settings.showCPU)
                    Toggle("GPU 占用百分比", isOn: $settings.showGPU)
                    Toggle("内存占用百分比", isOn: $settings.showMemory)
                    Toggle("核心温度 (°C)", isOn: $settings.showTemperature)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 11.5))
                .foregroundStyle(IStatTheme.textPrimary)
            }

            IStatSectionBox {
                Text("低功耗与采样")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(IStatTheme.textSecondary)

                HStack {
                    Text("刷新频率")
                        .font(.system(size: 11.5))
                        .foregroundStyle(IStatTheme.textPrimary)
                    Spacer()
                    Picker("", selection: $settings.refreshInterval) {
                        Text("1.0 秒").tag(1.0)
                        Text("1.5 秒").tag(1.5)
                        Text("2.0 秒 (推荐)").tag(2.0)
                        Text("3.0 秒").tag(3.0)
                        Text("5.0 秒 (极省电)").tag(5.0)
                    }
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 124)
                }

                Toggle("电池 / 低电量自动降频", isOn: $settings.batteryPowerSaver)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11.5))
                    .foregroundStyle(IStatTheme.textPrimary)

                Text("收起弹窗时跳过进程扫描、仅读取极少 SMC 核心温度键并调度至能效核；息屏自动暂停。")
                    .font(.system(size: 10))
                    .foregroundStyle(IStatTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            IStatSectionBox {
                HStack {
                    Text("温度单位")
                        .font(.system(size: 11.5))
                        .foregroundStyle(IStatTheme.textPrimary)
                    Spacer()
                    Picker("", selection: $settings.useFahrenheit) {
                        Text("°C").tag(false)
                        Text("°F").tag(true)
                    }
                    .pickerStyle(.segmented)
                    .controlSize(.small)
                    .frame(width: 100)
                }

                Toggle("登录 macOS 时自动启动", isOn: $settings.launchAtLogin)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11.5))
                    .foregroundStyle(IStatTheme.textPrimary)
            }

            HStack {
                Text("\(monitor.snapshot.cpu.chipName) · StatusScreen")
                    .font(.system(size: 10))
                    .foregroundStyle(IStatTheme.textMuted)
                Spacer()
                Button("退出应用") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(IStatTheme.red)
            }
            .padding(.top, 2)
        }
    }
}
