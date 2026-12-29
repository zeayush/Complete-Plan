import AppKit
// "icon DIR" draws the Mac icon, "icon DIR phone" the iPhone one: full square, no transparency.
let out = CommandLine.arguments[1], phone = CommandLine.arguments.count > 2
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for (n, px) in phone ? [("phone", 1024)] : [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: phone ? 3 : 4, hasAlpha: !phone, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: phone ? 32 : 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
    let s = CGFloat(px) / 1024
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ q: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: x * s, y: y * s, width: w * s, height: h * s), xRadius: q * s, yRadius: q * s) }
    NSColor(red: 0.98, green: 0.97, blue: 0.95, alpha: 1).setFill(); if phone { box(0, 0, 1024, 1024, 0).fill() } else { box(100, 100, 824, 824, 185).fill() }
    let ink = NSColor(red: 0.66, green: 0.26, blue: 0.12, alpha: 1)
    for (i, y) in [630, 452, 274].enumerated() {
        let y = CGFloat(y)
        if i < 2 { ink.setFill(); box(230, y, 120, 120, 30).fill()
            let c = NSBezierPath(); c.move(to: NSPoint(x: 260 * s, y: (y + 60) * s)); c.line(to: NSPoint(x: 283 * s, y: (y + 36) * s)); c.line(to: NSPoint(x: 322 * s, y: (y + 84) * s)); c.lineWidth = 17 * s; c.lineCapStyle = .round; c.lineJoinStyle = .round; NSColor.white.setStroke(); c.stroke()
        } else { ink.setStroke(); let b = box(239, y + 9, 102, 102, 24); b.lineWidth = 17 * s; b.stroke() }
        NSColor(white: 0.25, alpha: i < 2 ? 0.35 : 0.8).setFill(); box(415, y + 42, i == 1 ? 300 : 380, 36, 18).fill()
    }
    try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(out)/icon_\(n).png"))
}
