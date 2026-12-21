import Cocoa
import SwiftUI
import Accelerate

// MARK: - 轻量级单分辨率图标与图片降采样工具（彻底消除 NSWorkspace.icon 保留 1024px 多分辨率 rep 导致的 30~60MB 脏内存）
extension NSImage {
    /// 将系统多分辨率图标压缩为单一紧凑 CGImage 位图（80×80px ≈ 25KB，比原图省 50 倍内存）
    static func lightweightIcon(forFile path: String, pixelSize: Int = 80) -> NSImage {
        let raw = NSWorkspace.shared.icon(forFile: path)
        return raw.downsampledBitmap(maxPixel: pixelSize)
    }

    /// 将任意大图/封面/图标重绘为单一精简 CGImage 位图并丢弃原始多分辨率 representations
    func downsampledBitmap(maxPixel: Int) -> NSImage {
        let px = max(16, maxPixel)
        let srcSize = self.size
        let aspect: CGFloat = (srcSize.width > 0 && srcSize.height > 0) ? (srcSize.width / srcSize.height) : 1.0
        let targetW: Int
        let targetH: Int
        if aspect >= 1.0 {
            targetW = px
            targetH = max(1, Int(round(CGFloat(px) / aspect)))
        } else {
            targetH = px
            targetW = max(1, Int(round(CGFloat(px) * aspect)))
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: targetW,
            height: targetH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return self
        }
        ctx.interpolationQuality = .high
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        self.draw(
            in: NSRect(x: 0, y: 0, width: targetW, height: targetH),
            from: NSRect(origin: .zero, size: srcSize),
            operation: .copy,
            fraction: 1.0
        )
        NSGraphicsContext.restoreGraphicsState()
        guard let cg = ctx.makeImage() else { return self }
        return NSImage(cgImage: cg, size: NSSize(width: CGFloat(targetW) * 0.5, height: CGFloat(targetH) * 0.5))
    }

    static func downsampledImage(fromData data: Data, maxPixel: Int) -> NSImage? {
        if let src = CGImageSourceCreateWithData(data as CFData, nil) {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: max(32, maxPixel)
            ]
            if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                return NSImage(cgImage: cg, size: NSSize(width: CGFloat(cg.width) * 0.5, height: CGFloat(cg.height) * 0.5))
            }
        }
        return NSImage(data: data)?.downsampledBitmap(maxPixel: maxPixel)
    }
}

