import Foundation
import AppKit
import SwiftUI
import CoreGraphics
import AVFoundation
import CoreMedia
import Darwin

// MARK: - 捕获模式：滚动长截图 / 区域录屏 / 框选即标注
enum CaptureStudioMode: String, CaseIterable {
    case scroll   = "scroll"
    case video    = "video"
    case annotate = "annotate"

    var title: String {
        switch self {
        case .scroll:   return "滚动长截图"
        case .video:    return "录制视频"
        case .annotate: return "截图标注"
        }
    }

    var icon: String {
        switch self {
        case .scroll:   return "scroll.fill"
        case .video:    return "record.circle.fill"
        case .annotate: return "pencil.and.outline"
        }
    }

    var accentColor: NSColor {
        switch self {
        case .scroll:   return NSColor.systemBlue
        case .video:    return NSColor.systemRed
        case .annotate: return NSColor.systemTeal
        }
    }
}

// MARK: - 1. 统一屏幕区域框选视图（支持顶栏一键切换 长截图 / 录屏 / 截图标注，并支持一键全屏录屏）
private final class RegionSelectOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class RegionSelectCanvasView: NSView {
    var mode: CaptureStudioMode = .scroll {
        didSet { needsDisplay = true }
    }
    var onConfirm: ((CGRect, NSScreen, CaptureStudioMode) -> Void)?
    var onFullScreenVideo: ((NSScreen) -> Void)?
    var onCancel: (() -> Void)?

    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?
    private var modeButtonRects: [(CaptureStudioMode, CGRect)] = []
    private var fullScreenBtnRect: CGRect = .zero
    private var cancelBtnRect: CGRect = .zero

    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onCancel?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onCancel?()
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        for (m, r) in modeButtonRects {
            if r.contains(p) {
                mode = m
                return
            }
        }
        if mode == .video && fullScreenBtnRect.contains(p) {
            let screen = window?.screen ?? NSScreen.main ?? NSScreen.screens[0]
            onFullScreenVideo?(screen)
            return
        }
        if cancelBtnRect.contains(p) {
            onCancel?()
            return
        }
        startPoint = p
        currentPoint = p
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        guard startPoint != nil else { return }
        currentPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        guard startPoint != nil else { return }
        currentPoint = convert(event.locationInWindow, from: nil)
        guard let rect = selectedViewRect(), rect.width >= 36, rect.height >= 36,
              let screen = window?.screen ?? NSScreen.main else {
            startPoint = nil
            currentPoint = nil
            needsDisplay = true
            return
        }
        let winRect = window?.convertToScreen(rect) ?? rect
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.screens.first?.frame.height
            ?? screen.frame.height
        let cgY = primaryHeight - (winRect.origin.y + winRect.height)
        let cgRect = CGRect(x: winRect.origin.x, y: cgY, width: winRect.width, height: winRect.height).integral
        onConfirm?(cgRect, screen, mode)
    }

    private func selectedViewRect() -> CGRect? {
        guard let a = startPoint, let b = currentPoint else { return nil }
        return CGRect(
            x: min(a.x, b.x),
            y: min(a.y, b.y),
            width: abs(a.x - b.x),
            height: abs(a.y - b.y)
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.05, alpha: 0.44).setFill()
        bounds.fill()

        if let sel = selectedViewRect(), sel.width > 2, sel.height > 2 {
            // 镂空高亮选区
            NSGraphicsContext.current?.cgContext.saveGState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            NSColor.clear.setFill()
            sel.fill()
            NSGraphicsContext.current?.cgContext.restoreGState()

            let border = NSBezierPath(rect: sel.insetBy(dx: -1, dy: -1))
            border.lineWidth = 2.0
            mode.accentColor.setStroke()
            border.stroke()

            let actionHint: String = {
                switch mode {
                case .scroll:   return "松开鼠标开始滚动长截图"
                case .video:    return "松开鼠标开始录制区域视频"
                case .annotate: return "松开鼠标直接进入截图标注"
                }
            }()
            let dimText = "\(Int(sel.width)) × \(Int(sel.height))  ·  \(actionHint)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let sz = (dimText as NSString).size(withAttributes: attrs)
            let pillRect = CGRect(
                x: max(12, min(bounds.width - sz.width - 28, sel.minX)),
                y: min(bounds.height - 110, sel.maxY + 8),
                width: sz.width + 20,
                height: sz.height + 10
            )
            NSColor(calibratedWhite: 0.08, alpha: 0.84).setFill()
            NSBezierPath(roundedRect: pillRect, xRadius: 8, yRadius: 8).fill()
            (dimText as NSString).draw(at: NSPoint(x: pillRect.minX + 10, y: pillRect.minY + 5), withAttributes: attrs)
        }

        // 顶部居中模式切换胶囊（长截图 / 录制视频 / 截图标注 + 全屏录制 + 取消）
        drawTopModeBar()
    }

    private func drawTopModeBar() {
        modeButtonRects.removeAll()
        fullScreenBtnRect = .zero

        let barH: CGFloat = 42
        let btnH: CGFloat = 30
        let pad: CGFloat = 8
        let gap: CGFloat = 6

        let btnFont = NSFont.systemFont(ofSize: 12.5, weight: .semibold)
        let labels: [(String, CGFloat)] = CaptureStudioMode.allCases.map { m in
            let iconPrefix = m == .scroll ? "📜 " : (m == .video ? "🎬 " : "✏️ ")
            let text = iconPrefix + m.title
            let w = ceil((text as NSString).size(withAttributes: [.font: btnFont]).width) + 22
            return (text, w)
        }
        let fullText = "🖥️ 全屏录制"
        let fullW: CGFloat = mode == .video ? ceil((fullText as NSString).size(withAttributes: [.font: btnFont]).width) + 22 : 0
        let cancelText = "Esc 取消"
        let cancelW: CGFloat = ceil((cancelText as NSString).size(withAttributes: [.font: btnFont]).width) + 18

        var totalW = pad * 2 + cancelW
        for (_, w) in labels { totalW += w + gap }
        if fullW > 0 { totalW += fullW + gap }

        let barRect = CGRect(
            x: round((bounds.width - totalW) / 2),
            y: bounds.height - 84,
            width: totalW,
            height: barH
        )
        NSColor(calibratedRed: 0.08, green: 0.095, blue: 0.14, alpha: 0.92).setFill()
        let bgPath = NSBezierPath(roundedRect: barRect, xRadius: barH / 2, yRadius: barH / 2)
        bgPath.fill()
        NSColor.white.withAlphaComponent(0.24).setStroke()
        bgPath.lineWidth = 0.8
        bgPath.stroke()

        var x = barRect.minX + pad
        let y = barRect.minY + (barH - btnH) / 2

        for (idx, m) in CaptureStudioMode.allCases.enumerated() {
            let (text, w) = labels[idx]
            let r = CGRect(x: x, y: y, width: w, height: btnH)
            modeButtonRects.append((m, r))
            let active = (m == mode)
            (active ? m.accentColor : NSColor.white.withAlphaComponent(0.10)).setFill()
            NSBezierPath(roundedRect: r, xRadius: btnH / 2, yRadius: btnH / 2).fill()
            let attrs: [NSAttributedString.Key: Any] = [
                .font: btnFont,
                .foregroundColor: active ? NSColor.white : NSColor.white.withAlphaComponent(0.84)
            ]
            let ts = (text as NSString).size(withAttributes: attrs)
            (text as NSString).draw(at: NSPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2), withAttributes: attrs)
            x += w + gap
        }

        if fullW > 0 {
            let r = CGRect(x: x, y: y, width: fullW, height: btnH)
            fullScreenBtnRect = r
            NSColor.systemOrange.withAlphaComponent(0.88).setFill()
            NSBezierPath(roundedRect: r, xRadius: btnH / 2, yRadius: btnH / 2).fill()
            let attrs: [NSAttributedString.Key: Any] = [.font: btnFont, .foregroundColor: NSColor.white]
            let ts = (fullText as NSString).size(withAttributes: attrs)
            (fullText as NSString).draw(at: NSPoint(x: r.midX - ts.width / 2, y: r.midY - ts.height / 2), withAttributes: attrs)
            x += fullW + gap
        }

        let cr = CGRect(x: x, y: y, width: cancelW, height: btnH)
        cancelBtnRect = cr
        NSColor.white.withAlphaComponent(0.12).setFill()
        NSBezierPath(roundedRect: cr, xRadius: btnH / 2, yRadius: btnH / 2).fill()
        let cAttrs: [NSAttributedString.Key: Any] = [.font: btnFont, .foregroundColor: NSColor.white.withAlphaComponent(0.82)]
        let cs = (cancelText as NSString).size(withAttributes: cAttrs)
        (cancelText as NSString).draw(at: NSPoint(x: cr.midX - cs.width / 2, y: cr.midY - cs.height / 2), withAttributes: cAttrs)

        // 顶部模式条正下方清晰提示语，明确引导用户拖动框选需要截取的内容
        let subHint: String = {
            switch mode {
            case .scroll:   return "拖动鼠标框选需要滚动长截图的内容 · 右键或 Esc 取消"
            case .video:    return "拖动鼠标框选需要录屏的区域，或点击上方「全屏录制」· Esc 取消"
            case .annotate: return "拖动鼠标框选需要截图标注的内容 · 右键或 Esc 取消"
            }
        }()
        let subAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 11.8, weight: .medium),
            .foregroundColor: NSColor.white.withAlphaComponent(0.90)
        ]
        let subSz = (subHint as NSString).size(withAttributes: subAttrs)
        let subRect = CGRect(
            x: round((bounds.width - (subSz.width + 24)) / 2),
            y: barRect.minY - 34,
            width: subSz.width + 24,
            height: 26
        )
        NSColor(calibratedRed: 0.06, green: 0.075, blue: 0.11, alpha: 0.80).setFill()
        NSBezierPath(roundedRect: subRect, xRadius: 13, yRadius: 13).fill()
        (subHint as NSString).draw(at: NSPoint(x: subRect.minX + 12, y: subRect.midY - subSz.height / 2), withAttributes: subAttrs)
    }
}

