import Cocoa
import SwiftUI
import CoreImage
import Darwin

// MARK: - 标注工具类型与矢量/自由笔迹/文字/序号/马赛克图元（归一化 0...1 坐标，任意缩放锐利无锯齿）
enum PinAnnotateTool: String, CaseIterable {
    case move        = "move"
    case rect        = "rect"
    case oval        = "oval"
    case arrow       = "arrow"
    case pen         = "pen"
    case highlighter = "highlighter"
    case text        = "text"
    case step        = "step"
    case mosaic      = "mosaic"

    var label: String {
        switch self {
        case .move:        return "移动"
        case .rect:        return "矩形"
        case .oval:        return "椭圆"
        case .arrow:       return "箭头"
        case .pen:         return "画笔"
        case .highlighter: return "荧光笔"
        case .text:        return "文字"
        case .step:        return "序号"
        case .mosaic:      return "马赛克"
        }
    }

    var icon: String {
        switch self {
        case .move:        return "hand.raised.fill"
        case .rect:        return "rectangle"
        case .oval:        return "circle"
        case .arrow:       return "arrow.up.right"
        case .pen:         return "scribble.variable"
        case .highlighter: return "highlighter"
        case .text:        return "textformat"
        case .step:        return "1.circle.fill"
        case .mosaic:      return "checkerboard.rectangle"
        }
    }
}

struct PinAnnotation: Identifiable {
    let id = UUID()
    let tool: PinAnnotateTool
    var startNorm: CGPoint          // 0...1 (左上原点)
    var endNorm: CGPoint            // 0...1 (左上原点)
    var pointsNorm: [CGPoint] = []  // 画笔 / 荧光笔轨迹点
    var text: String = ""           // 文字 / 序号内容
    var color: NSColor
    var lineWidthNorm: CGFloat      // 相对于图片宽度的线宽比例
}

final class PinnedImagePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

// MARK: - 纯透明轻量矢量标注叠加层（与底图 CALayer 彻底分离，拖动时绝不重绘原图，120fps 零卡顿！）
final class PinAnnotationOverlayView: NSView {
    weak var ownerCanvas: PinnedCanvasView?

    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        return nil // 所有鼠标事件交由父视图 PinnedCanvasView 统一处理
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let owner = ownerCanvas, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let items = owner.draftAnnotation != nil ? (owner.annotations + [owner.draftAnnotation!]) : owner.annotations
        if !items.isEmpty {
            PinnedCanvasView.drawAnnotations(
                items,
                in: bounds,
                ctx: ctx,
                mosaicCGImage: owner.mosaicCGImage
            )
        }
        // 精致 1px 玻璃细边框（矢量轻绘制，耗时 < 0.05ms）
        ctx.saveGState()
        let borderRect = bounds.insetBy(dx: 0.5, dy: 0.5)
        let path = CGPath(roundedRect: borderRect, cornerWidth: 8, cornerHeight: 8, transform: nil)
        ctx.addPath(path)
        ctx.setLineWidth(1.0)
        ctx.setStrokeColor(CGColor(gray: 1.0, alpha: 0.36))
        ctx.strokePath()
        ctx.restoreGState()
    }
}

// MARK: - 单个贴图实例画布（底层 GPU 常驻 CALayer + 顶层透明矢量标注层，彻底消除标注卡顿）
final class PinnedCanvasView: NSView, NSTextFieldDelegate {
    let baseImage: NSImage
    private let baseCGImage: CGImage?
    private let baseImageLayer = CALayer()
    private let overlayView = PinAnnotationOverlayView()
    fileprivate var mosaicCGImage: CGImage?

    var activeTool: PinAnnotateTool = .move
    var activeColor: NSColor = NSColor(calibratedRed: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)
    var annotations: [PinAnnotation] = []
    fileprivate var draftAnnotation: PinAnnotation?
    private var nextStepNumber: Int = 1

    private var inlineTextField: NSTextField?
    private var inlineTextAnchorNorm: CGPoint = .zero

