import Cocoa
import SwiftUI
import CoreImage

// MARK: - 标注工具类型与矢量/马赛克图元（归一化 0...1 坐标，缩放任意倍率依然锐利精准）
enum PinAnnotateTool: String, CaseIterable {
    case move   = "move"
    case rect   = "rect"
    case arrow  = "arrow"
    case mosaic = "mosaic"

    var label: String {
        switch self {
        case .move:   return "移动"
        case .rect:   return "红框"
        case .arrow:  return "箭头"
        case .mosaic: return "马赛克"
        }
    }

    var icon: String {
        switch self {
        case .move:   return "hand.raised.fill"
        case .rect:   return "rectangle"
        case .arrow:  return "arrow.up.right"
        case .mosaic: return "checkerboard.rectangle"
        }
    }
}

struct PinAnnotation: Identifiable {
    let id = UUID()
    let tool: PinAnnotateTool // .rect | .arrow | .mosaic
    var startNorm: CGPoint    // 0...1 (左上原点)
    var endNorm: CGPoint      // 0...1 (左上原点)
    var color: NSColor
    var lineWidthNorm: CGFloat // 相对于图片宽度的线宽比例
}

final class PinnedImagePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - 单个贴图实例状态与渲染画布（支持滚轮缩放 / 透明度 / 穿透 / 红框 / 箭头 / 马赛克 / 复制 / 存 Vault）
final class PinnedCanvasView: NSView {
    let baseImage: NSImage
    private var mosaicImage: NSImage?

    var activeTool: PinAnnotateTool = .move
    var activeColor: NSColor = NSColor(calibratedRed: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)
    var annotations: [PinAnnotation] = []
    private var draftAnnotation: PinAnnotation?

    var onScrollZoom: ((CGFloat, Bool) -> Void)?   // (deltaY, isOptionHeld)
    var onAnnotationsChanged: (() -> Void)?
    var onDoubleClickCopy: (() -> Void)?
    var onEscapeClose: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?

    private var trackingAreaRef: NSTrackingArea?

    init(image: NSImage) {
        self.baseImage = image
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true
        self.mosaicImage = Self.buildPixellatedImage(from: image)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let old = trackingAreaRef { removeTrackingArea(old) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingAreaRef = area
    }

    override func mouseEntered(with event: NSEvent) {
        onHoverChanged?(true)
    }

    override func mouseExited(with event: NSEvent) {
        onHoverChanged?(false)
    }

    override func resetCursorRects() {
        switch activeTool {
        case .move:
            addCursorRect(bounds, cursor: .openHand)
        case .rect, .arrow, .mosaic:
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onEscapeClose?()
            return
        }
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "z" {
            undoLast()
            return
        }
        if event.modifierFlags.contains(.command) && event.charactersIgnoringModifiers?.lowercased() == "c" {
            onDoubleClickCopy?()
            return
        }
        super.keyDown(with: event)
    }

    override func scrollWheel(with event: NSEvent) {
        let dy = event.scrollingDeltaY
        guard abs(dy) > 0.1 else { return }
        let isOption = event.modifierFlags.contains(.option)
        onScrollZoom?(dy, isOption)
    }

    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if activeTool == .move {
            if event.clickCount == 2 {
                onDoubleClickCopy?()
                return
            }
            window?.performDrag(with: event)
            return
        }
        let pt = convert(event.locationInWindow, from: nil)
        let norm = toNormalized(pt)
        draftAnnotation = PinAnnotation(
            tool: activeTool,
            startNorm: norm,
            endNorm: norm,
            color: activeColor,
            lineWidthNorm: max(0.004, min(0.012, 3.0 / max(240.0, bounds.width)))
        )
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard var draft = draftAnnotation else { return }
        let pt = convert(event.locationInWindow, from: nil)
        draft.endNorm = toNormalized(pt)
        draftAnnotation = draft
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard var draft = draftAnnotation else { return }
        let pt = convert(event.locationInWindow, from: nil)
        draft.endNorm = toNormalized(pt)
        draftAnnotation = nil
        let dx = abs(draft.endNorm.x - draft.startNorm.x)
        let dy = abs(draft.endNorm.y - draft.startNorm.y)
        if dx > 0.008 || dy > 0.008 {
            annotations.append(draft)
            onAnnotationsChanged?()
        }
        needsDisplay = true
    }

