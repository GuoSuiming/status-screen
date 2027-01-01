import SwiftUI

enum DashboardTab: String, CaseIterable, Identifiable {
    case cpuGpu = "CPU & GPU"
    case memory = "内存"

    var id: String { rawValue }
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

    var body: some View {
        VStack(spacing: 0) {
            // Apple-Style Sliding Segmented Header
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(DashboardTab.allCases) { tab in
                        let isSelected = !uiState.showingSettings && uiState.selectedTab == tab
                        Button {
                            withAnimation(IStatTheme.tabSpring) {
                                uiState.showingSettings = false
                                uiState.selectedTab = tab
                            }
                        } label: {
                            Text(tab.rawValue)
                                .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                                .foregroundStyle(isSelected ? IStatTheme.textPrimary : IStatTheme.textSecondary)
                                .padding(.horizontal, 13)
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

                Spacer()

                Button(action: onTogglePin) {
                    Image(systemName: isPinnedWindow ? "pin.fill" : "pin")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isPinnedWindow ? IStatTheme.cyan : IStatTheme.textSecondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(Color.white.opacity(isPinnedWindow ? 0.14 : 0.06)))
                }
                .buttonStyle(.plain)
                .help(isPinnedWindow ? "收回到菜单栏弹窗" : "固定为置顶悬浮窗")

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
                .help("偏好设置")
            }
            .padding(.horizontal, 11)
            .padding(.top, 11)
            .padding(.bottom, 9)

            // Pre-warmed ZStack: ZERO view teardown/rebuilding when switching CPU & GPU <-> Memory!
            ZStack {
                ScrollView(.vertical, showsIndicators: false) {
                    CPUGPUPanelView(monitor: monitor, settings: settings)
                        .padding(.horizontal, 11)
                        .padding(.bottom, 11)
                }
                .opacity(!uiState.showingSettings && uiState.selectedTab == .cpuGpu ? 1 : 0)
                .offset(x: !uiState.showingSettings && uiState.selectedTab == .cpuGpu ? 0 : -14)
                .allowsHitTesting(!uiState.showingSettings && uiState.selectedTab == .cpuGpu)

                ScrollView(.vertical, showsIndicators: false) {
                    MemoryPanelView(monitor: monitor)
                        .padding(.horizontal, 11)
                        .padding(.bottom, 11)
                }
                .opacity(!uiState.showingSettings && uiState.selectedTab == .memory ? 1 : 0)
                .offset(x: !uiState.showingSettings && uiState.selectedTab == .memory ? 0 : 14)
                .allowsHitTesting(!uiState.showingSettings && uiState.selectedTab == .memory)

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
        .frame(width: 320, height: 556)
        .background {
            ZStack {
                Rectangle().fill(.ultraThinMaterial)
                IStatTheme.windowTint.opacity(0.76)
            }
        }
        .preferredColorScheme(.dark)
    }
}