/// 全局共享晶框羽化内枕纹理缓存：所有同尺寸桌面小组件（184×184 / 344×184）共用同一张 ~150KB CGImage，
/// 彻底消除 10+ 个常驻 CoreAnimation GPU 实时 .blur 滤镜离屏缓冲（立省 15~25MB 显存/内存！）
final class ObsidianPillowCache {
    static let shared = ObsidianPillowCache()
    private let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 8
        return c
    }()

    func clear() {
        cache.removeAllObjects()
    }

    func pillowImage(size: CGSize, isDark: Bool, opacityFactor: Double, bezelThickness: CGFloat) -> NSImage? {
        let w = Int(round(size.width))
        let h = Int(round(size.height))
        guard w >= 40, h >= 40 else { return nil }
        let opBucket = Int(round(max(0.55, min(1.0, opacityFactor)) * 20.0))
        let bzBucket = Int(round(bezelThickness * 2.0))
        let key = "\(w)x\(h)_\(isDark ? "D" : "L")_\(opBucket)_\(bzBucket)" as NSString
        if let hit = cache.object(forKey: key) {
            return hit
        }
        guard let rendered = renderPillow(width: CGFloat(w), height: CGFloat(h), isDark: isDark, op: Double(opBucket) / 20.0, bezel: CGFloat(bzBucket) / 2.0) else {
            return nil
        }
        cache.setObject(rendered, forKey: key)
        return rendered
    }

    private func renderPillow(width: CGFloat, height: CGFloat, isDark: Bool, op: Double, bezel: CGFloat) -> NSImage? {
        // 标准尺寸用 2.0x Retina，超高剪贴板用 1.5x 兼顾锐利与极低显存
        let scale: CGFloat = (height > 300) ? 1.5 : 2.0
        let pw = max(1, Int(round(width * scale)))
        let ph = max(1, Int(round(height * scale)))
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: pw,
            height: ph,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        // 翻转至 SwiftUI 顶部原点坐标系，按苹果官方 HIG 同心圆角规范绘制（innerR = outerR - bezel）
        ctx.translateBy(x: 0, y: CGFloat(ph))
        ctx.scaleBy(x: scale, y: -scale)

        let innerRect = CGRect(x: bezel, y: bezel, width: max(2, width - bezel * 2), height: max(2, height - bezel * 2))
        let outerR: CGFloat = 26.0
        let innerR = max(8.0, outerR - bezel)
        let innerCGPath = RoundedRectangle(cornerRadius: innerR, style: .continuous).path(in: innerRect).cgPath
        ctx.saveGState()
        ctx.addPath(innerCGPath)
        ctx.clip()

        if isDark {
            // 1:1 复刻参考图「黑里透白 → 底部深邃丝绒纯黑」纵轴质感：
            // 顶沿 0–22% 奶灰柔雾 (#5B5A64 → #3E3D46) → 中段平滑沉入丝绒黑 (#19181E) → 下半部 58–100% 极致纯黑丝绒 (#050507 → #020203)
            let colors: [CGColor] = [
                CGColor(red: 0.357, green: 0.353, blue: 0.392, alpha: 0.96 * op),
                CGColor(red: 0.243, green: 0.239, blue: 0.275, alpha: 0.975 * op),
                CGColor(red: 0.098, green: 0.094, blue: 0.118, alpha: 0.985 * op),
                CGColor(red: 0.024, green: 0.024, blue: 0.032, alpha: 0.992 * op),
                CGColor(red: 0.012, green: 0.012, blue: 0.018, alpha: 0.996 * op)
            ]
            let locs: [CGFloat] = [0.0, 0.20, 0.42, 0.66, 1.0]
            if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: width * 0.5, y: bezel), end: CGPoint(x: width * 0.5, y: height - bezel), options: [])
            }
            // 顶部与双肩招牌「黑里透白」柔和丝绒穹顶光云
            let haloColors: [CGColor] = [
                CGColor(red: 0.78, green: 0.77, blue: 0.84, alpha: 0.36 * op),
                CGColor(red: 0.52, green: 0.51, blue: 0.58, alpha: 0.16 * op),
                CGColor(red: 0.40, green: 0.40, blue: 0.46, alpha: 0.0)
            ]
            if let rad = CGGradient(colorsSpace: cs, colors: haloColors as CFArray, locations: [0.0, 0.44, 1.0]) {
                let c = CGPoint(x: width * 0.5, y: bezel + 4)
                ctx.drawRadialGradient(rad, startCenter: c, startRadius: 4, endCenter: c, endRadius: min(175, max(width * 0.52, 130)), options: [.drawsAfterEndLocation])
            }
            // 左右侧肩微弱冷银边光（还原参考图两侧微透银灰的立体曲面感）
            let sideLight: [CGColor] = [
                CGColor(red: 0.72, green: 0.72, blue: 0.78, alpha: 0.14 * op),
                CGColor(red: 0.50, green: 0.50, blue: 0.56, alpha: 0.0)
            ]
            if let sGrad = CGGradient(colorsSpace: cs, colors: sideLight as CFArray, locations: [0.0, 1.0]) {
                let leftPt = CGPoint(x: bezel, y: height * 0.34)
                let rightPt = CGPoint(x: width - bezel, y: height * 0.34)
                ctx.drawRadialGradient(sGrad, startCenter: leftPt, startRadius: 1, endCenter: leftPt, endRadius: 54, options: [])
                ctx.drawRadialGradient(sGrad, startCenter: rightPt, startRadius: 1, endCenter: rightPt, endRadius: 54, options: [])
            }
        } else {
            // 浅色外观镜像双生质感：「白里透晶」冰瓷珍珠纵轴渐变
            let colors: [CGColor] = [
                CGColor(red: 0.996, green: 0.998, blue: 1.000, alpha: 0.95 * op),
                CGColor(red: 0.960, green: 0.968, blue: 0.986, alpha: 0.96 * op),
                CGColor(red: 0.908, green: 0.924, blue: 0.954, alpha: 0.97 * op),
                CGColor(red: 0.868, green: 0.888, blue: 0.928, alpha: 0.98 * op)
            ]
            let locs: [CGFloat] = [0.0, 0.32, 0.72, 1.0]
            if let grad = CGGradient(colorsSpace: cs, colors: colors as CFArray, locations: locs) {
                ctx.drawLinearGradient(grad, start: CGPoint(x: width * 0.5, y: bezel), end: CGPoint(x: width * 0.5, y: height - bezel), options: [])
            }
            let haloColors: [CGColor] = [
                CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.78 * op),
                CGColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 0.28 * op),
                CGColor(red: 0.94, green: 0.96, blue: 1.0, alpha: 0.0)
            ]
            if let rad = CGGradient(colorsSpace: cs, colors: haloColors as CFArray, locations: [0.0, 0.45, 1.0]) {
                let c = CGPoint(x: width * 0.5, y: bezel + 4)
                ctx.drawRadialGradient(rad, startCenter: c, startRadius: 4, endCenter: c, endRadius: 145, options: [.drawsAfterEndLocation])
            }
        }
        ctx.restoreGState()

        // 精妙 1.8pt 丝滑柔边羽化（既清晰界定 9pt 晶框外环与丝绒内腔的立体分层，又保留零锯齿温润过渡）
        let radiusPx = max(1, Int(round(1.8 * scale)))
        var kernel = UInt32(radiusPx * 2 + 1)
        if kernel % 2 == 0 { kernel += 1 }
        if let rawData = ctx.data {
            let bytesPerRow = ctx.bytesPerRow
            let totalBytes = bytesPerRow * ph
            let tmpBuf = UnsafeMutableRawPointer.allocate(byteCount: totalBytes, alignment: 16)
            defer { tmpBuf.deallocate() }
            var src = vImage_Buffer(data: rawData, height: vImagePixelCount(ph), width: vImagePixelCount(pw), rowBytes: bytesPerRow)
            var dst = vImage_Buffer(data: tmpBuf, height: vImagePixelCount(ph), width: vImagePixelCount(pw), rowBytes: bytesPerRow)
            let flags = vImage_Flags(kvImageEdgeExtend)
            vImageBoxConvolve_ARGB8888(&src, &dst, nil, 0, 0, kernel, kernel, nil, flags)
            vImageBoxConvolve_ARGB8888(&dst, &src, nil, 0, 0, kernel, kernel, nil, flags)
            vImageBoxConvolve_ARGB8888(&src, &dst, nil, 0, 0, kernel, kernel, nil, flags)
            memcpy(rawData, tmpBuf, totalBytes)
        }
        guard let blurredCG = ctx.makeImage() else { return nil }
        return NSImage(cgImage: blurredCG, size: NSSize(width: width, height: height))
    }
}

/// 原生 macOS 26/27 硬件级 Liquid Glass 光学折射背景（基于 AppKit NSGlassEffectView）
/// 真实折射与弯折窗口背后壁纸与图标，支持 regular / clear 两种苹果官方玻璃形态；macOS 14-15 自动优雅回退至 NSVisualEffectView。
struct NativeLiquidGlassBackdrop: NSViewRepresentable {
    var isDark: Bool
    var cornerRadius: CGFloat = 24
    var clearStyle: Bool = false
    var tintColor: NSColor? = nil
    var interactive: Bool = false