    func undoLast() {
        guard !annotations.isEmpty else { return }
        annotations.removeLast()
        onAnnotationsChanged?()
        needsDisplay = true
    }

    private func toNormalized(_ pt: NSPoint) -> CGPoint {
        let w = max(1, bounds.width)
        let h = max(1, bounds.height)
        return CGPoint(
            x: max(0, min(1, pt.x / w)),
            y: max(0, min(1, pt.y / h))
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.interpolationQuality = .high

        // 1. 绘制原图（自动贴合当前缩放后的画布尺寸）
        baseImage.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)

        // 2. 绘制全部已落笔 + 正在拖动的标注
        let allItems = draftAnnotation != nil ? (annotations + [draftAnnotation!]) : annotations
        Self.drawAnnotations(allItems, in: bounds, mosaicImage: mosaicImage, isFlipped: true)

        // 3. 精致 1px 玻璃边框，确保贴图在浅色或深色背景上边缘都清晰可辨
        let border = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: 8, yRadius: 8)
        border.lineWidth = 1.0
        NSColor(calibratedWhite: 1.0, alpha: 0.35).setStroke()
        border.stroke()
    }

    /// 导出包含全部红框 / 箭头 / 马赛克标注的高清扁平化 PNG 数据（原图分辨率无损导出）
    func renderFlattenedPNG() -> Data? {
        let pixelSize: NSSize = {
            if let rep = baseImage.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
                return NSSize(width: rep.pixelsWide, height: rep.pixelsHigh)
            }
            return NSSize(width: max(1, Int(baseImage.size.width)), height: max(1, Int(baseImage.size.height)))
        }()
        let w = Int(pixelSize.width)
        let h = Int(pixelSize.height)
        guard w > 0, h > 0,
              let rep = NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: w,
                pixelsHigh: h,
                bitsPerSample: 8,
                samplesPerPixel: 4,
                hasAlpha: true,
                isPlanar: false,
                colorSpaceName: .deviceRGB,
                bytesPerRow: 0,
                bitsPerPixel: 0
              ) else {
            return nil
        }

        NSGraphicsContext.saveGraphicsState()
        let gc = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current = gc
        if let ctx = gc?.cgContext {
            ctx.interpolationQuality = .high
            // 翻转坐标系以与画布 isFlipped = true 保持 100% 坐标一致
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
        }
        let targetRect = NSRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h))
        baseImage.draw(in: targetRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
        Self.drawAnnotations(annotations, in: targetRect, mosaicImage: mosaicImage, isFlipped: true)
        NSGraphicsContext.restoreGraphicsState()

        return rep.representation(using: .png, properties: [:])
    }

    private static func drawAnnotations(_ items: [PinAnnotation], in rect: NSRect, mosaicImage: NSImage?, isFlipped: Bool) {
        for item in items {
            let p1 = CGPoint(x: rect.minX + item.startNorm.x * rect.width, y: rect.minY + item.startNorm.y * rect.height)
            let p2 = CGPoint(x: rect.minX + item.endNorm.x * rect.width, y: rect.minY + item.endNorm.y * rect.height)
            let box = NSRect(
                x: min(p1.x, p2.x),
                y: min(p1.y, p2.y),
                width: abs(p2.x - p1.x),
                height: abs(p2.y - p1.y)
            )
            let strokeW = max(2.2, item.lineWidthNorm * rect.width)

            switch item.tool {
            case .mosaic:
                guard box.width >= 2, box.height >= 2 else { continue }
                NSGraphicsContext.saveGraphicsState()
                let clipPath = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
                clipPath.addClip()
                if let mImg = mosaicImage {
                    mImg.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: isFlipped, hints: nil)
                } else {
                    NSColor(calibratedWhite: 0.15, alpha: 0.92).setFill()
                    clipPath.fill()
                }
                NSGraphicsContext.restoreGraphicsState()

            case .rect:
                guard box.width >= 2, box.height >= 2 else { continue }
                let path = NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4)
                path.lineWidth = strokeW
                item.color.setStroke()
                path.stroke()

            case .arrow:
                let dx = p2.x - p1.x
                let dy = p2.y - p1.y
                let dist = hypot(dx, dy)
                guard dist >= 6 else { continue }
                let angle = atan2(dy, dx)
                let headLen = max(12.0, min(28.0, strokeW * 4.4))
                let headAngle: CGFloat = .pi / 6.2

                // 箭杆缩短至箭头底部中心，视觉锐利不穿尖
                let shaftEnd = CGPoint(
                    x: p2.x - cos(angle) * (headLen * 0.68),
                    y: p2.y - sin(angle) * (headLen * 0.68)
                )
                let shaft = NSBezierPath()
                shaft.move(to: p1)
                shaft.line(to: shaftEnd)
                shaft.lineWidth = strokeW
                shaft.lineCapStyle = .round
                item.color.setStroke()
                shaft.stroke()

                let wing1 = CGPoint(
                    x: p2.x - headLen * cos(angle - headAngle),
                    y: p2.y - headLen * sin(angle - headAngle)
                )
                let wing2 = CGPoint(
                    x: p2.x - headLen * cos(angle + headAngle),
                    y: p2.y - headLen * sin(angle + headAngle)
                )
                let head = NSBezierPath()
                head.move(to: p2)
                head.line(to: wing1)
                head.line(to: wing2)
                head.close()
                item.color.setFill()
                head.fill()

            case .move:
                break
            }
        }
    }

    private static func buildPixellatedImage(from image: NSImage) -> NSImage? {
        guard let tiff = image.tiffRepresentation,
              let ciInput = CIImage(data: tiff),
              let filter = CIFilter(name: "CIPixellate") else {
            return nil
        }
        let scale = max(12.0, min(32.0, ciInput.extent.width / 34.0))
        filter.setValue(ciInput, forKey: kCIInputImageKey)
        filter.setValue(scale, forKey: kCIInputScaleKey)
        guard let output = filter.outputImage?.cropped(to: ciInput.extent) else { return nil }
        let ctx = CIContext(options: nil)
        guard let cgImg = ctx.createCGImage(output, from: ciInput.extent) else { return nil }
        return NSImage(cgImage: cgImg, size: image.size)
    }
}

