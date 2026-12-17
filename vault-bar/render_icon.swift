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
ctx.interpolationQuality = .high

let cs = CGColorSpaceCreateDeviceRGB()

// macOS 标准 Squircle 图标尺寸与圆角比例
let inset: CGFloat = 96
let tileRect = CGRect(x: inset, y: inset, width: size - inset * 2, height: size - inset * 2)
let tilePath = NSBezierPath(roundedRect: tileRect, xRadius: 196, yRadius: 196)

// 1. 精致柔和的底部立体投影
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -24), blur: 48, color: NSColor(calibratedWhite: 0.0, alpha: 0.44).cgColor)
NSColor(calibratedRed: 0.06, green: 0.065, blue: 0.08, alpha: 1.0).setFill()
tilePath.fill()
ctx.restoreGState()

// 2. 裁切至圆角矩形内绘制纯正无缝深空钛黑金属质感（无任何矩形接缝）
ctx.saveGState()
tilePath.addClip()

// 主体曜石石墨线性渐变
let bgGrad = NSGradient(colorsAndLocations:
    (NSColor(calibratedRed: 0.23, green: 0.242, blue: 0.272, alpha: 1.0), 0.0),
    (NSColor(calibratedRed: 0.135, green: 0.142, blue: 0.162, alpha: 1.0), 0.42),
    (NSColor(calibratedRed: 0.068, green: 0.072, blue: 0.088, alpha: 1.0), 0.80),
    (NSColor(calibratedRed: 0.042, green: 0.045, blue: 0.056, alpha: 1.0), 1.0)
)!
bgGrad.draw(in: tileRect, angle: -56)

// 全画布无边界顶部柔和径向高光（完全消除矩形裁切痕迹）
let topGlowColors = [
    CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.20])!,
    CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.06])!,
    CGColor(colorSpace: cs, components: [1.0, 1.0, 1.0, 0.0])!
] as CFArray
if let topRadial = CGGradient(colorsSpace: cs, colors: topGlowColors, locations: [0.0, 0.45, 1.0]) {
    ctx.drawRadialGradient(
        topRadial,
        startCenter: CGPoint(x: 380, y: 920),
        startRadius: 0,
        endCenter: CGPoint(x: 420, y: 860),
        endRadius: 680,
        options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )
}

// 全画布无边界中心冷白星芒微光
let centerGlowColors = [
    CGColor(colorSpace: cs, components: [0.80, 0.86, 1.0, 0.16])!,
    CGColor(colorSpace: cs, components: [0.80, 0.86, 1.0, 0.0])!
] as CFArray
if let centerRadial = CGGradient(colorsSpace: cs, colors: centerGlowColors, locations: [0.0, 1.0]) {
    ctx.drawRadialGradient(
        centerRadial,
        startCenter: CGPoint(x: 512, y: 512),
        startRadius: 0,
        endCenter: CGPoint(x: 512, y: 512),
        endRadius: 360,
        options: [.drawsBeforeStartLocation]
    )
}

// 3. 居中精雕银白 V 徽标 + 顶谷圆点（柔和白光外晕 + 钛银渐层）
let vLeft = NSPoint(x: 344, y: 632)
let vBottom = NSPoint(x: 512, y: 342)
let vRight = NSPoint(x: 680, y: 632)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 0), blur: 36, color: NSColor(calibratedRed: 0.88, green: 0.92, blue: 1.0, alpha: 0.62).cgColor)
let vGlowPath = NSBezierPath()
vGlowPath.move(to: vLeft)
vGlowPath.line(to: vBottom)
vGlowPath.line(to: vRight)
vGlowPath.lineWidth = 54
vGlowPath.lineCapStyle = .round
vGlowPath.lineJoinStyle = .round
NSColor(calibratedWhite: 0.98, alpha: 0.98).setStroke()
vGlowPath.stroke()
ctx.restoreGState()

ctx.saveGState()
let cgVPath = CGMutablePath()
cgVPath.move(to: vLeft)
cgVPath.addLine(to: vBottom)
cgVPath.addLine(to: vRight)
let strokedV = cgVPath.copy(strokingWithWidth: 54, lineCap: .round, lineJoin: .round, miterLimit: 10)
ctx.addPath(strokedV)
ctx.clip()
let vFillGrad = NSGradient(colors: [
    NSColor(calibratedWhite: 1.0, alpha: 1.0),
    NSColor(calibratedRed: 0.93, green: 0.95, blue: 0.99, alpha: 1.0),
    NSColor(calibratedRed: 0.82, green: 0.86, blue: 0.93, alpha: 1.0)
])!
vFillGrad.draw(in: CGRect(x: 290, y: 290, width: 444, height: 400), angle: -90)
ctx.restoreGState()

// V 谷上方高光纯白圆点
ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: 0), blur: 24, color: NSColor(calibratedWhite: 1.0, alpha: 0.78).cgColor)
let dotRect = CGRect(x: 484, y: 598, width: 56, height: 56)
let dotPath = NSBezierPath(ovalIn: dotRect)
NSColor.white.setFill()
dotPath.fill()
ctx.restoreGState()

ctx.restoreGState()

// 4. 苹果金属切角镜面描边（顶部亮银白高光 -> 底部含蓄暗银边）
ctx.saveGState()
let rimRect = tileRect.insetBy(dx: 3.5, dy: 3.5)
let cgRimPath = CGPath(roundedRect: rimRect, cornerWidth: 192.5, cornerHeight: 192.5, transform: nil)
let strokedRim = cgRimPath.copy(strokingWithWidth: 7.5, lineCap: .round, lineJoin: .round, miterLimit: 10)
ctx.addPath(strokedRim)
ctx.clip()
let rimGrad = NSGradient(colorsAndLocations:
    (NSColor(calibratedWhite: 1.0, alpha: 0.78), 0.0),
    (NSColor(calibratedWhite: 0.92, alpha: 0.36), 0.36),
    (NSColor(calibratedWhite: 0.65, alpha: 0.14), 0.78),
    (NSColor(calibratedWhite: 1.0, alpha: 0.22), 1.0)
)!
rimGrad.draw(in: tileRect, angle: -72)
ctx.restoreGState()

NSGraphicsContext.restoreGraphicsState()

if let png = rep.representation(using: .png, properties: [:]) {
    try png.write(to: URL(fileURLWithPath: outPath))
    print("Icon rendered: \(outPath)")
}