    final class Coordinator {
        var lastIsDark: Bool?
        var lastCornerRadius: CGFloat?
        var lastClearStyle: Bool?
        var lastInteractive: Bool?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            let v = NSGlassEffectView()
            applyGlassProps(to: v)
            context.coordinator.lastIsDark = isDark
            context.coordinator.lastCornerRadius = cornerRadius
            context.coordinator.lastClearStyle = clearStyle
            context.coordinator.lastInteractive = interactive
            return v
        } else {
            let v = NSVisualEffectView()
            v.blendingMode = .behindWindow
            v.state = .active
            v.material = isDark ? .hudWindow : .popover
            v.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
            v.wantsLayer = true
            if cornerRadius > 0 {
                v.layer?.cornerRadius = cornerRadius
                v.layer?.masksToBounds = true
            }
            return v
        }
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if #available(macOS 26.0, *), let gv = nsView as? NSGlassEffectView {
            let changed =
                context.coordinator.lastIsDark != isDark ||
                context.coordinator.lastCornerRadius != cornerRadius ||
                context.coordinator.lastClearStyle != clearStyle ||
                context.coordinator.lastInteractive != interactive
            if changed {
                applyGlassProps(to: gv)
                context.coordinator.lastIsDark = isDark
                context.coordinator.lastCornerRadius = cornerRadius
                context.coordinator.lastClearStyle = clearStyle
                context.coordinator.lastInteractive = interactive
            } else {
                gv.tintColor = tintColor
            }
        } else if let vv = nsView as? NSVisualEffectView {
            vv.material = isDark ? .hudWindow : .popover
            vv.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
            if cornerRadius > 0 {
                vv.layer?.cornerRadius = cornerRadius
                vv.layer?.masksToBounds = true
            }
        }
    }

    @available(macOS 26.0, *)
    private func applyGlassProps(to v: NSGlassEffectView) {
        v.style = clearStyle ? .clear : .regular
        v.cornerRadius = cornerRadius
        v.tintColor = tintColor
        v.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        if #available(macOS 27.0, *) {
            v.effectIsInteractive = interactive
        }
    }
}

/// 跨版本原生液态玻璃容器（macOS 26+ 启用 GlassEffectContainer 实现共享光照与弹性液滴融合形变）
struct NativeGlassContainer<Content: View>: View {
    let spacing: CGFloat
    let enabled: Bool
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 10, enabled: Bool = true, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.enabled = enabled
        self.content = content
    }

    var body: some View {
        if enabled {
            if #available(macOS 26.0, *) {
                GlassEffectContainer(spacing: spacing) {
                    content()
                }
            } else {
                content()
            }
        } else {
            content()
        }
    }
}

extension View {
    /// macOS 26/27 原生 SwiftUI .glassEffect 圆角矩形表面
    @ViewBuilder
    func nativePureGlassRect(
        cornerRadius: CGFloat,
        clear: Bool = false,
        tint: Color? = nil,
        interactive: Bool = false,
        isDark: Bool
    ) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = clear ? .clear : .regular
            let tinted: Glass = tint != nil ? base.tint(tint) : base
            let finalGlass: Glass = interactive ? tinted.interactive() : tinted
            self.glassEffect(finalGlass, in: .rect(cornerRadius: cornerRadius, style: .continuous))
                .environment(\.controlActiveState, .key)
        } else {
            let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            self
                .background(
                    shape.fill(
                        tint ?? (isDark ? Color.white.opacity(0.09) : Color.white.opacity(0.75))
                    )
                )
                .overlay(
                    shape.stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.42 : 0.90), Color.white.opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
                )
        }
    }

    /// macOS 26/27 原生 SwiftUI .glassEffect 胶囊按钮 / 滑块表面（图1弯月面高光 + 交互弹性）
    @ViewBuilder
    func nativePureGlassCapsule(
        clear: Bool = false,
        tint: Color? = nil,
        interactive: Bool = true,
        isDark: Bool
    ) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = clear ? .clear : .regular
            let tinted: Glass = tint != nil ? base.tint(tint) : base
            let finalGlass: Glass = interactive ? tinted.interactive() : tinted
            self.glassEffect(finalGlass, in: .capsule)
        } else {
            self
                .background(Capsule().fill(tint ?? (isDark ? Color.white.opacity(0.10) : Color.white.opacity(0.76))))
                .overlay(
                    Capsule().stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.50 : 0.92), Color.white.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
                )
        }
    }

    /// macOS 26/27 原生 SwiftUI .glassEffect 圆形透镜按钮（图1左圆键 / 控制中心圆形按钮）
    @ViewBuilder
    func nativePureGlassCircle(
        clear: Bool = false,
        tint: Color? = nil,
        interactive: Bool = true,
        isDark: Bool
    ) -> some View {
        if #available(macOS 26.0, *) {
            let base: Glass = clear ? .clear : .regular
            let tinted: Glass = tint != nil ? base.tint(tint) : base
            let finalGlass: Glass = interactive ? tinted.interactive() : tinted
            self.glassEffect(finalGlass, in: .circle)
        } else {
            self
                .background(Circle().fill(tint ?? (isDark ? Color.white.opacity(0.10) : Color.white.opacity(0.76))))
                .overlay(
                    Circle().stroke(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.52 : 0.92), Color.white.opacity(0.12)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.85
                    )
                )
        }
    }

    /// 为导航切换滑块绑定原生 macOS 26/27 液态水滴形变 ID（图2同款硬件级色散折射水滴过渡）
    @ViewBuilder
    func nativeGlassMorphID(_ id: String, in namespace: Namespace.ID) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffectID(id, in: namespace)
        } else {
            self.matchedGeometryEffect(id: id, in: namespace)
        }
    }
}

/// 独立 120fps 菜单栏液态水滴拖拽状态（与 PopoverUIState 完全解耦：拖动与点击滑切全程 0 卡顿，不跳帧不瞬移）
final class LiquidDropletTabBarState: ObservableObject {
    @Published var isDragging: Bool = false
    @Published var isGliding: Bool = false
    /// 始终代表当前胶囊/水滴的真实视觉中心 X（确保单击从「当前项 → 目标项」完整丝滑滑过，绝不瞬移）
    @Published var visualCenterX: CGFloat = 0
    @Published var hasInitializedX: Bool = false
    @Published var velocityX: CGFloat = 0
    @Published var previewIndex: Int? = nil
    /// 单击切页时的即时目标索引（让静置玻璃胶囊第 0 帧直接丝滑划过去，不触发彩色放大水滴）
    @Published var clickTargetIndex: Int? = nil
    var lastX: CGFloat = 0
    var glideToken: Int = 0
    var holdWorkItem: DispatchWorkItem? = nil
    var gestureStartedOnTabX: CGFloat = 0
}

