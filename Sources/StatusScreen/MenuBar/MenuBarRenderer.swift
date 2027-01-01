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
    private let ioTagFont = NSFont.systemFont(ofSize: 8.2, weight: .bold)
    private let ioValueFont = NSFont.monospacedDigitSystemFont(ofSize: 8.8, weight: .semibold)
    private let centerPara: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        return p
    }()
    private let rightPara: NSParagraphStyle = {
        let p = NSMutableParagraphStyle()
        p.alignment = .right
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
        let cyanRead = isDarkMenuBar
            ? NSColor(calibratedRed: 0.22, green: 0.78, blue: 1.0, alpha: 1.0)
            : NSColor(calibratedRed: 0.04, green: 0.50, blue: 0.90, alpha: 1.0)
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

        // 4. TMP (°C)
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

        // 5. Disk Read / Write compact single-slot widget (top = Read, bottom = Write, after TMP)
        if settings.showDisk {
            let slotW: CGFloat = 41
            let readVal = snapshot.disk.readBytesPerSec
            let writeVal = snapshot.disk.writeBytesPerSec
            let readStr = Self.compactMenuSpeed(readVal)
            let writeStr = Self.compactMenuSpeed(writeVal)
            segments.append(Segment(tab: .disks, width: slotW) { x in
                self.drawDiskRWSlot(
                    x: x,
                    width: slotW,
                    readText: readStr,
                    writeText: writeStr,
                    readActive: readVal >= 1024 * 1024,
                    writeActive: writeVal >= 1024 * 1024,
                    readColor: cyanRead,
                    writeColor: redAlert,
                    primaryColor: primaryText,
                    secondaryColor: secondaryText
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

    private func drawDiskRWSlot(
        x: CGFloat,
        width: CGFloat,
        readText: String,
        writeText: String,
        readActive: Bool,
        writeActive: Bool,
        readColor: NSColor,
        writeColor: NSColor,
        primaryColor: NSColor,
        secondaryColor: NSColor
    ) {
        let tagW: CGFloat = 9.5
        let valX = x + tagW
        let valW = width - tagW

        let rTagAttrs: [NSAttributedString.Key: Any] = [
            .font: ioTagFont,
            .foregroundColor: readColor
        ]
        let wTagAttrs: [NSAttributedString.Key: Any] = [
            .font: ioTagFont,
            .foregroundColor: writeColor
        ]
        let rValAttrs: [NSAttributedString.Key: Any] = [
            .font: ioValueFont,
            .foregroundColor: readActive ? readColor : (readText == "0K" ? secondaryColor : primaryColor),
            .paragraphStyle: rightPara
        ]
        let wValAttrs: [NSAttributedString.Key: Any] = [
            .font: ioValueFont,
            .foregroundColor: writeActive ? writeColor : (writeText == "0K" ? secondaryColor : primaryColor),
            .paragraphStyle: rightPara
        ]

        // Top row: Read (R)
        ("R" as NSString).draw(in: CGRect(x: x, y: 10.6, width: tagW, height: 10.6), withAttributes: rTagAttrs)
        (readText as NSString).draw(in: CGRect(x: valX, y: 10.5, width: valW, height: 10.8), withAttributes: rValAttrs)

        // Bottom row: Write (W)
        ("W" as NSString).draw(in: CGRect(x: x, y: 0.6, width: tagW, height: 10.6), withAttributes: wTagAttrs)
        (writeText as NSString).draw(in: CGRect(x: valX, y: 0.5, width: valW, height: 10.8), withAttributes: wValAttrs)
    }

    static func compactMenuSpeed(_ bytesPerSec: Double) -> String {
        let v = max(0, bytesPerSec)
        let gb = 1024.0 * 1024.0 * 1024.0
        let mb = 1024.0 * 1024.0
        let kb = 1024.0
        if v >= gb {
            return String(format: "%.1fG", v / gb)
        } else if v >= mb {
            if v >= 100 * mb {
                return String(format: "%.0fM", v / mb)
            }
            return String(format: "%.1fM", v / mb)
        } else if v >= kb {
            return String(format: "%.0fK", v / kb)
        }
        return "0K"
    }
}
