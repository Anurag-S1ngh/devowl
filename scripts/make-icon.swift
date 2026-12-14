// Draws DevOwl's app icon as vector art and writes Resources/AppIcon.icns.
// Run: swift scripts/make-icon.swift   (needs macOS; uses iconutil)
import AppKit

let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().deletingLastPathComponent()
let resources = root.appendingPathComponent("Resources")
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("DevOwl-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: resources, withIntermediateDirectories: true)

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

/// Draws the icon in a 1024×1024 coordinate space (origin bottom-left).
func drawIcon() {
    // Background tile: macOS icon grid, 824pt rounded square centred in 1024 with a soft shadow.
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x000000, 0.35)
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.shadowBlurRadius = 28
    shadow.set()
    color(0x1B1E3C).setFill()
    tilePath.fill()
    NSGraphicsContext.restoreGraphicsState()

    NSGraphicsContext.saveGraphicsState()
    tilePath.addClip()
    NSGradient(colors: [color(0x2C3170), color(0x15172E)])!.draw(in: tile, angle: -90)
    // Night-sky glow behind the owl.
    NSGradient(colors: [color(0x6C74FF, 0.35), color(0x6C74FF, 0)])!
        .draw(in: NSBezierPath(ovalIn: NSRect(x: 172, y: 230, width: 680, height: 680)), relativeCenterPosition: .zero)
    // Disk platter the owl perches on: owl watching your disk.
    let platter = NSRect(x: 170, y: 40, width: 684, height: 250)
    NSGradient(colors: [color(0x9AA3C7), color(0x5B6390)])!.draw(in: NSBezierPath(ovalIn: platter), angle: -90)
    color(0x3A4068).setStroke()
    for inset in [70.0, 140.0] {
        let ring = NSBezierPath(ovalIn: platter.insetBy(dx: inset * 1.6, dy: inset * 0.55))
        ring.lineWidth = 6
        ring.stroke()
    }
    NSGraphicsContext.restoreGraphicsState()

    // Body
    let body = NSBezierPath()
    body.move(to: NSPoint(x: 512, y: 215))
    body.curve(to: NSPoint(x: 300, y: 520), controlPoint1: NSPoint(x: 360, y: 215), controlPoint2: NSPoint(x: 290, y: 360))
    body.line(to: NSPoint(x: 300, y: 650))
    // Left ear tuft
    body.line(to: NSPoint(x: 330, y: 800))
    body.line(to: NSPoint(x: 420, y: 700))
    body.curve(to: NSPoint(x: 604, y: 700), controlPoint1: NSPoint(x: 470, y: 720), controlPoint2: NSPoint(x: 554, y: 720))
    // Right ear tuft
    body.line(to: NSPoint(x: 694, y: 800))
    body.line(to: NSPoint(x: 724, y: 650))
    body.line(to: NSPoint(x: 724, y: 520))
    body.curve(to: NSPoint(x: 512, y: 215), controlPoint1: NSPoint(x: 734, y: 360), controlPoint2: NSPoint(x: 664, y: 215))
    body.close()
    NSGradient(colors: [color(0xC98A4B), color(0x8A552B)])!.draw(in: body, angle: -90)

    // Belly with feather chevrons
    let belly = NSBezierPath(ovalIn: NSRect(x: 395, y: 235, width: 234, height: 250))
    color(0xF1D9B5).setFill()
    belly.fill()
    color(0xC9A27A).setStroke()
    for (y, w) in [(420.0, 70.0), (370.0, 90.0), (320.0, 80.0)] {
        for x in stride(from: 512 - w, through: 512 + w, by: w) {
            let v = NSBezierPath()
            v.move(to: NSPoint(x: x - 22, y: y + 14))
            v.line(to: NSPoint(x: x, y: y))
            v.line(to: NSPoint(x: x + 22, y: y + 14))
            v.lineWidth = 9
            v.lineCapStyle = .round
            v.lineJoinStyle = .round
            v.stroke()
        }
    }

    // Eyes: big, bright, watchful
    for cx in [420.0, 604.0] {
        let center = NSPoint(x: cx, y: 575)
        func circle(_ r: CGFloat) -> NSBezierPath {
            NSBezierPath(ovalIn: NSRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2))
        }
        color(0xF1D9B5).setFill(); circle(98).fill()
        NSGradient(colors: [color(0xFFD54A), color(0xF29A1F)])!.draw(in: circle(72), angle: -90)
        color(0x15172E).setFill(); circle(38).fill()
        color(0xFFFFFF, 0.95).setFill()
        NSBezierPath(ovalIn: NSRect(x: center.x + 6, y: center.y + 12, width: 20, height: 20)).fill()
    }

    // Beak
    let beak = NSBezierPath()
    beak.move(to: NSPoint(x: 482, y: 520))
    beak.line(to: NSPoint(x: 542, y: 520))
    beak.line(to: NSPoint(x: 512, y: 462))
    beak.close()
    color(0xF29A1F).setFill()
    beak.fill()
}

let sizes: [(Int, String)] = [
    (16, "16x16"), (32, "16x16@2x"), (32, "32x32"), (64, "32x32@2x"),
    (128, "128x128"), (256, "128x128@2x"), (256, "256x256"), (512, "256x256@2x"),
    (512, "512x512"), (1024, "512x512@2x"),
]

for (px, name) in sizes {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = NSSize(width: px, height: px)
    NSGraphicsContext.saveGraphicsState()
    let context = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = context
    context.imageInterpolation = .high
    let scale = CGFloat(px) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    try rep.representation(using: .png, properties: [:])!
        .write(to: iconset.appendingPathComponent("icon_\(name).png"))
    if px == 1024 && name == "512x512@2x" {
        try rep.representation(using: .png, properties: [:])!.write(to: resources.appendingPathComponent("AppIcon.png"))
    }
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", resources.appendingPathComponent("AppIcon.icns").path]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
print(iconutil.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns and Resources/AppIcon.png" : "iconutil failed")