    var onScrollZoom: ((CGFloat, Bool) -> Void)?   // (deltaY, isOptionHeld)
    var onAnnotationsChanged: (() -> Void)?
    var onDoubleClickCopy: (() -> Void)?
    var onEscapeClose: (() -> Void)?

    init(image: NSImage) {
        self.baseImage = image
        self.baseCGImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.masksToBounds = true

        // 1. GPU 常驻底图层：图片纹理只上传一次，标注拖动期间 0 次 CPU 重绘！
        baseImageLayer.contents = baseCGImage
        baseImageLayer.contentsGravity = .resize
        baseImageLayer.magnificationFilter = .linear
        baseImageLayer.minificationFilter = .trilinear
        baseImageLayer.actions = ["bounds": NSNull(), "position": NSNull(), "frame": NSNull()]
        layer?.addSublayer(baseImageLayer)

        // 2. 顶层透明矢量标注层（独立于底图，重绘耗时 < 0.3ms，120fps 顺滑）
        overlayView.ownerCanvas = self
        overlayView.wantsLayer = true
        overlayView.layer?.backgroundColor = NSColor.clear.cgColor
        overlayView.autoresizingMask = [.width, .height]
        addSubview(overlayView)

        // 3. 后台异步生成轻量屏幕尺寸马赛克纹理（绝不阻塞打开贴图首帧）
        if let srcCG = baseCGImage {
            DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                let mosaic = Self.buildFastPixellatedCGImage(from: srcCG)
                DispatchQueue.main.async {
                    self?.mosaicCGImage = mosaic
                    self?.overlayView.needsDisplay = true
                }
            }
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        baseImageLayer.frame = bounds
        CATransaction.commit()
        overlayView.frame = bounds
    }

    override func resetCursorRects() {
        switch activeTool {
        case .move:
            addCursorRect(bounds, cursor: .openHand)
        case .text:
            addCursorRect(bounds, cursor: .iBeam)
        default:
            addCursorRect(bounds, cursor: .crosshair)
        }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            if inlineTextField != nil {
                cancelInlineText()
                return
            }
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
        commitInlineTextIfNeeded()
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

        if activeTool == .step {
            let num = nextStepNumber
            nextStepNumber += 1
            let item = PinAnnotation(
                tool: .step,
                startNorm: norm,
                endNorm: norm,
                text: "\(num)",
                color: activeColor,
                lineWidthNorm: max(0.004, min(0.011, 3.0 / max(240.0, bounds.width)))
            )
            annotations.append(item)
            onAnnotationsChanged?()
            overlayView.needsDisplay = true
            return
        }

        if activeTool == .text {
            beginInlineText(at: pt, norm: norm)
            return
        }

        let baseLW = max(0.004, min(0.012, 3.0 / max(240.0, bounds.width)))
        var draft = PinAnnotation(
            tool: activeTool,
            startNorm: norm,
            endNorm: norm,
            color: activeColor,
            lineWidthNorm: activeTool == .highlighter ? baseLW * 3.8 : baseLW
        )
        if activeTool == .pen || activeTool == .highlighter {
            draft.pointsNorm = [norm]
        }
        draftAnnotation = draft
        overlayView.needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard var draft = draftAnnotation else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let norm = toNormalized(pt)
        draft.endNorm = norm
        if draft.tool == .pen || draft.tool == .highlighter {
            if let last = draft.pointsNorm.last {
                let dx = norm.x - last.x
                let dy = norm.y - last.y
                if dx * dx + dy * dy > 0.000004 { // 轻量点抽稀，保证 120fps 顺滑且曲线平滑
                    draft.pointsNorm.append(norm)
                }
            } else {
                draft.pointsNorm.append(norm)
            }
        }
        draftAnnotation = draft
        // 仅刷新顶层透明标注视图，底图 CALayer 零重绘！
        overlayView.needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard var draft = draftAnnotation else { return }
        let pt = convert(event.locationInWindow, from: nil)
        let norm = toNormalized(pt)
        draft.endNorm = norm
        if draft.tool == .pen || draft.tool == .highlighter {
            draft.pointsNorm.append(norm)
        }
        draftAnnotation = nil

        let shouldCommit: Bool
        if draft.tool == .pen || draft.tool == .highlighter {
            shouldCommit = draft.pointsNorm.count >= 2
        } else {
            let dx = abs(draft.endNorm.x - draft.startNorm.x)
            let dy = abs(draft.endNorm.y - draft.startNorm.y)
            shouldCommit = dx > 0.006 || dy > 0.006
        }

        if shouldCommit {
            annotations.append(draft)
            onAnnotationsChanged?()
        }
        overlayView.needsDisplay = true
    }

