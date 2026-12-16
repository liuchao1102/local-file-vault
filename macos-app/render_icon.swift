import Cocoa
import CoreGraphics

let size: CGFloat = 1024
let intSize = Int(size)
let colorSpace = CGColorSpaceCreateDeviceRGB()

func makeCtx() -> CGContext {
  let ctx = CGContext(
    data: nil,
    width: intSize,
    height: intSize,
    bitsPerComponent: 8,
    bytesPerRow: intSize * 4,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
  )!
  ctx.setAllowsAntialiasing(true)
  ctx.setShouldAntialias(true)
  ctx.interpolationQuality = .high
  return ctx
}

// 3-pass 分离式均值模糊（数学上等价于标准高斯模糊）+ 光学饱和度微提，纯 CPU 零依赖毫秒级出图
func makeFrostedBackdrop(from srcCtx: CGContext, radius: Int, satBoost: Double) -> CGImage {
  let w = intSize
  let h = intSize
  let count = w * h * 4
  guard let rawPtr = srcCtx.data else { fatalError("srcCtx.data nil") }
  let srcBytes = rawPtr.bindMemory(to: UInt8.self, capacity: count)
  var bufA = [Double](repeating: 0, count: count)
  var bufB = [Double](repeating: 0, count: count)
  for i in 0..<count { bufA[i] = Double(srcBytes[i]) }

  func blurH(_ input: [Double], _ output: inout [Double], r: Int) {
    let inv = 1.0 / Double(2 * r + 1)
    for y in 0..<h {
      let row = y * w * 4
      var sr = 0.0, sg = 0.0, sb = 0.0, sa = 0.0
      for k in -r...r {
        let x = min(w - 1, max(0, k))
        let idx = row + x * 4
        sr += input[idx]; sg += input[idx + 1]; sb += input[idx + 2]; sa += input[idx + 3]
      }
      for x in 0..<w {
        let outIdx = row + x * 4
        output[outIdx] = sr * inv
        output[outIdx + 1] = sg * inv
        output[outIdx + 2] = sb * inv
        output[outIdx + 3] = sa * inv
        let xOld = max(0, x - r)
        let xNew = min(w - 1, x + r + 1)
        let iOld = row + xOld * 4
        let iNew = row + xNew * 4
        sr += input[iNew] - input[iOld]
        sg += input[iNew + 1] - input[iOld + 1]
        sb += input[iNew + 2] - input[iOld + 2]
        sa += input[iNew + 3] - input[iOld + 3]
      }
    }
  }

  func blurV(_ input: [Double], _ output: inout [Double], r: Int) {
    let inv = 1.0 / Double(2 * r + 1)
    for x in 0..<w {
      var sr = 0.0, sg = 0.0, sb = 0.0, sa = 0.0
      for k in -r...r {
        let y = min(h - 1, max(0, k))
        let idx = (y * w + x) * 4
        sr += input[idx]; sg += input[idx + 1]; sb += input[idx + 2]; sa += input[idx + 3]
      }
      for y in 0..<h {
        let outIdx = (y * w + x) * 4
        output[outIdx] = sr * inv
        output[outIdx + 1] = sg * inv
        output[outIdx + 2] = sb * inv
        output[outIdx + 3] = sa * inv
        let yOld = max(0, y - r)
        let yNew = min(h - 1, y + r + 1)
        let iOld = (yOld * w + x) * 4
        let iNew = (yNew * w + x) * 4
        sr += input[iNew] - input[iOld]
        sg += input[iNew + 1] - input[iOld + 1]
        sb += input[iNew + 2] - input[iOld + 2]
        sa += input[iNew + 3] - input[iOld + 3]
      }
    }
  }

  for _ in 0..<3 {
    blurH(bufA, &bufB, r: radius)
    blurV(bufB, &bufA, r: radius)
  }

  let outCtx = makeCtx()
  let outPtr = outCtx.data!.bindMemory(to: UInt8.self, capacity: count)
  for p in 0..<(w * h) {
    let i = p * 4
    let r = bufA[i], g = bufA[i + 1], b = bufA[i + 2], a = bufA[i + 3]
    let lum = 0.299 * r + 0.587 * g + 0.114 * b
    let nr = min(255.0, max(0.0, lum + (r - lum) * satBoost + 10.0))
    let ng = min(255.0, max(0.0, lum + (g - lum) * satBoost + 10.0))
    let nb = min(255.0, max(0.0, lum + (b - lum) * satBoost + 12.0))
    outPtr[i] = UInt8(nr)
    outPtr[i + 1] = UInt8(ng)
    outPtr[i + 2] = UInt8(nb)
    outPtr[i + 3] = UInt8(min(255.0, max(0.0, a)))
  }
  return outCtx.makeImage()!
}

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
  CGColor(colorSpace: colorSpace, components: [r / 255.0, g / 255.0, b / 255.0, a])!
}