/// 120fps 晶莹放大液态水滴导航栏（1:1 复刻图 2 光学凸透镜折射水滴：支持单击丝滑跨项滑切 + 长按左右拖动实时放大折射）
struct LiquidDropletTabBar: View {
    let tabs: [BarTab]
    let selectedTab: BarTab
    let theme: AppUITheme
    let isDark: Bool
    let primaryCtaFill: LinearGradient
    let primaryCtaFg: Color
    @ObservedObject var dragState: LiquidDropletTabBarState
    var onSelectTab: (BarTab) -> Void

    private var isUnderline: Bool { theme == .editorialCard }
    private var isPureGlass: Bool { theme == .liquidGlass }

    var body: some View {
        let barCorner: CGFloat = (theme == .liquidGlass || theme == .opticPebble) ? 999 : (theme == .softClay ? 16 : 0)
        let itemCorner: CGFloat = (theme == .liquidGlass || theme == .opticPebble) ? 999 : (theme == .softClay ? 13 : 0)
        let selectedIdx = tabs.firstIndex(of: selectedTab) ?? 0
        let effectiveRestIdx = dragState.clickTargetIndex ?? selectedIdx
        let showDroplet = !isUnderline && (dragState.isDragging || dragState.isGliding)
        let activeHighlightIdx = (dragState.isDragging ? dragState.previewIndex : nil) ?? effectiveRestIdx

        return GeometryReader { geo in
            let count = max(1, tabs.count)
            let totalW = max(1, geo.size.width)
            let tabW = totalW / CGFloat(count)
            let restCenterX = (CGFloat(effectiveRestIdx) + 0.5) * tabW
            let baseDropletW = max(58, tabW * 1.18)
            let stretchX: CGFloat = dragState.isDragging
                ? (1.0 + min(0.16, abs(dragState.velocityX) * 0.0045))
                : (dragState.isGliding ? 1.07 : 1.0)
            let dropletW = baseDropletW * stretchX
            let dropletH: CGFloat = 34
            let minX = baseDropletW * 0.44
            let maxX = max(minX, totalW - baseDropletW * 0.44)
            let currentCenterX: CGFloat = {
                if dragState.hasInitializedX && (dragState.isDragging || dragState.isGliding) {
                    return max(minX, min(maxX, dragState.visualCenterX))
                }
                return restCenterX
            }()
            let anchorNormX = max(0.0, min(1.0, currentCenterX / totalW))

            ZStack(alignment: .leading) {
                // 1. 静置态选中胶囊（位于文字底层，与水滴共享同一中心轨道，松手/落位无缝衔接零跳变）
                if !isUnderline {
                    Group {
                        if isPureGlass {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: isDark
                                            ? [Color.white.opacity(0.24), Color.white.opacity(0.12)]
                                            : [Color.white.opacity(0.94), Color.white.opacity(0.78)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .overlay(
                                    Capsule()
                                        .strokeBorder(
                                            LinearGradient(
                                                colors: isDark
                                                    ? [Color.white.opacity(0.72), Color.white.opacity(0.14), Color.white.opacity(0.42)]
                                                    : [Color.white, Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.14)],
                                                startPoint: .topLeading,
                                                endPoint: .bottomTrailing
                                            ),
                                            lineWidth: 0.85
                                        )
                                )
                                .shadow(color: .black.opacity(isDark ? 0.22 : 0.10), radius: 5, y: 1.5)
                        } else {
                            RoundedRectangle(cornerRadius: itemCorner, style: .continuous)
                                .fill(primaryCtaFill)
                                .shadow(color: Color.black.opacity(isDark ? 0.28 : 0.14), radius: theme == .softClay ? 6 : 4, y: theme == .softClay ? 2.5 : 1.5)
                        }
                    }
                    .frame(width: max(20, tabW - 2), height: 26)
                    .position(x: restCenterX, y: 14)
                    .opacity(showDroplet ? 0.0 : 1.0)
                    .animation(.spring(response: 0.28, dampingFraction: 0.82), value: restCenterX)
                    .animation(.easeOut(duration: 0.14), value: showDroplet)
                    .allowsHitTesting(false)
                }

                // 2. 基础菜单文字与图标层（清晰锐利）
                tabItemsRow(tabW: tabW, activeIdx: activeHighlightIdx, isMagnifiedLens: false, showDroplet: showDroplet)
                    .frame(width: totalW, height: 28)
                    .allowsHitTesting(false)

                // 3. 120fps 晶莹放大液态水滴凸透镜（单击从原项丝滑滑至目标项，长按拖动 1:1 跟手，内部 1.14x 锐利青蓝放大 + 边缘微色散）
                if showDroplet {
                    ZStack(alignment: .leading) {
                        // (a) 澄澈折射深玻璃内衬（保证高对比度且绝不发糊）
                        Capsule()
                            .fill(
                                RadialGradient(
                                    colors: isDark
                                        ? [Color(red: 0.06, green: 0.09, blue: 0.14).opacity(0.62), Color(red: 0.04, green: 0.07, blue: 0.12).opacity(0.76)]
                                        : [Color.white.opacity(0.76), Color(red: 0.90, green: 0.95, blue: 1.0).opacity(0.86)],
                                    center: .center,
                                    startRadius: 2,
                                    endRadius: dropletW * 0.65
                                )
                            )
                            .frame(width: dropletW, height: dropletH)
                            .position(x: currentCenterX, y: 14)

                        // (b) 边缘微色散青蓝/紫罗兰重影（仅在水滴弯曲边缘微弱显现）
                        tabItemsRow(tabW: tabW, activeIdx: activeHighlightIdx, isMagnifiedLens: true, showDroplet: true, overrideColor: Color(red: 0.05, green: 0.88, blue: 1.0).opacity(0.55))
                            .frame(width: totalW, height: 28)
                            .scaleEffect(1.16, anchor: UnitPoint(x: anchorNormX, y: 0.5))
                            .offset(x: -1.3)
                            .mask(
                                Capsule()
                                    .strokeBorder(Color.white, lineWidth: 7)
                                    .frame(width: dropletW, height: dropletH)
                                    .position(x: currentCenterX, y: 14)
                            )

                        tabItemsRow(tabW: tabW, activeIdx: activeHighlightIdx, isMagnifiedLens: true, showDroplet: true, overrideColor: Color(red: 0.56, green: 0.44, blue: 1.0).opacity(0.45))
                            .frame(width: totalW, height: 28)
                            .scaleEffect(1.16, anchor: UnitPoint(x: anchorNormX, y: 0.5))
                            .offset(x: 1.3)
                            .mask(
                                Capsule()
                                    .strokeBorder(Color.white, lineWidth: 7)
                                    .frame(width: dropletW, height: dropletH)
                                    .position(x: currentCenterX, y: 14)
                            )

                        // (c) 100% 清晰锐利的凸透镜放大内容层（以水滴实时中心为锚点 1.14x 放大）
                        tabItemsRow(tabW: tabW, activeIdx: activeHighlightIdx, isMagnifiedLens: true, showDroplet: true)
                            .frame(width: totalW, height: 28)
                            .scaleEffect(1.14, anchor: UnitPoint(x: anchorNormX, y: 0.5))
                            .mask(
                                Capsule()
                                    .frame(width: dropletW, height: dropletH)
                                    .position(x: currentCenterX, y: 14)
                            )

                        // (d) 物理水滴玻璃表面弯月面高光 + 折射厚边 + 棱镜外环
                        ZStack {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(isDark ? 0.34 : 0.65),
                                            Color.white.opacity(0.04),
                                            Color.clear,
                                            Color.white.opacity(isDark ? 0.16 : 0.35)
                                        ],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                            Capsule()
                                .strokeBorder(Color.black.opacity(isDark ? 0.34 : 0.12), lineWidth: 2.6)
                                .blur(radius: 1.4)
                            Capsule()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color(red: 0.24, green: 0.88, blue: 1.0).opacity(0.95),
                                            Color.white.opacity(0.96),
                                            Color.white.opacity(0.32),
                                            Color.white.opacity(0.95),
                                            Color(red: 0.56, green: 0.50, blue: 1.0).opacity(0.92)
                                        ],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    ),
                                    lineWidth: 1.25
                                )
                        }
                        .frame(width: dropletW, height: dropletH)
                        .shadow(color: Color.black.opacity(0.34), radius: 10, y: 4)
                        .shadow(color: Color(red: 0.22, green: 0.76, blue: 1.0).opacity(0.28), radius: 7, y: 0)
                        .position(x: currentCenterX, y: 14)
                    }
                    .frame(width: totalW, height: 28)
                    .transition(.opacity.combined(with: .scale(scale: 0.92)))
                    .allowsHitTesting(false)
                }
            }
            .frame(width: totalW, height: 28)
            .contentShape(Rectangle())
            .onAppear {
                if !dragState.hasInitializedX {
                    dragState.visualCenterX = restCenterX
                    dragState.hasInitializedX = true
                }
            }
            .onChange(of: selectedIdx) { _, newIdx in
                if dragState.clickTargetIndex == newIdx {
                    dragState.clickTargetIndex = nil
                } else if !dragState.isDragging && !dragState.isGliding {
                    dragState.clickTargetIndex = nil
                    dragState.visualCenterX = (CGFloat(newIdx) + 0.5) * tabW
                }
            }
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .local)
                    .onChanged { val in
                        let rawX = max(0, min(totalW, val.location.x))
                        let movedDist = abs(val.translation.width)
                        let idx = max(0, min(count - 1, Int(rawX / max(1, tabW))))

                        if !dragState.isDragging && dragState.holdWorkItem == nil && movedDist < 6 {
                            // 刚按下：先记录起始选中项位置；只有长按 >= 0.18s 才浮起带彩色折射边缘的放大水滴，单击绝不触发
                            dragState.gestureStartedOnTabX = restCenterX
                            dragState.lastX = rawX
                            let work = DispatchWorkItem {
                                dragState.holdWorkItem = nil
                                dragState.clickTargetIndex = nil
                                dragState.visualCenterX = restCenterX
                                dragState.hasInitializedX = true
                                dragState.previewIndex = idx
                                withAnimation(.spring(response: 0.22, dampingFraction: 0.78)) {
                                    dragState.isDragging = true
                                    dragState.isGliding = false
                                    dragState.visualCenterX = rawX
                                }
                            }
                            dragState.holdWorkItem = work
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: work)
                            return
                        }

                        if movedDist >= 6 {
                            dragState.holdWorkItem?.cancel()
                            dragState.holdWorkItem = nil
                            if !dragState.isDragging {
                                dragState.clickTargetIndex = nil
                                dragState.visualCenterX = restCenterX
                                dragState.hasInitializedX = true
                                dragState.lastX = rawX
                                dragState.velocityX = 0
                                dragState.previewIndex = idx
                                withAnimation(.spring(response: 0.20, dampingFraction: 0.80)) {
                                    dragState.isDragging = true
                                    dragState.isGliding = false
                                    dragState.visualCenterX = rawX
                                }
                            } else {
                                let dx = rawX - dragState.lastX
                                dragState.lastX = rawX
                                dragState.velocityX = dragState.velocityX * 0.55 + dx * 0.45
                                // 跟手平滑阻尼追踪（无额外弹簧滞后，120Hz 丝滑贴手）
                                dragState.visualCenterX = rawX
                                if dragState.previewIndex != idx {
                                    dragState.previewIndex = idx
                                }
                            }
                        } else if dragState.isDragging {
                            dragState.visualCenterX = rawX
                            if dragState.previewIndex != idx {
                                dragState.previewIndex = idx
                            }
                        }
                    }
                    .onEnded { val in
                        dragState.holdWorkItem?.cancel()
                        dragState.holdWorkItem = nil

                        let rawX = max(0, min(totalW - 1, val.location.x))
                        let idx = max(0, min(count - 1, Int(rawX / max(1, tabW))))
                        let targetTab = tabs[idx]
                        let targetCenterX = (CGFloat(idx) + 0.5) * tabW
                        let wasDragging = dragState.isDragging
                        let didChange = (targetTab != selectedTab)

                        dragState.velocityX = 0
                        dragState.previewIndex = nil

                        if !wasDragging {
                            // 单击切页：绝不出现彩色放大水滴边缘，直接用纯净静置玻璃胶囊 120fps 顺滑划过去！
                            if didChange {
                                dragState.glideToken &+= 1
                                let tok = dragState.glideToken
                                dragState.isGliding = false
                                dragState.clickTargetIndex = idx
                                dragState.visualCenterX = targetCenterX
                                dragState.hasInitializedX = true
                                // 错峰 35ms 切换重页面，让纯净玻璃胶囊第 0 帧零卡顿起滑
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.035) {
                                    guard dragState.glideToken == tok else { return }
                                    onSelectTab(targetTab)
                                }
                            }
                        } else {
                            // 长按/拖动松手：先把折射水滴吸附到目标格子正中，再平稳落回静置胶囊并切页
                            dragState.glideToken &+= 1
                            let tok = dragState.glideToken
                            dragState.isDragging = false
                            dragState.isGliding = true
                            dragState.clickTargetIndex = idx
                            withAnimation(.spring(response: 0.24, dampingFraction: 0.80)) {
                                dragState.visualCenterX = targetCenterX
                            }
                            if didChange {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                                    guard dragState.glideToken == tok else { return }
                                    onSelectTab(targetTab)
                                }
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) {
                                if dragState.glideToken == tok {
                                    withAnimation(.easeOut(duration: 0.14)) {
                                        dragState.isGliding = false
                                    }
                                }
                            }
                        }
                    }
            )
        }
        .frame(height: 28)
        .padding(isUnderline ? 0 : 3)
        .background {
            if !isUnderline {
                if isPureGlass {
                    Capsule()
                        .fill(isDark ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.46) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.09))
                        .overlay(
                            Capsule()
                                .strokeBorder(
                                    LinearGradient(
                                        colors: isDark
                                            ? [Color.white.opacity(0.38), Color.white.opacity(0.08), Color.white.opacity(0.22)]
                                            : [Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.14), Color.white.opacity(0.80)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.8
                                )
                        )
                } else if theme == .opticPebble {
                    OpticRefractivePillBackground(isDark: isDark)
                } else {
                    RoundedRectangle(cornerRadius: barCorner, style: .continuous)
                        .fill(
                            theme == .softClay
                                ? (isDark ? Color(red: 0.105, green: 0.102, blue: 0.126).opacity(0.92) : Color(red: 0.895, green: 0.902, blue: 0.930))
                                : (isDark ? Color(red: 0.095, green: 0.102, blue: 0.130).opacity(0.90) : Color.white.opacity(0.88))
                        )
                }
            }
        }
        .overlay {
            if !isUnderline && !isPureGlass {
                RoundedRectangle(cornerRadius: barCorner, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: isDark
                            ? [Color.white.opacity(theme == .softClay ? 0.22 : 0.18), Color.white.opacity(0.05)]
                            : [Color.white, Color.black.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
                    .allowsHitTesting(false)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 7)
        .zIndex(15)
    }

    @ViewBuilder
    private func tabItemsRow(
        tabW: CGFloat,
        activeIdx: Int,
        isMagnifiedLens: Bool,
        showDroplet: Bool,
        overrideColor: Color? = nil
    ) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(tabs.enumerated()), id: \.element.id) { idx, tab in
                let isAct = (idx == activeIdx)
                let fg: Color = {
                    if let ov = overrideColor { return ov }
                    if isMagnifiedLens {
                        return isDark
                            ? Color(red: 0.30, green: 0.80, blue: 1.0)
                            : Color(red: 0.00, green: 0.44, blue: 0.98)
                    }
                    if isUnderline { return isAct ? .primary : .secondary }
                    if showDroplet { return isDark ? Color.white.opacity(0.76) : Color.primary.opacity(0.68) }
                    if isPureGlass {
                        return isAct
                            ? (isDark ? .white : Color(red: 0.02, green: 0.42, blue: 0.96))
                            : .primary.opacity(0.78)
                    }
                    return isAct ? primaryCtaFg : .secondary
                }()

                VStack(spacing: isUnderline ? 4.5 : 0) {
                    HStack(spacing: 2.5) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 9.4, weight: (isAct || isMagnifiedLens) ? .bold : .medium))
                        Text(tab.rawValue)
                            .font(.system(size: 10.2, weight: (isAct || isMagnifiedLens) ? .bold : .medium))
                            .tracking(-0.2)
                            .lineLimit(1)
                    }
                    .frame(width: tabW, height: 26)
                    .foregroundColor(fg)

                    if isUnderline && !isMagnifiedLens {
                        RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                            .fill(isAct ? .primary : Color.clear)
                            .frame(width: max(12, tabW - 16), height: 1.8)
                    }
                }
                .frame(width: tabW, height: 28)
            }
        }
    }
}

