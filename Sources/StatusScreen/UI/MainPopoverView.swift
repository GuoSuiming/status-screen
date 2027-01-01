import SwiftUI

enum DashboardTab: Int, CaseIterable, Identifiable {
    case cpuGpu = 0
    case memory = 1
    case disks = 2

    var id: Int { rawValue }

    var title: String {
        switch self {
        case .cpuGpu: return L10n.tabCPUGPU
        case .memory: return L10n.tabMemory
        case .disks: return L10n.tabDisks
        }
    }
}

@MainActor
final class DashboardUIState: ObservableObject {
    @Published var selectedTab: DashboardTab = .cpuGpu
    @Published var showingSettings: Bool = false
}

struct MainPopoverView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var settings: MonitorSettings
    @ObservedObject var uiState: DashboardUIState
    let isPinnedWindow: Bool
    let onTogglePin: () -> Void
    let onQuit: () -> Void

    @Namespace private var tabPillNamespace

    private var visibleTabs: [DashboardTab] {
        settings.showDiskTab ? [.cpuGpu, .memory, .disks] : [.cpuGpu, .memory]
    }

    private func slideOffset(for tab: DashboardTab) -> CGFloat {
        if uiState.showingSettings { return 0 }
        let delta = tab.rawValue - uiState.selectedTab.rawValue
        return CGFloat(delta) * 14.0
    }

    var body: some View {
        VStack(spacing: 0) {
            // Apple-Style Sliding Segmented Header (CPU & GPU | Memory | [Disks])
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(visibleTabs) { tab in
                        let isSelected = !uiState.showingSettings && uiState.selectedTab == tab
                        Button {
                            withAnimation(IStatTheme.tabSpring) {
                                uiState.showingSettings = false
                                uiState.selectedTab = tab
                            }
                        } label: {
                            Text(tab.title)
                                .font(.system(size: 11.2, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? IStatTheme.textPrimary : IStatTheme.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5.5)
                                .background {
                                    if isSelected {
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .fill(Color.white.opacity(0.14))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 0.6)
                                            )
                                            .matchedGeometryEffect(id: "activeTabPill", in: tabPillNamespace)
                                    }
                                }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white.opacity(0.055))
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.08), lineWidth: 0.6)
                        )
                )

                Spacer(minLength: 4)

                Button(action: onTogglePin) {
                    Image(systemName: isPinnedWindow ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isPinnedWindow ? IStatTheme.cyan : IStatTheme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(isPinnedWindow ? 0.14 : 0.06)))
                }
                .buttonStyle(.plain)
                .help(isPinnedWindow ? L10n.pinHelpUnpin : L10n.pinHelpPin)

                Button {
                    withAnimation(IStatTheme.tabSpring) {
                        uiState.showingSettings.toggle()
                    }
                } label: {
                    Image(systemName: uiState.showingSettings ? "xmark" : "gearshape.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(uiState.showingSettings ? IStatTheme.cyan : IStatTheme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(uiState.showingSettings ? 0.14 : 0.06)))
                }
                .buttonStyle(.plain)
                .help(L10n.settingsHelp)
            }
            .padding(.horizontal, 11)
            .padding(.top, 11)
            .padding(.bottom, 9)

            // Pre-warmed ZStack: ZERO view teardown/rebuilding across all 3 tabs!
            ZStack {
                ScrollView(.vertical, showsIndicators: false) {
                    CPUGPUPanelView(monitor: monitor, settings: settings)
                        .padding(.horizontal, 11)
                        .padding(.bottom, 11)
                }
                .opacity(!uiState.showingSettings && uiState.selectedTab == .cpuGpu ? 1 : 0)
                .offset(x: slideOffset(for: .cpuGpu))
                .allowsHitTesting(!uiState.showingSettings && uiState.selectedTab == .cpuGpu)

                ScrollView(.vertical, showsIndicators: false) {
                    MemoryPanelView(monitor: monitor)
                        .padding(.horizontal, 11)
                        .padding(.bottom, 11)
                }
                .opacity(!uiState.showingSettings && uiState.selectedTab == .memory ? 1 : 0)
                .offset(x: slideOffset(for: .memory))
                .allowsHitTesting(!uiState.showingSettings && uiState.selectedTab == .memory)

                if settings.showDiskTab {
                    ScrollView(.vertical, showsIndicators: false) {
                        DiskPanelView(monitor: monitor)
                            .padding(.horizontal, 11)
                            .padding(.bottom, 11)
                    }
                    .opacity(!uiState.showingSettings && uiState.selectedTab == .disks ? 1 : 0)
                    .offset(x: slideOffset(for: .disks))
                    .allowsHitTesting(!uiState.showingSettings && uiState.selectedTab == .disks)
                }

                if uiState.showingSettings {
                    ScrollView(.vertical, showsIndicators: false) {
                        SettingsView(settings: settings, monitor: monitor) {
                            withAnimation(IStatTheme.tabSpring) {
                                uiState.showingSettings = false
                            }
                        }
                        .padding(.horizontal, 11)
                        .padding(.bottom, 11)
                    }
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
                }
            }
            .animation(IStatTheme.tabSpring, value: uiState.selectedTab)
            .animation(IStatTheme.tabSpring, value: uiState.showingSettings)
        }
        .onChange(of: settings.showDiskTab) { _, enabled in
            if !enabled && uiState.selectedTab == .disks {
                uiState.selectedTab = .cpuGpu
            }
        }
        .frame(width: 324, height: 560)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                IStatTheme.windowTint.opacity(0.76)
            }
        }
        .preferredColorScheme(.dark)
    }
}
