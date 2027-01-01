import Foundation

/// Automatic system-language localization (respects macOS System Settings & per-app language preference).
public enum L10n {
    public static var isChinese: Bool {
        if let bundleLang = Bundle.main.preferredLocalizations.first?.lowercased(),
           bundleLang.hasPrefix("zh") {
            return true
        }
        if let sysLang = Locale.preferredLanguages.first?.lowercased(),
           sysLang.hasPrefix("zh") {
            return true
        }
        return false
    }

    public static func t(_ zh: String, _ en: String) -> String {
        isChinese ? zh : en
    }

    // Tabs
    static var tabCPUGPU: String { "CPU & GPU" }
    static var tabMemory: String { t("内存", "Memory") }
    static var tabDisks: String { t("硬盘", "Disks") }

    // Menu bar / Tooltips / Context Menu
    static var menuBarTooltip: String {
        t("StatusScreen — 点击查看 CPU / GPU / 内存 / 硬盘",
          "StatusScreen — Click for CPU, GPU, Memory & Disks")
    }
    static var menuOpenCPUGPU: String { t("打开 CPU & GPU", "Open CPU & GPU") }
    static var menuOpenMemory: String { t("打开内存", "Open Memory") }
    static var menuOpenDisks: String { t("打开硬盘", "Open Disks") }
    static var menuToggleDiskBar: String { t("菜单栏显示硬盘读写 (R/W)", "Show Disk R/W in Menu Bar") }
    static var menuPinWindow: String { t("固定为置顶悬浮窗", "Pin as Floating Window") }
    static var menuClosePinWindow: String { t("关闭置顶悬浮窗", "Close Floating Window") }
    static var menuQuit: String { t("退出 StatusScreen", "Quit StatusScreen") }

    static var pinHelpUnpin: String { t("收回到菜单栏弹窗", "Return to Menu Bar Popover") }
    static var pinHelpPin: String { t("固定为置顶悬浮窗", "Pin as Floating Window") }
    static var settingsHelp: String { t("偏好设置", "Preferences") }

    // CPU & GPU
    static var coresUnit: String { t("核", "Cores") }
    static var userLabel: String { t("用户", "User") }
    static var systemLabel: String { t("系统", "System") }
    static var efficiencyCores: String { t("能效核", "Efficiency Cores") }
    static var performanceCores: String { t("性能核", "Performance Cores") }
    static var superCores: String { t("超级核", "Super Cores") }
    static var gpuInUse: String { t("显存占用", "In Use") }
    static var gpuAllocated: String { t("已分配", "Allocated") }
    static var processesHeader: String { t("高负载进程", "PROCESSES") }
    static var samplingProcesses: String { t("正在采集进程…", "Sampling processes…") }
    static var loadAverage: String { t("平均负载", "Load Average") }
    static var uptime: String { t("运行时间", "Uptime") }

    // Memory
    static var pressureLabel: String { t("压力", "PRESSURE") }
    static var memoryLabel: String { t("内存", "MEMORY") }
    static var memApp: String { t("应用内存", "App") }
    static var memWired: String { t("联动内存", "Wired") }
    static var memCompressed: String { t("压缩内存", "Compressed") }
    static var memFree: String { t("可用内存", "Free") }
    static var memUsedTotal: String { t("已使用 / 总内存", "Used / Total") }
    static var memCached: String { t("文件缓存", "Cached") }
    static var memSwap: String { t("交换空间", "Swap") }
    static var pressureNormal: String { t("正常", "Normal") }
    static var pressureWarning: String { t("偏高", "Warning") }
    static var pressureCritical: String { t("紧急", "Critical") }

    // Disks
    static var diskAvailableSuffix: String { t("可用", "available") }
    static var diskRead: String { t("读取", "Read") }
    static var diskWrite: String { t("写入", "Write") }
    static var diskNoActivity: String { t("暂无活跃磁盘读写", "No active disk I/O") }
    static var diskTotalCapacity: String { t("总容量", "Total") }

    // Settings
    static var settingsTitle: String { t("偏好设置", "Preferences") }
    static var settingsDone: String { t("完成", "Done") }
    static var settingsMenuBarSection: String { t("菜单栏显示项", "MENU BAR ITEMS") }
    static var settingsShowCPU: String { t("CPU 占用百分比", "CPU Usage (%)") }
    static var settingsShowGPU: String { t("GPU 占用百分比", "GPU Usage (%)") }
    static var settingsShowMem: String { t("内存占用百分比", "Memory Usage (%)") }
    static var settingsShowDisk: String { t("硬盘读写速率 (R/W)", "Disk Read / Write (R/W)") }
    static var settingsShowTemp: String { t("核心温度", "Core Temperature") }
    static var settingsPowerSection: String { t("低功耗与采样", "LOW POWER & SAMPLING") }
    static var settingsRefreshRate: String { t("刷新频率", "Refresh Rate") }
    static var settingsBatterySaver: String { t("电池 / 低电量自动降频", "Auto-Throttle on Battery") }
    static var settingsLowPowerNote: String {
        t("收起弹窗时仅采样菜单栏可见项，跳过进程与磁盘扫描并调度至能效核；息屏或休眠时自动暂停。",
          "When closed, only visible menu bar metrics are sampled on Efficiency cores. Process & disk scans pause automatically, and sleep halts polling completely.")
    }
    static var settingsTempUnit: String { t("温度单位", "Temperature Unit") }
    static var settingsShowDiskTab: String { t("详情面板显示「硬盘」页", "Show Disks Tab in Popover") }
    static var settingsLaunchAtLogin: String { t("登录 macOS 时自动启动", "Launch at Login") }
    static var settingsQuit: String { t("退出应用", "Quit") }

    static func intervalOption(_ seconds: Double) -> String {
        switch seconds {
        case 2.0: return t("2.0 秒 (推荐)", "2.0s (Default)")
        case 5.0: return t("5.0 秒 (极省电)", "5.0s (Ultra Saver)")
        default: return isChinese ? String(format: "%.1f 秒", seconds) : String(format: "%.1fs", seconds)
        }
    }

    static func uptimeString(_ seconds: TimeInterval) -> String {
        let total = Int(max(0, seconds))
        let days = total / 86400
        let hours = (total % 86400) / 3600
        let minutes = (total % 3600) / 60
        if isChinese {
            if days > 0 { return "\(days)天 \(hours)小时" }
            if hours > 0 { return "\(hours)小时 \(minutes)分" }
            return "\(minutes)分钟"
        } else {
            if days > 0 { return "\(days)d \(hours)h" }
            if hours > 0 { return "\(hours)h \(minutes)m" }
            return "\(minutes)m"
        }
    }
}