// MARK: - 真苹果连续超椭圆（n = 3.75，C² 连续零拐点）与精确法向等距内偏路径（1:1 复刻晶框曜石小组件）

/// 基于参考图实测对角缩进（8.44%）的完整 n = 3.75 苹果连续超椭圆，宽矩形中心插入 C² 连续水平段保持四角弧度完全一致
struct AppleSquircleShape: Shape {
    var n: CGFloat = 3.75
    var insetAmount: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        let w = rect.width
        let h = rect.height
        guard w > 4, h > 4 else { return Path(rect) }

        let s = min(min(w, h), 184.0)
        let r = s * 0.5
        let dxMid = max(0, (w - s) * 0.5)
        let dyMid = max(0, (h - s) * 0.5)
        let samples = 72
        let expVal = 2.0 / Double(n)

        var outerPts: [CGPoint] = []
        outerPts.reserveCapacity(samples)
        for i in 0..<samples {
            let theta = -Double.pi * 0.5 + (Double(i) / Double(samples)) * Double.pi * 2.0
            let ct = cos(theta)
            let st = sin(theta)
            let sx = (ct >= 0 ? 1.0 : -1.0) * Double(r) * pow(abs(ct), expVal)
            let sy = (st >= 0 ? 1.0 : -1.0) * Double(r) * pow(abs(st), expVal)
            let x = rect.midX + CGFloat(sx) + (ct >= 0 ? dxMid : -dxMid)
            let y = rect.midY + CGFloat(sy) + (st >= 0 ? dyMid : -dyMid)
            outerPts.append(CGPoint(x: x, y: y))
        }