// Apple Big Sur / Sequoia / Liquid Glass 规范连续曲率圆角方框
func makeSquirclePath(rect: CGRect, radius: CGFloat) -> CGPath {
  return CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// 标志性 Vault 左低右高弧形阶梯前盖轮廓（超顺滑工业级贝塞尔曲线）
func makeFrontFlapPath() -> CGPath {
  let p = CGMutablePath()
  let left: CGFloat = 192
  let right: CGFloat = 832
  let bottom: CGFloat = 248
  let lowTop: CGFloat = 534
  let highTop: CGFloat = 592
  let r: CGFloat = 62

  p.move(to: CGPoint(x: left + r, y: lowTop))
  p.addLine(to: CGPoint(x: 404, y: lowTop))
  p.addCurve(
    to: CGPoint(x: 516, y: highTop),
    control1: CGPoint(x: 454, y: lowTop),
    control2: CGPoint(x: 466, y: highTop)
  )
  p.addLine(to: CGPoint(x: right - r, y: highTop))
  p.addArc(tangent1End: CGPoint(x: right, y: highTop), tangent2End: CGPoint(x: right, y: highTop - r), radius: r)
  p.addLine(to: CGPoint(x: right, y: bottom + r))
  p.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - r, y: bottom), radius: r)
  p.addLine(to: CGPoint(x: left + r, y: bottom))
  p.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom + r), radius: r)
  p.addLine(to: CGPoint(x: left, y: lowTop - r))
  p.addArc(tangent1End: CGPoint(x: left, y: lowTop), tangent2End: CGPoint(x: left + r, y: lowTop), radius: r)
  p.closeSubpath()
  return p
}

// 背板轮廓（带优雅左侧文件夹标签耳）
func makeBackPlatePath() -> CGPath {
  let p = CGMutablePath()
  let left: CGFloat = 204
  let right: CGFloat = 820
  let bottom: CGFloat = 264
  let tabTop: CGFloat = 744
  let bodyTop: CGFloat = 684
  let r: CGFloat = 58

  p.move(to: CGPoint(x: left + r, y: tabTop))
  p.addLine(to: CGPoint(x: 406, y: tabTop))
  p.addCurve(
    to: CGPoint(x: 500, y: bodyTop),
    control1: CGPoint(x: 448, y: tabTop),
    control2: CGPoint(x: 460, y: bodyTop)
  )
  p.addLine(to: CGPoint(x: right - r, y: bodyTop))
  p.addArc(tangent1End: CGPoint(x: right, y: bodyTop), tangent2End: CGPoint(x: right, y: bodyTop - r), radius: r)
  p.addLine(to: CGPoint(x: right, y: bottom + r))
  p.addArc(tangent1End: CGPoint(x: right, y: bottom), tangent2End: CGPoint(x: right - r, y: bottom), radius: r)
  p.addLine(to: CGPoint(x: left + r, y: bottom))
  p.addArc(tangent1End: CGPoint(x: left, y: bottom), tangent2End: CGPoint(x: left, y: bottom + r), radius: r)
  p.addLine(to: CGPoint(x: left, y: tabTop - r))
  p.addArc(tangent1End: CGPoint(x: left, y: tabTop), tangent2End: CGPoint(x: left + r, y: tabTop), radius: r)
  p.closeSubpath()
  return p
}

