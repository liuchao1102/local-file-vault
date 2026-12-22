import Cocoa
import WebKit
import Darwin

final class FramelessVaultWindow: NSWindow {
    override func layoutIfNeeded() {
        super.layoutIfNeeded()
        positionTrafficLights()
    }

    func positionTrafficLights() {
        guard !styleMask.contains(.fullScreen) else { return }
        let buttons: [NSWindow.ButtonType] = [.closeButton, .miniaturizeButton, .zoomButton]
        let startX: CGFloat = 16
        let spacing: CGFloat = 20
        let topOffset: CGFloat = 14

        for (index, type) in buttons.enumerated() {
            guard let btn = standardWindowButton(type), let superview = btn.superview else { continue }
            var frame = btn.frame
            frame.origin.x = startX + CGFloat(index) * spacing
            if superview.isFlipped {
                frame.origin.y = topOffset
            } else {
                frame.origin.y = superview.bounds.height - topOffset - frame.height
            }
            btn.setFrameOrigin(frame.origin)
        }
    }
}

final class VaultWindowController: NSObject, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler, NSToolbarDelegate {
    static let shared = VaultWindowController()

    private var window: FramelessVaultWindow?
    private var webView: WKWebView?
    private var mainBackdropView: NSVisualEffectView?
    private var unifiedToolbar: NSToolbar?
    private var previewWindow: FramelessVaultWindow?
    private var previewWebView: WKWebView?
    private var previewBackdropView: NSVisualEffectView?
    private var previewToolbar: NSToolbar?
    private var serverProcess: Process?
    private var serverOwnedByApp = false
    private var mainMenuInstalled = false
    var onWindowClosed: (() -> Void)?

    var isWindowOpen: Bool {
        if Thread.isMainThread { return window != nil || previewWindow != nil }
        return DispatchQueue.main.sync { window != nil || previewWindow != nil }
    }

    private let baseURLString = "http://127.0.0.1:7788"
    private let launchURLString = "http://127.0.0.1:7788/?app=1"

    func openVaultWindow() {
        DispatchQueue.main.async {
            // 临时切换为常规窗口模式以完整支持 Cmd+C/V/W/全屏 与原生菜单栏；关闭主窗口后自动回归纯顶栏极低内存模式
            NSApp.setActivationPolicy(.regular)
            self.installMainMenuIfNeeded()

            if let win = self.window {
                win.makeKeyAndOrderFront(nil)
                win.positionTrafficLights()
                NSApp.activate(ignoringOtherApps: true)
                return
            }

            self.createAndShowWindow()
            self.bootServerAndLoad()
        }
    }