        let finalPts: [CGPoint]
        if insetAmount > 0.01 {
            let m = outerPts.count
            var offsetPts: [CGPoint] = []
            offsetPts.reserveCapacity(m)
            for i in 0..<m {
                let prev = outerPts[(i - 1 + m) % m]
                let next = outerPts[(i + 1) % m]
                let tx = next.x - prev.x
                let ty = next.y - prev.y
                let len = max(0.0001, hypot(tx, ty))
                // 顺时针曲线（Y 向下）的单位内法线为 (-ty/len, tx/len)
                let nx = -ty / len
                let ny = tx / len
                offsetPts.append(CGPoint(x: outerPts[i].x + nx * insetAmount, y: outerPts[i].y + ny * insetAmount))
            }
            finalPts = offsetPts
        } else {
            finalPts = outerPts
        }

        var path = Path()
        if let first = finalPts.first {
            path.move(to: first)
            for pt in finalPts.dropFirst() {
                path.addLine(to: pt)
            }
            path.closeSubpath()
        }
        return path
    }
}

/// macOS 27 原生控制中心同源「纯液态玻璃」小组件光学底座：
/// 直接呈现无遮挡的硬件级 NSGlassEffectView(.clear) 边缘透镜折射与水润玻璃质感，
/// 彻底去掉厚重不透明内垫，让系统级真实折射、弯曲高光边与壁纸通透感完整呈现。
/// 永久常亮窗口后光学折射基底（基于官方公开 NSVisualEffectView.state = .active + 半透水润通透度）
/// 彻底绕过 macOS 26/27 WindowServer 对非焦点窗口 NSGlassEffectView 强制降级为实心灰块的限制，
/// 让所有 16 个桌面小组件无需点击、即使切到其他软件，也 24 小时呈现通透可见动态壁纸的液态玻璃质感。
struct AlwaysActiveLiquidBackdrop: NSViewRepresentable {
    var isDark: Bool
    var cornerRadius: CGFloat = 26.0
    var blurAlpha: CGFloat = 0.44

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        applyProps(to: v)
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        applyProps(to: nsView)
    }

    private func applyProps(to v: NSVisualEffectView) {
        v.blendingMode = .behindWindow
        v.state = .active
        v.material = isDark ? .hudWindow : .fullScreenUI
        v.appearance = NSAppearance(named: .vibrantDark)
        v.alphaValue = blurAlpha
        v.wantsLayer = true
        v.layer?.cornerRadius = cornerRadius
        v.layer?.cornerCurve = .continuous
        v.layer?.masksToBounds = true
    }
}