// =========================================================================
// PASS 1: 绘制底层场景（深邃丝绸钛灰底座 + 文件夹背板 + 3 张宝石色与珍珠白层叠文件卡）
// =========================================================================
let pad: CGFloat = 94
let boxRect = CGRect(x: pad, y: pad, width: size - pad * 2, height: size - pad * 2)
let squircle = makeSquirclePath(rect: boxRect, radius: 192)
let backPath = makeBackPlatePath()
let frontPath = makeFrontFlapPath()

let sceneCtx = makeCtx()

// 仅在圆角方框内部绘制完整光影底图（方便之后提取真实高斯模糊磨砂折射层）
sceneCtx.saveGState()
sceneCtx.addPath(squircle)
sceneCtx.clip()

// Apple Pro 深空黑钛金属柔光背景（干净、克制、无任何杂乱网格）
if let bgGrad = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(42, 47, 62, 1), rgba(22, 25, 34, 1), rgba(11, 13, 19, 1)] as CFArray,
  locations: [0.0, 0.48, 1.0]
) {
  sceneCtx.drawLinearGradient(
    bgGrad,
    start: CGPoint(x: size * 0.5, y: size - pad),
    end: CGPoint(x: size * 0.5, y: pad),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
  )
}

// 顶部柔和摄影棚顶光晕
if let topStudio = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(148, 163, 210, 0.22), rgba(99, 102, 241, 0.06), rgba(0, 0, 0, 0)] as CFArray,
  locations: [0.0, 0.45, 1.0]
) {
  sceneCtx.drawRadialGradient(
    topStudio,
    startCenter: CGPoint(x: 512, y: 860), startRadius: 0,
    endCenter: CGPoint(x: 512, y: 860), endRadius: 560,
    options: [.drawsBeforeStartLocation]
  )
}

// 底部微弱环境蓝紫反射光
if let botGlow = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(79, 70, 229, 0.24), rgba(0, 0, 0, 0)] as CFArray,
  locations: [0.0, 1.0]
) {
  sceneCtx.drawRadialGradient(
    botGlow,
    startCenter: CGPoint(x: 512, y: 240), startRadius: 0,
    endCenter: CGPoint(x: 512, y: 240), endRadius: 420,
    options: [.drawsBeforeStartLocation]
  )
}

// 1. 文件夹阳极氧化铝/深蓝钛背板 + 接触投影
sceneCtx.saveGState()
sceneCtx.setShadow(offset: CGSize(width: 0, height: -28), blur: 52, color: rgba(0, 0, 0, 0.62))
sceneCtx.addPath(backPath)
sceneCtx.setFillColor(rgba(28, 36, 56, 1))
sceneCtx.fillPath()
sceneCtx.restoreGState()

sceneCtx.saveGState()
sceneCtx.addPath(backPath)
sceneCtx.clip()
if let backGrad = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(74, 96, 152, 1), rgba(38, 49, 82, 1), rgba(18, 22, 36, 1)] as CFArray,
  locations: [0.0, 0.48, 1.0]
) {
  sceneCtx.drawLinearGradient(backGrad, start: CGPoint(x: 512, y: 744), end: CGPoint(x: 512, y: 264), options: [])
}
sceneCtx.restoreGState()

// 背板顶缘精密切角高光
sceneCtx.saveGState()
sceneCtx.addPath(backPath)
sceneCtx.setStrokeColor(rgba(255, 255, 255, 0.24))
sceneCtx.setLineWidth(3)
sceneCtx.strokePath()
sceneCtx.restoreGState()

// 2. 三层优雅叠放的彩色/珍珠白立体档案页（色彩在磨砂前盖后方透出梦幻苹果液态玻璃折光！）
func drawSheet(
  ctx: CGContext,
  cx: CGFloat, cy: CGFloat, w: CGFloat, h: CGFloat,
  angle: CGFloat, radius: CGFloat,
  colors: [CGColor],
  strokeAlpha: CGFloat
) {
  ctx.saveGState()
  ctx.translateBy(x: cx, y: cy)
  ctx.rotate(by: angle)
  let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
  let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

  ctx.saveGState()
  ctx.setShadow(offset: CGSize(width: 0, height: -14), blur: 30, color: rgba(0, 0, 0, 0.42))
  ctx.addPath(path)
  ctx.setFillColor(colors[0])
  ctx.fillPath()
  ctx.restoreGState()

  ctx.saveGState()
  ctx.addPath(path)
  ctx.clip()
  if let g = CGGradient(colorsSpace: colorSpace, colors: colors as CFArray, locations: [0.0, 1.0]) {
    ctx.drawLinearGradient(g, start: CGPoint(x: -w * 0.25, y: h / 2), end: CGPoint(x: w * 0.35, y: -h / 2), options: [])
  }
  ctx.restoreGState()

  ctx.addPath(path)
  ctx.setStrokeColor(rgba(255, 255, 255, strokeAlpha))
  ctx.setLineWidth(3)
  ctx.strokePath()
  ctx.restoreGState()
}