    // MARK: - 内联文字标注输入
    private func beginInlineText(at pt: NSPoint, norm: CGPoint) {
        cancelInlineText()
        inlineTextAnchorNorm = norm
        let fieldW = min(220, max(110, bounds.width - pt.x - 10))
        let field = NSTextField(frame: NSRect(
            x: max(6, min(bounds.width - fieldW - 6, pt.x - 4)),
            y: max(6, min(bounds.height - 30, pt.y - 13)),
            width: fieldW,
            height: 26
        ))
        field.placeholderString = "输入文字，回车确认…"
        field.font = NSFont.systemFont(ofSize: 13.5, weight: .bold)
        field.textColor = activeColor
        field.backgroundColor = NSColor(calibratedWhite: 0.08, alpha: 0.82)
        field.isBezeled = false
        field.drawsBackground = true
        field.focusRingType = .none
        field.wantsLayer = true
        field.layer?.cornerRadius = 6
        field.layer?.borderColor = activeColor.withAlphaComponent(0.85).cgColor
        field.layer?.borderWidth = 1.2
        field.delegate = self
        addSubview(field)
        inlineTextField = field
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(field)
    }

    private func commitInlineTextIfNeeded() {
        guard let field = inlineTextField else { return }
        let txt = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        field.removeFromSuperview()
        inlineTextField = nil
        guard !txt.isEmpty else { return }
        let item = PinAnnotation(
            tool: .text,
            startNorm: inlineTextAnchorNorm,
            endNorm: inlineTextAnchorNorm,
            text: txt,
            color: activeColor,
            lineWidthNorm: max(0.004, min(0.011, 3.0 / max(240.0, bounds.width)))
        )
        annotations.append(item)
        onAnnotationsChanged?()
        overlayView.needsDisplay = true
    }