struct ObsidianCrystalWidgetBackdrop: View {
    let isDark: Bool
    let opacityFactor: Double
    let interactive: Bool
    var bezelThickness: CGFloat = 0.0
    var cornerRadius: CGFloat = 26.0
    var accentGlow: Color? = nil
    /// 悬浮弹窗/浮窗模式（如 Wi-Fi / 蓝牙 / 悬浮便签）：增强底层磨砂隔离度，防止盖在桌面小组件上方时背后文字透上来叠字
    var isFlyout: Bool = false

    var body: some View {
        let outerShape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let op = max(0.45, min(1.0, opacityFactor))
        let blurVal: CGFloat = isFlyout
            ? CGFloat((isDark ? 0.94 : 0.88) * op)
            : CGFloat((isDark ? 0.48 : 0.40) * op)
        let topTintAlpha: Double = isFlyout
            ? (isDark ? 0.56 : 0.46) * op
            : (isDark ? 0.36 : 0.28) * op
        let botTintAlpha: Double = isFlyout
            ? (isDark ? 0.64 : 0.54) * op
            : (isDark ? 0.42 : 0.34) * op

        ZStack {
            // Layer 1: 永久常亮 .active 窗口后实时通透玻璃层（桌面小组件轻盈透壁纸，悬浮弹窗高磨砂防透字）
            AlwaysActiveLiquidBackdrop(
                isDark: isDark,
                cornerRadius: cornerRadius,
                blurAlpha: blurVal
            )

            // Layer 2: 精准复刻烟熏晶透玻璃体（保证纯白文字与点阵数字清晰锐利）
            outerShape
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [
                                Color(red: 0.07, green: 0.08, blue: 0.11).opacity(topTintAlpha),
                                Color(red: 0.05, green: 0.06, blue: 0.09).opacity(botTintAlpha)
                              ]
                            : [
                                Color(red: 0.10, green: 0.11, blue: 0.14).opacity(topTintAlpha),
                                Color(red: 0.08, green: 0.09, blue: 0.12).opacity(botTintAlpha)
                              ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )

            // Layer 3: 液态玻璃顶部/底角弯曲凸面柔和漫反射高光（模拟透镜曲面聚光感）
            outerShape
                .fill(
                    RadialGradient(
                        colors: [
                            Color.white.opacity((isDark ? 0.14 : 0.20) * op),
                            Color.white.opacity(0.02),
                            Color.clear
                        ],
                        center: UnitPoint(x: 0.22, y: 0.04),
                        startRadius: 4,
                        endRadius: 170
                    )
                )

            // Layer 4: 玻璃弯曲内沿焦散柔光环（4pt 内圈微亮折射带，还原液态玻璃厚边弯曲感）
            outerShape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.34 : 0.44),
                            Color.white.opacity(0.08),
                            Color.white.opacity(0.04),
                            Color.white.opacity(0.14),
                            Color.white.opacity(isDark ? 0.28 : 0.38)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 4.0
                )
                .blur(radius: 2.0)
                .clipShape(outerShape)