// 后层左卡：暖珊瑚玫瑰丝绸玻璃（呼应影音视觉资产）
drawSheet(
  ctx: sceneCtx,
  cx: 382, cy: 528, w: 310, h: 318,
  angle: 0.085, radius: 38,
  colors: [rgba(251, 113, 133, 1), rgba(225, 29, 72, 1)],
  strokeAlpha: 0.42
)

// 中层右卡：通透苹果蓝宝石渐变玻璃（呼应空间 3D 与音频资产）
drawSheet(
  ctx: sceneCtx,
  cx: 644, cy: 534, w: 316, h: 326,
  angle: -0.075, radius: 38,
  colors: [rgba(96, 165, 250, 1), rgba(79, 70, 229, 1)],
  strokeAlpha: 0.46
)

// 前层中卡：纯净苹果珍珠白高质感纸页（在顶部形成高辨识度极简层次）
drawSheet(
  ctx: sceneCtx,
  cx: 506, cy: 508, w: 356, h: 328,
  angle: 0.015, radius: 40,
  colors: [rgba(255, 255, 255, 1), rgba(226, 234, 246, 1)],
  strokeAlpha: 0.92
)

sceneCtx.restoreGState()

// =========================================================================
// PASS 2: 3-pass 分离高斯模糊生成真实 Apple 液态磨砂玻璃光学折射底图！
// =========================================================================
guard let sceneImage = sceneCtx.makeImage() else { fatalError("sceneImage failed") }
let frostedBackdrop = makeFrostedBackdrop(from: sceneCtx, radius: 26, satBoost: 1.42)

// =========================================================================
// PASS 3: 最终合成（macOS 圆角外投影 + 底层清晰档案页 + 真实液态磨砂前盖 + 精密镜面切角）
// =========================================================================
let finalCtx = makeCtx()

// Apple 图标外框柔和环境投影
finalCtx.saveGState()
finalCtx.setShadow(offset: CGSize(width: 0, height: -20), blur: 44, color: rgba(0, 0, 0, 0.48))
finalCtx.addPath(squircle)
finalCtx.setFillColor(rgba(14, 16, 24, 1))
finalCtx.fillPath()
finalCtx.restoreGState()

finalCtx.saveGState()
finalCtx.addPath(squircle)
finalCtx.clip()

// 1. 绘制清晰底层与 3 张彩色/珍珠白内页
finalCtx.draw(sceneImage, in: CGRect(x: 0, y: 0, width: size, height: size))

// 2. 前盖在下方内页上投下的柔和接触阴影
finalCtx.saveGState()
finalCtx.setShadow(offset: CGSize(width: 0, height: -24), blur: 46, color: rgba(0, 0, 0, 0.56))
finalCtx.addPath(frontPath)
finalCtx.setFillColor(rgba(14, 18, 30, 0.45))
finalCtx.fillPath()
finalCtx.restoreGState()

// 3. 裁切到标志性阶梯弧形前盖内，填入真实 CIGaussianBlur 光学磨砂玻璃折射层！
finalCtx.saveGState()
finalCtx.addPath(frontPath)
finalCtx.clip()

// 3a. 真实光学毛玻璃模糊折射背景（底部三张彩色卡片透出丝滑渐变光韵！）
finalCtx.draw(frostedBackdrop, in: CGRect(x: 0, y: 0, width: size, height: size))

