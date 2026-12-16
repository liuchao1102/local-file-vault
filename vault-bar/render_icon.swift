import Cocoa

let size: CGFloat = 1024
let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon_1024.png"

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let ctx = NSGraphicsContext.current!.cgContext
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)

// Apple macOS Big Sur / Sequoia squircle inset
let inset: CGFloat = 100
let tileRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: 190, yRadius: 190)

// Soft studio drop shadow
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -26), blur: 52, color: NSColor(calibratedWhite: 0, alpha: 0.45).cgColor)
NSColor(calibratedWhite: 0.08, alpha: 1.0).setFill()
tilePath.fill()
ctx.restoreGState()

// Clip to squircle
ctx.saveGState()
tilePath.addClip()

// Deep Obsidian Titanium gradient
let bgGrad = NSGradient(colors: [
    NSColor(calibratedRed: 0.17, green: 0.19, blue: 0.24, alpha: 1),
    NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.12, alpha: 1),
    NSColor(calibratedRed: 0.04, green: 0.045, blue: 0.06, alpha: 1)
])!
bgGrad.draw(in: tileRect, angle: -90)

// Top subtle horizon sheen (representing macOS Menu Bar)
let barRect = CGRect(x: tileRect.minX, y: tileRect.maxY - 128, width: tileRect.width, height: 128)
let barGrad = NSGradient(colors: [
    NSColor(calibratedWhite: 1.0, alpha: 0.16),
    NSColor(calibratedWhite: 1.0, alpha: 0.04)
])!
barGrad.draw(in: barRect, angle: -90)

// Hairline menu bar divider
let div = NSBezierPath()
div.move(to: NSPoint(x: tileRect.minX, y: tileRect.maxY - 128))
div.line(to: NSPoint(x: tileRect.maxX, y: tileRect.maxY - 128))
div.lineWidth = 2.5
NSColor(calibratedWhite: 1.0, alpha: 0.16).setStroke()
div.stroke()

// Subtle 3 menu-bar status indicator pills on top bar
for i in 0..<3 {
    let px = tileRect.maxX - 108 - CGFloat(i) * 44
    let py = tileRect.maxY - 76
    let pill = NSBezierPath(ovalIn: CGRect(x: px, y: py, width: 18, height: 18))
    NSColor(calibratedWhite: 1.0, alpha: i == 0 ? 0.72 : 0.34).setFill()
    pill.fill()
}

// Radial studio glow behind V
let glowGrad = NSGradient(starting: NSColor(calibratedRed: 0.45, green: 0.65, blue: 1.0, alpha: 0.28),
                          ending: NSColor(calibratedRed: 0.45, green: 0.65, blue: 1.0, alpha: 0.0))!
glowGrad.draw(in: CGRect(x: 240, y: 200, width: 544, height: 544), relativeCenterPosition: .zero)

// Sculpted Platinum V emblem
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 32, color: NSColor(calibratedWhite: 1.0, alpha: 0.35).cgColor)
let vPath = NSBezierPath()
vPath.move(to: NSPoint(x: 334, y: 635))
vPath.line(to: NSPoint(x: 512, y: 315))
vPath.line(to: NSPoint(x: 690, y: 635))
vPath.lineWidth = 62
vPath.lineCapStyle = .round
vPath.lineJoinStyle = .round
NSColor(calibratedWhite: 0.96, alpha: 1.0).setStroke()
vPath.stroke()

// Luminous center dot
let dot = NSBezierPath(ovalIn: CGRect(x: 484, y: 584, width: 56, height: 56))
NSColor.white.setFill()
dot.fill()
ctx.restoreGState()

ctx.restoreGState()

// Metallic inner rim
tilePath.lineWidth = 5
NSColor(calibratedWhite: 1.0, alpha: 0.24).setStroke()
tilePath.stroke()

NSGraphicsContext.restoreGraphicsState()

if let png = rep.representation(using: .png, properties: [:]) {
    try png.write(to: URL(fileURLWithPath: outPath))
    print("Icon rendered: \(outPath)")
}