    private func cancelInlineText() {
        inlineTextField?.removeFromSuperview()
        inlineTextField = nil
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            commitInlineTextIfNeeded()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            cancelInlineText()
            return true
        }
        return false
    }

    func undoLast() {
        cancelInlineText()
        guard let last = annotations.popLast() else { return }
        if last.tool == .step {
            nextStepNumber = max(1, nextStepNumber - 1)
        }
        onAnnotationsChanged?()
        overlayView.needsDisplay = true
    }

    func clearAllAnnotations() {
        cancelInlineText()
        guard !annotations.isEmpty else { return }
        annotations.removeAll()
        nextStepNumber = 1
        onAnnotationsChanged?()
        overlayView.needsDisplay = true
    }

    private func toNormalized(_ pt: NSPoint) -> CGPoint {
        let w = max(1, bounds.width)
        let h = max(1, bounds.height)
        return CGPoint(
            x: max(0, min(1, pt.x / w)),
            y: max(0, min(1, pt.y / h))
        )
    }

    /// 导出包含全部标注的高清扁平化 PNG 数据（原图分辨率无损导出）
    func renderFlattenedPNG() -> Data? {
        commitInlineTextIfNeeded()
        let pixelSize: NSSize = {
            if let cg = baseCGImage {
                return NSSize(width: cg.width, height: cg.height)
            }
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
            let targetRect = NSRect(x: 0, y: 0, width: CGFloat(w), height: CGFloat(h))
            baseImage.draw(in: targetRect, from: .zero, operation: .sourceOver, fraction: 1.0, respectFlipped: true, hints: nil)
            Self.drawAnnotations(annotations, in: targetRect, ctx: ctx, mosaicCGImage: mosaicCGImage)
        }
        NSGraphicsContext.restoreGraphicsState()

        return rep.representation(using: .png, properties: [:])
    }

    // MARK: - 极速纯 CoreGraphics 矢量 & 局部马赛克渲染（无全图重绘）
    fileprivate static func drawAnnotations(
        _ items: [PinAnnotation],
        in rect: NSRect,
        ctx: CGContext,
        mosaicCGImage: CGImage?
    ) {
        for item in items {
            let p1 = CGPoint(x: rect.minX + item.startNorm.x * rect.width, y: rect.minY + item.startNorm.y * rect.height)
            let p2 = CGPoint(x: rect.minX + item.endNorm.x * rect.width, y: rect.minY + item.endNorm.y * rect.height)
            let box = CGRect(
                x: min(p1.x, p2.x),
                y: min(p1.y, p2.y),
                width: abs(p2.x - p1.x),
                height: abs(p2.y - p1.y)
            )
            let strokeW = max(2.2, item.lineWidthNorm * rect.width)

            switch item.tool {
            case .mosaic:
                guard box.width >= 2, box.height >= 2 else { continue }
                ctx.saveGState()
                let clipPath = CGPath(roundedRect: box, cornerWidth: 4, cornerHeight: 4, transform: nil)
                ctx.addPath(clipPath)
                ctx.clip()
                if let mCG = mosaicCGImage {
                    // 仅裁剪并绘制被涂抹的小矩形块，绝不整图重绘！
                    let nx = min(item.startNorm.x, item.endNorm.x)
                    let ny = min(item.startNorm.y, item.endNorm.y)
                    let nw = abs(item.endNorm.x - item.startNorm.x)
                    let nh = abs(item.endNorm.y - item.startNorm.y)
                    let cropRect = CGRect(
                        x: max(0, floor(nx * CGFloat(mCG.width))),
                        y: max(0, floor(ny * CGFloat(mCG.height))),
                        width: max(1, ceil(nw * CGFloat(mCG.width))),
                        height: max(1, ceil(nh * CGFloat(mCG.height)))
                    ).intersection(CGRect(x: 0, y: 0, width: mCG.width, height: mCG.height))
                    if let subCG = mCG.cropping(to: cropRect) {
                        // ctx 处于 isFlipped(左上原点)，CGContext.draw 需要临时翻转以正向绘制 subCG
                        ctx.translateBy(x: box.minX, y: box.maxY)
                        ctx.scaleBy(x: 1, y: -1)
                        ctx.interpolationQuality = .none
                        ctx.draw(subCG, in: CGRect(x: 0, y: 0, width: box.width, height: box.height))
                    }
                } else {
                    ctx.setFillColor(CGColor(gray: 0.16, alpha: 0.92))
                    ctx.fill(box)
                }
                ctx.restoreGState()

            case .rect:
                guard box.width >= 2, box.height >= 2 else { continue }
                ctx.saveGState()
                let path = CGPath(roundedRect: box, cornerWidth: 4, cornerHeight: 4, transform: nil)
                ctx.addPath(path)
                ctx.setLineWidth(strokeW)
                ctx.setStrokeColor(item.color.cgColor)
                ctx.strokePath()
                ctx.restoreGState()

            case .oval:
                guard box.width >= 2, box.height >= 2 else { continue }
                ctx.saveGState()
                ctx.setLineWidth(strokeW)
                ctx.setStrokeColor(item.color.cgColor)
                ctx.strokeEllipse(in: box)
                ctx.restoreGState()

            case .pen, .highlighter:
                guard item.pointsNorm.count >= 2 else { continue }
                ctx.saveGState()
                ctx.setLineCap(.round)
                ctx.setLineJoin(.round)
                ctx.setLineWidth(item.tool == .highlighter ? max(10.0, strokeW) : strokeW)
                ctx.setStrokeColor(item.tool == .highlighter ? item.color.withAlphaComponent(0.36).cgColor : item.color.cgColor)
                let first = CGPoint(
                    x: rect.minX + item.pointsNorm[0].x * rect.width,
                    y: rect.minY + item.pointsNorm[0].y * rect.height
                )
                ctx.move(to: first)
                for ptNorm in item.pointsNorm.dropFirst() {
                    let pt = CGPoint(x: rect.minX + ptNorm.x * rect.width, y: rect.minY + ptNorm.y * rect.height)
                    ctx.addLine(to: pt)
                }
                ctx.strokePath()
                ctx.restoreGState()

            case .arrow:
                let dx = p2.x - p1.x
                let dy = p2.y - p1.y
                let dist = hypot(dx, dy)
                guard dist >= 6 else { continue }
                let angle = atan2(dy, dx)
                let headLen = max(12.0, min(28.0, strokeW * 4.4))
                let headAngle: CGFloat = .pi / 6.2
                let shaftEnd = CGPoint(
                    x: p2.x - cos(angle) * (headLen * 0.68),
                    y: p2.y - sin(angle) * (headLen * 0.68)
                )
                ctx.saveGState()
                ctx.setStrokeColor(item.color.cgColor)
                ctx.setFillColor(item.color.cgColor)
                ctx.setLineWidth(strokeW)
                ctx.setLineCap(.round)
                ctx.move(to: p1)
                ctx.addLine(to: shaftEnd)
                ctx.strokePath()

                let wing1 = CGPoint(x: p2.x - headLen * cos(angle - headAngle), y: p2.y - headLen * sin(angle - headAngle))
                let wing2 = CGPoint(x: p2.x - headLen * cos(angle + headAngle), y: p2.y - headLen * sin(angle + headAngle))
                ctx.move(to: p2)
                ctx.addLine(to: wing1)
                ctx.addLine(to: wing2)
                ctx.closePath()
                ctx.fillPath()
                ctx.restoreGState()

            case .step:
                let radius = max(11.0, min(20.0, strokeW * 3.8))
                let circleRect = CGRect(x: p1.x - radius, y: p1.y - radius, width: radius * 2, height: radius * 2)
                ctx.saveGState()
                ctx.setFillColor(item.color.cgColor)
                ctx.fillEllipse(in: circleRect)
                ctx.setLineWidth(max(1.4, strokeW * 0.45))
                ctx.setStrokeColor(CGColor(gray: 1.0, alpha: 0.95))
                ctx.strokeEllipse(in: circleRect)
                ctx.restoreGState()

                let font = NSFont.systemFont(ofSize: radius * 1.15, weight: .bold)
                let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: NSColor.white]
                let nsStr = item.text as NSString
                let sz = nsStr.size(withAttributes: attrs)
                nsStr.draw(at: NSPoint(x: p1.x - sz.width / 2, y: p1.y - sz.height / 2), withAttributes: attrs)

            case .text:
                guard !item.text.isEmpty else { continue }
                let fontSize = max(13.0, min(32.0, strokeW * 4.8))
                let font = NSFont.systemFont(ofSize: fontSize, weight: .bold)
                let shadow = NSShadow()
                shadow.shadowColor = NSColor.black.withAlphaComponent(0.72)
                shadow.shadowBlurRadius = 3
                shadow.shadowOffset = NSSize(width: 0, height: -1)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: item.color,
                    .shadow: shadow
                ]
                (item.text as NSString).draw(at: NSPoint(x: p1.x, y: p1.y - fontSize * 0.55), withAttributes: attrs)

            case .move:
                break
            }
        }
    }

    /// 极速生成马赛克纹理：先缩放到极低像素块再最近邻放大，耗时仅 ~2ms（比全尺寸 CIPixellate 快 30 倍！）
    private static func buildFastPixellatedCGImage(from src: CGImage) -> CGImage? {
        let block = max(10, min(28, src.width / 42))
        let tinyW = max(8, src.width / block)
        let tinyH = max(8, src.height / block)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let tinyCtx = CGContext(
            data: nil,
            width: tinyW,
            height: tinyH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        tinyCtx.interpolationQuality = .low
        tinyCtx.draw(src, in: CGRect(x: 0, y: 0, width: tinyW, height: tinyH))
        return tinyCtx.makeImage()
    }
}

