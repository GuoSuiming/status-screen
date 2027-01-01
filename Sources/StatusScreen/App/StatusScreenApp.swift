import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var monitor: SystemMonitor?
    private var statusBarController: StatusBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Pure menu bar utility: no Dock icon, no default window
        NSApp.setActivationPolicy(.accessory)

        let settings = MonitorSettings()
        let monitor = SystemMonitor(settings: settings)
        let controller = StatusBarController(monitor: monitor)

        self.monitor = monitor
        self.statusBarController = controller
        monitor.start()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor?.stop()
    }
}

@main
struct StatusScreenMain {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
