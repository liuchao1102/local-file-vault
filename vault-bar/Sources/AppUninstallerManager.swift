import Foundation
import AppKit
import SwiftUI
import Darwin

enum AppResidualKind: String {
    case appBundle       = "应用本体"
    case appSupport      = "应用支持数据"
    case caches          = "缓存文件"
    case preferences     = "偏好设置 plist"
    case containers      = "沙盒容器"
    case groupContainers = "共享组容器"
    case savedState      = "窗口状态"
    case logs            = "日志与崩溃报告"
    case httpStorage     = "网络存储"
    case webKit          = "WebKit 数据"
    case cookies         = "Cookies"
    case launchAgent     = "开机启动项"
    case scripts         = "应用脚本"
    case systemWide      = "系统级配置"

    var icon: String {
        switch self {
        case .appBundle:       return "app.fill"
        case .appSupport:      return "folder.fill"
        case .caches:          return "bolt.circle.fill"
        case .preferences:     return "slider.horizontal.3"
        case .containers:      return "shippingbox.fill"
        case .groupContainers: return "square.stack.3d.up.fill"
        case .savedState:      return "macwindow"
        case .logs:            return "doc.text.fill"
        case .httpStorage:     return "network"
        case .webKit:          return "globe"
        case .cookies:         return "circle.grid.2x2.fill"
        case .launchAgent:     return "power.circle.fill"
        case .scripts:         return "applescript.fill"
        case .systemWide:      return "lock.shield.fill"
        }
    }
}

struct AppResidualItem: Identifiable, Hashable {
    let id: String
    let path: String
    let name: String
    let kind: AppResidualKind
    let sizeBytes: Int64
    var selected: Bool
    let requiresManualFinder: Bool   // 位于 /Library 需管理员或 App Store 沙盒受限
    let maybeShared: Bool            // 宽松匹配（非精确 bundleId），提醒用户核对避免误删共用文件
}

struct InspectedAppTarget {
    let appURL: URL
    let name: String
    let bundleId: String
    let version: String
    let isAppStoreApp: Bool
    let isSystemApp: Bool
}

struct SmartDeleteAlertPayload: Identifiable {
    let id = UUID().uuidString
    let appName: String
    let bundleId: String
    let leftovers: [AppResidualItem]
    var totalBytes: Int64 { leftovers.reduce(0) { $0 + $1.sizeBytes } }
}

/// 深度应用卸载引擎（参考 AppCleaner 核心扫描与保护逻辑，纯原生 Swift 零第三方依赖）
/// - 按 Bundle ID / 应用名 / 厂商标识全盘检索 14 类 macOS 残留位置（plist / Application Support / 缓存 / 容器 / 启动项 / 日志）
/// - 保护正在运行的 App + 自定义保护名单（绝不误删系统核心与受保护软件）
/// - 全部移入 macOS 废纸篓（FileManager.trashItem），随时可还原
/// - 可选开启 SmartDelete：通过零轮询内核 kqueue (VNODE_WRITE) 监测 ~/.Trash，拖 App 进废纸篓自动提示清理残留
final class AppUninstallerManager: ObservableObject {
    @Published var target: InspectedAppTarget? = nil
    @Published var targetIcon: NSImage? = nil
    @Published var residuals: [AppResidualItem] = []
    @Published var isScanning: Bool = false
    @Published var isRemoving: Bool = false
    @Published var isTargetRunning: Bool = false
    @Published var isTargetProtected: Bool = false
    @Published var statusMessage: String = ""