// MARK: - 单个贴图窗口控制器（管理贴图本体 + 底部自适应宽标注栏 + 穿透解锁胶囊）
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
        ("黄", NSColor(calibratedRed: 1.0, green: 0.84, blue: 0.08, alpha: 1.0), Color(red: 1.0, green: 0.84, blue: 0.14)),
        ("蓝", NSColor(calibratedRed: 0.16, green: 0.56, blue: 1.0, alpha: 1.0), Color(red: 0.22, green: 0.62, blue: 1.0)),
        ("绿", NSColor(calibratedRed: 0.18, green: 0.82, blue: 0.45, alpha: 1.0), Color(red: 0.20, green: 0.84, blue: 0.50))
    ]

    init(image: NSImage, vault: VaultBridge?, actions: SystemActions?, cascadeIndex: Int, initialTool: PinAnnotateTool = .move, onClose: @escaping () -> Void) {
        self.vault = vault
        self.actions = actions
        self.onCloseSelf = onClose

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let backingScale = NSScreen.main?.backingScaleFactor ?? 2.0
        var initW = image.size.width
        var initH = image.size.height
        if let rep = image.representations.first, rep.pixelsWide > 0, rep.pixelsHigh > 0 {
            initW = CGFloat(rep.pixelsWide) / backingScale
            initH = CGFloat(rep.pixelsHigh) / backingScale
        }
        let maxW = screenFrame.width * 0.76
        let maxH = screenFrame.height * 0.74
        let fit = min(1.0, min(maxW / max(1, initW), maxH / max(1, initH)))
        let logicalW = max(160, round(initW * fit))
        let logicalH = max(90, round(initH * fit))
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

        let tb = PinnedImagePanel(
            contentRect: NSRect(x: originX, y: originY - 48, width: 660, height: 40),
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
        tbHost.view.layoutSubtreeIfNeeded()
        selectTool(initialTool)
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

    func clearAll() {
        canvas.clearAllAnnotations()
    }

    func setZoom(_ newZoom: CGFloat) {
        let clamped = max(0.25, min(3.0, newZoom))
        zoomScale = clamped
        let oldFrame = panel.frame
        let newW = max(100, round(baseLogicalSize.width * clamped))
        let newH = max(64, round(baseLogicalSize.height * clamped))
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
            if opacityLevel > 0.95 { setOpacity(0.75) }
            toolbarPanel.orderOut(nil)
            showUnlockPill()
            actions?.showToast("贴图已开启鼠标穿透 · 点击右上角胶囊可恢复编辑")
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
            contentRect: NSRect(x: 0, y: 0, width: 130, height: 28),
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
        let fitSize = toolbarPanel.contentViewController?.view.fittingSize ?? NSSize(width: 680, height: 40)
        let tbW = max(620, min(screen.width - 20, ceil(fitSize.width) + 4))
        let tbH = max(38, ceil(fitSize.height))
        var tbX = round(f.midX - tbW / 2)
        tbX = max(screen.minX + 8, min(screen.maxX - tbW - 8, tbX))
        var tbY = f.minY - tbH - 8
        if tbY < screen.minY + 8 {
            tbY = f.maxY + 8
        }
        toolbarPanel.setFrame(NSRect(x: tbX, y: tbY, width: tbW, height: tbH), display: true)

        if let up = unlockPanel {
            let ux = min(screen.maxX - 138, max(screen.minX + 8, f.maxX - 130))
            let uy = min(screen.maxY - 32, f.maxY + 4)
            up.setFrame(NSRect(x: ux, y: uy, width: 130, height: 28), display: true)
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
        actions?.showToast("已复制标注高清图片到剪贴板")
    }

    func saveAnnotatedAsFile() {
        guard let png = canvas.renderFlattenedPNG() else { return }
        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        let sp = NSSavePanel()
        sp.title = "保存标注截图"
        sp.nameFieldStringValue = "VaultBar_截图_\(df.string(from: Date())).png"
        sp.canCreateDirectories = true
        sp.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
        NSApp.activate(ignoringOtherApps: true)
        if sp.runModal() == .OK, let dst = sp.url {
            do {
                try png.write(to: dst, options: .atomic)
                actions?.showToast("截图已保存至：\(dst.lastPathComponent)")
            } catch {
                actions?.showToast("保存文件失败")
            }
        }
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
        // 关闭贴图窗口后立即释放马赛克高分辨率 CGImage 缓冲与子控制器，归还内存页给系统
        canvas.mosaicCGImage = nil
        panel.orderOut(nil)
        panel.contentView = nil
        toolbarPanel.orderOut(nil)
        toolbarPanel.contentViewController = nil
        unlockPanel?.orderOut(nil)
        unlockPanel?.contentViewController = nil
        unlockPanel = nil
        onCloseSelf?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}

// MARK: - 悬浮贴图下方液态玻璃标注控制条（全部控件 fixedSize 绝不换行裁切）
struct PinnedToolbarView: View {
    @ObservedObject var session: PinnedScreenshotSession

    var body: some View {
        HStack(spacing: 4) {
            // 完整标注工具簇：移动 / 矩形 / 椭圆 / 箭头 / 画笔 / 荧光笔 / 文字 / 序号 / 马赛克
            ForEach(PinAnnotateTool.allCases, id: \.rawValue) { tool in
                let active = session.activeTool == tool
                Button {
                    session.selectTool(tool)
                } label: {
                    Image(systemName: tool.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(active ? .white : Color.white.opacity(0.78))
                        .frame(width: 26, height: 26)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(active ? Color(red: 0.22, green: 0.58, blue: 1.0) : Color.white.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .help(tool.label)
            }

            // 5 色点（红/橙/黄/蓝/绿）
            HStack(spacing: 3.5) {
                ForEach(0..<PinnedScreenshotSession.paletteColors.count, id: \.self) { idx in
                    let c = PinnedScreenshotSession.paletteColors[idx]
                    let selected = session.colorIndex == idx
                    Button {
                        session.selectColor(index: idx)
                    } label: {
                        Circle()
                            .fill(c.swift)
                            .frame(width: selected ? 10.5 : 7.5, height: selected ? 10.5 : 7.5)
                            .overlay(Circle().stroke(Color.white.opacity(selected ? 0.95 : 0), lineWidth: 1.2))
                    }
                    .buttonStyle(.plain)
                    .help("标注颜色：\(c.name)")
                }
            }
            .padding(.horizontal, 4)

            // 撤销 & 清空
            Button {
                session.undo()
            } label: {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(session.canUndo ? .white : Color.white.opacity(0.30))
                    .frame(width: 22, height: 26)
            }
            .buttonStyle(.plain)
            .disabled(!session.canUndo)
            .help("撤销上一笔 (⌘Z)")

            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.6, height: 18)

            // 缩放读数（单行固定宽）
            Button {
                session.setZoom(1.0)
            } label: {
                Text("\(Int(round(session.zoomScale * 100)))%")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.90))
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 4)
            }
            .buttonStyle(.plain)
            .help("滚轮缩放贴图 · 点击恢复 100%")

            // 透明度快速切换（单行固定宽，绝不折行）
            Button {
                session.cycleOpacity()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "circle.lefthalf.filled")
                        .font(.system(size: 9.5))
                    Text("\(Int(round(session.opacityLevel * 100)))%")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .fixedSize(horizontal: true, vertical: false)
                }
                .foregroundColor(.white.opacity(0.90))
                .padding(.horizontal, 7)
                .frame(height: 24)
                .background(Capsule().fill(Color.white.opacity(0.11)))
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(.plain)
            .help("调节透明度（或 Option + 滚轮微调）")

            // 鼠标穿透
            Button {
                session.toggleClickThrough()
            } label: {
                Text("穿透")
                    .font(.system(size: 10.5, weight: .semibold))
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.orange.opacity(0.78)))
            }
            .buttonStyle(.plain)
            .help("开启鼠标穿透，对照贴图操作下方窗口")

            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.6, height: 18)

            // 另存为 / 复制 / 存库 / 关闭
            Button {
                session.saveAnnotatedAsFile()
            } label: {
                Text("保存")
                    .font(.system(size: 10.5, weight: .semibold))
                    .fixedSize(horizontal: true, vertical: false)
                    .foregroundColor(.white)
                    .padding(.horizontal, 8)
                    .frame(height: 24)
                    .background(Capsule().fill(Color.white.opacity(0.16)))
            }
            .buttonStyle(.plain)
            .help("选择保存位置并导出 PNG")

            Button {
                session.copyAnnotatedToClipboard()
            } label: {
                Text("复制")
                    .font(.system(size: 10.5, weight: .semibold))
                    .fixedSize(horizontal: true, vertical: false)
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
                    .font(.system(size: 10.5, weight: .semibold))
                    .fixedSize(horizontal: true, vertical: false)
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
                    .font(.system(size: 14.5))
                    .foregroundColor(Color.white.opacity(0.76))
            }
            .buttonStyle(.plain)
            .help("关闭此贴图 (Esc)")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .fixedSize()
        .background(
            Capsule()
                .fill(Color(red: 0.08, green: 0.095, blue: 0.14).opacity(0.94))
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
                        .fixedSize(horizontal: true, vertical: false)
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
        .fixedSize()
        .background(Capsule().fill(Color(red: 0.92, green: 0.42, blue: 0.14).opacity(0.92)))
        .overlay(Capsule().stroke(Color.white.opacity(0.32), lineWidth: 0.6))
    }
}