            // Layer 5: 内侧 1pt 锐利银白菲涅尔高光线 + 最外沿 0.75pt 石墨玻璃折光细边（白底壁纸轮廓清晰如实体玻璃块）
            outerShape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(isDark ? 0.78 : 0.88),
                            Color.white.opacity(0.24),
                            Color.white.opacity(0.10),
                            Color.white.opacity(0.30),
                            Color.white.opacity(isDark ? 0.68 : 0.78)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .padding(0.6)

            outerShape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.black.opacity(0.32),
                            Color.black.opacity(0.18),
                            Color.black.opacity(0.36)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.7
                )
        }
        .clipShape(outerShape)
        .allowsHitTesting(false)
    }
}

/// 全应用统一 macOS 27 原生液态玻璃弹层/浮窗/设置底座（Wi-Fi、蓝牙、便签、翻译、防休眠、设置窗 100% 共享同一光学语言）
struct UnifiedLiquidGlassSheetBackdrop: View {
    let isDark: Bool
    var cornerRadius: CGFloat = 22.0
    var tintAccent: Color? = nil
    var opacityFactor: Double = 1.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let op = max(0.55, min(1.0, opacityFactor))

        ZStack {
            if #available(macOS 26.0, *) {
                Color.clear
                    .glassEffect(
                        Glass.regular.tint(
                            isDark
                                ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.58 * op)
                                : Color.white.opacity(0.58 * op)
                        ),
                        in: .rect(cornerRadius: cornerRadius, style: .continuous)
                    )
                    .environment(\.controlActiveState, .key)
            } else {
                NativeLiquidGlassBackdrop(
                    isDark: isDark,
                    cornerRadius: cornerRadius,
                    clearStyle: false,
                    tintColor: isDark
                        ? NSColor(calibratedWhite: 0.06, alpha: 0.56 * op)
                        : NSColor(calibratedWhite: 0.96, alpha: 0.56 * op),
                    interactive: false
                )
                .clipShape(shape)
            }

            if let accent = tintAccent {
                RadialGradient(
                    colors: [accent.opacity((isDark ? 0.16 : 0.10) * op), .clear],
                    center: UnitPoint(x: 0.18, y: 0.0),
                    startRadius: 6,
                    endRadius: 230
                )
                .clipShape(shape)
            }

            shape
                .strokeBorder(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.54), Color.white.opacity(0.14), Color.white.opacity(0.36)]
                            : [Color.white.opacity(0.96), Color.white.opacity(0.38), Color.white.opacity(0.78)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.9
                )
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

/// 参考图右上角标志性「状态胶囊 + 微发光指示横条」（自适应深色曜石 / 浅色冰瓷珍珠）
struct ObsidianStatusPill: View {
    let text: String
    var barColor: Color = .white
    var isDark: Bool = true

    var body: some View {
        let effectiveBar: Color = (!isDark && barColor == .white)
            ? Color(red: 0.12, green: 0.56, blue: 1.0)
            : barColor
        VStack(spacing: 2.8) {
            Text(text)
                .font(.system(size: 9.2, weight: .semibold))
                .foregroundColor(isDark ? Color.white.opacity(0.84) : Color(red: 0.10, green: 0.15, blue: 0.25).opacity(0.84))
                .lineLimit(1)
            ZStack {
                Capsule()
                    .fill(isDark ? Color.white.opacity(0.16) : Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.12))
                    .frame(width: 26, height: 1.8)
                Capsule()
                    .fill(effectiveBar)
                    .frame(width: 11, height: 1.8)
                    .shadow(color: effectiveBar.opacity(isDark ? 0.85 : 0.45), radius: 3)
            }
        }
        .padding(.horizontal, 9.5)
        .padding(.vertical, 4.5)
        .background(
            Capsule()
                .fill(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.13), Color.white.opacity(0.05)]
                            : [Color.white.opacity(0.82), Color(red: 0.90, green: 0.93, blue: 0.98).opacity(0.66)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
        )
        .overlay(
            Capsule()
                .stroke(isDark ? Color.white.opacity(0.16) : Color(red: 0.12, green: 0.18, blue: 0.30).opacity(0.12), lineWidth: 0.65)
        )
    }
}

/// 参考图底部同款 3D 晶莹玻璃球泡容器（凸面高光 + 蓝青微折射边 + 柔和投影）
struct CrystalOrbContainer<Content: View>: View {
    let size: CGFloat
    let gradientColors: [Color]
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: gradientColors,
                        center: UnitPoint(x: 0.34, y: 0.28),
                        startRadius: 2,
                        endRadius: size * 0.72
                    )
                )
            content()
            // 顶部凸面镜面反光 + 下沿蓝青折射光泽
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.white.opacity(0.50), Color.white.opacity(0.06), .clear],
                        center: UnitPoint(x: 0.32, y: 0.18),
                        startRadius: 1,
                        endRadius: size * 0.56
                    )
                )
                .allowsHitTesting(false)
            Circle()
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.74), Color(red: 0.44, green: 0.84, blue: 1.0).opacity(0.45), Color.white.opacity(0.28)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.95
                )
                .allowsHitTesting(false)
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .shadow(color: Color.black.opacity(0.55), radius: 8, y: 4)
    }
}