    @Published var protectRunningApps: Bool {
        didSet {
            UserDefaults.standard.set(protectRunningApps, forKey: "VaultBarUninstallProtectRunning")
        }
    }
    @Published var smartDeleteEnabled: Bool {
        didSet {
            UserDefaults.standard.set(smartDeleteEnabled, forKey: "VaultBarSmartDeleteEnabled")
            if smartDeleteEnabled { startTrashWatcher() } else { stopTrashWatcher() }
        }
    }
    @Published var protectedBundleIds: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(protectedBundleIds), forKey: "VaultBarProtectedBundleIds")
            refreshTargetProtectionFlags()
        }
    }

    var onToast: ((String) -> Void)?
    var onInspectFromSmartDelete: ((URL) -> Void)?

    private let workQueue = DispatchQueue(label: "com.vault.bar.uninstaller", qos: .userInitiated)
    private let trashQueue = DispatchQueue(label: "com.vault.bar.smartdelete", qos: .utility)
    private var trashFD: Int32 = -1
    private var trashSource: DispatchSourceFileSystemObject?
    private var knownTrashedAppNames = Set<String>()
    private var smartDeletePanel: NSPanel?

    // 永远不可卸载的系统/自身保护名单
    private let builtInProtectedIds: Set<String> = [
        "com.vault.bar",
        "com.apple.finder",
        "com.apple.Safari",
        "com.apple.systempreferences",
        "com.apple.Terminal"
    ]

    init() {
        let defaults = UserDefaults.standard
        self.protectRunningApps = defaults.object(forKey: "VaultBarUninstallProtectRunning") as? Bool ?? true
        self.smartDeleteEnabled = defaults.bool(forKey: "VaultBarSmartDeleteEnabled")
        let savedIds = defaults.stringArray(forKey: "VaultBarProtectedBundleIds") ?? []
        self.protectedBundleIds = Set(savedIds)

        if smartDeleteEnabled {
            startTrashWatcher()
        }
    }

    deinit {
        stopTrashWatcher()
        dismissSmartDeletePanel()
    }

    var selectedCount: Int { residuals.filter { $0.selected }.count }
    var selectedBytes: Int64 { residuals.filter { $0.selected }.reduce(0) { $0 + $1.sizeBytes } }
    var totalBytes: Int64 { residuals.reduce(0) { $0 + $1.sizeBytes } }

    func isProtected(bundleId: String, path: String) -> Bool {
        if path.hasPrefix("/System/") { return true }
        if builtInProtectedIds.contains(bundleId) { return true }
        return protectedBundleIds.contains(bundleId)
    }

    func toggleProtection(for bundleId: String) {
        guard !bundleId.isEmpty, !builtInProtectedIds.contains(bundleId) else { return }
        if protectedBundleIds.contains(bundleId) {
            protectedBundleIds.remove(bundleId)
            onToast?("已从保护名单移除")
        } else {
            protectedBundleIds.insert(bundleId)
            onToast?("已加入卸载保护名单")
        }
    }

    func toggleItem(_ id: String) {
        if let idx = residuals.firstIndex(where: { $0.id == id }) {
            residuals[idx].selected.toggle()
        }
    }

    func setAllSelected(_ flag: Bool) {
        for idx in residuals.indices {
            residuals[idx].selected = flag && !residuals[idx].requiresManualFinder
        }
    }

    func clearTarget() {
        target = nil
        targetIcon = nil
        residuals.removeAll(keepingCapacity: false)
        isTargetRunning = false
        isTargetProtected = false
        statusMessage = ""
    }

    func reclaimIdleMemory() {
        DispatchQueue.main.async {
            if !self.isScanning && !self.isRemoving && self.target == nil {
                self.residuals.removeAll(keepingCapacity: false)
                self.targetIcon = nil
            }
        }
    }

    // MARK: - 1. 扫描指定 App 及全盘 14 类残留文件
    func inspectApp(at rawURL: URL) {
        let appURL = rawURL.standardizedFileURL
        guard appURL.pathExtension.lowercased() == "app",
              FileManager.default.fileExists(atPath: appURL.path) else {
            onToast?("请拖入或选择一个有效的 .app 应用程序")
            return
        }

        isScanning = true
        statusMessage = "正在扫描应用与全盘残留清单…"
        let icon = NSWorkspace.shared.icon(forFile: appURL.path)
        icon.size = NSSize(width: 40, height: 40)
        targetIcon = icon

        workQueue.async { [weak self] in
            guard let self = self else { return }
            let info = Self.readAppMetadata(appURL: appURL)
            let items = Self.scanResiduals(for: info, includeAppBundle: true)
            let running = Self.checkAppRunning(bundleId: info.bundleId, appURL: appURL)
            let protected = self.isProtected(bundleId: info.bundleId, path: appURL.path)

            DispatchQueue.main.async {
                self.target = info
                self.residuals = items
                self.isTargetRunning = running
                self.isTargetProtected = protected
                self.isScanning = false
                self.statusMessage = items.isEmpty ? "未找到相关文件" : "共发现 \(items.count) 项（\(SystemMonitor.formatBytes(items.reduce(0) { $0 + $1.sizeBytes }))），删除将移入废纸篓可还原"
            }
        }
    }

    func pickAppToInspect() {
        DispatchQueue.main.async { [weak self] in
            let panel = NSOpenPanel()
            panel.title = "选择要彻底卸载的应用程序 (.app)"
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = false
            panel.treatsFilePackagesAsDirectories = false
            panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
            NSApp.activate(ignoringOtherApps: true)
            if panel.runModal() == .OK, let url = panel.url {
                self?.inspectApp(at: url)
            }
        }
    }

    func terminateTargetApp() {
        guard let t = target else { return }
        for app in NSWorkspace.shared.runningApplications {
            if (!t.bundleId.isEmpty && app.bundleIdentifier == t.bundleId) ||
               app.bundleURL?.standardizedFileURL == t.appURL {
                app.terminate()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
            self?.refreshTargetProtectionFlags()
        }
    }

    func refreshTargetProtectionFlags() {
        guard let t = target else { return }
        isTargetRunning = Self.checkAppRunning(bundleId: t.bundleId, appURL: t.appURL)
        isTargetProtected = isProtected(bundleId: t.bundleId, path: t.appURL.path)
    }

    func revealItemInFinder(_ item: AppResidualItem) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
    }

    // MARK: - 2. 将勾选项目安全移入废纸篓（100% 可还原，绝不硬删）
    func moveSelectedToTrash(completion: @escaping (String) -> Void) {
        guard let t = target else { return }
        refreshTargetProtectionFlags()
        if isTargetProtected {
            completion("该应用处于保护名单或系统核心目录，已阻止卸载")
            return
        }
        if protectRunningApps && isTargetRunning {
            completion("应用正在运行，请先点击「退出应用」后再卸载")
            return
        }
        let chosen = residuals.filter { $0.selected }
        guard !chosen.isEmpty else {
            completion("请先勾选要移入废纸篓的项目")
            return
        }

        isRemoving = true
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            var trashedCount = 0
            var freedBytes: Int64 = 0
            var failedItems: [AppResidualItem] = []

            for item in chosen {
                let url = URL(fileURLWithPath: item.path)
                guard fm.fileExists(atPath: item.path) else { continue }
                do {
                    var resulting: NSURL?
                    try fm.trashItem(at: url, resultingItemURL: &resulting)
                    trashedCount += 1
                    freedBytes += item.sizeBytes
                } catch {
                    failedItems.append(item)
                }
            }

            DispatchQueue.main.async {
                self.isRemoving = false
                let trashedPaths = Set(chosen.map { $0.path }).subtracting(Set(failedItems.map { $0.path }))
                self.residuals.removeAll { trashedPaths.contains($0.path) }
                if self.residuals.isEmpty {
                    self.clearTarget()
                }
                let msg: String
                if failedItems.isEmpty {
                    msg = "已将「\(t.name)」的 \(trashedCount) 项移入废纸篓（\(SystemMonitor.formatBytes(freedBytes))），可随时还原"
                } else {
                    msg = "已移入废纸篓 \(trashedCount) 项；\(failedItems.count) 项受系统/沙盒保护，请点放大镜在访达中手动处理"
                }
                self.onToast?(msg)
                completion(msg)
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    // MARK: - 3. 核心残留扫描规则（14 类 macOS 标准路径）
    private static func readAppMetadata(appURL: URL) -> InspectedAppTarget {
        let plistURL = appURL.appendingPathComponent("Contents/Info.plist")
        let dict = (NSDictionary(contentsOf: plistURL) as? [String: Any]) ?? [:]
        let bid = (dict["CFBundleIdentifier"] as? String) ?? ""
        let disp = (dict["CFBundleDisplayName"] as? String) ?? (dict["CFBundleName"] as? String) ?? appURL.deletingPathExtension().lastPathComponent
        let ver = (dict["CFBundleShortVersionString"] as? String) ?? (dict["CFBundleVersion"] as? String) ?? ""
        let masReceipt = appURL.appendingPathComponent("Contents/_MASReceipt/receipt").path
        let isMAS = FileManager.default.fileExists(atPath: masReceipt)
        let isSys = appURL.path.hasPrefix("/System/")
        return InspectedAppTarget(appURL: appURL, name: disp, bundleId: bid, version: ver, isAppStoreApp: isMAS, isSystemApp: isSys)
    }

    private static func checkAppRunning(bundleId: String, appURL: URL) -> Bool {
        for app in NSWorkspace.shared.runningApplications {
            if !bundleId.isEmpty && app.bundleIdentifier == bundleId { return true }
            if app.bundleURL?.standardizedFileURL == appURL.standardizedFileURL { return true }
        }
        return false
    }

    static func scanResiduals(for target: InspectedAppTarget, includeAppBundle: Bool) -> [AppResidualItem] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        let lib = "\(home)/Library"

        let bidLower = target.bundleId.lowercased()
        let rawName = target.appURL.deletingPathExtension().lastPathComponent
        let nameTokens: [String] = Array(Set([target.name, rawName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 3 }))
        let lowerNames = nameTokens.map { $0.lowercased() }
        // 去除常见泛词（避免如 "App" / "Mac" / "Helper" 误伤其他应用）
        let genericBlocklist: Set<String> = ["app", "mac", "pro", "lite", "helper", "client", "desktop", "studio", "apple", "system"]
        let safeNames = lowerNames.filter { !genericBlocklist.contains($0) && $0.count >= 4 }

        // 从 com.vendor.appname 提取最后一段精确词（长度 >= 5）
        var bidTail = ""
        if let last = bidLower.split(separator: ".").last, last.count >= 5, !genericBlocklist.contains(String(last)) {
            bidTail = String(last)
        }

        var found: [AppResidualItem] = []
        var seenPaths = Set<String>()

        func appendIfExists(_ path: String, kind: AppResidualKind, maybeShared: Bool = false, forceManual: Bool = false) {
            let std = (path as NSString).standardizingPath
            guard !seenPaths.contains(std), fm.fileExists(atPath: std) else { return }
            seenPaths.insert(std)
            let sz = allocatedDiskSize(atPath: std)
            let writable = fm.isDeletableFile(atPath: std)
            let manual = forceManual || !writable
            found.append(AppResidualItem(
                id: std,
                path: std,
                name: (std as NSString).lastPathComponent,
                kind: kind,
                sizeBytes: sz,
                selected: !manual && !maybeShared,
                requiresManualFinder: manual,
                maybeShared: maybeShared
            ))
        }

        if includeAppBundle {
            appendIfExists(target.appURL.path, kind: .appBundle, maybeShared: false, forceManual: target.isSystemApp)
        }

        // 扫描单层目录并匹配精确 bundleId 或严格应用名
        func scanDir(_ dirPath: String, kind: AppResidualKind, systemLevel: Bool = false) {
            guard let entries = try? fm.contentsOfDirectory(atPath: dirPath) else { return }
            for entry in entries {
                if entry.hasPrefix(".") { continue }
                let el = entry.lowercased()
                let baseNoExt = (el as NSString).deletingPathExtension
                var exactMatch = false
                var looseMatch = false

                if !bidLower.isEmpty {
                    if el == bidLower || baseNoExt == bidLower || el.hasPrefix(bidLower + ".") || el.hasPrefix(bidLower + "-") || el.contains("." + bidLower) {
                        exactMatch = true
                    }
                }
                if !exactMatch {
                    for nm in safeNames {
                        if el == nm || baseNoExt == nm || el == "\(nm).plist" || el == "\(nm).log" {
                            exactMatch = true
                            break
                        }
                        if kind == .groupContainers && !bidTail.isEmpty && el.contains("." + bidTail) {
                            looseMatch = true
                            break
                        }
                        if (kind == .launchAgent || kind == .logs) && el.contains(nm) {
                            looseMatch = true
                            break
                        }
                    }
                }

                if exactMatch || looseMatch {
                    let full = (dirPath as NSString).appendingPathComponent(entry)
                    appendIfExists(full, kind: kind, maybeShared: looseMatch, forceManual: systemLevel)
                }
            }
        }

        // 用户级 13 类路径
        scanDir("\(lib)/Application Support", kind: .appSupport)
        scanDir("\(lib)/Caches", kind: .caches)
        scanDir("\(lib)/Preferences", kind: .preferences)
        scanDir("\(lib)/Preferences/ByHost", kind: .preferences)
        scanDir("\(lib)/Containers", kind: .containers)
        scanDir("\(lib)/Group Containers", kind: .groupContainers)
        scanDir("\(lib)/Saved Application State", kind: .savedState)
        scanDir("\(lib)/Logs", kind: .logs)
        scanDir("\(lib)/Logs/DiagnosticReports", kind: .logs)
        scanDir("\(lib)/HTTPStorages", kind: .httpStorage)
        scanDir("\(lib)/WebKit", kind: .webKit)
        scanDir("\(lib)/Cookies", kind: .cookies)
        scanDir("\(lib)/LaunchAgents", kind: .launchAgent)
        scanDir("\(lib)/Application Scripts", kind: .scripts)

        // 系统级 /Library（如无写权限标记为仅定位手动处理，不强行提权）
        scanDir("/Library/Application Support", kind: .systemWide, systemLevel: true)
        scanDir("/Library/Caches", kind: .systemWide, systemLevel: true)
        scanDir("/Library/Preferences", kind: .systemWide, systemLevel: true)
        scanDir("/Library/LaunchAgents", kind: .systemWide, systemLevel: true)
        scanDir("/Library/LaunchDaemons", kind: .systemWide, systemLevel: true)

        // 应用本体排第一，其余按体积从大到小排序
        return found.sorted { a, b in
            if a.kind == .appBundle && b.kind != .appBundle { return true }
            if a.kind != .appBundle && b.kind == .appBundle { return false }
            return a.sizeBytes > b.sizeBytes
        }
    }

    static func allocatedDiskSize(atPath path: String) -> Int64 {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        var isDir: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDir) else { return 0 }
        if !isDir.boolValue {
            if let v = try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]) {
                return Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
            }
            return 0
        }
        var total: Int64 = 0
        if let enumerator = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey],
            options: []
        ) {
            for case let fileURL as URL in enumerator {
                if let v = try? fileURL.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .isRegularFileKey]),
                   v.isRegularFile == true {
                    total += Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? 0)
                }
            }
        }
        return total
    }

    // MARK: - 4. SmartDelete：零 CPU 内核级 ~/.Trash 监测（拖 App 进废纸篓自动弹窗提示清理残留）
    func startTrashWatcher() {
        stopTrashWatcher()
        let trashPath = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash").path
        guard FileManager.default.fileExists(atPath: trashPath) else { return }

        if let existing = try? FileManager.default.contentsOfDirectory(atPath: trashPath) {
            knownTrashedAppNames = Set(existing.filter { $0.lowercased().hasSuffix(".app") })
        }

        let fd = open(trashPath, O_EVTONLY)
        guard fd >= 0 else { return }
        trashFD = fd

        let src = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: .write, queue: trashQueue)
        src.setEventHandler { [weak self] in
            self?.handleTrashDirectoryChanged(trashPath: trashPath)
        }
        src.setCancelHandler { [weak self] in
            if let f = self?.trashFD, f >= 0 {
                close(f)
                self?.trashFD = -1
            }
        }
        trashSource = src
        src.resume()
    }

    func stopTrashWatcher() {
        trashSource?.cancel()
        trashSource = nil
        if trashFD >= 0 {
            close(trashFD)
            trashFD = -1
        }
    }

    private func handleTrashDirectoryChanged(trashPath: String) {
        guard let entries = try? FileManager.default.contentsOfDirectory(atPath: trashPath) else { return }
        let currentApps = Set(entries.filter { $0.lowercased().hasSuffix(".app") })
        let newlyTrashed = currentApps.subtracting(knownTrashedAppNames)
        knownTrashedAppNames = currentApps

        for appName in newlyTrashed {
            let trashedURL = URL(fileURLWithPath: (trashPath as NSString).appendingPathComponent(appName))
            let meta = Self.readAppMetadata(appURL: trashedURL)
            guard !isProtected(bundleId: meta.bundleId, path: trashedURL.path) else { continue }
            let leftovers = Self.scanResiduals(for: meta, includeAppBundle: false)
                .filter { !$0.requiresManualFinder }
            guard !leftovers.isEmpty else { continue }
            let payload = SmartDeleteAlertPayload(appName: meta.name, bundleId: meta.bundleId, leftovers: leftovers)
            DispatchQueue.main.async { [weak self] in
                self?.presentSmartDeletePanel(payload: payload, trashedAppURL: trashedURL)
            }
            break
        }
    }

    private func presentSmartDeletePanel(payload: SmartDeleteAlertPayload, trashedAppURL: URL) {
        dismissSmartDeletePanel()
        let w: CGFloat = 368
        let h: CGFloat = 176
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(x: screen.maxX - w - 18, y: screen.maxY - h - 18)

        let p = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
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
        p.isMovableByWindowBackground = true

        let view = SmartDeleteOfferView(
            payload: payload,
            onTrashLeftovers: { [weak self] in
                self?.trashSmartDeleteLeftovers(payload)
                self?.dismissSmartDeletePanel()
            },
            onReviewInApp: { [weak self] in
                self?.dismissSmartDeletePanel()
                self?.onInspectFromSmartDelete?(trashedAppURL)
            },
            onDismiss: { [weak self] in
                self?.dismissSmartDeletePanel()
            }
        )
        let hc = NSHostingController(rootView: view)
        hc.preferredContentSize = NSSize(width: w, height: h)
        p.contentViewController = hc
        p.setFrameOrigin(origin)
        smartDeletePanel = p
        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
        NSSound(named: "Glass")?.play()
    }

    private func trashSmartDeleteLeftovers(_ payload: SmartDeleteAlertPayload) {
        workQueue.async { [weak self] in
            let fm = FileManager.default
            var count = 0
            var bytes: Int64 = 0
            for item in payload.leftovers where !item.maybeShared {
                let u = URL(fileURLWithPath: item.path)
                if fm.fileExists(atPath: item.path) {
                    var res: NSURL?
                    if (try? fm.trashItem(at: u, resultingItemURL: &res)) != nil {
                        count += 1
                        bytes += item.sizeBytes
                    }
                }
            }
            DispatchQueue.main.async {
                self?.onToast?("SmartDelete 已将「\(payload.appName)」的 \(count) 项残留（\(SystemMonitor.formatBytes(bytes))）移入废纸篓")
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    func dismissSmartDeletePanel() {
        smartDeletePanel?.orderOut(nil)
        smartDeletePanel?.contentViewController = nil
        smartDeletePanel = nil
    }
}

/// SmartDelete 废纸篓联动残留清理浮窗（v5 烟熏曜石质感）
struct SmartDeleteOfferView: View {
    @Environment(\.colorScheme) private var colorScheme
    let payload: SmartDeleteAlertPayload
    var onTrashLeftovers: () -> Void
    var onReviewInApp: () -> Void
    var onDismiss: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        let accent = Color(red: 1.0, green: 0.44, blue: 0.36)
        ZStack {
            VisualEffectBackdrop(isDark: isDark)
            (isDark
             ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.94), Color(red: 0.075, green: 0.082, blue: 0.108).opacity(0.95)], startPoint: .top, endPoint: .bottom)
             : LinearGradient(colors: [Color.white.opacity(0.96), Color(red: 0.975, green: 0.980, blue: 0.992).opacity(0.96)], startPoint: .top, endPoint: .bottom))

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    ZStack {
                        Circle().fill(accent.opacity(0.18)).frame(width: 32, height: 32)
                        Image(systemName: "trash.slash.fill").font(.system(size: 13.5, weight: .semibold)).foregroundColor(accent)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SmartDelete 发现卸载残留")
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.primary)
                        Text("「\(payload.appName)」已移入废纸篓")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button(action: onDismiss) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }

                Text("检测到 \(payload.leftovers.count) 项关联残留（共 \(SystemMonitor.formatBytes(payload.totalBytes))，含偏好配置/缓存/支持目录）。全部操作均移入废纸篓，随时可还原。")
                    .font(.system(size: 10.8))
                    .foregroundColor(.secondary)
                    .lineSpacing(2)

                HStack(spacing: 8) {
                    Button(action: onReviewInApp) {
                        Text("逐项查看清单")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7.5)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)

                    Button(action: onTrashLeftovers) {
                        Text("移入废纸篓")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7.5)
                            .background(Capsule().fill(isDark ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12)))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .frame(width: 368, height: 176)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(isDark ? 0.20 : 0.12), lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }
}