// MARK: - 单个贴图窗口控制器（管理贴图本体 + 底部标注控制栏 + 穿透解锁胶囊）
final class PinnedScreenshotSession: ObservableObject {
    let id = UUID()
    let panel: PinnedImagePanel
    let toolbarPanel: PinnedImagePanel
    var unlockPanel: PinnedImagePanel?
    let canvas: PinnedCanvasView

    @Published var activeTool: PinAnnotateTool = .move
    @Published var colorIndex: Int = 0
    @Published var zoomScale: CGFloat = 1.0
    @Published var opacityLevel: Double = 1.0
    @Published var isClickThrough: Bool = false
    @Published var canUndo: Bool = false

    private let baseLogicalSize: NSSize
    private var frameObserver: NSObjectProtocol?
    private weak var vault: VaultBridge?
    private weak var actions: SystemActions?
    private var onCloseSelf: (() -> Void)?

    static let paletteColors: [(name: String, ns: NSColor, swift: Color)] = [
        ("红", NSColor(calibratedRed: 1.0, green: 0.23, blue: 0.19, alpha: 1.0), Color(red: 1.0, green: 0.26, blue: 0.22)),
        ("橙", NSColor(calibratedRed: 1.0, green: 0.58, blue: 0.0, alpha: 1.0), Color(red: 1.0, green: 0.60, blue: 0.10)),
        ("蓝", NSColor(calibratedRed: 0.16, green: 0.56, blue: 1.0, alpha: 1.0), Color(red: 0.22, green: 0.62, blue: 1.0)),
        ("绿", NSColor(calibratedRed: 0.18, green: 0.82, blue: 0.45, alpha: 1.0), Color(red: 0.20, green: 0.84, blue: 0.50))
    ]