// 3b. 半透明烟熏蓝灰液态玻璃基底，增强层次质感与对比度（全幅延展零斜切接缝）
if let glassTint = CGGradient(
  colorsSpace: colorSpace,
  colors: [
    rgba(255, 255, 255, 0.16),
    rgba(195, 212, 242, 0.1),
    rgba(18, 24, 42, 0.52)
  ] as CFArray,
  locations: [0.0, 0.45, 1.0]
) {
  finalCtx.drawLinearGradient(
    glassTint,
    start: CGPoint(x: 512, y: 592),
    end: CGPoint(x: 512, y: 248),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
  )
}

// 3c. 顶部玻璃漫射柔光（像苹果摄影棚柔光箱打在磨砂玻璃顶缘）
if let topSpecular = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(255, 255, 255, 0.42), rgba(255, 255, 255, 0.08), rgba(255, 255, 255, 0.0)] as CFArray,
  locations: [0.0, 0.32, 1.0]
) {
  finalCtx.drawRadialGradient(
    topSpecular,
    startCenter: CGPoint(x: 380, y: 615), startRadius: 0,
    endCenter: CGPoint(x: 380, y: 615), endRadius: 410,
    options: [.drawsBeforeStartLocation]
  )
}

// 3d. 底部微弱内凹暗角增强玻璃厚度感
if let innerDepth = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(0, 0, 0, 0.0), rgba(5, 8, 18, 0.44)] as CFArray,
  locations: [0.58, 1.0]
) {
  finalCtx.drawLinearGradient(innerDepth, start: CGPoint(x: 512, y: 592), end: CGPoint(x: 512, y: 248), options: [])
}

// 3e. 极简精密钛金属水平推槽凹刻（零文字、零卡通装饰，纯粹工业硬件美学）
let notchRect = CGRect(x: 446, y: 312, width: 132, height: 14)
let notchPath = CGPath(roundedRect: notchRect, cornerWidth: 7, cornerHeight: 7, transform: nil)
finalCtx.saveGState()
finalCtx.addPath(notchPath)
finalCtx.setFillColor(rgba(255, 255, 255, 0.34))
finalCtx.fillPath()
finalCtx.restoreGState()

finalCtx.restoreGState() // end frontPath clip

// 4. 前盖精密钻石切角光学棱边（全幅顺滑渐变，零截断）
finalCtx.saveGState()
finalCtx.addPath(frontPath)
finalCtx.setLineWidth(5.0)
finalCtx.replacePathWithStrokedPath()
finalCtx.clip()
if let bevelGrad = CGGradient(
  colorsSpace: colorSpace,
  colors: [
    rgba(255, 255, 255, 0.86),
    rgba(219, 234, 254, 0.46),
    rgba(148, 163, 184, 0.18),
    rgba(255, 255, 255, 0.34)
  ] as CFArray,
  locations: [0.0, 0.32, 0.74, 1.0]
) {
  finalCtx.drawLinearGradient(
    bevelGrad,
    start: CGPoint(x: 200, y: 592),
    end: CGPoint(x: 824, y: 248),
    options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
  )
}
finalCtx.restoreGState()

// 5. 图标外框 1.5px Apple 标志性顶缘玻璃高光描边
finalCtx.restoreGState() // end squircle clip
finalCtx.saveGState()
finalCtx.addPath(squircle)
finalCtx.setLineWidth(3.5)
finalCtx.replacePathWithStrokedPath()
finalCtx.clip()
if let outerRim = CGGradient(
  colorsSpace: colorSpace,
  colors: [rgba(255, 255, 255, 0.32), rgba(255, 255, 255, 0.08), rgba(255, 255, 255, 0.14)] as CFArray,
  locations: [0.0, 0.5, 1.0]
) {
  finalCtx.drawLinearGradient(outerRim, start: CGPoint(x: 512, y: size - pad), end: CGPoint(x: 512, y: pad), options: [])
}
finalCtx.restoreGState()

guard let outCG = finalCtx.makeImage() else { fatalError("Failed to make final image") }
let rep = NSBitmapImageRep(cgImage: outCG)
guard let pngData = rep.representation(using: .png, properties: [:]) else { fatalError("Failed PNG encode") }

let outPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon_1024.png"
try pngData.write(to: URL(fileURLWithPath: outPath))
print("Rendered Apple Liquid-Glass icon to \(outPath)")
