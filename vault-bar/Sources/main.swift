import Cocoa
import SwiftUI
import Combine
import QuartzCore
import Darwin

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

/// 经典菜单栏模式与刘海屏模式 100% 同源的无边框透明圆角外壳（26pt 连续圆角 + 镜面细边框）
private struct MenuBarFloatingDrawerShell<Content: View>: View {
    @ObservedObject var actions: SystemActions
    @ObservedObject var prefs: AppPreferencesManager = .shared
    let content: () -> Content

    var body: some View {
        let cornerR = prefs.uiTheme.cardCornerRadius + 2
        let shape = RoundedRectangle(cornerRadius: cornerR, style: .continuous)
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .clipShape(shape)
            .overlay(
                shape
                    .stroke(
                        LinearGradient(
                            colors: actions.isDarkAppearance
                                ? [Color.white.opacity(0.24), Color.white.opacity(0.05)]
                                : [Color(red: 0.10, green: 0.15, blue: 0.24).opacity(0.22), Color(red: 0.10, green: 0.15, blue: 0.24).opacity(0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: actions.isDarkAppearance ? 0.85 : 1.0
                    )
                    .allowsHitTesting(false)
            )
    }
}

final class VaultBarAppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var menuBarPanel: DynamicNotchPanel?
    private var isMenuBarPanelShown: Bool = false
    private var eventMonitor: Any?
    private var outsideMouseDownPoint: NSPoint?
    private var outsideDidDrag: Bool = false
    private var cancellables = Set<AnyCancellable>()

    private let monitor = SystemMonitor()
    private let clipboard = ClipboardManager()
    private let actions = SystemActions()
    private let cleaner = DiskCleanerManager()
    private let uninstaller = AppUninstallerManager()
    private let sysData = SystemDataAnalyzer()
    private let music = MusicPlayerManager()
    private let stickyNotes = StickyNotesManager()
    private let lanShare = LANShareManager()
    private let audioBT = AudioBluetoothManager()
    private let updater = AppUpdaterManager()
    private let vault = VaultBridge()
    private let appLauncher = AppLauncherManager()
    private let aiToken = AITokenUsageManager()
    private let notch = DynamicNotchManager()
    private let widgets = DesktopWidgetManager()
    private let uiState = PopoverUIState()

    private var statusMode: StatusDisplayMode = StatusDisplayMode(rawValue: UserDefaults.standard.string(forKey: "VaultBarStatusMode") ?? "cpumem") ?? .cpuMem
    private var popoverResizeTimer: Timer?
    private var popoverTargetHeight: CGFloat = 666
    private var idleReclaimWork: DispatchWorkItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // 极低常驻内存策略：纯原生 SwiftUI + AppKit，零大缓存
        URLCache.shared = URLCache(memoryCapacity: 1 * 1024 * 1024, diskCapacity: 0, diskPath: nil)
        NSApp.setActivationPolicy(.accessory)

        setupStatusItem()
        setupPopover()
        setupDynamicNotch()
        notch.isPinnedProvider = { [weak self] in
            self?.uiState.isPopoverPinned ?? false
        }
        setupDesktopWidgets()
        setupSettingsWindow()

        monitor.start()
        clipboard.start()
        vault.refresh()
        aiToken.refreshNow()

        VaultWindowController.shared.onWindowClosed = { [weak self] in
            self?.vault.refresh()
        }

        lanShare.onToast = { [weak self] msg in
            self?.actions.showToast(msg)
            self?.notch.showTransientHUD(icon: "paperplane.fill", title: "局域网快传", detail: msg, tintHex: "#40E685", duration: 2.2)
        }
        lanShare.onFileReceivedForVault = { [weak self] url in
            self?.vault.importFiles([url]) { _ in }
        }
        lanShare.onTextReceived = { [weak self] text, sender in
            self?.clipboard.copyPlain(text)
            self?.clipboard.insert(content: text, kind: text.hasPrefix("http") ? "url" : "text")
            self?.actions.showToast("已收到「\(sender)」发来的文字并写入剪贴板")
            self?.notch.showTransientHUD(icon: "doc.on.clipboard.fill", title: "收到文字", detail: sender, tintHex: "#38BDF8", duration: 2.2)
        }
        // 按需启动局域网互传：全新安装默认关闭，避免冷启动触发 macOS「查找本地网络设备」权限弹窗
        if lanShare.isEnabled {
            lanShare.start()
        }

        updater.onToast = { [weak self] msg in
            self?.actions.showToast(msg)
        }
        uninstaller.onToast = { [weak self] msg in
            self?.actions.showToast(msg)
        }
        uninstaller.onInspectFromSmartDelete = { [weak self] trashedURL in
            guard let self = self else { return }
            self.uiState.selectedTab = .cleaner
            self.uiState.cleanerSubTab = "uninstall"
            self.uninstaller.inspectApp(at: trashedURL)
            self.openPopover()
        }
        sysData.onToast = { [weak self] msg in
            self?.actions.showToast(msg)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.updater.checkForUpdates(silent: true)
        }
        // 启动 12 秒后立即执行一次冷启动堆页归还，并开启 5 分钟低功耗定期内存保洁 + 息屏保洁
        DispatchQueue.main.asyncAfter(deadline: .now() + 12.0) { [weak self] in
            self?.scheduleIdleMemoryReclaim(delay: 0.2)
        }
        let hygieneTimer = Timer.scheduledTimer(withTimeInterval: 300.0, repeats: true) { [weak self] _ in
            self?.performIdleMemoryReclaimIfInactive()
        }
        hygieneTimer.tolerance = 60.0
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.screensDidSleepNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.performIdleMemoryReclaimIfInactive()
        }

        Publishers.CombineLatest4(monitor.$cpuUsage, monitor.$memPercent, monitor.$netDownBps, actions.$timerTickPulse)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _, _, _, _ in
                self?.updateStatusButtonTitle()
            }
            .store(in: &cancellables)