    init(image: NSImage, vault: VaultBridge?, actions: SystemActions?, cascadeIndex: Int, onClose: @escaping () -> Void) {
        self.vault = vault
        self.actions = actions
        self.onCloseSelf = onClose

        // 计算合理的初始贴图逻辑尺寸（Retina 2x 缩放适配，最大不超过屏幕 72%）
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let backingScale = NSScreen.main?.backingScaleFactor ?? 2.0
        var initW = image.size.width
        var initH = image.size.height
        if let rep = image.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
            initW = CGFloat(rep.pixelsWide) / backingScale
            initH = CGFloat(rep.pixelsHigh) / backingScale
        }
        let maxW = screenFrame.width * 0.72
        let maxH = screenFrame.height * 0.72
        let fit = min(1.0, min(maxW / max(1, initW), maxH / max(1, initH)))
        let logicalW = max(120, round(initW * fit))
        let logicalH = max(80, round(initH * fit))
        self.baseLogicalSize = NSSize(width: logicalW, height: logicalH)

        let offset = CGFloat((cascadeIndex % 6) * 26)
        let originX = round(screenFrame.midX - logicalW / 2 + offset)
        let originY = round(screenFrame.midY - logicalH / 2 - offset)

        let p = PinnedImagePanel(
            contentRect: NSRect(x: originX, y: originY, width: logicalW, height: logicalH),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        self.panel = p

        let c = PinnedCanvasView(image: image)
        c.frame = NSRect(x: 0, y: 0, width: logicalW, height: logicalH)
        c.autoresizingMask = [.width, .height]
        self.canvas = c
        p.contentView = c

        // 悬浮标注与操作工具条（紧贴贴图正下方）
        let tb = PinnedImagePanel(
            contentRect: NSRect(x: originX, y: originY - 46, width: 416, height: 38),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        tb.isFloatingPanel = true
        tb.hidesOnDeactivate = false
        tb.level = .floating
        tb.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        tb.backgroundColor = .clear
        tb.isOpaque = false
        tb.hasShadow = true
        self.toolbarPanel = tb

        setupCallbacks()
        let tbHost = NSHostingController(rootView: PinnedToolbarView(session: self))
        tb.contentViewController = tbHost
        repositionAccessoryPanels()

        p.orderFrontRegardless()
        tb.orderFrontRegardless()

        frameObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: p,
            queue: .main
        ) { [weak self] _ in
            self?.repositionAccessoryPanels()
        }
    }