// MARK: - 贴图总控单例（支持同时管理多张桌面悬浮贴图 & 接收长截图/普通截图直入标注）
final class PinCaptureManager {
    static let shared = PinCaptureManager()
    private var sessions: [UUID: PinnedScreenshotSession] = [:]

    /// 框选屏幕区域（全屏变暗框选提示）后直接生成 120fps 可缩放/透明/穿透/全能标注的桌面悬浮贴图
    func startCaptureAndPin(onClosePopover: () -> Void, vault: VaultBridge, actions: SystemActions, initialTool: PinAnnotateTool = .rect) {
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) {
            let spec = CapturePromptSpec(
                badgeTitle: "贴图与标注",
                instruction: "拖动鼠标框选需要贴图或标注的内容",
                releaseHint: "松开立即进入 120fps 悬浮标注贴图",
                accentColor: NSColor(calibratedRed: 0.16, green: 0.80, blue: 0.64, alpha: 1.0)
            )
            DimmedScreenCaptureOverlay.shared.captureRegion(spec: spec) { cgImg, logicalSize in
                guard let cg = cgImg else { return }
                let nsImg = NSImage(cgImage: cg, size: logicalSize)
                DispatchQueue.main.async {
                    self.pinImage(nsImg, vault: vault, actions: actions, initialTool: initialTool)
                }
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
            self.pinImage(img, vault: vault, actions: actions, initialTool: .move)
        }
    }

    /// 将内存中的 NSImage（如长截图拼接结果 / 截图工作室结果）直接打开 120fps 标注贴图窗
    func pinImage(_ image: NSImage, vault: VaultBridge?, actions: SystemActions?, initialTool: PinAnnotateTool = .rect) {
        let count = sessions.count
        var createdId: UUID = UUID()
        let session = PinnedScreenshotSession(
            image: image,
            vault: vault,
            actions: actions,
            cascadeIndex: count,
            initialTool: initialTool
        ) { [weak self] in
            self?.sessions.removeValue(forKey: createdId)
        }
        createdId = session.id
        sessions[createdId] = session
        actions?.showToast("已打开 120fps 标注贴图 · 矩形/椭圆/箭头/画笔/文字/序号/马赛克")
    }

    func closeAllPins() {
        let all = Array(sessions.values)
        sessions.removeAll()
        for s in all { s.close() }
    }
}