        actions.defaultClipboard = clipboard
        actions.onOpenTranslatorRequested = { [weak self] in
            guard let self = self else { return }
            self.actions.presentQuickTranslatorPanel(clipboard: self.clipboard)
        }

        // 启动最高优先级全局快捷键引擎（CGEventTap Head-Insert 优先于其他所有软件，未授权时自动降级 Carbon）
        GlobalShortcutManager.shared.configure { [weak self] act in
            guard let self = self else { return }
            switch act {
            case .ocr:
                self.actions.captureAndOCR(onClosePopover: { [weak self] in self?.closePopover() }, clipboard: self.clipboard)
            case .quickTranslate:
                self.actions.presentQuickTranslatorPanel(clipboard: self.clipboard)
            case .screenTranslate:
                self.closePopover()
                self.actions.captureAndTranslateFloating(clipboard: self.clipboard)
            case .scrollingCapture:
                ScrollingCaptureManager.shared.start(onClosePopover: { [weak self] in self?.closePopover() }, vault: self.vault, actions: self.actions, initialMode: .scroll)
            case .videoRecord:
                ScrollingCaptureManager.shared.startVideoRecording(onClosePopover: { [weak self] in self?.closePopover() }, vault: self.vault, actions: self.actions)
            case .pinCapture:
                PinCaptureManager.shared.startCaptureAndPin(onClosePopover: { [weak self] in self?.closePopover() }, vault: self.vault, actions: self.actions)
            case .arrangeWidgets:
                self.widgets.arrangeAllCleanly()
                self.actions.showToast("已整齐排列桌面小组件")
            }
        }

