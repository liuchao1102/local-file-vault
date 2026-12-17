import Cocoa
import SwiftUI
import Combine

// 支持直接把文件拖到顶部菜单栏图标上自动入库 Vault
final class StatusDropView: NSView {
    var onDropFiles: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        return .copy
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        guard let items = sender.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !items.isEmpty else {
            return false
        }
        onDropFiles?(items)
        return true
    }
}

final class VaultBarAppDelegate: NSObject, NSApplicationDelegate, NSPopoverDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var eventMonitor: Any?
    private var outsideMouseDownPoint: NSPoint?
    private var outsideDidDrag: Bool = false
    private var cancellables = Set<AnyCancellable>()

    private let monitor = SystemMonitor()
    private let clipboard = ClipboardManager()
    private let actions = SystemActions()
    private let cleaner = DiskCleanerManager()
    private let music = MusicPlayerManager()
    private let stickyNotes = StickyNotesManager()
    private let lanShare = LANShareManager()
    private let audioBT = AudioBluetoothManager()
    private let updater = AppUpdaterManager()
    private let vault = VaultBridge()
    private let appLauncher = AppLauncherManager()
    private let uiState = PopoverUIState()

    private var statusMode: StatusDisplayMode = StatusDisplayMode(rawValue: UserDefaults.standard.string(forKey: "VaultBarStatusMode") ?? "cpumem") ?? .cpuMem

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 极低常驻内存策略：纯原生 SwiftUI + AppKit，零大缓存
        URLCache.shared = URLCache(memoryCapacity: 1 * 1024 * 1024, diskCapacity: 0, diskPath: nil)
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()

        monitor.start()
        clipboard.start()
        vault.refresh()

        lanShare.onToast = { [weak self] msg in
            self?.actions.showToast(msg)
        }
        lanShare.onFileReceivedForVault = { [weak self] url in
            self?.vault.importFiles([url]) { _ in }
        }
        lanShare.onTextReceived = { [weak self] text, sender in
            self?.clipboard.copyPlain(text)
            self?.clipboard.insert(content: text, kind: text.hasPrefix("http") ? "url" : "text")
            self?.actions.showToast("已收到「\(sender)」发来的文字并写入剪贴板")
        }
        lanShare.start()

        updater.onToast = { [weak self] msg in
            self?.actions.showToast(msg)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.updater.checkForUpdates(silent: true)
        }

        Publishers.CombineLatest4(monitor.$cpuUsage, monitor.$memPercent, monitor.$netDownBps, actions.$timerTickPulse)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _, _ in
                self?.updateStatusButtonTitle()
            }
            .store(in: &cancellables)

        // 实时同步深浅色外观到 NSPopover 外壳（含顶角箭头）及悬浮便签窗
        actions.$isDarkAppearance
            .receive(on: DispatchQueue.main)
            .sink { [weak self] dark in
                let app = NSAppearance(named: dark ? .darkAqua : .aqua)
                self?.popover.appearance = app
                self?.stickyNotes.applyAppearance(isDark: dark)
            }
            .store(in: &cancellables)

        // 首次安装启动时自动弹出原生权限引导界面，一次性开启全部所需权限
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            PermissionManager.shared.showOnboardingWindowIfNeeded { [weak self] in
                self?.openPopover()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        actions.disableKeepAwake()
        lanShare.stop()
        monitor.stop()
        clipboard.stop()
        VaultWindowController.shared.shutdownOwnedServer()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        VaultWindowController.shared.openVaultWindow()
        return true
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let btn = statusItem.button else { return }

        btn.image = makeMenuBarIcon()
        btn.imagePosition = .imageLeading
        btn.font = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        btn.target = self
        btn.action = #selector(handleStatusClick(_:))
        btn.sendAction(on: [.leftMouseUp, .rightMouseUp])
        btn.toolTip = "Vault Bar · 点击展开系统管家，或直接拖入文件存入 Vault"

        // 挂载透明拖放接收层（支持直接把文件拖到顶部菜单栏图标上）
        let dropOverlay = StatusDropView(frame: btn.bounds)
        dropOverlay.autoresizingMask = [.width, .height]
        dropOverlay.onDropFiles = { [weak self] urls in
            guard let self = self else { return }
            self.vault.importFiles(urls) { msg in
                self.actions.showToast(msg)
                self.flashMenuBarSuccess()
            }
        }
        btn.addSubview(dropOverlay)
        updateStatusButtonTitle()
    }

    private func makeMenuBarIcon() -> NSImage {
        let size = NSSize(width: 17, height: 17)
        let img = NSImage(size: size, flipped: false) { rect in
            let path = NSBezierPath()
            path.move(to: NSPoint(x: 3.2, y: 13.0))
            path.line(to: NSPoint(x: 8.5, y: 3.6))
            path.line(to: NSPoint(x: 13.8, y: 13.0))
            path.lineWidth = 2.0
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            NSColor.labelColor.setStroke()
            path.stroke()

            let dot = NSBezierPath(ovalIn: NSRect(x: 7.3, y: 11.4, width: 2.4, height: 2.4))
            NSColor.labelColor.setFill()
            dot.fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    private func flashMenuBarSuccess() {
        guard let btn = statusItem.button else { return }
        let old = btn.title
        btn.title = " ✓ 已入库"
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            self?.updateStatusButtonTitle()
            if btn.title == " ✓ 已入库" { btn.title = old }
        }
    }

    private func updateStatusButtonTitle() {
        guard let btn = statusItem.button else { return }
        if let badge = actions.activeMenuBarBadge {
            btn.title = " \(badge)"
            return
        }
        switch statusMode {
        case .iconOnly:
            btn.title = ""
        case .cpuMem:
            btn.title = String(format: " %.0f%% · %.0f%%", monitor.cpuUsage, monitor.memPercent)
        case .network:
            btn.title = " ↓\(SystemMonitor.formatSpeed(monitor.netDownBps))"
        }
    }

    private func setupPopover() {
        let size = NSSize(width: 448, height: 676)
        popover = NSPopover()
        popover.contentSize = size
        // 使用 applicationDefined 防止在桌面/Finder 按下拖动文件时弹窗被系统立即收起
        popover.behavior = .applicationDefined
        popover.animates = true
        popover.delegate = self

        let rootView = PopoverView(
            monitor: monitor,
            clipboard: clipboard,
            actions: actions,
            cleaner: cleaner,
            music: music,
            stickyNotes: stickyNotes,
            lanShare: lanShare,
            audioBT: audioBT,
            updater: updater,
            vault: vault,
            appLauncher: appLauncher,
            ui: uiState,
            onClosePopover: { [weak self] in
                self?.closePopover()
            },
            onOpenPopover: { [weak self] in
                self?.openPopover()
            },
            onStatusModeChanged: { [weak self] mode in
                self?.statusMode = mode
                self?.updateStatusButtonTitle()
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
        let hc = NSHostingController(rootView: rootView)
        hc.preferredContentSize = size
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        popover.contentViewController = hc
    }

    @objc private func handleStatusClick(_ sender: Any?) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showQuickContextMenu()
            return
        }
        if popover.isShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        guard let btn = statusItem.button else { return }
        monitor.onPopoverOpened()
        music.onPopoverOpened()
        audioBT.refreshAll()
        actions.refreshStates()
        vault.refresh()

        popover.appearance = NSAppearance(named: actions.isDarkAppearance ? .darkAqua : .aqua)
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: btn.bounds, of: btn, preferredEdge: .minY)
        // 保持浮在 Finder / 桌面之上，确保外部文件拖放至 Vault 投放区时不会被遮挡
        if let popWin = popover.contentViewController?.view.window {
            popWin.level = .floating
        }

        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
        outsideMouseDownPoint = nil
        outsideDidDrag = false

        // 智能区分「外部单击」与「从桌面/Finder 拖动文件」：
        // - 按下鼠标准备拖动文件时不关闭弹窗；
        // - 拖动距离 > 4px 判定为拖拽操作（文件拖入 / 拖移窗口），全程保持弹窗展开；
        // - 仅当在外部纯点击（未拖动）且未命中悬浮便签窗 / 弹窗自身 / 顶栏图标时，松开后自动收起。
        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .leftMouseDragged, .leftMouseUp, .rightMouseDown]) { [weak self] event in
            guard let self = self, self.popover.isShown else { return }
            let screenPt = NSEvent.mouseLocation

            let insideOwnWindow: Bool = {
                if let popWin = self.popover.contentViewController?.view.window, popWin.frame.contains(screenPt) {
                    return true
                }
                if let btnWin = self.statusItem.button?.window, btnWin.frame.contains(screenPt) {
                    return true
                }
                if self.stickyNotes.containsPointInFloatingWindow(screenPt) {
                    return true
                }
                return false
            }()

            switch event.type {
            case .leftMouseDown:
                if insideOwnWindow {
                    self.outsideMouseDownPoint = nil
                    self.outsideDidDrag = false
                } else {
                    self.outsideMouseDownPoint = screenPt
                    self.outsideDidDrag = false
                }
            case .leftMouseDragged:
                if let downPt = self.outsideMouseDownPoint {
                    let dist = hypot(screenPt.x - downPt.x, screenPt.y - downPt.y)
                    if dist > 4.0 {
                        self.outsideDidDrag = true
                    }
                }
            case .leftMouseUp:
                let dist: CGFloat = {
                    guard let downPt = self.outsideMouseDownPoint else { return 0 }
                    return hypot(screenPt.x - downPt.x, screenPt.y - downPt.y)
                }()
                let wasDragging = self.outsideDidDrag || self.uiState.isDropTargeted || dist > 4.0
                let startedOutside = (self.outsideMouseDownPoint != nil)
                self.outsideMouseDownPoint = nil
                self.outsideDidDrag = false
                if startedOutside && !wasDragging && !insideOwnWindow && !self.uiState.isPopoverPinned {
                    self.closePopover()
                }
            case .rightMouseDown:
                if !insideOwnWindow && !self.uiState.isPopoverPinned {
                    self.closePopover()
                }
            default:
                break
            }
        }
    }

    private func closePopover() {
        popover.performClose(nil)
        monitor.onPopoverClosed()
        music.onPopoverClosed()
        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
    }

    func popoverDidClose(_ notification: Notification) {
        monitor.onPopoverClosed()
        music.onPopoverClosed()
        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
    }

    // 右键菜单栏图标快捷菜单
    private func showQuickContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "打开 Vault 文件库", action: #selector(ctxOpenVault), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "截图识字 OCR", action: #selector(ctxOCR), keyEquivalent: "")
        menu.addItem(withTitle: "截屏翻译", action: #selector(ctxScreenTranslate), keyEquivalent: "")
        menu.addItem(withTitle: "截图贴图与标注 (Snipaste)", action: #selector(ctxPinCapture), keyEquivalent: "")
        menu.addItem(withTitle: "滚动长截图", action: #selector(ctxScrollingCapture), keyEquivalent: "")
        menu.addItem(withTitle: "新建桌面悬浮便签", action: #selector(ctxNewStickyNote), keyEquivalent: "")
        menu.addItem(withTitle: "屏幕取色器", action: #selector(ctxColor), keyEquivalent: "")
        menu.addItem(withTitle: actions.desktopHidden ? "恢复显示桌面图标" : "隐藏桌面图标", action: #selector(ctxDesktop), keyEquivalent: "")
        menu.addItem(withTitle: actions.keepAwakeMode == "off" ? "开启防休眠（2小时）" : "关闭防休眠", action: #selector(ctxAwake), keyEquivalent: "")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "检查更新…", action: #selector(ctxCheckUpdate), keyEquivalent: "")
        menu.addItem(withTitle: "权限检查与引导…", action: #selector(ctxPermissions), keyEquivalent: "")
        menu.addItem(withTitle: "退出 Vault Bar", action: #selector(ctxQuit), keyEquivalent: "q")

        statusItem.menu = menu
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    @objc private func ctxOpenVault() { vault.openVaultApp() }
    @objc private func ctxOCR() { actions.captureAndOCR(onClosePopover: {}, clipboard: clipboard) }
    @objc private func ctxScreenTranslate() {
        actions.captureAndTranslate(
            onClosePopover: { [weak self] in self?.closePopover() },
            onReopenTranslator: { [weak self] in
                guard let self = self else { return }
                self.uiState.selectedTab = .overview
                self.uiState.showTranslatorModal = true
                self.openPopover()
            }
        )
    }
    @objc private func ctxPinCapture() {
        PinCaptureManager.shared.startCaptureAndPin(onClosePopover: { [weak self] in self?.closePopover() }, vault: vault, actions: actions)
    }
    @objc private func ctxScrollingCapture() {
        ScrollingCaptureManager.shared.start(onClosePopover: { [weak self] in self?.closePopover() }, vault: vault, actions: actions)
    }
    @objc private func ctxCheckUpdate() {
        updater.checkForUpdates(silent: false)
    }
    @objc private func ctxNewStickyNote() {
        let item = stickyNotes.createNote(colorKey: "amber")
        stickyNotes.openFloatingWindow(id: item.id)
    }
    @objc private func ctxColor() { actions.pickScreenColor(onClosePopover: {}, clipboard: clipboard) }
    @objc private func ctxDesktop() { actions.toggleDesktopIcons() }
    @objc private func ctxAwake() { actions.setKeepAwake(mode: actions.keepAwakeMode == "off" ? "2h" : "off") }
    @objc private func ctxPermissions() {
        closePopover()
        PermissionManager.shared.presentOnboardingWindow { [weak self] in
            self?.openPopover()
        }
    }
    @objc private func ctxQuit() { NSApp.terminate(nil) }
}

let app = NSApplication.shared
let delegate = VaultBarAppDelegate()
app.delegate = delegate
app.run()