    private func setupCallbacks() {
        canvas.onScrollZoom = { [weak self] deltaY, isOption in
            guard let self = self else { return }
            if isOption {
                let deltaOp = Double(deltaY > 0 ? 0.06 : -0.06)
                self.setOpacity(self.opacityLevel + deltaOp)
            } else {
                let factor: CGFloat = deltaY > 0 ? 1.06 : 0.94
                self.setZoom(self.zoomScale * factor)
            }
        }
        canvas.onAnnotationsChanged = { [weak self] in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.canUndo = !self.canvas.annotations.isEmpty
            }
        }
        canvas.onDoubleClickCopy = { [weak self] in
            self?.copyAnnotatedToClipboard()
        }
        canvas.onEscapeClose = { [weak self] in
            self?.close()
        }
    }

    func selectTool(_ tool: PinAnnotateTool) {
        activeTool = tool
        canvas.activeTool = tool
        panel.invalidateCursorRects(for: canvas)
    }

    func selectColor(index: Int) {
        guard index >= 0 && index < Self.paletteColors.count else { return }
        colorIndex = index
        canvas.activeColor = Self.paletteColors[index].ns
    }

    func undo() {
        canvas.undoLast()
    }

    func setZoom(_ newZoom: CGFloat) {
        let clamped = max(0.25, min(3.0, newZoom))
        zoomScale = clamped
        let oldFrame = panel.frame
        let newW = max(90, round(baseLogicalSize.width * clamped))
        let newH = max(60, round(baseLogicalSize.height * clamped))
        let newOrigin = NSPoint(
            x: round(oldFrame.midX - newW / 2),
            y: round(oldFrame.midY - newH / 2)
        )
        panel.setFrame(NSRect(origin: newOrigin, size: NSSize(width: newW, height: newH)), display: true)
        repositionAccessoryPanels()
    }

    func setOpacity(_ value: Double) {
        let clamped = max(0.20, min(1.0, value))
        opacityLevel = clamped
        panel.alphaValue = CGFloat(clamped)
    }

    func cycleOpacity() {
        if opacityLevel > 0.85 {
            setOpacity(0.65)
        } else if opacityLevel > 0.50 {
            setOpacity(0.38)
        } else {
            setOpacity(1.0)
        }
    }

    func toggleClickThrough() {
        isClickThrough.toggle()
        panel.ignoresMouseEvents = isClickThrough
        if isClickThrough {
            // 默认略降透明度方便对照下方代码/设计稿（若当前 100%）
            if opacityLevel > 0.95 { setOpacity(0.75) }
            toolbarPanel.orderOut(nil)
            showUnlockPill()
            actions?.showToast("贴图已开启鼠标穿透 · 点击右上角小胶囊可恢复编辑")
        } else {
            unlockPanel?.orderOut(nil)
            unlockPanel = nil
            toolbarPanel.orderFrontRegardless()
            repositionAccessoryPanels()
            actions?.showToast("已退出鼠标穿透，可继续缩放与标注")
        }
    }

    private func showUnlockPill() {
        unlockPanel?.orderOut(nil)
        let pill = PinnedImagePanel(
            contentRect: NSRect(x: 0, y: 0, width: 126, height: 26),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        pill.isFloatingPanel = true
        pill.hidesOnDeactivate = false
        pill.level = .floating
        pill.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        pill.backgroundColor = .clear
        pill.isOpaque = false
        pill.hasShadow = true
        pill.contentViewController = NSHostingController(rootView: PinnedUnlockPillView(
            onRestore: { [weak self] in self?.toggleClickThrough() },
            onClose: { [weak self] in self?.close() }
        ))
        self.unlockPanel = pill
        repositionAccessoryPanels()
        pill.orderFrontRegardless()
    }

    private func repositionAccessoryPanels() {
        let f = panel.frame
        let screen = panel.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let tbW: CGFloat = 446
        let tbH: CGFloat = 38
        var tbX = round(f.midX - tbW / 2)
        tbX = max(screen.minX + 8, min(screen.maxX - tbW - 8, tbX))
        var tbY = f.minY - tbH - 8
        if tbY < screen.minY + 8 {
            tbY = f.maxY + 8
        }
        toolbarPanel.setFrame(NSRect(x: tbX, y: tbY, width: tbW, height: tbH), display: true)

        if let up = unlockPanel {
            let ux = min(screen.maxX - 134, max(screen.minX + 8, f.maxX - 126))
            let uy = min(screen.maxY - 30, f.maxY + 4)
            up.setFrame(NSRect(x: ux, y: uy, width: 126, height: 26), display: true)
        }
    }

    func copyAnnotatedToClipboard() {
        guard let png = canvas.renderFlattenedPNG(), let img = NSImage(data: png) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(png, forType: .png)
        if let tiff = img.tiffRepresentation {
            pb.setData(tiff, forType: .tiff)
        }
        actions?.showToast("已复制标注贴图到剪贴板")
    }

    func saveAnnotatedToVault() {
        guard let png = canvas.renderFlattenedPNG() else { return }
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        let tmpURL = URL(fileURLWithPath: "/tmp/贴图标注_\(df.string(from: Date())).png")
        do {
            try png.write(to: tmpURL, options: .atomic)
            vault?.importFiles([tmpURL]) { [weak self] msg in
                self?.actions?.showToast(msg)
                try? FileManager.default.removeItem(at: tmpURL)
            }
        } catch {
            actions?.showToast("导出贴图失败")
        }
    }

    func close() {
        if let obs = frameObserver {
            NotificationCenter.default.removeObserver(obs)
            frameObserver = nil
        }
        panel.orderOut(nil)
        toolbarPanel.orderOut(nil)
        unlockPanel?.orderOut(nil)
        unlockPanel = nil
        onCloseSelf?()
    }
}