// MARK: - 2. 录制 / 长截图期间的悬浮选区边框（点击穿透，外扩 4px 绝不进入画面）
private final class CaptureBorderView: NSView {
    var borderColor: NSColor = NSColor.systemBlue.withAlphaComponent(0.92)
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 4, yRadius: 4)
        path.lineWidth = 2.5
        let pattern: [CGFloat] = [6, 4]
        path.setLineDash(pattern, count: 2, phase: 0)
        borderColor.setStroke()
        path.stroke()
    }
}

// MARK: - 3. 长截图悬浮控制 HUD（全部 Text 启用 fixedSize，彻底根治文字被挤消失与外框灰晕！）
private final class ScrollHUDState: ObservableObject {
    @Published var frameCount: Int = 1
    @Published var stitchedWidth: Int = 0
    @Published var stitchedHeight: Int = 0
    @Published var autoScrolling: Bool = false
    @Published var statusText: String = "向下滚动页面，或点自动滚动"
    @Published var isFinalizing: Bool = false
}

private struct ScrollCaptureHUDView: View {
    @ObservedObject var state: ScrollHUDState
    var onToggleAutoScroll: () -> Void
    var onFinishAnnotate: () -> Void
    var onFinishCopy: () -> Void
    var onFinishSaveAs: () -> Void
    var onFinishVault: () -> Void
    var onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.autoScrolling ? Color.green : Color(red: 0.24, green: 0.62, blue: 1.0))
                    .frame(width: 8, height: 8)
                VStack(alignment: .leading, spacing: 1.5) {
                    Text("长截图 · 已拼 \(state.frameCount) 屏")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                        .fixedSize(horizontal: true, vertical: false)
                    Text(state.stitchedHeight > 0 ? "\(state.stitchedWidth)×\(state.stitchedHeight)px · \(state.statusText)" : state.statusText)
                        .font(.system(size: 9.8))
                        .foregroundColor(.white.opacity(0.76))
                        .lineLimit(1)
                        .frame(maxWidth: 168, alignment: .leading)
                }
            }
            .fixedSize(horizontal: true, vertical: false)

            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.6, height: 22)

            Button(action: onToggleAutoScroll) {
                HStack(spacing: 3.5) {
                    Image(systemName: state.autoScrolling ? "pause.fill" : "arrow.down.circle.fill")
                        .font(.system(size: 10.5))
                    Text(state.autoScrolling ? "暂停" : "自动滚动")
                        .font(.system(size: 10.5, weight: .semibold))
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(state.autoScrolling ? Color.orange.opacity(0.88) : Color.white.opacity(0.15)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)

            Button(action: onFinishAnnotate) {
                HStack(spacing: 3.5) {
                    Image(systemName: "pencil.and.outline").font(.system(size: 10.5))
                    Text("标注").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(red: 0.16, green: 0.78, blue: 0.64)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isFinalizing)
            .help("完成拼接并进入 120fps 标注贴图")

            Button(action: onFinishCopy) {
                HStack(spacing: 3.5) {
                    Image(systemName: "doc.on.doc.fill").font(.system(size: 10))
                    Text("复制").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isFinalizing)

            Button(action: onFinishSaveAs) {
                HStack(spacing: 3.5) {
                    Image(systemName: "folder.fill").font(.system(size: 10))
                    Text("保存").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isFinalizing)
            .help("自选文件夹保存长截图 PNG")

            Button(action: onFinishVault) {
                HStack(spacing: 3.5) {
                    Image(systemName: "square.and.arrow.down.fill").font(.system(size: 10))
                    Text("存库").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(red: 0.18, green: 0.56, blue: 1.0)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isFinalizing)

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.84))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .help("取消 (Esc)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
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

// MARK: - 4. 原生屏幕视频录制 HUD 状态与视图（AVFoundation 硬件编码 MP4）
private final class VideoRecordHUDState: ObservableObject {
    @Published var elapsedSec: Int = 0
    @Published var isPaused: Bool = false
    @Published var micEnabled: Bool = false
    @Published var regionLabel: String = ""
    @Published var isStopping: Bool = false

    var formattedTime: String {
        let m = elapsedSec / 60
        let s = elapsedSec % 60
        return String(format: "%02d:%02d", m, s)
    }
}

private struct VideoRecordHUDView: View {
    @ObservedObject var state: VideoRecordHUDState
    var onTogglePause: () -> Void
    var onStopSaveAs: () -> Void
    var onStopSaveVault: () -> Void
    var onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.isPaused ? Color.orange : Color.red)
                    .frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(state.isPaused ? "已暂停" : "录屏中")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.white)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(state.formattedTime)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundColor(state.isPaused ? .orange : Color(red: 1.0, green: 0.44, blue: 0.44))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    Text(state.regionLabel)
                        .font(.system(size: 9.5))
                        .foregroundColor(.white.opacity(0.72))
                        .fixedSize(horizontal: true, vertical: false)
                }
            }

            Rectangle().fill(Color.white.opacity(0.18)).frame(width: 0.6, height: 22)

            Button(action: onTogglePause) {
                HStack(spacing: 3.5) {
                    Image(systemName: state.isPaused ? "play.fill" : "pause.fill").font(.system(size: 10))
                    Text(state.isPaused ? "继续" : "暂停").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color.white.opacity(0.16)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isStopping)

            Button(action: onStopSaveAs) {
                HStack(spacing: 3.5) {
                    Image(systemName: "stop.fill").font(.system(size: 9.5))
                    Text(state.isStopping ? "保存中…" : "停止并保存").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(red: 0.96, green: 0.28, blue: 0.26)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isStopping)
            .help("停止录制并选择保存视频位置 (.mp4)")

            Button(action: onStopSaveVault) {
                HStack(spacing: 3.5) {
                    Image(systemName: "square.and.arrow.down.fill").font(.system(size: 10))
                    Text("存 Vault").font(.system(size: 10.5, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Capsule().fill(Color(red: 0.18, green: 0.56, blue: 1.0)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isStopping)
            .help("停止录制并自动归档视频至 Vault 文件库")

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.84))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .help("放弃本次录屏 (Esc)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .fixedSize()
        .background(
            Capsule()
                .fill(Color(red: 0.08, green: 0.095, blue: 0.14).opacity(0.94))
        )
        .overlay(
            Capsule()
                .stroke(Color.red.opacity(0.45), lineWidth: 0.8)
        )
    }
}

// MARK: - 5. 核心长截图 / 区域录屏 / 截图标注一体化工作室引擎
final class ScrollingCaptureManager: NSObject, AVCaptureFileOutputRecordingDelegate {
    static let shared = ScrollingCaptureManager()

    private var selectorWindows: [NSWindow] = []
    private var borderWindow: NSWindow?
    private var hudWindow: NSPanel?
    private var escMonitor: Any?

    // 长截图状态
    private var captureCGRect: CGRect = .zero
    private var hudState = ScrollHUDState()
    private var captureTimer: Timer?
    private var isCapturingFrame: Bool = false
    private var stationaryTicks: Int = 0
    private let stitchQueue = DispatchQueue(label: "com.vault.bar.scrollstitch", qos: .userInitiated)
    private var stitchedImage: CGImage?
    private var lastFrameImage: CGImage?
    private var maxPixelHeight: Int = 22000

    // 视频录制状态（原生 AVFoundation 硬件编码）
    private var videoSession: AVCaptureSession?
    private var movieOutput: AVCaptureMovieFileOutput?
    private var videoHUDState = VideoRecordHUDState()
    private var videoTimer: Timer?
    private var videoTempURL: URL?
    private var videoPendingSaveMode: String = "saveAs" // "saveAs" | "vault" | "discard"

    private var activeVault: VaultBridge?
    private var activeActions: SystemActions?

    /// 启动长截图（同时可在顶部模式条一键切换为「录制视频」或「截图标注」）
    func start(onClosePopover: () -> Void, vault: VaultBridge, actions: SystemActions, initialMode: CaptureStudioMode = .scroll) {
        cancelAll()
        onClosePopover()
        activeVault = vault
        activeActions = actions

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.showRegionSelector(initialMode: initialMode)
        }
    }

    /// 一键直接进入区域/全屏录屏模式
    func startVideoRecording(onClosePopover: () -> Void, vault: VaultBridge, actions: SystemActions) {
        start(onClosePopover: onClosePopover, vault: vault, actions: actions, initialMode: .video)
    }

    private func dismissSelectorWindows() {
        for w in selectorWindows {
            w.orderOut(nil)
            w.contentView = nil
        }
        selectorWindows.removeAll()
    }

    private func showRegionSelector(initialMode: CaptureStudioMode) {
        dismissSelectorWindows()
        let mouseLoc = NSEvent.mouseLocation
        let primaryScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens[0]

        var primaryWin: RegionSelectOverlayWindow?
        var primaryCanvas: RegionSelectCanvasView?

        for screen in NSScreen.screens {
            let win = RegionSelectOverlayWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            win.level = .screenSaver
            win.backgroundColor = .clear
            win.isOpaque = false
            win.hasShadow = false
            win.alphaValue = 0.0
            win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let canvas = RegionSelectCanvasView(frame: NSRect(origin: .zero, size: screen.frame.size))
            canvas.mode = initialMode
            canvas.onCancel = { [weak self] in
                self?.cancelAll()
            }
            canvas.onFullScreenVideo = { [weak self] targetScreen in
                self?.dismissSelectorWindows()
                let primaryH = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height ?? targetScreen.frame.height
                let f = targetScreen.frame
                let cgRect = CGRect(x: f.origin.x, y: primaryH - (f.origin.y + f.height), width: f.width, height: f.height).integral
                self?.beginVideoRecording(cgRect: cgRect, screen: targetScreen, isFullScreen: true)
            }
            canvas.onConfirm = { [weak self] cgRect, targetScreen, chosenMode in
                self?.dismissSelectorWindows()
                switch chosenMode {
                case .scroll:
                    self?.beginScrollingSession(cgRect: cgRect)
                case .video:
                    self?.beginVideoRecording(cgRect: cgRect, screen: targetScreen, isFullScreen: false)
                case .annotate:
                    self?.captureRegionAndAnnotate(cgRect: cgRect)
                }
            }
            win.contentView = canvas
            selectorWindows.append(win)
            if screen == primaryScreen {
                primaryWin = win
                primaryCanvas = canvas
            }
        }

        NSApp.activate(ignoringOtherApps: true)
        for w in selectorWindows {
            w.orderFrontRegardless()
        }
        if let pw = primaryWin, let pc = primaryCanvas {
            pw.makeKeyAndOrderFront(nil)
            pw.makeFirstResponder(pc)
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.10
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            for w in selectorWindows {
                w.animator().alphaValue = 1.0
            }
        }
    }

    // MARK: - 模式 A：框选即进入 120fps 截图标注
    private func captureRegionAndAnnotate(cgRect: CGRect) {
        let vaultRef = activeVault
        let actionsRef = activeActions
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.stitchQueue.async {
                guard let cgImg = self?.grabRegionCGImage(cgRect: cgRect) else {
                    DispatchQueue.main.async { actionsRef?.showToast("截图失败，请检查屏幕录制权限") }
                    return
                }
                let nsImg = NSImage(cgImage: cgImg, size: NSSize(width: cgRect.width, height: cgRect.height))
                DispatchQueue.main.async {
                    PinCaptureManager.shared.pinImage(nsImg, vault: vaultRef, actions: actionsRef, initialTool: .rect)
                }
            }
        }
    }

    // MARK: - 模式 B：原生 AVFoundation 区域 / 全屏视频录制（硬件 H.264 MP4）
    private func beginVideoRecording(cgRect: CGRect, screen: NSScreen, isFullScreen: Bool) {
        let displayID: CGDirectDisplayID = {
            if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                return CGDirectDisplayID(num.uint32Value)
            }
            return CGMainDisplayID()
        }()

        let session = AVCaptureSession()
        session.beginConfiguration()
        session.sessionPreset = .high

        guard let screenInput = AVCaptureScreenInput(displayID: displayID) else {
            activeActions?.showToast("无法初始化录屏，请确认已授予「屏幕录制」权限")
            cancelAll()
            return
        }
        screenInput.capturesCursor = true
        screenInput.capturesMouseClicks = true
        screenInput.minFrameDuration = CMTime(value: 1, timescale: 30)

        if !isFullScreen {
            // AVCaptureScreenInput.cropRect 使用该显示器左下角为原点（与 AppKit 坐标系一致）
            let primaryH = NSScreen.screens.first?.frame.height ?? screen.frame.height
            let appKitY = primaryH - (cgRect.origin.y + cgRect.height)
            let localX = max(0, cgRect.origin.x - screen.frame.origin.x)
            let localY = max(0, appKitY - screen.frame.origin.y)
            let cropW = min(screen.frame.width - localX, cgRect.width)
            let cropH = min(screen.frame.height - localY, cgRect.height)
            screenInput.cropRect = CGRect(x: localX, y: localY, width: max(32, cropW), height: max(32, cropH)).integral
        }

        if session.canAddInput(screenInput) {
            session.addInput(screenInput)
        } else {
            activeActions?.showToast("添加录屏画面源失败")
            cancelAll()
            return
        }

        let output = AVCaptureMovieFileOutput()
        if session.canAddOutput(output) {
            session.addOutput(output)
        } else {
            activeActions?.showToast("无法创建视频输出流")
            cancelAll()
            return
        }
        session.commitConfiguration()

        let df = DateFormatter()
        df.dateFormat = "yyyyMMdd_HHmmss"
        let tmpURL = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("VaultBar_录屏_\(df.string(from: Date())).mp4")
        try? FileManager.default.removeItem(at: tmpURL)

        videoSession = session
        movieOutput = output
        videoTempURL = tmpURL
        videoPendingSaveMode = "saveAs"
        videoHUDState = VideoRecordHUDState()
        videoHUDState.regionLabel = isFullScreen ? "全屏录制 · 30fps MP4" : "\(Int(cgRect.width))×\(Int(cgRect.height)) · 30fps MP4"

        showVideoBorderAndHUD(for: cgRect, isFullScreen: isFullScreen)

        escMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 {
                DispatchQueue.main.async { self?.stopVideoRecording(mode: "discard") }
            }
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            session.startRunning()
            output.startRecording(to: tmpURL, recordingDelegate: self)
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.videoTimer?.invalidate()
                self.videoTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    guard let self = self, !self.videoHUDState.isPaused else { return }
                    self.videoHUDState.elapsedSec += 1
                }
            }
        }
    }

    private func showVideoBorderAndHUD(for cgRect: CGRect, isFullScreen: Bool) {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
        let appKitY = primaryHeight - (cgRect.origin.y + cgRect.height)
        let appKitRect = NSRect(x: cgRect.origin.x, y: appKitY, width: cgRect.width, height: cgRect.height)

        if !isFullScreen {
            let borderFrame = appKitRect.insetBy(dx: -4, dy: -4)
            let bWin = NSWindow(contentRect: borderFrame, styleMask: [.borderless], backing: .buffered, defer: false)
            bWin.level = .floating
            bWin.backgroundColor = .clear
            bWin.isOpaque = false
            bWin.hasShadow = false
            bWin.ignoresMouseEvents = true
            let bv = CaptureBorderView(frame: NSRect(origin: .zero, size: borderFrame.size))
            bv.borderColor = NSColor.systemRed.withAlphaComponent(0.92)
            bWin.contentView = bv
            bWin.orderFrontRegardless()
            borderWindow = bWin
        }

        let hudView = VideoRecordHUDView(
            state: videoHUDState,
            onTogglePause: { [weak self] in self?.toggleVideoPause() },
            onStopSaveAs: { [weak self] in self?.stopVideoRecording(mode: "saveAs") },
            onStopSaveVault: { [weak self] in self?.stopVideoRecording(mode: "vault") },
            onCancel: { [weak self] in self?.stopVideoRecording(mode: "discard") }
        )
        let hc = NSHostingController(rootView: hudView)
        hc.view.layoutSubtreeIfNeeded()
        let fit = hc.view.fittingSize
        let hudW = max(390, ceil(fit.width) + 4)
        let hudH = max(44, ceil(fit.height) + 2)

        let screenFrame = NSScreen.screens.first(where: { $0.frame.intersects(appKitRect) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        var hudX = round(appKitRect.midX - hudW / 2)
        hudX = max(screenFrame.minX + 12, min(screenFrame.maxX - hudW - 12, hudX))
        var hudY = isFullScreen ? (screenFrame.maxY - hudH - 16) : (appKitRect.minY - hudH - 12)
        if hudY < screenFrame.minY + 10 {
            hudY = min(screenFrame.maxY - hudH - 10, appKitRect.maxY + 12)
        }

        let panel = NSPanel(
            contentRect: NSRect(x: hudX, y: hudY, width: hudW, height: hudH),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.contentViewController = hc
        panel.setContentSize(NSSize(width: hudW, height: hudH))
        panel.orderFrontRegardless()
        hudWindow = panel
    }

    private func toggleVideoPause() {
        guard let out = movieOutput, out.isRecording else { return }
        if videoHUDState.isPaused {
            out.resumeRecording()
            videoHUDState.isPaused = false
        } else {
            out.pauseRecording()
            videoHUDState.isPaused = true
        }
    }

    private func stopVideoRecording(mode: String) {
        videoPendingSaveMode = mode
        videoHUDState.isStopping = true
        videoTimer?.invalidate()
        videoTimer = nil

        if let out = movieOutput, out.isRecording {
            out.stopRecording()
        } else {
            cleanupVideoResources()
            cancelAll()
        }
    }

    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let mode = videoPendingSaveMode
        let vaultRef = activeVault
        let actionsRef = activeActions
        let durationSec = videoHUDState.elapsedSec

        DispatchQueue.main.async { [weak self] in
            self?.cleanupVideoResources()
            self?.cancelAll()

            if mode == "discard" {
                try? FileManager.default.removeItem(at: outputFileURL)
                actionsRef?.showToast("已取消录屏")
                return
            }

            guard FileManager.default.fileExists(atPath: outputFileURL.path),
                  let sz = (try? FileManager.default.attributesOfItem(atPath: outputFileURL.path)[.size] as? Int64),
                  sz > 0 else {
                actionsRef?.showToast("录屏保存失败：请确认已开启「屏幕录制」权限")
                return
            }

            if mode == "vault", let vault = vaultRef {
                vault.importFiles([outputFileURL]) { msg in
                    try? FileManager.default.removeItem(at: outputFileURL)
                    actionsRef?.showToast("录屏视频（\(durationSec)s）已存入 Vault · \(msg)")
                }
                return
            }

            // mode == "saveAs"：弹出系统原生「另存为」窗口让用户任选保存位置（默认桌面）
            let sp = NSSavePanel()
            sp.title = "保存录屏视频"
            sp.nameFieldStringValue = outputFileURL.lastPathComponent
            sp.canCreateDirectories = true
            sp.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
            NSApp.activate(ignoringOtherApps: true)
            if sp.runModal() == .OK, let dst = sp.url {
                do {
                    if FileManager.default.fileExists(atPath: dst.path) {
                        try FileManager.default.removeItem(at: dst)
                    }
                    try FileManager.default.moveItem(at: outputFileURL, to: dst)
                    NSWorkspace.shared.activateFileViewerSelecting([dst])
                    actionsRef?.showToast("录屏视频已保存：\(dst.lastPathComponent)")
                } catch {
                    actionsRef?.showToast("移动录屏视频失败")
                }
            } else {
                try? FileManager.default.removeItem(at: outputFileURL)
                actionsRef?.showToast("已取消保存录屏")
            }
        }
    }

    private func cleanupVideoResources() {
        videoTimer?.invalidate()
        videoTimer = nil
        if let s = videoSession, s.isRunning {
            DispatchQueue.global(qos: .utility).async { s.stopRunning() }
        }
        videoSession = nil
        movieOutput = nil
        videoTempURL = nil
    }

    // MARK: - 模式 C：长截图 / 滚动截图无缝拼接
    private func beginScrollingSession(cgRect: CGRect) {
        captureCGRect = cgRect
        stitchedImage = nil
        lastFrameImage = nil
        stationaryTicks = 0
        isCapturingFrame = false

        hudState = ScrollHUDState()
        hudState.statusText = "正在捕获首屏…"

        showFloatingBorderAndHUD(for: cgRect)

        escMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 {
                DispatchQueue.main.async { self?.cancelAll() }
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            self?.captureAndStitchTick(isInitial: true)
            self?.captureTimer = Timer.scheduledTimer(withTimeInterval: 0.38, repeats: true) { [weak self] _ in
                self?.captureAndStitchTick(isInitial: false)
            }
        }
    }

    private func showFloatingBorderAndHUD(for cgRect: CGRect) {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
        let appKitY = primaryHeight - (cgRect.origin.y + cgRect.height)
        let appKitRect = NSRect(x: cgRect.origin.x, y: appKitY, width: cgRect.width, height: cgRect.height)

        let borderFrame = appKitRect.insetBy(dx: -4, dy: -4)
        let bWin = NSWindow(
            contentRect: borderFrame,
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        bWin.level = .floating
        bWin.backgroundColor = .clear
        bWin.isOpaque = false
        bWin.hasShadow = false
        bWin.ignoresMouseEvents = true
        bWin.contentView = CaptureBorderView(frame: NSRect(origin: .zero, size: borderFrame.size))
        bWin.orderFrontRegardless()
        borderWindow = bWin

        let hudView = ScrollCaptureHUDView(
            state: hudState,
            onToggleAutoScroll: { [weak self] in self?.toggleAutoScroll() },
            onFinishAnnotate: { [weak self] in self?.finishCapture(action: .annotate) },
            onFinishCopy: { [weak self] in self?.finishCapture(action: .copy) },
            onFinishSaveAs: { [weak self] in self?.finishCapture(action: .saveAs) },
            onFinishVault: { [weak self] in self?.finishCapture(action: .vault) },
            onCancel: { [weak self] in self?.cancelAll() }
        )

        let hc = NSHostingController(rootView: hudView)
        hc.view.layoutSubtreeIfNeeded()
        let fit = hc.view.fittingSize
        let hudW = max(560, ceil(fit.width) + 6)
        let hudH = max(46, ceil(fit.height) + 2)

        let screenFrame = NSScreen.screens.first(where: { $0.frame.intersects(appKitRect) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var hudX = round(appKitRect.midX - hudW / 2)
        hudX = max(screenFrame.minX + 12, min(screenFrame.maxX - hudW - 12, hudX))
        var hudY = appKitRect.minY - hudH - 12
        if hudY < screenFrame.minY + 10 {
            hudY = min(screenFrame.maxY - hudH - 10, appKitRect.maxY + 12)
        }

        let panel = NSPanel(
            contentRect: NSRect(x: hudX, y: hudY, width: hudW, height: hudH),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.contentViewController = hc
        panel.setContentSize(NSSize(width: hudW, height: hudH))
        panel.orderFrontRegardless()
        hudWindow = panel
    }

    private func toggleAutoScroll() {
        hudState.autoScrolling.toggle()
        stationaryTicks = 0
        hudState.statusText = hudState.autoScrolling ? "自动向下滚动拼接中…" : "已暂停（可手动滚动）"
    }

    private func sendScrollDownAtCaptureCenter() {
        let centerCG = CGPoint(x: captureCGRect.midX, y: captureCGRect.midY)
        if let moveEv = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: centerCG, mouseButton: .left) {
            moveEv.post(tap: .cghidEventTap)
        }
        let linesPerStep: Int32 = -5
        for step in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 0.04) {
                if let ev = CGEvent(
                    scrollWheelEvent2Source: nil,
                    units: .line,
                    wheelCount: 1,
                    wheel1: linesPerStep,
                    wheel2: 0,
                    wheel3: 0
                ) {
                    ev.location = centerCG
                    ev.post(tap: .cghidEventTap)
                }
            }
        }
    }

    private func captureAndStitchTick(isInitial: Bool) {
        guard !isCapturingFrame else { return }
        if hudState.isFinalizing { return }

        let shouldAutoScroll = !isInitial && hudState.autoScrolling
        if shouldAutoScroll {
            sendScrollDownAtCaptureCenter()
        }

        isCapturingFrame = true
        let rect = captureCGRect
        let delay: TimeInterval = shouldAutoScroll ? 0.20 : 0.0

        stitchQueue.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self else { return }
            defer {
                DispatchQueue.main.async { self.isCapturingFrame = false }
            }

            guard let frame = self.grabRegionCGImage(cgRect: rect) else { return }

            if self.stitchedImage == nil {
                self.stitchedImage = frame
                self.lastFrameImage = frame
                DispatchQueue.main.async {
                    self.hudState.frameCount = 1
                    self.hudState.stitchedWidth = frame.width
                    self.hudState.stitchedHeight = frame.height
                    self.hudState.statusText = "向下滚动或点自动滚动"
                }
                return
            }

            guard let prev = self.lastFrameImage, let currentTotal = self.stitchedImage else { return }
            if currentTotal.height >= self.maxPixelHeight {
                DispatchQueue.main.async {
                    self.hudState.autoScrolling = false
                    self.hudState.statusText = "已达最大拼接高度"
                }
                return
            }

            let shift = Self.findDownwardScrollShift(prev: prev, next: frame)
            if shift > 6 {
                if let merged = Self.appendBottomSlice(base: currentTotal, next: frame, newRows: shift) {
                    self.stitchedImage = merged
                    self.lastFrameImage = frame
                    self.stationaryTicks = 0
                    DispatchQueue.main.async {
                        self.hudState.frameCount += 1
                        self.hudState.stitchedWidth = merged.width
                        self.hudState.stitchedHeight = merged.height
                        if !self.hudState.autoScrolling {
                            self.hudState.statusText = "继续滚动或点击完成"
                        }
                    }
                }
            } else {
                self.stationaryTicks += 1
                if self.hudState.autoScrolling && self.stationaryTicks >= 3 {
                    DispatchQueue.main.async {
                        self.hudState.autoScrolling = false
                        self.hudState.statusText = "已到达底部，可标注/保存"
                    }
                }
            }
        }
    }

    private func grabRegionCGImage(cgRect: CGRect) -> CGImage? {
        let tmpPath = "/tmp/vaultbar_scroll_\(Int(Date().timeIntervalSince1970 * 1000)).png"
        let rArg = "\(Int(cgRect.origin.x)),\(Int(cgRect.origin.y)),\(Int(cgRect.width)),\(Int(cgRect.height))"
        ShellRunner.run("/usr/sbin/screencapture", args: ["-x", "-t", "png", "-R", rArg, tmpPath], timeout: 4.0)
        defer { try? FileManager.default.removeItem(atPath: tmpPath) }
        guard FileManager.default.fileExists(atPath: tmpPath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
              let provider = CGDataProvider(data: data as CFData),
              let cgImg = CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            return nil
        }
        return cgImg
    }

    private enum ScrollFinishAction {
        case annotate
        case copy
        case saveAs
        case vault
    }

    private func finishCapture(action: ScrollFinishAction) {
        captureTimer?.invalidate()
        captureTimer = nil
        hudState.autoScrolling = false
        hudState.isFinalizing = true

        stitchQueue.async { [weak self] in
            guard let self = self, let finalImg = self.stitchedImage else {
                DispatchQueue.main.async { self?.cancelAll() }
                return
            }

            let rep = NSBitmapImageRep(cgImage: finalImg)
            guard let pngData = rep.representation(using: .png, properties: [:]) else {
                DispatchQueue.main.async { self.cancelAll() }
                return
            }

            let scale = NSScreen.main?.backingScaleFactor ?? 2.0
            let nsImg = NSImage(cgImage: finalImg, size: NSSize(width: CGFloat(finalImg.width) / scale, height: CGFloat(finalImg.height) / scale))
            let frames = self.hudState.frameCount

            DispatchQueue.main.async {
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setData(pngData, forType: .png)
                if let tiff = nsImg.tiffRepresentation {
                    pb.setData(tiff, forType: .tiff)
                }

                let vaultRef = self.activeVault
                let actionsRef = self.activeActions
                self.cancelAll()

                switch action {
                case .annotate:
                    PinCaptureManager.shared.pinImage(nsImg, vault: vaultRef, actions: actionsRef, initialTool: .rect)
                case .copy:
                    actionsRef?.showToast("长截图已复制到剪贴板（共 \(frames) 屏，可 ⌘V 粘贴）")
                case .saveAs:
                    let fmt = DateFormatter()
                    fmt.dateFormat = "yyyyMMdd_HHmmss"
                    let sp = NSSavePanel()
                    sp.title = "保存滚动长截图"
                    sp.nameFieldStringValue = "长截图_\(fmt.string(from: Date())).png"
                    sp.canCreateDirectories = true
                    sp.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Desktop")
                    NSApp.activate(ignoringOtherApps: true)
                    if sp.runModal() == .OK, let dst = sp.url {
                        try? pngData.write(to: dst, options: .atomic)
                        actionsRef?.showToast("长截图已保存至：\(dst.lastPathComponent)")
                    }
                case .vault:
                    if let vault = vaultRef {
                        let fmt = DateFormatter()
                        fmt.dateFormat = "yyyyMMdd_HHmmss"
                        let tmpURL = URL(fileURLWithPath: "/tmp/长截图_\(fmt.string(from: Date())).png")
                        try? pngData.write(to: tmpURL)
                        vault.importFiles([tmpURL]) { msg in
                            try? FileManager.default.removeItem(at: tmpURL)
                            actionsRef?.showToast("长截图已存至 Vault 并复制（共 \(frames) 屏）· \(msg)")
                        }
                    }
                }
            }
        }
    }

    func cancelAll() {
        captureTimer?.invalidate()
        captureTimer = nil
        videoTimer?.invalidate()
        videoTimer = nil
        if let m = escMonitor {
            NSEvent.removeMonitor(m)
            escMonitor = nil
        }
        dismissSelectorWindows()
        borderWindow?.orderOut(nil)
        borderWindow = nil
        hudWindow?.orderOut(nil)
        hudWindow?.contentViewController = nil
        hudWindow = nil
        stitchedImage = nil
        lastFrameImage = nil
        isCapturingFrame = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    // MARK: - 像素级垂直滚动位移匹配算法（忽略左右滚动条边缘 & 抗吸顶导航栏干扰）
    private static func rgbaPixels(of img: CGImage) -> [UInt8]? {
        let w = img.width
        let h = img.height
        guard w > 16, h > 32 else { return nil }
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &buf,
            width: w,
            height: h,
            bitsPerComponent: 8,
            bytesPerRow: w * 4,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
        return buf
    }

    private static func findDownwardScrollShift(prev: CGImage, next: CGImage) -> Int {
        guard prev.width == next.width, prev.height == next.height else { return 0 }
        let w = prev.width
        let h = prev.height
        guard let pBuf = rgbaPixels(of: prev), let nBuf = rgbaPixels(of: next) else { return 0 }

        let stripH = max(24, min(64, h / 8))
        let prevStripY = max(h / 4, min(h - stripH - 12, Int(Double(h) * 0.74)))

        let xStart = max(4, w / 8)
        let xEnd = min(w - 4, w - w / 8)
        let xStep = max(2, (xEnd - xStart) / 96)

        func stripSAD(nextY: Int) -> Int64 {
            var sum: Int64 = 0
            for dy in stride(from: 0, to: stripH, by: 2) {
                let py = prevStripY + dy
                let ny = nextY + dy
                let pRow = py * w * 4
                let nRow = ny * w * 4
                for x in stride(from: xStart, to: xEnd, by: xStep) {
                    let pi = pRow + x * 4
                    let ni = nRow + x * 4
                    sum += Int64(abs(Int(pBuf[pi]) - Int(nBuf[ni])))
                        + Int64(abs(Int(pBuf[pi + 1]) - Int(nBuf[ni + 1])))
                        + Int64(abs(Int(pBuf[pi + 2]) - Int(nBuf[ni + 2])))
                }
            }
            return sum
        }

        let samplesCount = Int64(((stripH + 1) / 2) * max(1, (xEnd - xStart) / xStep) * 3)
        let zeroErr = Double(stripSAD(nextY: prevStripY)) / Double(max(1, samplesCount))
        if zeroErr < 1.2 { return 0 }

        let minNextY = max(4, h / 12)
        let maxNextY = prevStripY - 6
        guard maxNextY > minNextY else { return 0 }

        var bestY = prevStripY
        var bestSAD = Int64.max

        for ny in stride(from: maxNextY, through: minNextY, by: -3) {
            let s = stripSAD(nextY: ny)
            if s < bestSAD { bestSAD = s; bestY = ny }
        }

        let fineLo = max(minNextY, bestY - 4)
        let fineHi = min(maxNextY, bestY + 4)
        for ny in fineLo...fineHi {
            let s = stripSAD(nextY: ny)
            if s < bestSAD { bestSAD = s; bestY = ny }
        }

        let avgDiff = Double(bestSAD) / Double(max(1, samplesCount))
        if avgDiff < 14.0 { return prevStripY - bestY }
        return avgDiff < 32.0 ? (prevStripY - bestY) : 0
    }

    private static func appendBottomSlice(base: CGImage, next: CGImage, newRows: Int) -> CGImage? {
        let w = base.width
        let oldH = base.height
        let addH = max(1, min(next.height, newRows))
        let totalH = oldH + addH

        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil,
            width: w,
            height: totalH,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: cs,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        ctx.draw(base, in: CGRect(x: 0, y: addH, width: w, height: oldH))
        let cropRect = CGRect(x: 0, y: next.height - addH, width: w, height: addH)
        if let slice = next.cropping(to: cropRect) {
            ctx.draw(slice, in: CGRect(x: 0, y: 0, width: w, height: addH))
        }
        return ctx.makeImage()
    }
}
