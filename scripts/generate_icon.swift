import AppKit

// Generates a crisp macOS squircle AppIcon.icns for StatusScreen using CoreGraphics
let args = CommandLine.arguments
guard args.count >= 2 else {
    fputs("Usage: swift generate_icon.swift <output_iconset_dir>\n", stderr)
    exit(1)
}
let iconsetDir = args[1]
let fm = FileManager.default
try? fm.createDirectory(atPath: iconsetDir, withIntermediateDirectories: true)

func renderIcon(size: Int) -> Data? {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!
    rep.size = NSSize(width: s, height: s)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    guard let ctx = NSGraphicsContext.current?.cgContext else { return nil }

    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let corner = rect.width * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: corner, cornerHeight: corner, transform: nil)

    // Deep slate gradient background
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    let bgColors = [
        NSColor(calibratedRed: 0.07, green: 0.11, blue: 0.18, alpha: 1.0).cgColor,
        NSColor(calibratedRed: 0.03, green: 0.05, blue: 0.10, alpha: 1.0).cgColor
    ] as CFArray
    let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: bgColors, locations: [0.0, 1.0])!
    ctx.drawLinearGradient(grad, start: CGPoint(x: s * 0.5, y: rect.maxY), end: CGPoint(x: s * 0.5, y: rect.minY), options: [])

    // Subtle radial glow
    let glowColors = [
        NSColor(calibratedRed: 0.15, green: 0.65, blue: 1.0, alpha: 0.30).cgColor,
        NSColor(calibratedRed: 0.15, green: 0.65, blue: 1.0, alpha: 0.0).cgColor
    ] as CFArray
    let rad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: glowColors, locations: [0.0, 1.0])!
    ctx.drawRadialGradient(rad, startCenter: CGPoint(x: s * 0.5, y: s * 0.58), startRadius: 0, endCenter: CGPoint(x: s * 0.5, y: s * 0.58), endRadius: s * 0.45, options: [])

    // Waveform / Telemetry ECG Curve
    let wave = CGMutablePath()
    let pts: [(CGFloat, CGFloat)] = [
        (0.18, 0.45), (0.28, 0.45), (0.35, 0.62), (0.43, 0.32),
        (0.52, 0.74), (0.61, 0.40), (0.70, 0.56), (0.82, 0.56)
    ]
    for (idx, p) in pts.enumerated() {
        let pt = CGPoint(x: s * p.0, y: s * p.1)
        if idx == 0 { wave.move(to: pt) } else { wave.addLine(to: pt) }
    }
    ctx.addPath(wave)
    ctx.setStrokeColor(NSColor(calibratedRed: 0.24, green: 0.80, blue: 1.0, alpha: 1.0).cgColor)
    ctx.setLineWidth(max(2.0, s * 0.055))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.strokePath()

    // Bottom 3 mini status bars (CPU / GPU / Thermal)
    let barColors: [NSColor] = [
        NSColor(calibratedRed: 0.24, green: 0.80, blue: 1.0, alpha: 0.9),
        NSColor(calibratedRed: 0.68, green: 0.46, blue: 1.0, alpha: 0.9),
        NSColor(calibratedRed: 0.26, green: 0.86, blue: 0.58, alpha: 0.9)
    ]
    let barY = s * 0.20
    let barH = max(2.0, s * 0.055)
    let barW = s * 0.17
    let gap = s * 0.045
    let startX = (s - (barW * 3 + gap * 2)) / 2.0
    for i in 0..<3 {
        let bx = startX + CGFloat(i) * (barW + gap)
        let bp = CGPath(roundedRect: CGRect(x: bx, y: barY, width: barW, height: barH), cornerWidth: barH / 2, cornerHeight: barH / 2, transform: nil)
        ctx.addPath(bp)
        ctx.setFillColor(barColors[i].cgColor)
        ctx.fillPath()
    }
    ctx.restoreGState()

    // Subtle glass rim
    ctx.addPath(path)
    ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.18).cgColor)
    ctx.setLineWidth(max(1.0, s * 0.015))
    ctx.strokePath()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024)
]

for (name, px) in specs {
    if let data = renderIcon(size: px) {
        let url = URL(fileURLWithPath: iconsetDir).appendingPathComponent(name)
        try? data.write(to: url)
    }
}
