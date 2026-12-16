import Foundation
import AppKit
import SwiftUI
import CoreGraphics

// MARK: - 1. 屏幕区域框选视图（用于长截图 / 滚动截图）
private final class RegionSelectOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class RegionSelectCanvasView: NSView {
    var onConfirm: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?

    override var acceptsFirstResponder: Bool { true }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .crosshair)
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Esc
            onCancel?()
        }
    }

    override func mouseDown(with event: NSEvent) {
        let p = convert(event.locationInWindow, from: nil)
        startPoint = p
        currentPoint = p
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        currentPoint = convert(event.locationInWindow, from: nil)
        guard let rect = selectedViewRect(), rect.width >= 40, rect.height >= 40,
              let screen = window?.screen ?? NSScreen.main else {
            onCancel?()
            return
        }
        // 转换为 macOS CoreGraphics / screencapture 左上角坐标系的全局坐标
        let winRect = window?.convertToScreen(rect) ?? rect
        let primaryHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
        let cgY = primaryHeight - (winRect.origin.y + winRect.height)
        let cgRect = CGRect(x: winRect.origin.x, y: cgY, width: winRect.width, height: winRect.height).integral
        onConfirm?(cgRect)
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
        NSColor.black.withAlphaComponent(0.32).setFill()
        bounds.fill()

        if let sel = selectedViewRect(), sel.width > 2, sel.height > 2 {
            // 镂空高亮选区
            NSGraphicsContext.current?.cgContext.saveGState()
            NSGraphicsContext.current?.cgContext.setBlendMode(.clear)
            NSColor.clear.setFill()
            sel.fill()
            NSGraphicsContext.current?.cgContext.restoreGState()

            // 精致苹果蓝边框
            let border = NSBezierPath(rect: sel.insetBy(dx: -1, dy: -1))
            border.lineWidth = 2.0
            NSColor.systemBlue.setStroke()
            border.stroke()

            // 尺寸胶囊提示
            let dimText = "\(Int(sel.width)) × \(Int(sel.height))  ·  松开鼠标开始滚动长截图"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let sz = (dimText as NSString).size(withAttributes: attrs)
            let pillRect = CGRect(
                x: max(12, min(bounds.width - sz.width - 28, sel.minX)),
                y: min(bounds.height - 36, sel.maxY + 8),
                width: sz.width + 20,
                height: sz.height + 10
            )
            NSColor.black.withAlphaComponent(0.76).setFill()
            NSBezierPath(roundedRect: pillRect, xRadius: 8, yRadius: 8).fill()
            (dimText as NSString).draw(at: NSPoint(x: pillRect.minX + 10, y: pillRect.minY + 5), withAttributes: attrs)
        } else {
            // 顶部居中操作提示
            let hint = "拖动框选需要滚动长截图的区域（按 Esc 取消）"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let sz = (hint as NSString).size(withAttributes: attrs)
            let pillRect = CGRect(
                x: (bounds.width - sz.width - 32) / 2,
                y: bounds.height - 86,
                width: sz.width + 32,
                height: sz.height + 16
            )
            NSColor.black.withAlphaComponent(0.78).setFill()
            NSBezierPath(roundedRect: pillRect, xRadius: 12, yRadius: 12).fill()
            (hint as NSString).draw(at: NSPoint(x: pillRect.minX + 16, y: pillRect.minY + 8), withAttributes: attrs)
        }
    }
}

// MARK: - 2. 录制期间的悬浮选区边框（点击穿透，不影响下方滚动）
private final class CaptureBorderView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 2, dy: 2), xRadius: 4, yRadius: 4)
        path.lineWidth = 2.5
        let pattern: [CGFloat] = [6, 4]
        path.setLineDash(pattern, count: 2, phase: 0)
        NSColor.systemBlue.withAlphaComponent(0.92).setStroke()
        path.stroke()
    }
}

// MARK: - 3. 悬浮控制 HUD 状态与视图
private final class ScrollHUDState: ObservableObject {
    @Published var frameCount: Int = 1
    @Published var stitchedWidth: Int = 0
    @Published var stitchedHeight: Int = 0
    @Published var autoScrolling: Bool = false
    @Published var statusText: String = "向下滚动页面，或点击「自动滚动」"
    @Published var isFinalizing: Bool = false
}