    /// 独立弹出 Vault 单文件预览/编辑页（不打开 3D Vault 主界面；复用窗口 0ms 切换文件，关闭即释放 WebContent 与本地服务）
    func openStandalonePreview(itemId: String, title: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            NSApp.setActivationPolicy(.regular)
            self.installMainMenuIfNeeded()

            let encodedId = itemId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? itemId
            let targetURLStr = "\(self.baseURLString)/?app=1&standalonePreview=\(encodedId)"

            if let pWin = self.previewWindow, let pWv = self.previewWebView {
                pWin.makeKeyAndOrderFront(nil)
                pWin.positionTrafficLights()
                NSApp.activate(ignoringOtherApps: true)
                let escaped = itemId
                    .replacingOccurrences(of: "\\", with: "\\\\")
                    .replacingOccurrences(of: "'", with: "\\'")
                pWv.evaluateJavaScript("if (typeof window.vaultOpenStandalonePreview === 'function') { window.vaultOpenStandalonePreview('\(escaped)'); true; } else { false; }") { ok, err in
                    if err != nil || (ok as? Bool) != true, let url = URL(string: targetURLStr) {
                        DispatchQueue.main.async {
                            pWv.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
                        }
                    }
                }
                return
            }

            self.createAndShowStandalonePreviewWindow()
            self.ensureServerRunning { [weak self] ok in
                DispatchQueue.main.async {
                    guard let self = self, let pWv = self.previewWebView else { return }
                    if ok, let url = URL(string: targetURLStr) {
                        pWv.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
                    } else {
                        pWv.loadHTMLString("<html><body style='background:#0b0d12;color:#f5f5f7;font-family:-apple-system;display:flex;align-items:center;justify-content:center;height:100vh'>无法启动本地 Vault 预览服务，请检查端口 7788。</body></html>", baseURL: nil)
                    }
                }
            }
        }
    }

    private func createAndShowStandalonePreviewWindow() {
        let screenFrame = activeScreen()?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = round(min(1040, max(820, screenFrame.width * 0.66)))
        let height = round(min(740, max(560, screenFrame.height * 0.72)))
        let frame = NSRect(
            x: round(screenFrame.origin.x + (screenFrame.width - width) / 2.0),
            y: round(screenFrame.origin.y + (screenFrame.height - height) / 2.0),
            width: width,
            height: height
        )

        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        let win = FramelessVaultWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        win.title = ""
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.minSize = NSSize(width: 680, height: 480)
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: .darkAqua)
        win.collectionBehavior = [.fullScreenPrimary]

        let tb = NSToolbar(identifier: "VaultStandalonePreviewToolbar")
        tb.delegate = self
        tb.displayMode = .iconOnly
        win.toolbar = tb
        win.toolbarStyle = .unified
        previewToolbar = tb

        let userContent = WKUserContentController()
        userContent.add(self, name: "vaultWindow")
        let bootScript = WKUserScript(
            source: "document.documentElement.classList.add('mac-app', 'vault-standalone-preview');",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        userContent.addUserScript(bootScript)

        let config = WKWebViewConfiguration()
        config.userContentController = userContent
        let debugEnabled = ProcessInfo.processInfo.environment["VAULT_DEBUG"] == "1"
        config.preferences.setValue(debugEnabled, forKey: "developerExtrasEnabled")
        config.websiteDataStore = .default()

        guard let contentView = win.contentView else { return }
        let bgView = installLiquidGlassBackdrop(in: contentView, isDark: true)
        self.previewBackdropView = bgView

        let wv = WKWebView(frame: contentView.bounds, configuration: config)
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.setValue(false, forKey: "drawsBackground")

        contentView.addSubview(wv)
        NSLayoutConstraint.activate([
            wv.topAnchor.constraint(equalTo: contentView.topAnchor),
            wv.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            wv.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])

        self.previewWindow = win
        self.previewWebView = wv
        loadBootPlaceholder(in: wv)

        centerWindowOnActiveScreen(win)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let w = self.previewWindow else { return }
            self.centerWindowOnActiveScreen(w)
            w.positionTrafficLights()
        }
    }

    func ensureServerRunning(completion: @escaping (Bool) -> Void) {
        checkServerAlive { [weak self] alive in
            if alive {
                completion(true)
                return
            }
            self?.startServerBackground(completion: completion)
        }
    }

    func shutdownOwnedServer() {
        shutdownServerCompletely()
    }

    func shutdownOwnedServerIfWindowClosed() {
        DispatchQueue.main.async {
            guard self.window == nil && self.previewWindow == nil else { return }
            self.shutdownServerCompletely()
        }
    }

    /// 彻底关闭本地 :7788 Node 服务（包含本实例启动的进程及任何残留的 Vault Bar 孤儿 node 进程）
    private func shutdownServerCompletely() {
        let ownedProc = serverProcess
        let owned = serverOwnedByApp
        serverProcess = nil
        serverOwnedByApp = false

        DispatchQueue.global(qos: .utility).async {
            if owned, let proc = ownedProc, proc.isRunning {
                let pid = proc.processIdentifier
                proc.terminate()
                let deadline = Date().addingTimeInterval(0.45)
                while proc.isRunning && Date() < deadline {
                    Thread.sleep(forTimeInterval: 0.04)
                }
                if proc.isRunning {
                    kill(pid, SIGKILL)
                }
            }

            // 兜底检查 7788 监听进程：仅当确认属于 Vault Bar / local-file-vault 的 node 服务时才清理，绝不误杀其他进程
            let lsofOut = ShellRunner.run("/usr/sbin/lsof", args: ["-nP", "-iTCP:7788", "-sTCP:LISTEN", "-t"], timeout: 1.5)
            let pids = lsofOut.split(whereSeparator: \.isNewline).compactMap { Int32($0.trimmingCharacters(in: .whitespaces)) }
            for pid in pids where pid > 1 {
                let cmd = ShellRunner.run("/bin/ps", args: ["-p", "\(pid)", "-o", "command="], timeout: 1.5)
                if cmd.contains("Vault Bar.app") || (cmd.contains("local-file-vault") && cmd.contains("server.js")) || cmd.contains("Resources/server/server.js") {
                    kill(pid, SIGTERM)
                    usleep(180_000)
                    if kill(pid, 0) == 0 {
                        kill(pid, SIGKILL)
                    }
                }
            }
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    // MARK: - Window Lifecycle（关闭 Vault 主窗口 / 独立预览窗时彻底释放 WKWebView 进程，全部关闭后立即关停 :7788 服务）
    func windowWillClose(_ notification: Notification) {
        let closingWin = notification.object as? NSWindow
        let isPreview = (closingWin != nil && closingWin === previewWindow)

        if isPreview {
            if let wv = previewWebView {
                wv.uiDelegate = nil
                wv.navigationDelegate = nil
                wv.configuration.userContentController.removeScriptMessageHandler(forName: "vaultWindow")
                wv.configuration.userContentController.removeAllUserScripts()
                wv.stopLoading()
                wv.loadHTMLString("", baseURL: nil)
                wv.removeFromSuperview()
            }
            previewWebView = nil
            previewBackdropView?.removeFromSuperview()
            previewBackdropView = nil
            previewWindow?.contentView = nil
            previewWindow?.delegate = nil
            previewWindow = nil
            previewToolbar = nil
        } else {
            if let wv = webView {
                wv.uiDelegate = nil
                wv.navigationDelegate = nil
                wv.configuration.userContentController.removeScriptMessageHandler(forName: "vaultWindow")
                wv.configuration.userContentController.removeAllUserScripts()
                wv.stopLoading()
                wv.loadHTMLString("", baseURL: nil)
                wv.removeFromSuperview()
            }
            webView = nil
            mainBackdropView?.removeFromSuperview()
            mainBackdropView = nil
            window?.contentView = nil
            window?.delegate = nil
            window = nil
            unifiedToolbar = nil
        }

        let cacheTypes: Set<String> = [
            WKWebsiteDataTypeMemoryCache,
            WKWebsiteDataTypeDiskCache,
            WKWebsiteDataTypeFetchCache
        ]
        WKWebsiteDataStore.default().removeData(ofTypes: cacheTypes, modifiedSince: .distantPast) {}
        URLCache.shared.removeAllCachedResponses()

        // 仅当主窗口与独立预览窗都已关闭时，才关停 :7788 服务并切回纯顶栏极低内存模式
        if window == nil && previewWindow == nil {
            shutdownServerCompletely()
            onWindowClosed?()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                if self.window == nil && self.previewWindow == nil {
                    NSApp.setActivationPolicy(.accessory)
                    malloc_zone_pressure_relief(nil, 0)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                if self.window == nil && self.previewWindow == nil {
                    malloc_zone_pressure_relief(nil, 0)
                }
            }
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    func windowDidResize(_ notification: Notification) {
        (notification.object as? FramelessVaultWindow)?.positionTrafficLights()
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        (notification.object as? FramelessVaultWindow)?.positionTrafficLights()
    }

    func windowDidMiniaturize(_ notification: Notification) {
        URLCache.shared.removeAllCachedResponses()
    }

    func windowDidBecomeKey(_ notification: Notification) {
        (notification.object as? FramelessVaultWindow)?.positionTrafficLights()
    }

    func window(
        _ window: NSWindow,
        willUseFullScreenPresentationOptions proposedOptions: NSApplication.PresentationOptions
    ) -> NSApplication.PresentationOptions {
        return [.fullScreen, .autoHideMenuBar, .autoHideToolbar]
    }

    func windowWillEnterFullScreen(_ notification: Notification) {
        window?.toolbar = nil
        webView?.evaluateJavaScript("document.documentElement.classList.add('mac-fullscreen');", completionHandler: nil)
    }

    func windowDidEnterFullScreen(_ notification: Notification) {
        window?.toolbar = nil
        webView?.evaluateJavaScript("document.documentElement.classList.add('mac-fullscreen');", completionHandler: nil)
    }

    func windowWillExitFullScreen(_ notification: Notification) {
        webView?.evaluateJavaScript("document.documentElement.classList.remove('mac-fullscreen');", completionHandler: nil)
    }

    func windowDidExitFullScreen(_ notification: Notification) {
        window?.toolbar = unifiedToolbar
        window?.toolbarStyle = .unified
        DispatchQueue.main.async { [weak self] in
            self?.window?.positionTrafficLights()
        }
    }

    // MARK: - Menu Setup
    private func installMainMenuIfNeeded() {
        guard !mainMenuInstalled else { return }
        mainMenuInstalled = true

        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        mainMenu.addItem(appMenuItem)
        let appMenu = NSMenu(title: "Vault Bar")
        appMenu.addItem(withTitle: "关于 Vault Bar", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "隐藏 Vault", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(NSMenuItem.separator())
        appMenu.addItem(withTitle: "退出 Vault Bar", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu

        let editMenuItem = NSMenuItem()
        mainMenu.addItem(editMenuItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(NSMenuItem.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu

        let viewMenuItem = NSMenuItem()
        mainMenu.addItem(viewMenuItem)
        let viewMenu = NSMenu(title: "显示")
        let reloadItem = viewMenu.addItem(withTitle: "重新加载", action: #selector(reloadPage), keyEquivalent: "r")
        reloadItem.target = self
        let splashItem = viewMenu.addItem(withTitle: "重播开屏动画", action: #selector(replaySplash), keyEquivalent: "R")
        splashItem.target = self
        viewMenu.addItem(NSMenuItem.separator())
        let fsItem = viewMenu.addItem(withTitle: "进入/退出全屏", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
        fsItem.keyEquivalentModifierMask = [.command, .control]
        viewMenuItem.submenu = viewMenu

        let winMenuItem = NSMenuItem()
        mainMenu.addItem(winMenuItem)
        let winMenu = NSMenu(title: "窗口")
        winMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        winMenu.addItem(withTitle: "关闭窗口（保留顶栏）", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        winMenuItem.submenu = winMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func reloadPage() {
        webView?.reload()
    }

    @objc private func replaySplash() {
        if let url = URL(string: launchURLString) {
            webView?.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
        }
    }

    // MARK: - Window Creation
    private func activeScreen() -> NSScreen? {
        let mouseLoc = NSEvent.mouseLocation
        if let hovered = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) {
            return hovered
        }
        return NSScreen.main ?? NSScreen.screens.first
    }

    private func centerWindowOnActiveScreen(_ win: NSWindow) {
        guard let screen = activeScreen() else {
            win.center()
            return
        }
        let vf = screen.visibleFrame
        let x = round(vf.origin.x + (vf.width - win.frame.width) / 2.0)
        let y = round(vf.origin.y + (vf.height - win.frame.height) / 2.0)
        win.setFrameOrigin(NSPoint(x: x, y: y))
    }

    private func createAndShowWindow() {
        let screenFrame = activeScreen()?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let width = round(min(1380, max(1080, screenFrame.width * 0.84)))
        let height = round(min(880, max(700, screenFrame.height * 0.84)))
        let frame = NSRect(
            x: round(screenFrame.origin.x + (screenFrame.width - width) / 2.0),
            y: round(screenFrame.origin.y + (screenFrame.height - height) / 2.0),
            width: width,
            height: height
        )

        let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
        let win = FramelessVaultWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
        win.title = ""
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.minSize = NSSize(width: 920, height: 620)
        win.isReleasedWhenClosed = false
        win.delegate = self
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: .darkAqua)
        win.collectionBehavior = [.fullScreenPrimary]

        let tb = NSToolbar(identifier: "VaultUnifiedToolbar")
        tb.delegate = self
        tb.displayMode = .iconOnly
        win.toolbar = tb
        win.toolbarStyle = .unified
        unifiedToolbar = tb

        let userContent = WKUserContentController()
        userContent.add(self, name: "vaultWindow")
        let bootScript = WKUserScript(
            source: "document.documentElement.classList.add('mac-app');",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        userContent.addUserScript(bootScript)

        let config = WKWebViewConfiguration()
        config.userContentController = userContent
        let debugEnabled = ProcessInfo.processInfo.environment["VAULT_DEBUG"] == "1"
        config.preferences.setValue(debugEnabled, forKey: "developerExtrasEnabled")
        config.websiteDataStore = .default()

        guard let contentView = win.contentView else { return }
        let bgView = installLiquidGlassBackdrop(in: contentView, isDark: true)
        self.mainBackdropView = bgView

        let wv = WKWebView(frame: contentView.bounds, configuration: config)
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.uiDelegate = self
        wv.navigationDelegate = self
        wv.setValue(false, forKey: "drawsBackground")

        contentView.addSubview(wv)
        NSLayoutConstraint.activate([
            wv.topAnchor.constraint(equalTo: contentView.topAnchor),
            wv.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            wv.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            wv.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])

        self.window = win
        self.webView = wv
        loadBootPlaceholder(in: wv)

        centerWindowOnActiveScreen(win)
        win.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let w = self.window else { return }
            self.centerWindowOnActiveScreen(w)
            w.positionTrafficLights()
        }
    }

    /// 安装与桌面小组件/设置页 100% 同源的常亮窗口后液态玻璃光学底座（不随失焦变灰）
    private func installLiquidGlassBackdrop(in contentView: NSView, isDark: Bool) -> NSVisualEffectView {
        let v = NSVisualEffectView(frame: contentView.bounds)
        v.translatesAutoresizingMaskIntoConstraints = false
        v.blendingMode = .behindWindow
        v.state = .active
        applyGlassTheme(to: v, isDark: isDark)
        contentView.addSubview(v)
        NSLayoutConstraint.activate([
            v.topAnchor.constraint(equalTo: contentView.topAnchor),
            v.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
            v.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            v.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
        ])
        return v
    }

    private func applyGlassTheme(to v: NSVisualEffectView?, isDark: Bool) {
        guard let v = v else { return }
        v.blendingMode = .behindWindow
        v.state = .active
        v.material = isDark ? .hudWindow : .fullScreenUI
        v.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        // 0.80 / 0.86 提供真实硬件级高磨砂液态玻璃：既流畅透出壁纸光影，又彻底柔化背后桌面小组件文字防干扰
        v.alphaValue = isDark ? 0.80 : 0.86
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [] }
    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [] }

    // MARK: - WKScriptMessageHandler
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "vaultWindow", let cmd = message.body as? String else { return }
        let isPreview = (message.webView === previewWebView)
        let targetWin: FramelessVaultWindow? = isPreview ? previewWindow : window
        let targetBg: NSVisualEffectView? = isPreview ? previewBackdropView : mainBackdropView
        switch cmd {
        case "drag":
            if let event = NSApp.currentEvent { targetWin?.performDrag(with: event) }
        case "zoom":
            targetWin?.performZoom(nil)
        case "close-standalone":
            previewWindow?.performClose(nil)
        case "theme:light":
            targetWin?.isOpaque = false
            targetWin?.backgroundColor = .clear
            targetWin?.appearance = NSAppearance(named: .aqua)
            applyGlassTheme(to: targetBg, isDark: false)
        case "theme:dark":
            targetWin?.isOpaque = false
            targetWin?.backgroundColor = .clear
            targetWin?.appearance = NSAppearance(named: .darkAqua)
            applyGlassTheme(to: targetBg, isDark: true)
        default:
            break
        }
    }

    // MARK: - WKUIDelegate（支持文件选择器、alert/confirm）
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = parameters.allowsDirectories
        panel.allowsMultipleSelection = parameters.allowsMultipleSelection
        panel.resolvesAliases = true
        if let win = window {
            panel.beginSheetModal(for: win) { resp in
                completionHandler(resp == .OK ? panel.urls : nil)
            }
        } else {
            completionHandler(panel.runModal() == .OK ? panel.urls : nil)
        }
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = "Vault 文件库"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        alert.runModal()
        completionHandler()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let alert = NSAlert()
        alert.messageText = "Vault 文件库"
        alert.informativeText = message
        alert.addButton(withTitle: "确定")
        alert.addButton(withTitle: "取消")
        completionHandler(alert.runModal() == .alertFirstButtonReturn)
    }

    // MARK: - Bundled Server Management
    private func loadBootPlaceholder(in wv: WKWebView) {
        let html = """
        <!DOCTYPE html><html><head><meta charset="utf-8"><style>
        html,body{margin:0;width:100%;height:100%;background:rgba(14,17,24,0.28);display:flex;align-items:center;justify-content:center;overflow:hidden}
        .ring{width:44px;height:44px;border-radius:50%;border:2px solid rgba(255,255,255,0.18);border-top-color:#fff;animation:s .8s linear infinite}
        @keyframes s{to{transform:rotate(360deg)}}
        </style></head><body><div class="ring"></div></body></html>
        """
        wv.loadHTMLString(html, baseURL: nil)
    }

    private func resolveServerScript() -> (path: String, isBundled: Bool)? {
        let fm = FileManager.default
        let bundleParent = URL(fileURLWithPath: Bundle.main.bundlePath).deletingLastPathComponent().path
        let grandParent = URL(fileURLWithPath: bundleParent).deletingLastPathComponent().path
        var external: [String] = []
        if let envDir = ProcessInfo.processInfo.environment["VAULT_PROJECT_DIR"], !envDir.isEmpty {
            external.append((envDir as NSString).appendingPathComponent("server.js"))
        }
        external.append((bundleParent as NSString).appendingPathComponent("server.js"))
        external.append((grandParent as NSString).appendingPathComponent("server.js"))
        for p in external where fm.fileExists(atPath: p) {
            return (p, false)
        }
        if let resPath = Bundle.main.resourcePath {
            let bundled = (resPath as NSString).appendingPathComponent("server/server.js")
            if fm.fileExists(atPath: bundled) { return (bundled, true) }
        }
        return nil
    }

    private func resolveNodeBinary() -> String? {
        let fm = FileManager.default
        var candidates: [String] = []
        if let resPath = Bundle.main.resourcePath {
            candidates.append((resPath as NSString).appendingPathComponent("runtime/node"))
        }
        let home = NSHomeDirectory()
        candidates.append(contentsOf: [
            home + "/.local/bin/node",
            "/opt/homebrew/bin/node",
            "/usr/local/bin/node",
            "/usr/bin/node"
        ])
        for p in candidates where fm.isExecutableFile(atPath: p) {
            return p
        }
        return nil
    }

    private func checkServerAlive(completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: baseURLString + "/api/status") else { completion(false); return }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 0.45)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { _, resp, err in
            if err == nil, let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                completion(true)
            } else {
                completion(false)
            }
        }.resume()
    }

    private func bootServerAndLoad() {
        ensureServerRunning { [weak self] ok in
            DispatchQueue.main.async {
                guard let self = self, let wv = self.webView else { return }
                if ok, let url = URL(string: self.launchURLString) {
                    wv.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData))
                } else {
                    wv.loadHTMLString("<html><body style='background:#0b0d12;color:#f5f5f7;font-family:-apple-system;display:flex;align-items:center;justify-content:center;height:100vh'>启动本地 Vault 服务失败，请检查端口 7788。</body></html>", baseURL: nil)
                }
            }
        }
    }

    private func startServerBackground(completion: @escaping (Bool) -> Void) {
        guard let resolved = resolveServerScript(), let nodePath = resolveNodeBinary() else {
            completion(false)
            return
        }
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: nodePath)
        proc.arguments = ["--max-old-space-size=128", "--optimize-for-size", "--no-compilation-cache", resolved.path]
        proc.currentDirectoryURL = URL(fileURLWithPath: resolved.path).deletingLastPathComponent()

        var env = ProcessInfo.processInfo.environment
        let existingPath = env["PATH"] ?? "/usr/bin:/bin"
        env["PATH"] = "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:\(existingPath)"
        if resolved.isBundled && (env["VAULT_STORE_DIR"] == nil || env["VAULT_STORE_DIR"]!.isEmpty) {
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            let storeURL = (appSupport ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support"))
                .appendingPathComponent("Vault 文件库", isDirectory: true)
                .appendingPathComponent("vault-store", isDirectory: true)
            try? FileManager.default.createDirectory(at: storeURL, withIntermediateDirectories: true)
            env["VAULT_STORE_DIR"] = storeURL.path
        }
        proc.environment = env

        let logURL = URL(fileURLWithPath: "/tmp/vault-bar-server.log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil, attributes: nil)
        if let handle = try? FileHandle(forWritingTo: logURL) {
            handle.seekToEndOfFile()
            proc.standardOutput = handle
            proc.standardError = handle
        }

        do {
            try proc.run()
            self.serverProcess = proc
            self.serverOwnedByApp = true
            pollReady(attemptsLeft: 50, completion: completion)
        } catch {
            completion(false)
        }
    }

    private func pollReady(attemptsLeft: Int, completion: @escaping (Bool) -> Void) {
        guard attemptsLeft > 0 else { completion(false); return }
        checkServerAlive { [weak self] alive in
            if alive {
                completion(true)
            } else {
                DispatchQueue.global().asyncAfter(deadline: .now() + 0.15) {
                    self?.pollReady(attemptsLeft: attemptsLeft - 1, completion: completion)
                }
            }
        }
    }
}
