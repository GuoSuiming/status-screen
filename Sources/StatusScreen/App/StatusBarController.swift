import AppKit
import SwiftUI

@MainActor
final class StatusBarController: NSObject, NSPopoverDelegate, NSWindowDelegate {
    private let statusItem: NSStatusItem
    private let monitor: SystemMonitor
    private let uiState = DashboardUIState()
    private let renderer = MenuBarRenderer()
    private let popover = NSPopover()
    private var floatingWindow: NSPanel?
    private var appearanceObservation: NSKeyValueObservation?

    private var lastSnapshot = SystemSnapshot()
    private var lastMenuBarSignature: String = ""
    private var lastIsDark: Bool? = nil
    private var hitZones: [(range: ClosedRange<CGFloat>, tab: DashboardTab)] = []

    init(monitor: SystemMonitor) {
        self.monitor = monitor
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        super.init()

        configureStatusItem()
        configurePopover()
        bindMonitor()
    }

    private func configureStatusItem() {
        guard let button = statusItem.button else { return }
        button.imagePosition = .imageOnly
        button.target = self
        button.action = #selector(handleStatusItemClick(_:))
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.toolTip = L10n.menuBarTooltip

        appearanceObservation = NSApp.observe(\.effectiveAppearance, options: [.new]) { [weak self] _, _ in
            Task { @MainActor in
                guard let self, let btn = self.statusItem.button else { return }
                let isDark = btn.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                if self.lastIsDark != isDark {
                    self.redrawMenuBar()
                }
            }
        }
    }

    private func configurePopover() {
        popover.contentSize = NSSize(width: 324, height: 560)
        popover.behavior = .transient
        popover.animates = true
        popover.appearance = NSAppearance(named: .darkAqua)
        popover.delegate = self
        popover.contentViewController = makeHostingController(isPinned: false)
    }

    private func makeHostingController(isPinned: Bool) -> NSHostingController<MainPopoverView> {
        let rootView = MainPopoverView(
            monitor: monitor,
            settings: monitor.settings,
            uiState: uiState,
            isPinnedWindow: isPinned,
            onTogglePin: { [weak self] in
                self?.togglePinnedWindow()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        return NSHostingController(rootView: rootView)
    }

    private func bindMonitor() {
        monitor.onMenuBarUpdate = { [weak self] snap in
            guard let self else { return }
            self.lastSnapshot = snap
            self.redrawMenuBar()
        }

        monitor.settings.onVisualChanged = { [weak self] in
            guard let self else { return }
            self.lastMenuBarSignature = ""
            self.redrawMenuBar()
        }

        redrawMenuBar()
    }

    private func computeSignature(snap: SystemSnapshot, isDark: Bool) -> String {
        let s = monitor.settings
        var parts: [String] = [isDark ? "D" : "L"]
        if s.showCPU {
            parts.append("C:\(Int(snap.cpu.totalPercent.rounded()))")
        }
        if s.showGPU {
            parts.append("G:\(Int(snap.gpu.deviceUtilization.rounded()))")
        }
        if s.showMemory {
            parts.append("M:\(Int(snap.memory.usedPercent.rounded())):\(snap.memory.pressure.rawValue)")
        }
        if s.showDisk {
            let r = MenuBarRenderer.compactMenuSpeed(snap.disk.readBytesPerSec)
            let w = MenuBarRenderer.compactMenuSpeed(snap.disk.writeBytesPerSec)
            parts.append("D:\(r)/\(w)")
        }
        if s.showTemperature {
            let t = snap.thermal.cpuMaxCelsius > 1 ? snap.thermal.cpuMaxCelsius : snap.thermal.cpuAvgCelsius
            parts.append("T:\(UnitFormatter.temperature(t, useFahrenheit: s.useFahrenheit))")
        }
        return parts.joined(separator: "|")
    }

    private func redrawMenuBar() {
        guard let button = statusItem.button else { return }
        let isDark = button.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        let sig = computeSignature(snap: lastSnapshot, isDark: isDark)

        if sig == lastMenuBarSignature && button.image != nil {
            return
        }
        lastMenuBarSignature = sig
        lastIsDark = isDark

        let result = renderer.render(
            snapshot: lastSnapshot,
            settings: monitor.settings,
            isDarkMenuBar: isDark
        )
        button.image = result.image
        self.hitZones = result.hitZones
    }

    // MARK: - Interactions

    @objc private func handleStatusItemClick(_ sender: NSStatusBarButton) {
        let event = NSApp.currentEvent
        if event?.type == .rightMouseUp {
            showContextMenu(sender)
            return
        }

        if let evt = event, !hitZones.isEmpty {
            let localPt = sender.convert(evt.locationInWindow, from: nil)
            if let matched = hitZones.first(where: { $0.range.contains(localPt.x) }) {
                let desiredTab: DashboardTab = (matched.tab == .disks && !monitor.settings.showDiskTab) ? .cpuGpu : matched.tab
                if popover.isShown && uiState.selectedTab != desiredTab {
                    withAnimation(IStatTheme.tabSpring) {
                        uiState.showingSettings = false
                        uiState.selectedTab = desiredTab
                    }
                    return
                }
                uiState.showingSettings = false
                uiState.selectedTab = desiredTab
            }
        }

        togglePopover(sender)
    }

    private func togglePopover(_ sender: NSStatusBarButton) {
        if let win = floatingWindow, win.isVisible {
            win.makeKeyAndOrderFront(nil)
            return
        }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
            updateDetailVisibility()
        }
    }

    private func togglePinnedWindow() {
        if let win = floatingWindow, win.isVisible {
            win.close()
            floatingWindow = nil
            updateDetailVisibility()
            if let button = statusItem.button {
                popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
                updateDetailVisibility()
            }
            return
        }

        popover.performClose(nil)

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 324, height: 560),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.title = "StatusScreen"
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.appearance = NSAppearance(named: .darkAqua)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.delegate = self
        panel.contentViewController = makeHostingController(isPinned: true)

        if let screen = NSScreen.main {
            let vf = screen.visibleFrame
            let origin = NSPoint(x: vf.maxX - 340, y: vf.maxY - 576)
            panel.setFrameOrigin(origin)
        }

        panel.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        self.floatingWindow = panel
        updateDetailVisibility()
    }

