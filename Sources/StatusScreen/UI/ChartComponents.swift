import SwiftUI
import AppKit
import QuartzCore

// MARK: - Apple-Refined Dark Graphite Theme (iStat Menus 7 + macOS Glass)

enum IStatTheme {
    static let windowTint = Color(red: 0.085, green: 0.090, blue: 0.108)
    static let cardFill = Color.white.opacity(0.055)
    static let cardBorderTop = Color.white.opacity(0.15)
    static let cardBorderBottom = Color.white.opacity(0.045)
    static let divider = Color.white.opacity(0.08)
    static let ringTrackNS = NSColor(white: 1.0, alpha: 0.11)

    static let textPrimary = Color(red: 0.96, green: 0.97, blue: 0.99)
    static let textSecondary = Color(red: 0.60, green: 0.63, blue: 0.69)
    static let textMuted = Color(red: 0.46, green: 0.49, blue: 0.56)

    static let cyan = Color(red: 0.20, green: 0.78, blue: 1.0)
    static let cyanLight = Color(red: 0.45, green: 0.88, blue: 1.0)
    static let red = Color(red: 1.0, green: 0.30, blue: 0.34)
    static let redLight = Color(red: 1.0, green: 0.48, blue: 0.46)
    static let violet = Color(red: 0.58, green: 0.45, blue: 1.0)
    static let pink = Color(red: 0.96, green: 0.32, blue: 0.62)
    static let gray = Color(red: 0.50, green: 0.53, blue: 0.60)
    static let amber = Color(red: 1.0, green: 0.68, blue: 0.22)
    static let green = Color(red: 0.22, green: 0.86, blue: 0.56)

    static let cyanNS = NSColor(calibratedRed: 0.20, green: 0.78, blue: 1.0, alpha: 1.0)
    static let redNS = NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.34, alpha: 1.0)
    static let violetNS = NSColor(calibratedRed: 0.58, green: 0.45, blue: 1.0, alpha: 1.0)
    static let pinkNS = NSColor(calibratedRed: 0.96, green: 0.32, blue: 0.62, alpha: 1.0)
    static let amberNS = NSColor(calibratedRed: 1.0, green: 0.68, blue: 0.22, alpha: 1.0)
    static let secondaryNS = NSColor(white: 0.65, alpha: 1.0)

    static let tabSpring = Animation.spring(response: 0.30, dampingFraction: 0.86)

    static func temperatureColor(_ celsius: Double) -> Color {
        if celsius <= 1 { return textSecondary }
        if celsius >= 84 { return red }
        if celsius >= 68 { return amber }
        return cyan
    }

    static func temperatureNSColor(_ celsius: Double) -> NSColor {
        if celsius <= 1 { return secondaryNS }
        if celsius >= 84 { return redNS }
        if celsius >= 68 { return amberNS }
        return cyanNS
    }

    static func pressureNSColor(_ level: MemoryPressureLevel, percent: Double) -> NSColor {
        if level == .critical || percent >= 82 { return redNS }
        if level == .warning || percent >= 62 { return amberNS }
        return cyanNS
    }
}

// MARK: - Native Apple Glass Section Card

struct IStatSectionBox<Content: View>: View {
    var paddingH: CGFloat = 12
    var paddingV: CGFloat = 11
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, paddingH)
        .padding(.vertical, paddingV)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(IStatTheme.cardFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [IStatTheme.cardBorderTop, IStatTheme.cardBorderBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
        )
    }
}

// MARK: - Zero-Overhead Single-Canvas Discrete Vertical Stacked Bar Graph

struct IStatVerticalBarGraph: View {
    let userSeries: [Double]
    let systemSeries: [Double]
    var barCount: Int = 44
    var height: CGFloat = 70

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 10 && h > 10 else { return }

            for frac in [0.25, 0.5, 0.75] {
                let y = floor(h * (1.0 - frac)) + 0.5
                var line = Path()
                line.move(to: CGPoint(x: 0, y: y))
                line.addLine(to: CGPoint(x: w, y: y))
                context.stroke(line, with: .color(Color.white.opacity(0.05)), lineWidth: 0.5)
            }
            var base = Path()
            base.move(to: CGPoint(x: 0, y: h - 0.5))
            base.addLine(to: CGPoint(x: w, y: h - 0.5))
            context.stroke(base, with: .color(Color.white.opacity(0.10)), lineWidth: 0.75)

