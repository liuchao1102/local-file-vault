import Cocoa
import WebKit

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
      // titlebarView 为默认自底向上坐标系（或翻转坐标系兼容）
      if superview.isFlipped {
        frame.origin.y = topOffset
      } else {
        frame.origin.y = superview.bounds.height - topOffset - frame.height
      }
      btn.setFrameOrigin(frame.origin)
    }
  }
}

final class VaultAppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, WKUIDelegate, WKNavigationDelegate, WKScriptMessageHandler, NSToolbarDelegate {
  private var window: FramelessVaultWindow!
  private var webView: WKWebView!
  private var unifiedToolbar: NSToolbar!
  private var serverProcess: Process?
  private var serverOwnedByApp = false

  private let port = 7788
  private let baseURLString = "http://127.0.0.1:7788"
  private let launchURLString = "http://127.0.0.1:7788/?app=1"

  func applicationDidFinishLaunching(_ notification: Notification) {
    // 本地 127.0.0.1 直连无需大内存 HTTP 缓存，限制 URLCache 仅 2MB 显著降低常驻内存
    URLCache.shared = URLCache(memoryCapacity: 2 * 1024 * 1024, diskCapacity: 0, diskPath: nil)
    NSApp.setActivationPolicy(.regular)
    setupMainMenu()
    setupWindow()
    NSApp.activate(ignoringOtherApps: true)
    bootServerAndLoad()
  }

  func applicationDidHide(_ notification: Notification) {
    URLCache.shared.removeAllCachedResponses()
  }

  func windowDidMiniaturize(_ notification: Notification) {
    URLCache.shared.removeAllCachedResponses()
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag {
      window.makeKeyAndOrderFront(nil)
      window.positionTrafficLights()
    }
    NSApp.activate(ignoringOtherApps: true)
    return true
  }

  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  func applicationWillTerminate(_ notification: Notification) {
    if serverOwnedByApp, let proc = serverProcess, proc.isRunning {
      proc.terminate()
    }
  }

  // MARK: - Window Resize / Fullscreen Traffic Light & Toolbar Sync
  func windowDidResize(_ notification: Notification) {
    window.positionTrafficLights()
  }

  func windowDidEndLiveResize(_ notification: Notification) {
    window.positionTrafficLights()
  }

  func window(
    _ window: NSWindow,
    willUseFullScreenPresentationOptions proposedOptions: NSApplication.PresentationOptions
  ) -> NSApplication.PresentationOptions {
    return [.fullScreen, .autoHideMenuBar, .autoHideToolbar]
  }

  func windowWillEnterFullScreen(_ notification: Notification) {
    // 全屏时移除空 NSToolbar，彻底消除顶部黑色空白条与遮挡
    window.toolbar = nil
    webView.evaluateJavaScript("document.documentElement.classList.add('mac-fullscreen');", completionHandler: nil)
  }

  func windowDidEnterFullScreen(_ notification: Notification) {
    window.toolbar = nil
    webView.evaluateJavaScript("document.documentElement.classList.add('mac-fullscreen');", completionHandler: nil)
  }

  func windowWillExitFullScreen(_ notification: Notification) {
    webView.evaluateJavaScript("document.documentElement.classList.remove('mac-fullscreen');", completionHandler: nil)
  }

  func windowDidExitFullScreen(_ notification: Notification) {
    window.toolbar = unifiedToolbar
    window.toolbarStyle = .unified
    DispatchQueue.main.async { [weak self] in
      self?.window.positionTrafficLights()
    }
  }

  func windowDidBecomeKey(_ notification: Notification) {
    window.positionTrafficLights()
  }

