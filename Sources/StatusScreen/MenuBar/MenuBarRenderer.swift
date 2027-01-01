import AppKit

struct MenuBarRenderResult {
    let image: NSImage
    let hitZones: [(range: ClosedRange<CGFloat>, tab: DashboardTab)]
}

@MainActor
final class MenuBarRenderer {
    private let height: CGFloat = 22.0
    private let labelFont = NSFont.systemFont(ofSize: 7.5, weight: .semibold)
    private let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .semibold)
    private let centerPara: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        return p
    }()

    func render(
        snapshot: SystemSnapshot,
        settings: MonitorSettings,
        isDarkMenuBar: Bool
    ) -> MenuBarRenderResult {
        let primaryText = isDarkMenuBar
            ? NSColor(white: 1.0, alpha: 0.94)
            : NSColor(white: 0.08, alpha: 0.92)
        let secondaryText = isDarkMenuBar
            ? NSColor(white: 1.0, alpha: 0.60)
            : NSColor(white: 0.12, alpha: 0.56)

        let redAlert = NSColor(calibratedRed: 0.95, green: 0.28, blue: 0.30, alpha: 1.0)
        let amberWarn = NSColor(calibratedRed: 1.0, green: 0.65, blue: 0.18, alpha: 1.0)
        let violetGPU = isDarkMenuBar
            ? NSColor(calibratedRed: 0.56, green: 0.45, blue: 1.0, alpha: 1.0)
            : NSColor(calibratedRed: 0.42, green: 0.28, blue: 0.88, alpha: 1.0)

        struct Segment {
            let tab: DashboardTab
            let width: CGFloat
            let draw: (CGFloat) -> Void
        }

        var segments: [Segment] = []
        let labelFont = self.labelFont
        let valueFont = self.valueFont

        // 1. CPU
        if settings.showCPU {
            let textW: CGFloat = 28
            let cpuVal = snapshot.cpu.totalPercent
            let cpuStr = String(format: "%2.0f%%", cpuVal)
            segments.append(Segment(tab: .cpuGpu, width: textW) { x in
                self.drawStacked(
                    top: "CPU",
                    bottom: cpuStr,
                    x: x,
                    width: textW,
                    topColor: secondaryText,
                    bottomColor: cpuVal >= 85 ? redAlert : primaryText,
                    labelFont: labelFont,
                    valueFont: valueFont
                )
            })
        }

        // 2. GPU
        if settings.showGPU {
            let textW: CGFloat = 28
            let gpuVal = snapshot.gpu.deviceUtilization
            let gpuStr = String(format: "%2.0f%%", gpuVal)
            segments.append(Segment(tab: .cpuGpu, width: textW) { x in
                self.drawStacked(
                    top: "GPU",
                    bottom: gpuStr,
                    x: x,
                    width: textW,
                    topColor: secondaryText,
                    bottomColor: gpuVal >= 80 ? violetGPU : primaryText,
                    labelFont: labelFont,
                    valueFont: valueFont
                )
            })
        }

        // 3. MEM
        if settings.showMemory {
            let textW: CGFloat = 28
            let memPct = snapshot.memory.usedPercent
            let memStr = String(format: "%2.0f%%", memPct)
            segments.append(Segment(tab: .memory, width: textW) { x in
                self.drawStacked(
                    top: "MEM",
                    bottom: memStr,
                    x: x,
                    width: textW,
                    topColor: secondaryText,
                    bottomColor: snapshot.memory.pressure == .critical ? redAlert : primaryText,
                    labelFont: labelFont,
                    valueFont: valueFont
                )
            })
        }

        // 4. SSD (Optional, toggleable in Settings)
        if settings.showDisk {
            let textW: CGFloat = 28
            let diskPct = snapshot.disk.primaryUsedPercent
            let diskStr = String(format: "%2.0f%%", diskPct)
            let diskColor = diskPct >= 92 ? redAlert : (diskPct >= 82 ? amberWarn : primaryText)
            segments.append(Segment(tab: .disks, width: textW) { x in
                self.drawStacked(
                    top: "SSD",
                    bottom: diskStr,
                    x: x,
                    width: textW,
                    topColor: secondaryText,
                    bottomColor: diskColor,
                    labelFont: labelFont,
                    valueFont: valueFont
                )
            })
        }

        // 5. TMP (°C)
        if settings.showTemperature {
            let tempW: CGFloat = 33
            let cpuTemp = snapshot.thermal.cpuMaxCelsius > 1 ? snapshot.thermal.cpuMaxCelsius : snapshot.thermal.cpuAvgCelsius
            let tempStr = UnitFormatter.temperature(cpuTemp, useFahrenheit: settings.useFahrenheit)
            let tempColor = cpuTemp >= 82 ? redAlert : (cpuTemp >= 68 ? amberWarn : primaryText)
            segments.append(Segment(tab: .cpuGpu, width: tempW) { x in
                self.drawStacked(
                    top: "TMP",
                    bottom: tempStr,
                    x: x,
                    width: tempW,
                    topColor: secondaryText,
                    bottomColor: tempColor,
                    labelFont: labelFont,
                    valueFont: valueFont
                )
            })
        }

        if segments.isEmpty {
            segments.append(Segment(tab: .cpuGpu, width: 28) { x in
                self.drawStacked(
                    top: "CPU",
                    bottom: String(format: "%2.0f%%", snapshot.cpu.totalPercent),
                    x: x,
                    width: 28,
                    topColor: secondaryText,
                    bottomColor: primaryText,
                    labelFont: labelFont,
                    valueFont: valueFont
                )
            })
        }

        let paddingX: CGFloat = 4
        let gap: CGFloat = 9
        let totalWidth = paddingX * 2
            + segments.reduce(0) { $0 + $1.width }
            + CGFloat(max(0, segments.count - 1)) * gap

        var hitZones: [(ClosedRange<CGFloat>, DashboardTab)] = []
        let image = NSImage(size: NSSize(width: ceil(totalWidth), height: height))
        image.lockFocus()
        defer { image.unlockFocus() }

        var curX = paddingX
        for (idx, seg) in segments.enumerated() {
            let lo = curX - gap / 2.0
            let hi = curX + seg.width + gap / 2.0
            hitZones.append((lo...hi, seg.tab))
            seg.draw(curX)
            curX += seg.width
            if idx < segments.count - 1 {
                curX += gap
            }
        }

        image.isTemplate = false
        return MenuBarRenderResult(image: image, hitZones: hitZones)
    }

    private func drawStacked(
        top: String,
        bottom: String,
        x: CGFloat,
        width: CGFloat,
        topColor: NSColor,
        bottomColor: NSColor,
        labelFont: NSFont,
        valueFont: NSFont
    ) {
        let topAttrs: [NSAttributedString.Key: Any] = [
            .font: labelFont,
            .foregroundColor: topColor,
            .paragraphStyle: centerPara
        ]
        let botAttrs: [NSAttributedString.Key: Any] = [
            .font: valueFont,
            .foregroundColor: bottomColor,
            .paragraphStyle: centerPara
        ]
        (top as NSString).draw(in: CGRect(x: x, y: 12.2, width: width, height: 9.2), withAttributes: topAttrs)
        (bottom as NSString).draw(in: CGRect(x: x, y: 0.4, width: width, height: 12.5), withAttributes: botAttrs)
    }
}