// MARK: - 悬浮贴图下方液态玻璃标注控制条
struct PinnedToolbarView: View {
    @ObservedObject var session: PinnedScreenshotSession

    var body: some View {
        HStack(spacing: 4) {
            // 标注工具簇：移动 / 红框 / 箭头 / 马赛克
            ForEach(PinAnnotateTool.allCases, id: \.rawValue) { tool in
                let active = session.activeTool == tool
                Button {
                    session.selectTool(tool)
                } label: {
                    Image(systemName: tool.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(active ? .white : Color.white.opacity(0.76))
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(active ? Color(red: 0.22, green: 0.58, blue: 1.0) : Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .help(tool.label)
            }

            // 4 色点（红/橙/蓝/绿）
            HStack(spacing: 3.5) {
                ForEach(0..<PinnedScreenshotSession.paletteColors.count, id: \.self) { idx in
                    let c = PinnedScreenshotSession.paletteColors[idx]
                    let selected = session.colorIndex == idx
                    Button {
                        session.selectColor(index: idx)
                    } label: {
                        Circle()
                            .fill(c.swift)
                            .frame(width: selected ? 10 : 7.5, height: selected ? 10 : 7.5)
                            .overlay(Circle().stroke(Color.white.opacity(selected ? 0.95 : 0), lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                    .help("标注颜色：\(c.name)")
                }
            }
            .padding(.horizontal, 4)

            // 撤销
            Button {
                session.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(session.canUndo ? .white : Color.white.opacity(0.32))
                    .frame(width: 24, height: 26)
            }
            .buttonStyle(.plain)
            .disabled(!session.canUndo)
            .help("撤销上一笔标注 (⌘Z)")

            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.6, height: 18)

            // 缩放读数（滚轮缩放，点击还原 100%）
            Button {
                session.setZoom(1.0)
            } label: {
                Text("\(Int(round(session.zoomScale * 100)))%")
                    .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.88))
                    .frame(width: 34)
            }
            .buttonStyle(.plain)
            .help("滚轮缩放贴图 · 点击恢复 100%")

            // 透明度快速切换（也支持 Option + 滚轮微调）
            Button {
                session.cycleOpacity()
            } label: {
                HStack(spacing: 2) {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 9.5))
                    Text("\(Int(round(session.opacityLevel * 100)))%")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                }
                .foregroundColor(.white.opacity(0.88))
                .padding(.horizontal, 5)
                .frame(height: 24)
                .background(Capsule().fill(Color.white.opacity(0.10)))
            }
            .buttonStyle(.plain)
            .help("调节透明度（或按住 Option + 滚轮微调）")

            // 鼠标穿透
            Button {
                session.toggleClickThrough()
            } label: {
                Text("穿透")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 7)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.orange.opacity(0.75)))
            }
            .buttonStyle(.plain)
            .help("开启鼠标穿透，对照贴图直接操作下方窗口")

            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.6, height: 18)

            // 复制 & 存 Vault & 关闭
            Button {
                session.copyAnnotatedToClipboard()
            } label: {
                Text("复制")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(Capsule().fill(Color(red: 0.22, green: 0.58, blue: 1.0)))
            }
            .buttonStyle(.plain)
            .help("复制标注后的高清贴图 (⌘C)")

            Button {
                session.saveAnnotatedToVault()
            } label: {
                Text("存库")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(Capsule().fill(Color(red: 0.16, green: 0.78, blue: 0.62)))
            }
            .buttonStyle(.plain)
            .help("保存标注后的高清贴图至 Vault 文件库")

            Button {
                session.close()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 14))
                    .foregroundColor(Color.white.opacity(0.72))
            }
            .buttonStyle(.plain)
            .help("关闭此贴图 (Esc)")
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(Color(red: 0.08, green: 0.095, blue: 0.14).opacity(0.92))
        )
        .overlay(
            Capsule()
                .stroke(Color.white.opacity(0.24), lineWidth: 0.7)
        )
    }
}