  private func setupMainMenu() {
    let mainMenu = NSMenu()

    let appMenuItem = NSMenuItem()
    mainMenu.addItem(appMenuItem)
    let appMenu = NSMenu(title: "Vault 文件库")
    appMenu.addItem(withTitle: "关于 Vault 文件库", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
    appMenu.addItem(NSMenuItem.separator())
    appMenu.addItem(withTitle: "隐藏 Vault 文件库", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
    let hideOthers = appMenu.addItem(withTitle: "隐藏其他", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
    hideOthers.keyEquivalentModifierMask = [.command, .option]
    appMenu.addItem(withTitle: "全部显示", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
    appMenu.addItem(NSMenuItem.separator())
    appMenu.addItem(withTitle: "退出 Vault 文件库", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    appMenuItem.submenu = appMenu

    let editMenuItem = NSMenuItem()
    mainMenu.addItem(editMenuItem)
    let editMenu = NSMenu(title: "编辑")
    editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
    let redoItem = editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
    redoItem.keyEquivalentModifierMask = [.command, .shift]
    editMenu.addItem(NSMenuItem.separator())
    editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    editMenuItem.submenu = editMenu

    let viewMenuItem = NSMenuItem()
    mainMenu.addItem(viewMenuItem)
    let viewMenu = NSMenu(title: "显示")
    viewMenu.addItem(withTitle: "重新加载", action: #selector(reloadPage), keyEquivalent: "r")
    viewMenu.addItem(withTitle: "重播开屏动画", action: #selector(replaySplash), keyEquivalent: "R")
    viewMenu.addItem(NSMenuItem.separator())
    let fsItem = viewMenu.addItem(withTitle: "进入/退出全屏", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
    fsItem.keyEquivalentModifierMask = [.command, .control]
    viewMenuItem.submenu = viewMenu

    let winMenuItem = NSMenuItem()
    mainMenu.addItem(winMenuItem)
    let winMenu = NSMenu(title: "窗口")
    winMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    winMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    winMenuItem.submenu = winMenu

    NSApp.mainMenu = mainMenu
  }

  private func activeScreen() -> NSScreen? {
    let mouseLoc = NSEvent.mouseLocation
    if let hovered = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) {
      return hovered
    }
    return NSScreen.main ?? NSScreen.screens.first
  }

  private func centerWindowOnActiveScreen() {
    guard let screen = activeScreen() else {
      window.center()
      return
    }
    let vf = screen.visibleFrame
    let w = window.frame.width
    let h = window.frame.height
    let x = round(vf.origin.x + (vf.width - w) / 2.0)
    let y = round(vf.origin.y + (vf.height - h) / 2.0)
    window.setFrameOrigin(NSPoint(x: x, y: y))
  }

  private func setupWindow() {
    let screenFrame = activeScreen()?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
    let width = round(min(1380, max(1080, screenFrame.width * 0.84)))
    let height = round(min(880, max(700, screenFrame.height * 0.84)))
    let frame = NSRect(
      x: round(screenFrame.origin.x + (screenFrame.width - width) / 2.0),
      y: round(screenFrame.origin.y + (screenFrame.height - height) / 2.0),
      width: width,
      height: height
    )

    // 无外框沉浸式窗口：fullSizeContentView 让网页内容直抵窗口顶部，三色交通灯内嵌进左侧圆角侧栏顶部
    let style: NSWindow.StyleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    window = FramelessVaultWindow(contentRect: frame, styleMask: style, backing: .buffered, defer: false)
    window.title = ""
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.minSize = NSSize(width: 920, height: 620)
    window.isReleasedWhenClosed = false
    window.delegate = self
    window.backgroundColor = NSColor(calibratedRed: 0.02, green: 0.028, blue: 0.055, alpha: 1.0)
    window.appearance = NSAppearance(named: .darkAqua)
    window.collectionBehavior = [.fullScreenPrimary]

    // 挂载极简空 NSToolbar（仅窗口模式下用于撑高 titlebar 容器，全屏时自动卸除避免顶部黑条空白）
    unifiedToolbar = NSToolbar(identifier: "VaultUnifiedToolbar")
    unifiedToolbar.delegate = self
    unifiedToolbar.displayMode = .iconOnly
    window.toolbar = unifiedToolbar
    window.toolbarStyle = .unified

    let userContent = WKUserContentController()
    userContent.add(self, name: "vaultWindow")
    // 首帧渲染前注入 html.mac-app，侧栏顶部立刻预留三颗交通灯位置，零闪烁跳动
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

    guard let contentView = window.contentView else { return }
    webView = WKWebView(frame: contentView.bounds, configuration: config)
    webView.translatesAutoresizingMaskIntoConstraints = false
    webView.uiDelegate = self
    webView.navigationDelegate = self
    webView.setValue(false, forKey: "drawsBackground")

    contentView.addSubview(webView)
    NSLayoutConstraint.activate([
      webView.topAnchor.constraint(equalTo: contentView.topAnchor),
      webView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor),
      webView.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
      webView.trailingAnchor.constraint(equalTo: contentView.trailingAnchor)
    ])
    loadBootPlaceholder()
    // 挂载 toolbar 并完成布局后再次强制在当前活跃屏幕正居中，避免 toolbar 高度引起偏移
    centerWindowOnActiveScreen()
    window.makeKeyAndOrderFront(nil)
    DispatchQueue.main.async { [weak self] in
      self?.centerWindowOnActiveScreen()
      self?.window.positionTrafficLights()
    }
  }

  // MARK: - NSToolbarDelegate
  func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [] }
  func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [] }

  // MARK: - WKScriptMessageHandler（支持拖拽窗口顶部空白处移动、双击缩放、主题同步）
  func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
    guard message.name == "vaultWindow" else { return }
    if let cmd = message.body as? String {
      switch cmd {
      case "drag":
        if let event = NSApp.currentEvent {
          window.performDrag(with: event)
        }
      case "zoom":
        window.performZoom(nil)
      case "theme:light":
        window.appearance = NSAppearance(named: .aqua)
        window.backgroundColor = NSColor(calibratedRed: 0.922, green: 0.929, blue: 0.949, alpha: 1.0)
      case "theme:dark":
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedRed: 0.045, green: 0.05, blue: 0.068, alpha: 1.0)
      default:
        break
      }
    }
  }

  private func loadBootPlaceholder() {
    let html = """
    <!DOCTYPE html>
    <html><head><meta charset="utf-8"><style>
      html, body {
        margin: 0; width: 100%; height: 100%;
        background: radial-gradient(ellipse 85% 75% at 50% 44%, #0c1222 0%, #05070e 65%, #020308 100%);
        display: flex; align-items: center; justify-content: center;
        color: #94a3b8; font-family: -apple-system, BlinkMacSystemFont, monospace;
        overflow: hidden;
      }
      .ring {
        width: 54px; height: 54px; border-radius: 50%;
        border: 2px solid rgba(56,189,248,0.18);
        border-top-color: #38bdf8;
        animation: spin 0.9s linear infinite;
        box-shadow: 0 0 24px rgba(56,189,248,0.35);
      }
      @keyframes spin { to { transform: rotate(360deg); } }
    </style></head><body><div class="ring"></div></body></html>
    """
    webView.loadHTMLString(html, baseURL: nil)
  }

  private func resolveServerScript() -> (path: String, isBundled: Bool)? {
    let fm = FileManager.default
    let bundleParent = URL(fileURLWithPath: Bundle.main.bundlePath).deletingLastPathComponent().path
    var externalCandidates: [String] = []
    if let envDir = ProcessInfo.processInfo.environment["VAULT_PROJECT_DIR"], !envDir.isEmpty {
      externalCandidates.append((envDir as NSString).appendingPathComponent("server.js"))
    }
    externalCandidates.append((bundleParent as NSString).appendingPathComponent("server.js"))
    for path in externalCandidates {
      if fm.fileExists(atPath: path) {
        return (path, false)
      }
    }
    if let resPath = Bundle.main.resourcePath {
      let bundled = (resPath as NSString).appendingPathComponent("server/server.js")
      if fm.fileExists(atPath: bundled) {
        return (bundled, true)
      }
    }
    let cwdCandidate = (fm.currentDirectoryPath as NSString).appendingPathComponent("server.js")
    if fm.fileExists(atPath: cwdCandidate) {
      return (cwdCandidate, false)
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
    let nvmDir = home + "/.nvm/versions/node"
    if let versions = try? fm.contentsOfDirectory(atPath: nvmDir) {
      for v in versions.sorted().reversed() {
        candidates.append(nvmDir + "/" + v + "/bin/node")
      }
    }
    for path in candidates {
      if fm.isExecutableFile(atPath: path) {
        return path
      }
    }
    return nil
  }

  private func checkServerAlive(completion: @escaping (Bool) -> Void) {
    guard let url = URL(string: baseURLString + "/api/status") else {
      completion(false)
      return
    }
    var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 0.45)
    req.httpMethod = "GET"
    URLSession.shared.dataTask(with: req) { _, response, error in
      if error == nil, let http = response as? HTTPURLResponse, http.statusCode == 200 {
        completion(true)
      } else {
        completion(false)
      }
    }.resume()
  }

  private func bootServerAndLoad() {
    checkServerAlive { [weak self] alive in
      guard let self = self else { return }
      if alive {
        DispatchQueue.main.async {
          self.openVaultURL()
        }
        return
      }
      self.startLocalServerAndWait()
    }
  }

  private func startLocalServerAndWait() {
    guard let resolved = resolveServerScript(), let nodePath = resolveNodeBinary() else {
      DispatchQueue.main.async {
        self.showBootError("未找到内置运行环境或 server.js，请重新下载完整的「Vault 文件库」安装包。")
      }
      return
    }

    let scriptPath = resolved.path
    let proc = Process()
    proc.executableURL = URL(fileURLWithPath: nodePath)
    // V8 极低内存模式：限制老生代上限并优先压缩堆体积（大文件上传已全程流式落盘，不受影响）
    proc.arguments = ["--max-old-space-size=256", "--optimize-for-size", "--no-compilation-cache", scriptPath]
    proc.currentDirectoryURL = URL(fileURLWithPath: scriptPath).deletingLastPathComponent()

    var env = ProcessInfo.processInfo.environment
    let existingPath = env["PATH"] ?? "/usr/bin:/bin"
    env["PATH"] = "\(NSHomeDirectory())/.local/bin:/opt/homebrew/bin:/usr/local/bin:\(existingPath)"
    // 独立安装包运行模式（例如拖入 /Applications 后）：数据持久化到 macOS 标准 Application Support 目录
    if resolved.isBundled && (env["VAULT_STORE_DIR"] == nil || env["VAULT_STORE_DIR"]!.isEmpty) {
      let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
      let storeURL = (appSupport ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support"))
        .appendingPathComponent("Vault 文件库", isDirectory: true)
        .appendingPathComponent("vault-store", isDirectory: true)
      try? FileManager.default.createDirectory(at: storeURL, withIntermediateDirectories: true)
      env["VAULT_STORE_DIR"] = storeURL.path
    }
    proc.environment = env

    let logURL = URL(fileURLWithPath: "/tmp/vault-app-server.log")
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
      self.pollServerReady(attemptsLeft: 60)
    } catch {
      DispatchQueue.main.async {
        self.showBootError("启动本地文件库服务失败：\(error.localizedDescription)")
      }
    }
  }

  private func pollServerReady(attemptsLeft: Int) {
    checkServerAlive { [weak self] alive in
      guard let self = self else { return }
      if alive {
        DispatchQueue.main.async {
          self.openVaultURL()
        }
      } else if attemptsLeft > 0 {
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.1) {
          self.pollServerReady(attemptsLeft: attemptsLeft - 1)
        }
      } else {
        DispatchQueue.main.async {
          self.showBootError("本地服务 127.0.0.1:\(self.port) 启动超时，请查看 /tmp/vault-app-server.log。")
        }
      }
    }
  }

  private func openVaultURL() {
    if let url = URL(string: launchURLString) {
      webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15))
    }
  }

  private func showBootError(_ message: String) {
    let alert = NSAlert()
    alert.alertStyle = .warning
    alert.messageText = "Vault 文件库启动失败"
    alert.informativeText = message
    alert.addButton(withTitle: "重试")
    alert.addButton(withTitle: "退出")
    let res = alert.runModal()
    if res == .alertFirstButtonReturn {
      bootServerAndLoad()
    } else {
      NSApp.terminate(nil)
    }
  }

  @objc private func reloadPage() {
    webView.reload()
  }

  @objc private func replaySplash() {
    openVaultURL()
  }

  // MARK: - WKUIDelegate
  func webView(
    _ webView: WKWebView,
    runOpenPanelWith parameters: WKOpenPanelParameters,
    initiatedByFrame frame: WKFrameInfo,
    completionHandler: @escaping ([URL]?) -> Void
  ) {
    let panel = NSOpenPanel()
    panel.canChooseFiles = !parameters.allowsDirectories
    panel.canChooseDirectories = parameters.allowsDirectories
    panel.allowsMultipleSelection = parameters.allowsMultipleSelection
    panel.resolvesAliases = true
    panel.beginSheetModal(for: window) { response in
      completionHandler(response == .OK ? panel.urls : nil)
    }
  }

  func webView(
    _ webView: WKWebView,
    createWebViewWith configuration: WKWebViewConfiguration,
    for navigationAction: WKNavigationAction,
    windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    if let url = navigationAction.request.url {
      NSWorkspace.shared.open(url)
    }
    return nil
  }

  func webView(
    _ webView: WKWebView,
    runJavaScriptAlertPanelWithMessage message: String,
    initiatedByFrame frame: WKFrameInfo,
    completionHandler: @escaping () -> Void
  ) {
    let alert = NSAlert()
    alert.messageText = "Vault 文件库"
    alert.informativeText = message
    alert.addButton(withTitle: "确定")
    alert.beginSheetModal(for: window) { _ in completionHandler() }
  }

  func webView(
    _ webView: WKWebView,
    runJavaScriptConfirmPanelWithMessage message: String,
    initiatedByFrame frame: WKFrameInfo,
    completionHandler: @escaping (Bool) -> Void
  ) {
    let alert = NSAlert()
    alert.messageText = "Vault 文件库"
    alert.informativeText = message
    alert.addButton(withTitle: "确定")
    alert.addButton(withTitle: "取消")
    alert.beginSheetModal(for: window) { resp in
      completionHandler(resp == .alertFirstButtonReturn)
    }
  }
}

let app = NSApplication.shared
let delegate = VaultAppDelegate()
app.delegate = delegate
app.run()