            let spacing: CGFloat = 1.6
            let barW = max(1.5, (w - CGFloat(barCount - 1) * spacing) / CGFloat(barCount))
            let count = min(userSeries.count, systemSeries.count)
            let startIdx = max(0, count - barCount)
            let sliceLen = count - startIdx
            let usableH = h - 2.0

            let userGrad = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [IStatTheme.cyanLight, IStatTheme.cyan]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: h)
            )
            let sysGrad = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [IStatTheme.redLight, IStatTheme.red]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: h)
            )

            for i in 0..<barCount {
                let x = CGFloat(i) * (barW + spacing)
                let dataOffset = i - (barCount - sliceLen)
                if dataOffset < 0 {
                    let stub = Path(roundedRect: CGRect(x: x, y: h - 1.8, width: barW, height: 1.8), cornerRadius: 0.9)
                    context.fill(stub, with: .color(Color.white.opacity(0.09)))
                    continue
                }

                let idx = startIdx + dataOffset
                let u = min(100, max(0, userSeries[idx])) / 100.0
                let s = min(100, max(0, systemSeries[idx])) / 100.0

                let uH = usableH * CGFloat(u)
                let sH = usableH * CGFloat(min(1.0 - u, s))

                if uH + sH < 1.8 {
                    let stub = Path(roundedRect: CGRect(x: x, y: h - 1.8, width: barW, height: 1.8), cornerRadius: 0.9)
                    context.fill(stub, with: .color(IStatTheme.cyan.opacity(0.42)))
                } else {
                    if uH > 0.3 {
                        let rect = CGRect(x: x, y: h - uH, width: barW, height: uH)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.1), with: userGrad)
                    }
                    if sH > 0.3 {
                        let rect = CGRect(x: x, y: h - uH - sH, width: barW, height: sH)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.1), with: sysGrad)
                    }
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - Iconic iStat Menus 7 Bipolar Vertical Bar Graph (Disk Read UP / Write DOWN)

struct IStatBipolarBarGraph: View {
    let topSeries: [Double]    // Read (grows upward from centerline)
    let bottomSeries: [Double] // Write (grows downward from centerline)
    var barCount: Int = 44
    var height: CGFloat = 76

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            guard w > 10 && h > 10 else { return }

            let midY = floor(h / 2.0) + 0.5
            let halfH = h / 2.0 - 3.0

            // Subtle top/bottom reference guides & crisp centerline
            var topGuide = Path()
            topGuide.move(to: CGPoint(x: 0, y: floor(h * 0.25) + 0.5))
            topGuide.addLine(to: CGPoint(x: w, y: floor(h * 0.25) + 0.5))
            context.stroke(topGuide, with: .color(Color.white.opacity(0.04)), lineWidth: 0.5)

            var botGuide = Path()
            botGuide.move(to: CGPoint(x: 0, y: floor(h * 0.75) + 0.5))
            botGuide.addLine(to: CGPoint(x: w, y: floor(h * 0.75) + 0.5))
            context.stroke(botGuide, with: .color(Color.white.opacity(0.04)), lineWidth: 0.5)

            var centerLine = Path()
            centerLine.move(to: CGPoint(x: 0, y: midY))
            centerLine.addLine(to: CGPoint(x: w, y: midY))
            context.stroke(centerLine, with: .color(Color.white.opacity(0.11)), lineWidth: 0.7)

            let spacing: CGFloat = 1.6
            let barW = max(1.5, (w - CGFloat(barCount - 1) * spacing) / CGFloat(barCount))
            let count = min(topSeries.count, bottomSeries.count)
            let startIdx = max(0, count - barCount)
            let sliceLen = count - startIdx

            // Auto-scale smoothly with a sensible 1 MB/s minimum floor so tiny blips look proportional
            var maxVal: Double = 1024.0 * 1024.0
            for i in startIdx..<count {
                maxVal = max(maxVal, topSeries[i], bottomSeries[i])
            }
            maxVal *= 1.12