        // 实时同步深浅色外观到全局偏好、NSPopover 外壳、独立翻译/OCR 浮窗及悬浮便签窗
        AppPreferencesManager.shared.isDarkAppearance = actions.isDarkAppearance
        actions.$isDarkAppearance
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] dark in
                AppPreferencesManager.shared.isDarkAppearance = dark
                ObsidianPillowCache.shared.clear()
                let app = NSAppearance(named: dark ? .darkAqua : .aqua)
                self?.menuBarPanel?.appearance = app
                self?.stickyNotes.applyAppearance(isDark: dark)
                self?.widgets.applyAppearance(isDark: dark)
                self?.actions.applyFloatingPanelsAppearance(isDark: dark)
                SettingsWindowController.shared.applyAppearance(isDark: dark)
            }
            .store(in: &cancellables)

        // 首次安装启动时弹出轻量 2 步场景化欢迎引导（零权限弹窗轰炸，系统权限延后到实际点击对应功能时按需申请）
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
            guard let self = self else { return }
            WelcomeOnboardingController.shared.showIfNeeded(
                notch: self.notch,
                onOpenPermissions: { [weak self] in
                    PermissionManager.shared.presentOnboardingWindow {
                        self?.openPopover()
                    }
                },
                onFinished: { [weak self] in
                    self?.openPopover()
                }
            )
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
        let initLen: CGFloat = (statusMode == .iconOnly) ? 28 : 102
        statusItem = NSStatusBar.system.statusItem(withLength: initLen)
        guard let btn = statusItem.button else { return }

        btn.image = makeMenuBarIcon()
        btn.imagePosition = .imageLeading
        btn.alignment = .center
        btn.font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .medium)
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
        let size = NSSize(width: 16, height: 16)
        let img = NSImage(size: size, flipped: false) { _ in
            // 圆角方徽底板 + 镂空粗圆体 V（isTemplate = true，浅色菜单栏呈黑底白 V，深色菜单栏呈白底黑 V，与弹窗头部徽章 100% 同源）
            let badgeRect = NSRect(x: 0.75, y: 0.75, width: 14.5, height: 14.5)
            let squircle = NSBezierPath(roundedRect: badgeRect, xRadius: 4.1, yRadius: 4.1)
            NSColor.black.setFill()
            squircle.fill()

            if let cg = NSGraphicsContext.current?.cgContext {
                cg.saveGState()
                cg.setBlendMode(.clear)
                let vPath = NSBezierPath()
                vPath.move(to: NSPoint(x: 5.05, y: 11.35))
                vPath.line(to: NSPoint(x: 8.0, y: 4.75))
                vPath.line(to: NSPoint(x: 10.95, y: 11.35))
                vPath.lineWidth = 2.4
                vPath.lineCapStyle = .round
                vPath.lineJoinStyle = .round
                NSColor.black.setStroke()
                vPath.stroke()
                cg.restoreGState()
            }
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
        if notch.presentationMode == .notch {
            // 灵动刘海屏模式下：顶部菜单栏仅保留极简 V 图标入口，不重复显示系统数字
            if abs(statusItem.length - 28) > 0.5 { statusItem.length = 28 }
            btn.title = ""
            return
        }
        if let badge = actions.activeMenuBarBadge {
            if abs(statusItem.length - 102) > 0.5 { statusItem.length = 102 }
            btn.title = " \(badge)"
            return
        }
        switch statusMode {
        case .iconOnly:
            if abs(statusItem.length - 28) > 0.5 { statusItem.length = 28 }
            btn.title = ""
        case .cpuMem:
            if abs(statusItem.length - 102) > 0.5 { statusItem.length = 102 }
            btn.title = String(format: " %.0f%% · %.0f%%", monitor.cpuUsage, monitor.memPercent)
        case .network:
            if abs(statusItem.length - 102) > 0.5 { statusItem.length = 102 }
            btn.title = " ↓\(SystemMonitor.formatSpeed(monitor.netDownBps))"
        }
    }

    private func makePopoverContentView() -> PopoverView {
        PopoverView(
            monitor: monitor,
            clipboard: clipboard,
            actions: actions,
            cleaner: cleaner,
            uninstaller: uninstaller,
            sysData: sysData,
            music: music,
            stickyNotes: stickyNotes,
            lanShare: lanShare,
            audioBT: audioBT,
            updater: updater,
            vault: vault,
            appLauncher: appLauncher,
            aiToken: aiToken,
            notch: notch,
            widgets: widgets,
            ui: uiState,
            onClosePopover: { [weak self] in
                guard let self = self else { return }
                if self.notch.presentationMode == .notch {
                    self.notch.collapse(animated: true)
                } else {
                    self.closePopover()
                }
            },
            onOpenPopover: { [weak self] in
                guard let self = self else { return }
                if self.notch.presentationMode == .notch {
                    self.notch.expand()
                } else {
                    self.openPopover()
                }
            },
            onOpenSettings: { [weak self] sec in
                self?.openSettingsWindow(section: sec)
            },
            onStatusModeChanged: { [weak self] mode in
                self?.statusMode = mode
                self?.updateStatusButtonTitle()
            },
            onPreferredHeightChanged: { [weak self] targetHeight in
                guard let self = self else { return }
                if self.notch.presentationMode == .notch {
                    self.notch.updateExpandedHeight(targetHeight)
                } else {
                    self.animatePopoverHeight(to: targetHeight)
                }
            },
            onQuit: {
                NSApp.terminate(nil)
            }
        )
    }

    private func setupPopover() {
        // 经典菜单栏模式改用与灵动刘海屏 100% 同源的透明无边框 DynamicNotchPanel，按需延迟创建，未打开时 0 视图树内存占用
    }

    private func computeMenuBarPanelFrame(height: CGFloat) -> NSRect {
        let w: CGFloat = 448
        let h = max(340, min(842, ceil(height)))
        if let btn = statusItem.button, let btnWin = btn.window {
            let btnScreenRect = btnWin.convertToScreen(btn.convert(btn.bounds, to: nil))
            let screen = NSScreen.screens.first(where: { $0.frame.intersects(btnScreenRect) })
                ?? NSScreen.main
                ?? NSScreen.screens.first
            let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let rawX = btnScreenRect.midX - w * 0.5
            let x = round(min(max(rawX, vf.minX + 10), vf.maxX - w - 10))
            let topY = min(btnScreenRect.minY - 6, vf.maxY - 4)
            let y = round(max(vf.minY + 10, topY - h))
            return NSRect(x: x, y: y, width: w, height: h)
        }
        let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSRect(x: round(vf.maxX - w - 16), y: round(vf.maxY - h - 8), width: w, height: h)
    }

    private func ensurePopoverContentMounted() {
        if menuBarPanel != nil { return }
        let frame = computeMenuBarPanelFrame(height: popoverTargetHeight)
        let dp = DynamicNotchPanel(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        dp.isFloatingPanel = true
        dp.hidesOnDeactivate = false
        dp.isOpaque = false
        dp.backgroundColor = .clear
        dp.hasShadow = true
        dp.level = .floating
        dp.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        dp.allowKeyFocus = true
        dp.isMovable = false

        let shell = MenuBarFloatingDrawerShell(actions: actions) {
            self.makePopoverContentView()
        }
        let hc = NSHostingController(rootView: shell)
        hc.preferredContentSize = frame.size
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        hc.view.wantsLayer = true
        hc.view.layer?.backgroundColor = NSColor.clear.cgColor
        hc.view.autoresizingMask = [.width, .height]
        hc.view.frame = NSRect(origin: .zero, size: frame.size)
        dp.contentViewController = hc
        dp.setFrame(frame, display: true)
        menuBarPanel = dp
    }

    private func setupDynamicNotch() {
        notch.onModeChanged = { [weak self] mode in
            guard let self = self else { return }
            if mode == .notch {
                if self.isMenuBarPanelShown { self.closePopover() }
            }
            self.syncBackgroundPolling()
            self.updateStatusButtonTitle()
        }
        notch.onDisplaySlotsChanged = { [weak self] in
            self?.syncBackgroundPolling()
        }
        notch.onExpandStateChanged = { [weak self] expanded in
            guard let self = self else { return }
            if expanded {
                self.cancelIdleMemoryReclaim()
                // 先执行零开销状态对齐，将后台子进程刷新延后 0.24s 到展开弹簧结束后执行，确保展开动画满帧 0 卡顿！
                self.actions.setPanelVisible(true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.24) { [weak self] in
                    guard let self = self, self.notch.isExpanded else { return }
                    self.monitor.onPopoverOpened()
                    self.music.onPopoverOpened()
                    self.audioBT.refreshAll()
                    self.actions.refreshStates()
                    self.vault.refresh()
                }
            } else {
                self.monitor.onPopoverClosed()
                self.music.onPopoverClosed()
                self.actions.setPanelVisible(false)
                self.scheduleIdleMemoryReclaim()
            }
        }
        notch.configure(
            rootViewFactory: { [weak self] scrKey in
                guard let self = self else { return AnyView(EmptyView()) }
                return AnyView(
                    DynamicNotchRootView(
                        screenKey: scrKey,
                        notch: self.notch,
                        monitor: self.monitor,
                        music: self.music,
                        lanShare: self.lanShare,
                        audioBT: self.audioBT,
                        aiToken: self.aiToken,
                        actions: self.actions,
                        vault: self.vault,
                        onOpenSettings: { [weak self] sec in
                            self?.openSettingsWindow(section: sec)
                        }
                    )
                )
            },
            drawerViewFactory: { [weak self] in
                guard let self = self else { return AnyView(EmptyView()) }
                return AnyView(
                    DynamicNotchDrawerView(notch: self.notch, actions: self.actions) {
                        self.makePopoverContentView()
                    }
                )
            },
            sizeAdjustViewFactory: { [weak self] in
                guard let self = self else { return AnyView(EmptyView()) }
                return AnyView(
                    NotchSizeAdjustPopoverView(notch: self.notch, aiToken: self.aiToken) { [weak self] in
                        self?.notch.dismissSizeAdjustPanel()
                    }
                )
            }
        )
        if notch.presentationMode == .notch {
            syncBackgroundPolling()
            updateStatusButtonTitle()
        }
    }

    private func setupDesktopWidgets() {
        widgets.onActiveWidgetsChanged = { [weak self] active in
            guard let self = self else { return }
            self.syncBackgroundPolling()
            let hasControl = active.contains(.sliders) || active.contains(.quickSwitches)
            self.actions.setControlWidgetsActive(hasControl)
            if hasControl || active.contains(.music) {
                self.audioBT.refreshAll()
            }
            if hasControl {
                self.actions.refreshPairedBluetoothDevices(batteryDevices: self.audioBT.bluetoothDevices)
                self.actions.scanWiFiNetworks()
            }
            if active.contains(.cleaner) && self.cleaner.lastScanAt == nil {
                self.cleaner.scanCaches()
            }
        }
        widgets.configure(
            viewFactory: { [weak self] kind in
                guard let self = self else { return AnyView(EmptyView()) }
                return AnyView(
                    DesktopWidgetCardView(
                        kind: kind,
                        widgetManager: self.widgets,
                        monitor: self.monitor,
                        music: self.music,
                        actions: self.actions,
                        cleaner: self.cleaner,
                        audioBT: self.audioBT,
                        clipboard: self.clipboard,
                        vault: self.vault,
                        lanShare: self.lanShare,
                        appLauncher: self.appLauncher,
                        aiToken: self.aiToken,
                        onOpenMainPanel: { [weak self] in
                            self?.openPopover()
                        },
                        onOpenTranslator: { [weak self] in
                            guard let self = self else { return }
                            // 直接弹出独立悬浮快捷翻译窗，绝不展开菜单栏或灵动岛
                            self.actions.presentQuickTranslatorPanel(clipboard: self.clipboard)
                        },
                        onOpenWidgetCenter: { [weak self] in
                            // 直接打开独立偏好设置 -> 桌面小组件，绝不展开菜单栏或灵动岛
                            self?.openSettingsWindow(section: .widgets)
                        },
                        onOpenNotchConfig: { [weak self] in
                            // 直接打开独立偏好设置 -> AI 额度配置，绝不展开菜单栏或灵动岛
                            self?.openSettingsWindow(section: .aiAndAbout)
                        },
                        onOpenSettings: { [weak self] sec in
                            self?.openSettingsWindow(section: sec)
                        }
                    )
                )
            },
            connectivityFlyoutFactory: { [weak self] flyoutKind, uiState, onRequestKeyFocus, onDismiss in
                guard let self = self else { return AnyView(EmptyView()) }
                // 弹出浮窗时即时刷新对应硬件数据，绝不打开主软件面板
                switch flyoutKind {
                case .wifi:
                    self.actions.syncFinderPrefsQuick()
                    self.actions.scanWiFiNetworks()
                case .bluetooth:
                    self.actions.syncFinderPrefsQuick()
                    self.audioBT.refreshAll()
                    self.actions.refreshPairedBluetoothDevices(batteryDevices: self.audioBT.bluetoothDevices)
                case .airDrop:
                    self.actions.syncFinderPrefsQuick()
                }
                return AnyView(
                    AppleConnectivityPanelView(
                        kind: flyoutKind,
                        actions: self.actions,
                        audioBT: self.audioBT,
                        uiState: uiState,
                        showBackdropShell: true,
                        onRequestKeyFocus: onRequestKeyFocus,
                        onDismiss: onDismiss
                    )
                )
            }
        )
        widgets.applyAppearance(isDark: actions.isDarkAppearance)
        AppPreferencesManager.shared.onWidgetOpacityChanged = { [weak self] op in
            self?.widgets.applyGlobalOpacity(op)
        }
    }

    private func setupSettingsWindow() {
        SettingsWindowController.shared.configure { [weak self] nav in
            guard let self = self else { return AnyView(EmptyView()) }
            return AnyView(
                VaultBarSettingsView(
                    nav: nav,
                    prefs: AppPreferencesManager.shared,
                    actions: self.actions,
                    music: self.music,
                    notch: self.notch,
                    widgets: self.widgets,
                    aiToken: self.aiToken,
                    updater: self.updater,
                    uiState: self.uiState,
                    onStatusModeChanged: { [weak self] mode in
                        self?.statusMode = mode
                        self?.updateStatusButtonTitle()
                    },
                    onOpenPermissions: { [weak self] in
                        guard let self = self else { return }
                        PermissionManager.shared.presentOnboardingWindow { [weak self] in
                            self?.openPopover()
                        }
                    }
                )
            )
        }
    }

    private func openSettingsWindow(section: SettingsSection? = nil) {
        if notch.presentationMode == .notch {
            notch.collapse(animated: true)
        } else {
            closePopover()
        }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            SettingsWindowController.shared.open(section: section, isDark: self.actions.isDarkAppearance)
        }
    }

    /// 仅当灵动岛或对应桌面小组件实际需要时才开启极低功耗后台检测，关闭即停零开销
    private func syncBackgroundPolling() {
        let needMusicBg = (notch.presentationMode == .notch) || widgets.isActive(.music)
        music.setNotchBackgroundPolling(needMusicBg)
        let needAIBg = (notch.presentationMode == .notch && (notch.leftSlot == .aiToken || notch.rightSlot == .aiToken))
            || widgets.isActive(.aiToken)
        aiToken.setActivePolling(needAIBg)
    }

    /// 面板收起闲置后自动释放 7 标签 SwiftUI 视图树与临时缓存，并归还空闲堆内存页给系统
    private func scheduleIdleMemoryReclaim(delay: TimeInterval = 18.0) {
        idleReclaimWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.performIdleMemoryReclaimIfInactive()
        }
        idleReclaimWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func performIdleMemoryReclaimIfInactive() {
        if self.isMenuBarPanelShown || self.notch.isExpanded { return }
        // 卸载闲置的经典菜单栏 7 标签 SwiftUI 视图树（节省 15~25MB AttributeGraph 内存，再次点击 <20ms 秒级重建）
        if !self.isMenuBarPanelShown, let dp = self.menuBarPanel {
            dp.orderOut(nil)
            dp.contentViewController = nil
            self.menuBarPanel = nil
        }
        self.cleaner.reclaimMemory()
        self.uninstaller.reclaimIdleMemory()
        self.sysData.reclaimIdleMemory()
        self.monitor.reclaimIdleMemory()
        self.appLauncher.reclaimMemory()
        if !self.widgets.isActive(.clipboard) {
            self.clipboard.reclaimMemory()
        }
        self.music.reclaimIdleMemory()
        self.actions.reclaimIdleMemory()
        self.notch.reclaimIdleDrawerPanel()
        URLCache.shared.removeAllCachedResponses()
        malloc_zone_pressure_relief(nil, 0)
    }

    private func cancelIdleMemoryReclaim() {
        idleReclaimWork?.cancel()
        idleReclaimWork = nil
    }

    /// 60fps 顶部锚定平滑伸缩高度：彻底规避高度变化时窗口顶部跳动（仅底部丝滑过渡，与刘海屏展开面板 100% 一致）
    private func animatePopoverHeight(to rawTarget: CGFloat) {
        let targetH = max(340, min(842, ceil(rawTarget)))
        let currentH = menuBarPanel?.frame.height ?? popoverTargetHeight
        if abs(targetH - popoverTargetHeight) < 0.8 && abs(targetH - currentH) < 0.8 {
            return
        }
        popoverTargetHeight = targetH
        popoverResizeTimer?.invalidate()
        popoverResizeTimer = nil

        guard isMenuBarPanelShown, let dp = menuBarPanel else {
            if let dp = menuBarPanel {
                let f = computeMenuBarPanelFrame(height: targetH)
                dp.contentViewController?.preferredContentSize = f.size
                dp.setFrame(f, display: true)
            }
            return
        }

        let startFrame = dp.frame
        let fixedTopY = startFrame.maxY
        let startH = startFrame.height
        let delta = targetH - startH
        if abs(delta) < 1.0 {
            let f = NSRect(x: startFrame.origin.x, y: round(fixedTopY - targetH), width: startFrame.width, height: targetH)
            dp.contentViewController?.preferredContentSize = f.size
            dp.setFrame(f, display: true)
            dp.invalidateShadow()
            return
        }

        let startT = CFAbsoluteTimeGetCurrent()
        let duration: Double = 0.20

        let timer = Timer.scheduledTimer(withTimeInterval: 1.0 / 60.0, repeats: true) { [weak self] t in
            guard let self = self, let panel = self.menuBarPanel, self.isMenuBarPanelShown else {
                t.invalidate()
                return
            }
            let p = min(1.0, (CFAbsoluteTimeGetCurrent() - startT) / duration)
            let eased = 1.0 - pow(1.0 - p, 3.0)
            let h = round(startH + delta * CGFloat(eased))
            let f = NSRect(x: startFrame.origin.x, y: round(fixedTopY - h), width: startFrame.width, height: h)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            panel.contentViewController?.preferredContentSize = f.size
            panel.setFrame(f, display: true)
            panel.invalidateShadow()
            CATransaction.commit()
            if p >= 1.0 {
                t.invalidate()
                self.popoverResizeTimer = nil
            }
        }
        popoverResizeTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func handleStatusClick(_ sender: Any?) {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp {
            showQuickContextMenu()
            return
        }
        if notch.presentationMode == .notch {
            notch.toggleExpand()
            return
        }
        if isMenuBarPanelShown {
            closePopover()
        } else {
            openPopover()
        }
    }

    private func openPopover() {
        if notch.presentationMode == .notch {
            notch.expand()
            return
        }
        guard statusItem.button != nil else { return }
        cancelIdleMemoryReclaim()
        ensurePopoverContentMounted()
        guard let dp = menuBarPanel else { return }

        monitor.onPopoverOpened()
        music.onPopoverOpened()
        audioBT.refreshAll()
        actions.refreshStates()
        actions.setPanelVisible(true)
        vault.refresh()

        let frame = computeMenuBarPanelFrame(height: popoverTargetHeight)
        dp.appearance = NSAppearance(named: actions.isDarkAppearance ? .darkAqua : .aqua)
        dp.allowKeyFocus = true
        dp.ignoresMouseEvents = false
        dp.contentViewController?.preferredContentSize = frame.size
        dp.setFrame(frame, display: true)
        dp.alphaValue = 0.0
        NSApp.activate(ignoringOtherApps: true)
        dp.makeKeyAndOrderFront(nil)
        dp.invalidateShadow()
        isMenuBarPanelShown = true

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.16
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            dp.animator().alphaValue = 1.0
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
            guard let self = self, self.isMenuBarPanelShown else { return }
            let screenPt = NSEvent.mouseLocation

            let insideOwnWindow: Bool = {
                if let popWin = self.menuBarPanel, popWin.frame.contains(screenPt) {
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
        popoverResizeTimer?.invalidate()
        popoverResizeTimer = nil
        isMenuBarPanelShown = false
        if let dp = menuBarPanel {
            dp.allowKeyFocus = false
            dp.ignoresMouseEvents = true
            dp.orderOut(nil)
        }
        monitor.onPopoverClosed()
        music.onPopoverClosed()
        actions.setPanelVisible(false)
        if let m = eventMonitor {
            NSEvent.removeMonitor(m)
            eventMonitor = nil
        }
        scheduleIdleMemoryReclaim()
    }

    // 右键菜单栏图标快捷菜单
    private func showQuickContextMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "偏好设置（主题 / 功能 / 样式）…", action: #selector(ctxOpenSettings), keyEquivalent: ",")
        menu.addItem(NSMenuItem.separator())
        menu.addItem(withTitle: "打开 Vault 文件库", action: #selector(ctxOpenVault), keyEquivalent: "")
        menu.addItem(withTitle: "管理桌面小组件…", action: #selector(ctxOpenWidgetCenter), keyEquivalent: "")
        menu.addItem(withTitle: notch.presentationMode == .notch ? "切回经典菜单栏形态" : "切换为灵动刘海屏形态", action: #selector(ctxTogglePresentationMode), keyEquivalent: "")
        if notch.presentationMode == .notch {
            menu.addItem(withTitle: "调节灵动岛长度与宽度…", action: #selector(ctxAdjustNotchSize), keyEquivalent: "")
        }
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

    @objc private func ctxOpenSettings() { openSettingsWindow(section: nil) }
    @objc private func ctxOpenVault() { vault.openVaultApp() }
    @objc private func ctxOpenWidgetCenter() {
        uiState.selectedTab = .overview
        uiState.showTranslatorModal = false
        uiState.showStickyNotesModal = false
        uiState.showDesktopWidgetsModal = true
        openPopover()
    }
    @objc private func ctxTogglePresentationMode() { notch.togglePresentationMode() }
    @objc private func ctxAdjustNotchSize() { notch.openSizeAdjustPanel() }
    @objc private func ctxOCR() { actions.captureAndOCR(onClosePopover: {}, clipboard: clipboard) }
    @objc private func ctxScreenTranslate() {
        closePopover()
        actions.captureAndTranslateFloating(clipboard: clipboard)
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