    private func showContextMenu(_ sender: NSStatusBarButton) {
        let menu = NSMenu()

        let cpuItem = NSMenuItem(title: L10n.menuOpenCPUGPU, action: #selector(menuOpenCPUGPU), keyEquivalent: "")
        cpuItem.target = self
        menu.addItem(cpuItem)

        let memItem = NSMenuItem(title: L10n.menuOpenMemory, action: #selector(menuOpenMemory), keyEquivalent: "")
        memItem.target = self
        menu.addItem(memItem)

        if monitor.settings.showDiskTab {
            let diskItem = NSMenuItem(title: L10n.menuOpenDisks, action: #selector(menuOpenDisks), keyEquivalent: "")
            diskItem.target = self
            menu.addItem(diskItem)
        }

        menu.addItem(.separator())

        let diskBarToggle = NSMenuItem(title: L10n.menuToggleDiskBar, action: #selector(menuToggleDiskBar), keyEquivalent: "")
        diskBarToggle.target = self
        diskBarToggle.state = monitor.settings.showDisk ? .on : .off
        menu.addItem(diskBarToggle)

        let pinTitle = (floatingWindow?.isVisible == true) ? L10n.menuClosePinWindow : L10n.menuPinWindow
        let pinItem = NSMenuItem(title: pinTitle, action: #selector(menuTogglePin), keyEquivalent: "p")
        pinItem.target = self
        menu.addItem(pinItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: L10n.menuQuit, action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
        sender.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func menuOpenCPUGPU() {
        openTab(.cpuGpu)
    }

    @objc private func menuOpenMemory() {
        openTab(.memory)
    }

    @objc private func menuOpenDisks() {
        openTab(.disks)
    }

    @objc private func menuToggleDiskBar() {
        monitor.settings.showDisk.toggle()
    }

    private func openTab(_ tab: DashboardTab) {
        uiState.showingSettings = false
        uiState.selectedTab = tab
        if let button = statusItem.button, !popover.isShown {
            togglePopover(button)
        }
    }

    @objc private func menuTogglePin() {
        togglePinnedWindow()
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }

    private func updateDetailVisibility() {
        let visible = popover.isShown || (floatingWindow?.isVisible ?? false)
        monitor.isDetailVisible = visible
    }

    // MARK: - Delegates

    func popoverDidShow(_ notification: Notification) {
        updateDetailVisibility()
    }

    func popoverDidClose(_ notification: Notification) {
        updateDetailVisibility()
    }

    func windowWillClose(_ notification: Notification) {
        if (notification.object as? NSWindow) === floatingWindow {
            floatingWindow = nil
            updateDetailVisibility()
        }
    }
}