private struct ScrollCaptureHUDView: View {
    @ObservedObject var state: ScrollHUDState
    var onToggleAutoScroll: () -> Void
    var onFinishCopy: () -> Void
    var onFinishVault: () -> Void
    var onCancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(state.autoScrolling ? Color.green : Color.blue)
                    .frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text("滚动长截图 · 已拼 \(state.frameCount) 屏")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.white)
                    Text(state.stitchedHeight > 0 ? "\(state.stitchedWidth)×\(state.stitchedHeight) px · \(state.statusText)" : state.statusText)
                        .font(.system(size: 9.5))
                        .foregroundColor(.white.opacity(0.76))
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            Button(action: onToggleAutoScroll) {
                HStack(spacing: 3.5) {
                    Image(systemName: state.autoScrolling ? "pause.fill" : "arrow.down.circle.fill")
                        .font(.system(size: 10.5))
                    Text(state.autoScrolling ? "暂停滚动" : "自动滚动")
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(Capsule().fill(state.autoScrolling ? Color.orange.opacity(0.88) : Color.white.opacity(0.16)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)

            Button(action: onFinishCopy) {
                HStack(spacing: 3.5) {
                    Image(systemName: "doc.on.doc.fill").font(.system(size: 10))
                    Text("复制长图").font(.system(size: 10.5, weight: .semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .background(Capsule().fill(Color.white.opacity(0.18)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isFinalizing)

            Button(action: onFinishVault) {
                HStack(spacing: 3.5) {
                    Image(systemName: "square.and.arrow.down.fill").font(.system(size: 10))
                    Text("存至 Vault").font(.system(size: 10.5, weight: .semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(Capsule().fill(Color(red: 0.16, green: 0.58, blue: 1.0)))
                .foregroundColor(.white)
            }
            .buttonStyle(.plain)
            .disabled(state.isFinalizing)

            Button(action: onCancel) {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 24, height: 24)
                    .background(Circle().fill(Color.white.opacity(0.14)))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.92))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.white.opacity(0.22), lineWidth: 0.7)
                )
        )
        .shadow(color: .black.opacity(0.45), radius: 14, y: 5)
    }
}

// MARK: - 4. 核心长截图 / 滚动截图拼接引擎
final class ScrollingCaptureManager {
    static let shared = ScrollingCaptureManager()

    private var selectorWindow: NSWindow?
    private var borderWindow: NSWindow?
    private var hudWindow: NSPanel?
    private var escMonitor: Any?

    private var captureCGRect: CGRect = .zero
    private var hudState = ScrollHUDState()
    private var captureTimer: Timer?
    private var isCapturingFrame: Bool = false
    private var stationaryTicks: Int = 0

    private let stitchQueue = DispatchQueue(label: "com.vault.bar.scrollstitch", qos: .userInitiated)
    private var stitchedImage: CGImage?
    private var lastFrameImage: CGImage?
    private var maxPixelHeight: Int = 20000

    private var activeVault: VaultBridge?
    private var activeActions: SystemActions?

    func start(onClosePopover: () -> Void, vault: VaultBridge, actions: SystemActions) {
        cancelAll()
        onClosePopover()
        activeVault = vault
        activeActions = actions

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) { [weak self] in
            self?.showRegionSelector()
        }
    }

    private func showRegionSelector() {
        let mouseLoc = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens[0]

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
        win.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let canvas = RegionSelectCanvasView(frame: NSRect(origin: .zero, size: screen.frame.size))
        canvas.onCancel = { [weak self] in
            self?.cancelAll()
        }
        canvas.onConfirm = { [weak self] cgRect in
            self?.selectorWindow?.orderOut(nil)
            self?.selectorWindow = nil
            self?.beginScrollingSession(cgRect: cgRect)
        }
        win.contentView = canvas
        selectorWindow = win

        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
        win.makeFirstResponder(canvas)
    }

    private func beginScrollingSession(cgRect: CGRect) {
        captureCGRect = cgRect
        stitchedImage = nil
        lastFrameImage = nil
        stationaryTicks = 0
        isCapturingFrame = false

        hudState = ScrollHUDState()
        hudState.statusText = "正在捕获首屏…"

        showFloatingBorderAndHUD(for: cgRect)

        // 全局 Esc 监听随时退出
        escMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 {
                DispatchQueue.main.async { self?.cancelAll() }
            }
        }

        // 先拍第一帧，然后每 0.42s 检测页面是否向下滚动并自动无缝拼接
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            self?.captureAndStitchTick(isInitial: true)
            self?.captureTimer = Timer.scheduledTimer(withTimeInterval: 0.42, repeats: true) { [weak self] _ in
                self?.captureAndStitchTick(isInitial: false)
            }
        }
    }

    private func showFloatingBorderAndHUD(for cgRect: CGRect) {
        let primaryHeight = NSScreen.screens.first?.frame.height ?? 900
        let appKitY = primaryHeight - (cgRect.origin.y + cgRect.height)
        let appKitRect = NSRect(x: cgRect.origin.x, y: appKitY, width: cgRect.width, height: cgRect.height)

        // 1. 边框窗口（比截取区域外扩 3px，避免虚线框被截进画面！）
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

        // 2. 悬浮操作 HUD 面板（放在选区下方或上方，不遮挡截取内容）
        let hudW: CGFloat = 496
        let hudH: CGFloat = 52
        let screenFrame = NSScreen.screens.first(where: { $0.frame.intersects(appKitRect) })?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var hudX = appKitRect.midX - hudW / 2
        hudX = max(screenFrame.minX + 12, min(screenFrame.maxX - hudW - 12, hudX))
        var hudY = appKitRect.minY - hudH - 12
        if hudY < screenFrame.minY + 10 {
            hudY = min(screenFrame.maxY - hudH - 10, appKitRect.maxY + 12)
        }

        let hudView = ScrollCaptureHUDView(
            state: hudState,
            onToggleAutoScroll: { [weak self] in self?.toggleAutoScroll() },
            onFinishCopy: { [weak self] in self?.finishCapture(saveToVault: false) },
            onFinishVault: { [weak self] in self?.finishCapture(saveToVault: true) },
            onCancel: { [weak self] in self?.cancelAll() }
        )

        let panel = NSPanel(
            contentRect: NSRect(x: hudX, y: hudY, width: hudW, height: hudH),
            styleMask: [.nonactivatingPanel, .borderless],
            backing: .buffered,
            defer: false
        )
        panel.level = .floating
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.isMovableByWindowBackground = true
        panel.contentViewController = NSHostingController(rootView: hudView)
        panel.orderFrontRegardless()
        hudWindow = panel
    }

    private func toggleAutoScroll() {
        hudState.autoScrolling.toggle()
        stationaryTicks = 0
        hudState.statusText = hudState.autoScrolling ? "正在自动向下滚动拼接…" : "已暂停自动滚动（可手动滚动）"
    }

    private func sendScrollDownAtCaptureCenter() {
        // 将滚轮事件精准发送到选区中心位置（不抢焦点）
        let centerCG = CGPoint(x: captureCGRect.midX, y: captureCGRect.midY)
        if let moveEv = CGEvent(mouseEventSource: nil, mouseType: .mouseMoved, mouseCursorPosition: centerCG, mouseButton: .left) {
            moveEv.post(tap: .cghidEventTap)
        }
        // 每次平滑向下滚动约 55% 选区高度（分 3 小步防跳帧）
        let linesPerStep: Int32 = -5
        for step in 0..<3 {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(step) * 0.045) {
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
        let delay: TimeInterval = shouldAutoScroll ? 0.22 : 0.0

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
                    self.hudState.statusText = "向下滚动页面，或点击「自动滚动」"
                }
                return
            }

            guard let prev = self.lastFrameImage, let currentTotal = self.stitchedImage else { return }
            if currentTotal.height >= self.maxPixelHeight {
                DispatchQueue.main.async {
                    self.hudState.autoScrolling = false
                    self.hudState.statusText = "已达最大拼接高度，请点击完成"
                }
                return
            }

            // 计算新帧相对于上一帧向下滚动的像素位移 dy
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
                            self.hudState.statusText = "继续滚动，或点击完成"
                        }
                    }
                }
            } else {
                self.stationaryTicks += 1
                if self.hudState.autoScrolling && self.stationaryTicks >= 3 {
                    DispatchQueue.main.async {
                        self.hudState.autoScrolling = false
                        self.hudState.statusText = "已到达页面底部，请点击复制或存至 Vault"
                    }
                }
            }
        }
    }

    private func grabRegionCGImage(cgRect: CGRect) -> CGImage? {
        let tmpPath = "/tmp/vaultbar_scroll_\(Int(Date().timeIntervalSince1970 * 1000)).png"
        let rArg = "\(Int(cgRect.origin.x)),\(Int(cgRect.origin.y)),\(Int(cgRect.width)),\(Int(cgRect.height))"
        ShellRunner.run("/usr/sbin/screencapture", args: ["-x", "-R", rArg, tmpPath], timeout: 4.0)
        defer { try? FileManager.default.removeItem(atPath: tmpPath) }
        guard FileManager.default.fileExists(atPath: tmpPath),
              let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
              let provider = CGDataProvider(data: data as CFData),
              let cgImg = CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
            return nil
        }
        return cgImg
    }

    private func finishCapture(saveToVault: Bool) {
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

            let nsImg = NSImage(cgImage: finalImg, size: NSSize(width: finalImg.width / 2, height: finalImg.height / 2))
            let frames = self.hudState.frameCount

            DispatchQueue.main.async {
                // 无论哪种方式都顺手写入剪贴板，方便直接 ⌘V 粘贴
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.writeObjects([nsImg])

                let vaultRef = self.activeVault
                let actionsRef = self.activeActions
                self.cancelAll()

                if saveToVault, let vault = vaultRef {
                    let fmt = DateFormatter()
                    fmt.dateFormat = "yyyyMMdd_HHmmss"
                    let tmpURL = URL(fileURLWithPath: "/tmp/长截图_\(fmt.string(from: Date())).png")
                    try? pngData.write(to: tmpURL)
                    vault.importFiles([tmpURL]) { msg in
                        try? FileManager.default.removeItem(at: tmpURL)
                        actionsRef?.showToast("长截图已存至 Vault 并复制（共 \(frames) 屏）")
                        self.postNotification(title: "Vault Bar 长截图已归档", body: "已拼接 \(frames) 屏（\(finalImg.width)×\(finalImg.height)）并复制到剪贴板 · \(msg)")
                    }
                } else {
                    actionsRef?.showToast("长截图已复制到剪贴板（共 \(frames) 屏，可 ⌘V 粘贴）")
                    self.postNotification(title: "Vault Bar 长截图完成", body: "已无缝拼接 \(frames) 屏（\(finalImg.width)×\(finalImg.height)），可直接 ⌘V 粘贴发送")
                }
            }
        }
    }

    func cancelAll() {
        captureTimer?.invalidate()
        captureTimer = nil
        if let m = escMonitor {
            NSEvent.removeMonitor(m)
            escMonitor = nil
        }
        selectorWindow?.orderOut(nil)
        selectorWindow = nil
        borderWindow?.orderOut(nil)
        borderWindow = nil
        hudWindow?.orderOut(nil)
        hudWindow = nil
        stitchedImage = nil
        lastFrameImage = nil
        isCapturingFrame = false
    }

    private func postNotification(title: String, body: String) {
        let t = title.replacingOccurrences(of: "\"", with: "\\\"")
        let b = body.replacingOccurrences(of: "\"", with: "\\\"")
        DispatchQueue.global(qos: .utility).async {
            ShellRunner.run("/usr/bin/osascript", args: ["-e", "display notification \"\(b)\" with title \"\(t)\""])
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

        // 取上一帧底部上方（避开底部可能存在的固定栏，取 72%~88% 区间作为模板带）
        let stripH = max(24, min(64, h / 8))
        let prevStripY = max(h / 4, min(h - stripH - 12, Int(Double(h) * 0.74)))

        // 水平跳过左右 12%（避开 macOS 滚动条），每 4 像素采样一次以实现毫秒级匹配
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

        // 先检查是否根本没动（shift == 0）
        let zeroErr = Double(stripSAD(nextY: prevStripY)) / Double(max(1, samplesCount))
        if zeroErr < 1.2 {
            return 0
        }

        // 在 next 中向上搜索模板带（步长 3px 粗搜 -> 1px 精搜）
        let minNextY = max(4, h / 12)
        let maxNextY = prevStripY - 6
        guard maxNextY > minNextY else { return 0 }

        var bestY = prevStripY
        var bestSAD = Int64.max

        for ny in stride(from: maxNextY, through: minNextY, by: -3) {
            let s = stripSAD(nextY: ny)
            if s < bestSAD {
                bestSAD = s
                bestY = ny
            }
        }

        // 围绕粗搜最佳点做 1px 精搜
        let fineLo = max(minNextY, bestY - 4)
        let fineHi = min(maxNextY, bestY + 4)
        for ny in fineLo...fineHi {
            let s = stripSAD(nextY: ny)
            if s < bestSAD {
                bestSAD = s
                bestY = ny
            }
        }

        let avgDiff = Double(bestSAD) / Double(max(1, samplesCount))
        // 平均通道误差 < 14 视为可靠无缝重合
        if avgDiff < 14.0 {
            return prevStripY - bestY
        }

        // 若滚动幅度过大超出重叠区，做保守 70% 步长拼接避免漏内容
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

        // CoreGraphics 坐标系原点在左下角：
        // 1. 原拼接长图画在上方 [0, addH, w, oldH]
        ctx.draw(base, in: CGRect(x: 0, y: addH, width: w, height: oldH))

        // 2. 从 next 底部裁出新增的 addH 像素行，画在最底部 [0, 0, w, addH]
        let cropRect = CGRect(x: 0, y: next.height - addH, width: w, height: addH)
        if let slice = next.cropping(to: cropRect) {
            ctx.draw(slice, in: CGRect(x: 0, y: 0, width: w, height: addH))
        }
        return ctx.makeImage()
    }
}