            let readGrad = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [IStatTheme.cyanLight, IStatTheme.cyan]),
                startPoint: CGPoint(x: 0, y: 0),
                endPoint: CGPoint(x: 0, y: midY)
            )
            let writeGrad = GraphicsContext.Shading.linearGradient(
                Gradient(colors: [IStatTheme.red, IStatTheme.redLight]),
                startPoint: CGPoint(x: 0, y: midY),
                endPoint: CGPoint(x: 0, y: h)
            )

            for i in 0..<barCount {
                let x = CGFloat(i) * (barW + spacing)
                let dataOffset = i - (barCount - sliceLen)
                if dataOffset < 0 {
                    let dot = Path(roundedRect: CGRect(x: x, y: midY - 0.9, width: barW, height: 1.8), cornerRadius: 0.9)
                    context.fill(dot, with: .color(Color.white.opacity(0.10)))
                    continue
                }

                let idx = startIdx + dataOffset
                let rNorm = min(1.0, max(0.0, topSeries[idx] / maxVal))
                let wNorm = min(1.0, max(0.0, bottomSeries[idx] / maxVal))

                // Use gentle power scaling (0.75) so KB/s activity remains visible alongside MB/s spikes
                let rH = rNorm > 0.001 ? max(2.0, halfH * CGFloat(pow(rNorm, 0.72))) : 0
                let wH = wNorm > 0.001 ? max(2.0, halfH * CGFloat(pow(wNorm, 0.72))) : 0

                if rH == 0 && wH == 0 {
                    let dot = Path(roundedRect: CGRect(x: x, y: midY - 0.9, width: barW, height: 1.8), cornerRadius: 0.9)
                    context.fill(dot, with: .color(IStatTheme.cyan.opacity(0.32)))
                } else {
                    if rH > 0 {
                        let rect = CGRect(x: x, y: midY - 1.0 - rH, width: barW, height: rH)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.1), with: readGrad)
                    }
                    if wH > 0 {
                        let rect = CGRect(x: x, y: midY + 1.0, width: barW, height: wH)
                        context.fill(Path(roundedRect: rect, cornerRadius: 1.1), with: writeGrad)
                    }
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - GPU-Accelerated U-Tube Liquid Ring Layer (CoreAnimation CAShapeLayer + CASpringAnimation)

private final class LiquidRingNSView: NSView {
    private let trackLayer = CAShapeLayer()
    private let arcLayer = CAShapeLayer()
    private var currentTarget: CGFloat = 0
    private var currentLineWidth: CGFloat = 5.0
    private var lastBounds: CGRect = .zero
    private var hasInitialized = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        trackLayer.fillColor = NSColor.clear.cgColor
        trackLayer.strokeColor = IStatTheme.ringTrackNS.cgColor
        trackLayer.lineCap = .round

        arcLayer.fillColor = NSColor.clear.cgColor
        arcLayer.lineCap = .round
        arcLayer.strokeStart = 0
        arcLayer.strokeEnd = 0

        layer?.addSublayer(trackLayer)
        layer?.addSublayer(arcLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        rebuildPathIfNeeded()
    }

    private func rebuildPathIfNeeded() {
        guard bounds != lastBounds && bounds.width > 2 && bounds.height > 2 else { return }
        lastBounds = bounds
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2.0 - currentLineWidth / 2.0
        // AppKit layer coordinate system: y increases upward -> pi/2 is 12 o'clock, clockwise = true goes right->down->left!
        let path = CGMutablePath()
        path.addArc(center: center, radius: max(1, radius), startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi, clockwise: true)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        trackLayer.frame = bounds
        trackLayer.path = path
        trackLayer.lineWidth = currentLineWidth
        arcLayer.frame = bounds
        arcLayer.path = path
        arcLayer.lineWidth = currentLineWidth
        CATransaction.commit()
    }

    func update(fraction: Double, color: NSColor, lineWidth: CGFloat) {
        let clamped = CGFloat(max(0.0, min(1.0, fraction)))
        if abs(currentLineWidth - lineWidth) > 0.05 {
            currentLineWidth = lineWidth
            lastBounds = .zero
            rebuildPathIfNeeded()
        }

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arcLayer.strokeColor = color.cgColor
        CATransaction.commit()

        if !hasInitialized || window == nil {
            hasInitialized = true
            currentTarget = clamped
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            arcLayer.removeAllAnimations()
            arcLayer.strokeEnd = clamped
            CATransaction.commit()
            return
        }

        guard abs(clamped - currentTarget) > 0.002 else { return }

        // Read live in-flight presentation value so liquid glides continuously from its exact current spot!
        let fromVal = arcLayer.presentation()?.strokeEnd ?? arcLayer.strokeEnd
        currentTarget = clamped

        let anim = CASpringAnimation(keyPath: "strokeEnd")
        anim.fromValue = fromVal
        anim.toValue = clamped
        // U-tube fluid inertia: velvety, unhurried, gentle settle
        anim.mass = 1.0
        anim.stiffness = 46.0
        anim.damping = 12.2
        anim.initialVelocity = 0.0
        anim.duration = min(1.6, anim.settlingDuration)
        anim.isRemovedOnCompletion = true

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        arcLayer.strokeEnd = clamped
        CATransaction.commit()
        arcLayer.add(anim, forKey: "liquidStrokeEnd")
    }
}

