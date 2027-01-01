import SwiftUI

struct SettingsView: View {
    @ObservedObject var settings: MonitorSettings
    @ObservedObject var monitor: SystemMonitor
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(L10n.settingsTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(IStatTheme.textPrimary)
                Spacer()
                Button(L10n.settingsDone, action: onClose)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            IStatSectionBox {
                Text(L10n.settingsMenuBarSection)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(IStatTheme.textSecondary)

                VStack(spacing: 7) {
                    Toggle(L10n.settingsShowCPU, isOn: $settings.showCPU)
                    Toggle(L10n.settingsShowGPU, isOn: $settings.showGPU)
                    Toggle(L10n.settingsShowMem, isOn: $settings.showMemory)
                    Toggle(L10n.settingsShowTemp, isOn: $settings.showTemperature)
                    Toggle(L10n.settingsShowDisk, isOn: $settings.showDisk)
                }
                .toggleStyle(.switch)
                .controlSize(.small)
                .font(.system(size: 11.5))
                .foregroundStyle(IStatTheme.textPrimary)
            }

            IStatSectionBox {
                Text(L10n.settingsPowerSection)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(IStatTheme.textSecondary)

                HStack {
                    Text(L10n.settingsRefreshRate)
                        .font(.system(size: 11.5))
                        .foregroundStyle(IStatTheme.textPrimary)
                    Spacer()
                    Picker("", selection: $settings.refreshInterval) {
                        ForEach([1.0, 1.5, 2.0, 3.0, 5.0], id: \.self) { sec in
                            Text(L10n.intervalOption(sec)).tag(sec)
                        }
                    }
                    .pickerStyle(.menu)
                    .controlSize(.small)
                    .frame(width: 132)
                }

                Toggle(L10n.settingsBatterySaver, isOn: $settings.batteryPowerSaver)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11.5))
                    .foregroundStyle(IStatTheme.textPrimary)

                Text(L10n.settingsLowPowerNote)
                    .font(.system(size: 10))
                    .foregroundStyle(IStatTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            IStatSectionBox {
                HStack {
                    Text(L10n.settingsTempUnit)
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

                Toggle(L10n.settingsShowDiskTab, isOn: $settings.showDiskTab)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                    .font(.system(size: 11.5))
                    .foregroundStyle(IStatTheme.textPrimary)

                Toggle(L10n.settingsLaunchAtLogin, isOn: $settings.launchAtLogin)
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
                Button(L10n.settingsQuit) {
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