struct PinnedUnlockPillView: View {
    var onRestore: () -> Void
    var onClose: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onRestore) {
                HStack(spacing: 3.5) {
                    Image(systemName: "hand.tap.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text("退出穿透")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)

            Rectangle().fill(Color.white.opacity(0.25)).frame(width: 0.6, height: 12)

            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(Color.white.opacity(0.8))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4.5)
        .background(Capsule().fill(Color(red: 0.92, green: 0.42, blue: 0.14).opacity(0.92)))
        .overlay(Capsule().stroke(Color.white.opacity(0.32), lineWidth: 0.6))
    }
}

// MARK: - 贴图总控单例（支持同时管理多张桌面悬浮贴图）
final class PinCaptureManager {
    static let shared = PinCaptureManager()
    private var sessions: [UUID: PinnedScreenshotSession] = [:]

    /// 框选屏幕区域后直接生成可缩放/透明/穿透/标注的桌面悬浮贴图
    func startCaptureAndPin(onClosePopover: () -> Void, vault: VaultBridge, actions: SystemActions) {
        onClosePopover()
        DispatchQueue.global(qos: .userInitiated).async {
            let tmpPath = "/tmp/vaultbar_pin_\(Int(Date().timeIntervalSince1970)).png"
            ShellRunner.run("/usr/sbin/screencapture", args: ["-i", "-x", tmpPath], timeout: 60)
            defer { try? FileManager.default.removeItem(atPath: tmpPath) }
            guard FileManager.default.fileExists(atPath: tmpPath),
                  let img = NSImage(contentsOfFile: tmpPath) else {
                return
            }
            DispatchQueue.main.async {
                self.pinImage(img, vault: vault, actions: actions)
            }
        }
    }

    /// 将已有图片文件（如剪贴板图片历史）直接贴在屏幕上并开启标注
    func pinImageFile(at url: URL, vault: VaultBridge, actions: SystemActions) {
        guard let img = NSImage(contentsOf: url) else {
            actions.showToast("无法读取图片文件")
            return
        }
        DispatchQueue.main.async {
            self.pinImage(img, vault: vault, actions: actions)
        }
    }

    private func pinImage(_ image: NSImage, vault: VaultBridge, actions: SystemActions) {
        let count = sessions.count
        var createdId: UUID = UUID()
        let session = PinnedScreenshotSession(
            image: image,
            vault: vault,
            actions: actions,
            cascadeIndex: count
        ) { [weak self] in
            self?.sessions.removeValue(forKey: createdId)
        }
        createdId = session.id
        sessions[createdId] = session
        actions.showToast("已贴图置顶 · 滚轮缩放 / Option+滚轮调透明 / 可直接红框箭头马赛克")
    }

    func closeAllPins() {
        let all = Array(sessions.values)
        sessions.removeAll()
        for s in all { s.close() }
    }
}