private struct LiquidRingLayerRepresentable: NSViewRepresentable {
    let fraction: Double
    let color: NSColor
    let lineWidth: CGFloat

    func makeNSView(context: Context) -> LiquidRingNSView {
        let v = LiquidRingNSView()
        v.update(fraction: fraction, color: color, lineWidth: lineWidth)
        return v
    }

    func updateNSView(_ nsView: LiquidRingNSView, context: Context) {
        nsView.update(fraction: fraction, color: color, lineWidth: lineWidth)
    }
}

// MARK: - Single-Series GPU Liquid Ring Gauge

struct IStatRingGauge: View {
    let fraction: Double
    let color: NSColor
    var lineWidth: CGFloat = 5.0
    var size: CGFloat = 60
    var primaryText: String? = nil
    var secondaryText: String? = nil
    var primaryFontSize: CGFloat = 14.5
    var secondaryFontSize: CGFloat = 8.5

    var body: some View {
        ZStack {
            LiquidRingLayerRepresentable(
                fraction: fraction,
                color: color,
                lineWidth: lineWidth
            )

            if primaryText != nil || secondaryText != nil {
                VStack(spacing: 1) {
                    if let primaryText {
                        Text(primaryText)
                            .font(.system(size: primaryFontSize, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(IStatTheme.textPrimary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                    }
                    if let secondaryText {
                        Text(secondaryText)
                            .font(.system(size: secondaryFontSize, weight: .semibold))
                            .tracking(0.4)
                            .foregroundStyle(IStatTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, lineWidth + 2)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - GPU-Accelerated Multi-Segment Liquid Ring (Memory Donut)

private final class LiquidMultiRingNSView: NSView {
    private let trackLayer = CAShapeLayer()
    private let appLayer = CAShapeLayer()
    private let wiredLayer = CAShapeLayer()
    private let compLayer = CAShapeLayer()
    private var currentLineWidth: CGFloat = 7.5
    private var lastBounds: CGRect = .zero
    private var hasInitialized = false
    private var lastValues: (CGFloat, CGFloat, CGFloat) = (0, 0, 0)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = false

        let all = [trackLayer, appLayer, wiredLayer, compLayer]
        for l in all {
            l.fillColor = NSColor.clear.cgColor
            l.lineCap = .round
            layer?.addSublayer(l)
        }
        trackLayer.strokeColor = IStatTheme.ringTrackNS.cgColor
        appLayer.strokeColor = IStatTheme.cyanNS.cgColor
        wiredLayer.strokeColor = IStatTheme.redNS.cgColor
        compLayer.strokeColor = IStatTheme.pinkNS.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layout() {
        super.layout()
        rebuildPathIfNeeded()
    }

    private func rebuildPathIfNeeded() {
        guard bounds != lastBounds && bounds.width > 2 && bounds.height > 2 else { return }
        lastBounds = bounds
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let radius = min(bounds.width, bounds.height) / 2.0 - currentLineWidth / 2.0
        let path = CGMutablePath()
        path.addArc(center: center, radius: max(1, radius), startAngle: .pi / 2, endAngle: .pi / 2 - 2 * .pi, clockwise: true)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        for l in [trackLayer, appLayer, wiredLayer, compLayer] {
            l.frame = bounds
            l.path = path
            l.lineWidth = currentLineWidth
        }
        CATransaction.commit()
    }

    private func animateLayer(_ layer: CAShapeLayer, start: CGFloat, end: CGFloat, animate: Bool) {
        if !animate {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            layer.removeAllAnimations()
            layer.strokeStart = start
            layer.strokeEnd = end
            CATransaction.commit()
            return
        }

        let curStart = layer.presentation()?.strokeStart ?? layer.strokeStart
        let curEnd = layer.presentation()?.strokeEnd ?? layer.strokeEnd

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.strokeStart = start
        layer.strokeEnd = end
        CATransaction.commit()

        if abs(curStart - start) > 0.001 {
            let a1 = CASpringAnimation(keyPath: "strokeStart")
            a1.fromValue = curStart
            a1.toValue = start
            a1.mass = 1.0
            a1.stiffness = 46.0
            a1.damping = 12.2
            a1.duration = min(1.6, a1.settlingDuration)
            layer.add(a1, forKey: "liquidStart")
        }
        if abs(curEnd - end) > 0.001 {
            let a2 = CASpringAnimation(keyPath: "strokeEnd")
            a2.fromValue = curEnd
            a2.toValue = end
            a2.mass = 1.0
            a2.stiffness = 46.0
            a2.damping = 12.2
            a2.duration = min(1.6, a2.settlingDuration)
            layer.add(a2, forKey: "liquidEnd")
        }
    }

    func update(app: Double, wired: Double, compressed: Double, lineWidth: CGFloat) {
        if abs(currentLineWidth - lineWidth) > 0.05 {
            currentLineWidth = lineWidth
            lastBounds = .zero
            rebuildPathIfNeeded()
        }

        let a = CGFloat(max(0, min(1, app)))
        let w = CGFloat(max(0, min(1 - Double(a), wired)))
        let c = CGFloat(max(0, min(1 - Double(a) - Double(w), compressed)))

        let shouldAnimate = hasInitialized && window != nil
        if shouldAnimate &&
            abs(a - lastValues.0) < 0.002 &&
            abs(w - lastValues.1) < 0.002 &&
            abs(c - lastValues.2) < 0.002 {
            return
        }
        hasInitialized = true
        lastValues = (a, w, c)

        let gap: CGFloat = 0.008
        let aEnd = max(0, a - ((w > 0.004 || c > 0.004) ? gap : 0))
        let wStart = a
        let wEnd = max(wStart, a + w - (c > 0.004 ? gap : 0))
        let cStart = a + w
        let cEnd = max(cStart, a + w + c)

        animateLayer(appLayer, start: 0, end: aEnd, animate: shouldAnimate)
        animateLayer(wiredLayer, start: wStart, end: wEnd, animate: shouldAnimate)
        animateLayer(compLayer, start: cStart, end: cEnd, animate: shouldAnimate)
    }
}

private struct LiquidMultiRingRepresentable: NSViewRepresentable {
    let appFraction: Double
    let wiredFraction: Double
    let compressedFraction: Double
    let lineWidth: CGFloat

    func makeNSView(context: Context) -> LiquidMultiRingNSView {
        let v = LiquidMultiRingNSView()
        v.update(app: appFraction, wired: wiredFraction, compressed: compressedFraction, lineWidth: lineWidth)
        return v
    }

    func updateNSView(_ nsView: LiquidMultiRingNSView, context: Context) {
        nsView.update(app: appFraction, wired: wiredFraction, compressed: compressedFraction, lineWidth: lineWidth)
    }
}

struct IStatMultiRingGauge: View {
    let appFraction: Double
    let wiredFraction: Double
    let compressedFraction: Double
    var lineWidth: CGFloat = 7.5
    var size: CGFloat = 114
    let primaryText: String
    let secondaryText: String

    var body: some View {
        ZStack {
            LiquidMultiRingRepresentable(
                appFraction: appFraction,
                wiredFraction: wiredFraction,
                compressedFraction: compressedFraction,
                lineWidth: lineWidth
            )

            VStack(spacing: 2) {
                Text(primaryText)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(IStatTheme.textPrimary)
                Text(secondaryText)
                    .font(.system(size: 9.5, weight: .semibold))
                    .tracking(0.6)
                    .foregroundStyle(IStatTheme.textSecondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Legend Dot Row

struct IStatLegendRow: View {
    let color: Color
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 7) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(label)
                .font(.system(size: 12, weight: .regular))
                .foregroundStyle(IStatTheme.textPrimary.opacity(0.88))
            Spacer()
            Text(value)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(IStatTheme.textPrimary)
        }
    }
}

// MARK: - Process Row with Non-Blocking Cached macOS App Icon

struct IStatProcessRow: View {
    let proc: ProcessMetric
    let trailingValue: String
    var valueColor: Color = IStatTheme.textPrimary
    @ObservedObject private var iconCache = ProcessIconCache.shared

    var body: some View {
        let _ = iconCache.revision
        HStack(spacing: 8) {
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

            Spacer(minLength: 6)

            Text(trailingValue)
                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(valueColor)
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2.5)
        .background(
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.white.opacity(0.025))
        )
    }
}
