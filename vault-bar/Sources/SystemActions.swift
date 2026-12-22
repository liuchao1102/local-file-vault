import Foundation
import AppKit
import SwiftUI
import Vision
import ImageIO
import IOKit.pwr_mgt
import CoreImage
import CoreWLAN
import IOBluetooth
import Darwin

/// 线程安全共享日期格式化器（避免在 SwiftUI 渲染/定时器热路径重复分配高开销的 DateFormatter）
enum SharedFormatters {
    private static let lock = NSLock()
    private static let fileTimestampFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd_HHmmss"
        return f
    }()
    private static let dayKeyFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    private static let logTimeFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()
    private static var hmCache: [String: DateFormatter] = [:]

    static func fileTimestamp(_ date: Date = Date()) -> String {
        lock.lock()
        defer { lock.unlock() }
        return fileTimestampFmt.string(from: date)
    }

    static func dayKey(_ date: Date = Date()) -> String {
        lock.lock()
        defer { lock.unlock() }
        return dayKeyFmt.string(from: date)
    }

    static func logTime(_ date: Date = Date()) -> String {
        lock.lock()
        defer { lock.unlock() }
        return logTimeFmt.string(from: date)
    }

    static func hm(_ date: Date = Date(), tzIdentifier: String? = nil) -> String {
        lock.lock()
        defer { lock.unlock() }
        let key = tzIdentifier ?? "__local__"
        let fmt: DateFormatter
        if let cached = hmCache[key] {
            fmt = cached
        } else {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "HH:mm"
            if let tzId = tzIdentifier, let tz = TimeZone(identifier: tzId) {
                f.timeZone = tz
            }
            hmCache[key] = f
            fmt = f
        }
        return fmt.string(from: date)
    }
}

/// 原生进程内 AppleScript 执行器（零 fork/exec 子进程开销；仅在极少数脚本失败时按需回退 osascript）
enum AppleScriptRunner {
    private static let lock = NSLock()

    @discardableResult
    static func run(_ source: String, fallbackToCLI: Bool = false) -> String {
        lock.lock()
        var errInfo: NSDictionary?
        let descriptor = NSAppleScript(source: source)?.executeAndReturnError(&errInfo)
        lock.unlock()

        if errInfo == nil {
            if let s = descriptor?.stringValue {
                return s
            }
            if let desc = descriptor {
                // 处理列表返回值（如 {output volume, output muted}）
                let count = desc.numberOfItems
                if count > 0 {
                    var items: [String] = []
                    for i in 1...count {
                        if let item = desc.atIndex(i) {
                            items.append(item.stringValue ?? "\(item.int32Value)")
                        }
                    }
                    return items.joined(separator: ", ")
                }
            }
            return ""
        }

        if fallbackToCLI {
            return ShellRunner.run("/usr/bin/osascript", args: ["-e", source], timeout: 2.0)
        }
        return ""
    }
}

enum ShellRunner {
    @discardableResult
    static func run(_ executable: String, args: [String] = [], timeout: TimeInterval = 5.0) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe
        defer {
            try? outPipe.fileHandleForReading.close()
            try? outPipe.fileHandleForWriting.close()
            try? errPipe.fileHandleForReading.close()
            try? errPipe.fileHandleForWriting.close()
        }
        do {
            try proc.run()
            var outputData = Data()
            let readGroup = DispatchGroup()
            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                outputData = outPipe.fileHandleForReading.readDataToEndOfFile()
                readGroup.leave()
            }
            if readGroup.wait(timeout: .now() + timeout) == .timedOut {
                if proc.isRunning {
                    let pid = proc.processIdentifier
                    proc.terminate()
                    let deadline = Date().addingTimeInterval(0.3)
                    while proc.isRunning && Date() < deadline {
                        Thread.sleep(forTimeInterval: 0.03)
                    }
                    if proc.isRunning {
                        kill(pid, SIGKILL)
                    }
                }
            }
            if proc.isRunning { proc.waitUntilExit() }
            return String(data: outputData, encoding: .utf8) ?? ""
        } catch {
            return ""
        }
    }
}

struct ListeningPort: Identifiable, Hashable {
    let pid: Int32
    let process: String
    let port: Int
    let address: String
    var id: String { "\(pid)-\(port)-\(address)" }
}

struct WiFiNetworkItem: Identifiable, Hashable {
    let ssid: String
    let rssi: Int
    let isSecured: Bool
    let isCurrent: Bool
    let isKnown: Bool
    var id: String { ssid }
}

enum AirDropMode: String, CaseIterable, Equatable {
    case off = "Off"
    case contactsOnly = "Contacts Only"
    case everyone = "Everyone"

    var title: String {
        switch self {
        case .off:          return "接收关闭"
        case .contactsOnly: return "仅限联系人"
        case .everyone:     return "所有人"
        }
    }

    var subtitle: String {
        switch self {
        case .off:          return "关闭后附近设备无法通过隔空投送发现此 Mac"
        case .contactsOnly: return "仅通讯录中的联系人可发现此 Mac"
        case .everyone:     return "附近的所有 Apple 设备均可发现此 Mac"
        }
    }
}

struct PairedBluetoothItem: Identifiable, Hashable {
    let address: String
    let name: String
    let isConnected: Bool
    let icon: String
    let batteryPercent: Int?
    var id: String { address }
}

final class SystemActions: ObservableObject {
    @Published var keepAwakeMode: String = "off" // "off" | "30m" | "2h" | "forever"
    @Published var keepAwakeUntil: Date? = nil
    @Published var desktopHidden: Bool = false
    @Published var showHiddenFiles: Bool = false
    @Published var isDarkAppearance: Bool = true
    @Published var isMuted: Bool = false
    @Published var wifiEnabled: Bool = true
    @Published var wifiName: String = ""
    @Published var bluetoothEnabled: Bool = true
    @Published var airDropMode: AirDropMode = .contactsOnly
    var airDropEnabled: Bool { airDropMode != .off }
    @Published var scannedWiFiNetworks: [WiFiNetworkItem] = []
    @Published var isScanningWiFi: Bool = false
    @Published var connectingWiFiSSID: String? = nil
    @Published var pairedBluetoothDevices: [PairedBluetoothItem] = []
    @Published var togglingBTAddress: String? = nil
    @Published var launchAtLogin: Bool = false
    @Published var pickedColors: [String] = []
    @Published var localIP: String = "未连接"
    @Published var proxyStatus: String = "未开启"
    @Published var listeningPorts: [ListeningPort] = []
    @Published var toastMessage: String? = nil

    // 番茄钟 / 计时器（正计时+倒计时）/ 喝水提醒
    @Published var pomoPhase: String = "focus" // "focus" | "shortBreak" | "longBreak"
    @Published var pomoRemainingSec: Int = 0
    @Published var pomoTotalSec: Int = 0
    @Published var pomoRunning: Bool = false
    @Published var pomoCompletedToday: Int = 0

    @Published var countdownRemainingSec: Int = 0
    @Published var countdownTotalSec: Int = 0
    @Published var countdownRunning: Bool = false

    @Published var stopwatchElapsedSec: Int = 0
    @Published var stopwatchRunning: Bool = false

    @Published var waterEnabled: Bool = false
    @Published var waterIntervalMin: Int = 45
    @Published var waterRemainingSec: Int = 0
    @Published var waterCupsToday: Int = 0
    let waterDailyGoal: Int = 8

    @Published var timerTickPulse: Int = 0

    // 快捷多语种翻译
    static let translateLangs: [(code: String, name: String)] = [
        ("auto", "自动检测"),
        ("zh-CN", "简体中文"),
        ("en", "English"),
        ("ja", "日本語"),
        ("ko", "한국어"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("es", "Español"),
        ("ru", "Русский")
    ]
    static let translateTargetLangs: [(code: String, name: String)] = [
        ("zh-CN", "简体中文"),
        ("en", "English"),
        ("ja", "日本語"),
        ("ko", "한국어"),
        ("fr", "Français"),
        ("de", "Deutsch"),
        ("es", "Español"),
        ("ru", "Русский")
    ]
    @Published var translateInput: String = ""
    @Published var translateOutput: String = ""
    @Published var translateFromLang: String = "auto"
    @Published var translateToLang: String = "zh-CN"
    @Published var translateDetectedLabel: String = ""
    @Published var translateLatencyLabel: String = ""
    @Published var isTranslating: Bool = false

    /// 供 OCR 浮窗一键跳转翻译弹窗的回调（由 PopoverView 注入）
    var onOpenTranslatorRequested: (() -> Void)?

    // 极速持久化连接池（直连 + 代理双路并发竞速 + 0ms 内存缓存）
    private let directTranslateSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3.8
        cfg.timeoutIntervalForResource = 5.0
        cfg.connectionProxyDictionary = [:] // 直连绕过慢代理，Edge 翻译稳定 180~500ms！
        cfg.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: cfg)
    }()
    private let proxyTranslateSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 3.8
        cfg.timeoutIntervalForResource = 5.0
        cfg.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: cfg)
    }()
    private var translateCache: [String: (output: String, detected: String)] = [:]
    private var translateRequestSeq: Int = 0
    private var translateDebounceWork: DispatchWorkItem?
    private var ocrResultPanel: NSPanel?
    private var ocrProgressPanel: NSPanel?
    private var ocrProgressTimer: Timer?
    private var ocrProgressState: OCRProgressHUDState?
    private var ocrKeyMonitor: Any?

    private final class OCRProgressHUDState: ObservableObject {
        @Published var title: String
        @Published var elapsedSeconds: Int = 0
        init(title: String) { self.title = title }
    }
    private var translatorPanel: NSPanel?
    private var translatorKeyMonitor: Any?
    private var floatingToastPanel: NSPanel?
    private var isCapturingScreen: Bool = false
    weak var defaultClipboard: ClipboardManager?

    private var assertionID: IOPMAssertionID = 0
    private var awakeTimer: Timer?
    private var sharedSecTimer: Timer?
    private var toastTimer: Timer?
    private var finderSyncTimer: Timer?
    private var appActivateObserver: NSObjectProtocol?
    private var isPanelCurrentlyVisible: Bool = false
    private var hasActiveControlWidgets: Bool = false
    private var lastActiveAirDropMode: AirDropMode = .everyone
    private var lastConnectedSSID: String = ""
    private var btObserver: BluetoothConnectObserver?
    private var btRefreshSeq: Int = 0

    private final class BluetoothConnectObserver: NSObject {
        private var connectNotif: IOBluetoothUserNotification?
        private var onChange: () -> Void

        init(onChange: @escaping () -> Void) {
            self.onChange = onChange
            super.init()
            self.connectNotif = IOBluetoothDevice.register(
                forConnectNotifications: self,
                selector: #selector(deviceConnected(_:device:))
            )
            // 同时为启动时已连接的设备挂接断开通知
            if let paired = IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice] {
                for dev in paired where dev.isConnected() {
                    dev.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))
                }
            }
        }

        deinit {
            connectNotif?.unregister()
        }

        @objc private func deviceConnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
            device?.register(forDisconnectNotification: self, selector: #selector(deviceDisconnected(_:device:)))
            onChange()
        }

        @objc private func deviceDisconnected(_ notification: IOBluetoothUserNotification?, device: IOBluetoothDevice?) {
            onChange()
        }
    }

    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.vault.bar.plist")
    }

    init() {
        loadDailyWellnessState()
        syncFinderPrefsQuick()
        refreshStates()
        appActivateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.syncFinderPrefsQuick()
        }
        btObserver = BluetoothConnectObserver { [weak self] in
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                self?.refreshPairedBluetoothDevices()
            }
        }
        // 启动 10 秒后在后台低优先级静默预热一次 Vision OCR 神经引擎缓存，彻底消除首次截图 OCR 30~60s 冷启动卡顿
        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 10.0) {
            Self.prewarmVisionOCRCache()
        }
    }

    deinit {
        if let obs = appActivateObserver {
            NSWorkspace.shared.notificationCenter.removeObserver(obs)
        }
        finderSyncTimer?.invalidate()
        disableKeepAwake()
    }

    /// 零子进程实时读取 Finder 偏好（双向同步 Cmd+Shift+. 与桌面图标状态）
    private func readFinderBoolPref(_ key: String, defaultValue: Bool) -> Bool {
        let domain = "com.apple.finder" as CFString
        CFPreferencesAppSynchronize(domain)
        guard let raw = CFPreferencesCopyAppValue(key as CFString, domain) else { return defaultValue }
        if let b = raw as? Bool { return b }
        if let n = raw as? NSNumber { return n.boolValue }
        if let s = raw as? String {
            let lower = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if lower == "1" || lower == "true" || lower == "yes" { return true }
            if lower == "0" || lower == "false" || lower == "no" { return false }
        }
        return defaultValue
    }

    /// 零子进程实时读取隔空投送（com.apple.sharingd DiscoverableMode）状态
    private func readAirDropModePref() -> AirDropMode {
        let domain = "com.apple.sharingd" as CFString
        CFPreferencesAppSynchronize(domain)
        if let raw = CFPreferencesCopyAppValue("DiscoverableMode" as CFString, domain) as? String {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.caseInsensitiveCompare("Off") == .orderedSame { return .off }
            if trimmed.caseInsensitiveCompare("Everyone") == .orderedSame { return .everyone }
            if trimmed.caseInsensitiveCompare("Contacts Only") == .orderedSame { return .contactsOnly }
        }
        return .contactsOnly
    }

    func syncFinderPrefsQuick() {
        let showHidden = readFinderBoolPref("AppleShowAllFiles", defaultValue: false)
        let createDesk = readFinderBoolPref("CreateDesktop", defaultValue: true)
        let deskHidden = !createDesk
        let wifiIface = CWWiFiClient.shared().interface()
        let wifiOn = wifiIface?.powerOn() ?? true
        let ssid = wifiIface?.ssid() ?? ""
        let btOn = (IOBluetoothHostController.default()?.powerState.rawValue ?? 1) != 0
        let adMode = readAirDropModePref()
        let apply = {
            if self.showHiddenFiles != showHidden { self.showHiddenFiles = showHidden }
            if self.desktopHidden != deskHidden { self.desktopHidden = deskHidden }
            if self.wifiEnabled != wifiOn { self.wifiEnabled = wifiOn }
            if !wifiOn {
                if !self.wifiName.isEmpty { self.wifiName = "" }
            } else if !ssid.isEmpty && self.wifiName != ssid {
                self.wifiName = ssid
            }
            if self.bluetoothEnabled != btOn { self.bluetoothEnabled = btOn }
            if self.airDropMode != adMode {
                self.airDropMode = adMode
                if adMode != .off { self.lastActiveAirDropMode = adMode }
            }
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    /// 面板展开或桌面控制小组件存活期间按轻量零子进程轮询系统开关状态，全部关闭后停表零功耗
    func setPanelVisible(_ visible: Bool) {
        isPanelCurrentlyVisible = visible
        updateQuickSyncTimer()
    }

    func setControlWidgetsActive(_ active: Bool) {
        hasActiveControlWidgets = active
        updateQuickSyncTimer()
    }

    private func updateQuickSyncTimer() {
        finderSyncTimer?.invalidate()
        finderSyncTimer = nil
        guard isPanelCurrentlyVisible || hasActiveControlWidgets else { return }
        syncFinderPrefsQuick()
        let interval: TimeInterval = isPanelCurrentlyVisible ? 1.3 : 2.5
        let t = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            self?.syncFinderPrefsQuick()
        }
        t.tolerance = 0.4
        finderSyncTimer = t
    }

    /// 空闲内存回收：释放临时监听端口列表、扫描 Wi-Fi 列表与过大翻译缓存
    func reclaimIdleMemory() {
        DispatchQueue.main.async {
            if !self.listeningPorts.isEmpty {
                self.listeningPorts.removeAll(keepingCapacity: false)
            }
            if !self.scannedWiFiNetworks.isEmpty {
                self.scannedWiFiNetworks.removeAll(keepingCapacity: false)
            }
            if self.translateCache.count > 12 {
                self.translateCache.removeAll(keepingCapacity: false)
            }
        }
    }

    /// 按鼠标当前所在的显示器返回目标屏幕（多屏下 OCR/翻译/HUD 弹窗始终出现在当前操作屏）
    private func activePointerScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        if let hit = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            return hit
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    func applyFloatingPanelsAppearance(isDark: Bool) {
        let app = NSAppearance(named: isDark ? .darkAqua : .aqua)
        ocrResultPanel?.appearance = app
        translatorPanel?.appearance = app
        floatingToastPanel?.appearance = app
    }

    private func dismissFloatingToastPanel() {
        if let p = floatingToastPanel {
            p.orderOut(nil)
            p.contentViewController = nil
            floatingToastPanel = nil
        }
    }

    private func showFloatingToastHUD(_ msg: String) {
        dismissFloatingToastPanel()
        let isDark = isDarkAppearance
        let view = FloatingHUDToastView(message: msg, isDark: isDark)
        let hc = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        let fitSize: NSSize
        if #available(macOS 13.0, *) {
            fitSize = hc.sizeThatFits(in: NSSize(width: 420, height: 48))
        } else {
            fitSize = hc.view.fittingSize
        }
        let w = min(420, max(160, ceil(fitSize.width) + 6))
        let h = max(34, ceil(fitSize.height) + 4)
        let vf = activePointerScreen().visibleFrame
        let origin = NSPoint(x: round(vf.midX - w / 2), y: round(vf.minY + 46))

        let p = NSPanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.ignoresMouseEvents = true
        p.level = .statusBar
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        hc.preferredContentSize = NSSize(width: w, height: h)
        p.contentViewController = hc
        p.setContentSize(NSSize(width: w, height: h))
        p.setFrameOrigin(origin)
        floatingToastPanel = p
        p.orderFrontRegardless()
    }

    func showToast(_ msg: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.toastMessage = msg
            if !self.isPanelCurrentlyVisible {
                self.showFloatingToastHUD(msg)
            }
            self.toastTimer?.invalidate()
            self.toastTimer = Timer.scheduledTimer(withTimeInterval: 2.6, repeats: false) { [weak self] _ in
                self?.toastMessage = nil
                self?.dismissFloatingToastPanel()
            }
        }
    }

    func refreshStates() {
        syncFinderPrefsQuick()
        DispatchQueue.global(qos: .utility).async {
            let showAll = self.readFinderBoolPref("AppleShowAllFiles", defaultValue: false)
            let createDesk = self.readFinderBoolPref("CreateDesktop", defaultValue: true)
            let style = (UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String) ?? ""
            let dark = style.lowercased() == "dark"
            let muted = AudioBluetoothManager.readSystemVolume().1
            let lan = self.readLocalIP()
            let proxy = self.readProxySummary()
            let autostart = FileManager.default.fileExists(atPath: self.launchAgentURL.path)

            DispatchQueue.main.async {
                self.desktopHidden = !createDesk
                self.showHiddenFiles = showAll
                self.isDarkAppearance = dark
                self.isMuted = muted
                self.localIP = lan
                self.proxyStatus = proxy
                self.launchAtLogin = autostart
            }
        }
    }

    // MARK: - 防休眠（原生 IOKit IOPMAssertion，支持多档预设与自定义分钟时长，零子进程）
    var keepAwakeRemainingText: String {
        guard keepAwakeMode != "off" else { return "当前已关闭" }
        guard let until = keepAwakeUntil else { return "持续常亮中" }
        let rem = max(0, Int(until.timeIntervalSinceNow))
        let h = rem / 3600
        let m = (rem % 3600) / 60
        if h > 0 {
            return "剩余 \(h)小时\(m)分"
        }
        return "剩余 \(max(1, m)) 分钟"
    }

    func setKeepAwakeCustomMinutes(_ minutes: Int) {
        let clamped = max(1, min(1440, minutes))
        if clamped % 60 == 0 && clamped >= 60 {
            setKeepAwake(mode: "\(clamped / 60)h")
        } else {
            setKeepAwake(mode: "\(clamped)m")
        }
    }

    func setKeepAwake(mode: String) {
        disableKeepAwake()
        guard mode != "off" else {
            showToast("已关闭防休眠")
            return
        }
        let reason = "Vault Bar Keep Awake" as CFString
        let res = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason,
            &assertionID
        )
        guard res == kIOReturnSuccess else {
            showToast("开启防休眠失败")
            return
        }
        keepAwakeMode = mode
        if mode == "forever" {
            keepAwakeUntil = nil
            showToast("防休眠已开启：持续常亮")
        } else if mode.hasSuffix("h"), let hrs = Int(mode.dropLast()), hrs > 0 {
            let secs = TimeInterval(hrs * 3600)
            keepAwakeUntil = Date().addingTimeInterval(secs)
            scheduleAwakeStop(seconds: secs)
            showToast("防休眠已开启：\(hrs) 小时")
        } else if mode.hasSuffix("m"), let mins = Int(mode.dropLast()), mins > 0 {
            let secs = TimeInterval(mins * 60)
            keepAwakeUntil = Date().addingTimeInterval(secs)
            scheduleAwakeStop(seconds: secs)
            showToast("防休眠已开启：\(mins) 分钟")
        } else {
            keepAwakeUntil = nil
            showToast("防休眠已开启：持续常亮")
        }
    }

    private func scheduleAwakeStop(seconds: TimeInterval) {
        awakeTimer?.invalidate()
        awakeTimer = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
            self?.disableKeepAwake()
            self?.showToast("防休眠定时结束")
        }
    }

    func disableKeepAwake() {
        awakeTimer?.invalidate()
        awakeTimer = nil
        if assertionID != 0 {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
        }
        keepAwakeMode = "off"
        keepAwakeUntil = nil
    }

    // MARK: - 系统高频开关
    func toggleDesktopIcons() {
        // 先与系统实时对齐，再取反写入，确保双向状态一致
        let currentHidden = !readFinderBoolPref("CreateDesktop", defaultValue: true)
        let nextHidden = !currentHidden
        desktopHidden = nextHidden
        DispatchQueue.global(qos: .userInitiated).async {
            let domain = "com.apple.finder" as CFString
            CFPreferencesSetAppValue("CreateDesktop" as CFString, (!nextHidden) as CFBoolean, domain)
            CFPreferencesAppSynchronize(domain)
            ShellRunner.run("/usr/bin/defaults", args: ["write", "com.apple.finder", "CreateDesktop", "-bool", nextHidden ? "false" : "true"])
            ShellRunner.run("/usr/bin/killall", args: ["Finder"])
            self.showToast(nextHidden ? "已隐藏桌面图标（演示模式）" : "已恢复显示桌面图标")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                self.syncFinderPrefsQuick()
            }
        }
    }

    func toggleHiddenFiles() {
        // 先读取 macOS Finder 当前真实状态再取反，彻底双向同步（兼容访达快捷键 Cmd+Shift+.）
        let currentShow = readFinderBoolPref("AppleShowAllFiles", defaultValue: false)
        let nextShow = !currentShow
        showHiddenFiles = nextShow
        DispatchQueue.global(qos: .userInitiated).async {
            let domain = "com.apple.finder" as CFString
            CFPreferencesSetAppValue("AppleShowAllFiles" as CFString, nextShow as CFBoolean, domain)
            CFPreferencesAppSynchronize(domain)
            ShellRunner.run("/usr/bin/defaults", args: ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", nextShow ? "true" : "false"])
            ShellRunner.run("/usr/bin/killall", args: ["Finder"])
            self.showToast(nextShow ? "已显示隐藏文件 (.env / .git)" : "已隐藏系统隐藏文件")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                self.syncFinderPrefsQuick()
            }
        }
    }

    func toggleAppearance() {
        let nextDark = !isDarkAppearance
        isDarkAppearance = nextDark
        DispatchQueue.global(qos: .userInitiated).async {
            AppleScriptRunner.run("tell application \"System Events\" to tell appearance preferences to set dark mode to \(nextDark ? "true" : "false")", fallbackToCLI: true)
            self.showToast(nextDark ? "已切换为深色外观" : "已切换为浅色外观")
        }
    }

    func toggleMute() {
        let nextMuted = !isMuted
        isMuted = nextMuted
        DispatchQueue.global(qos: .userInitiated).async {
            AudioBluetoothManager.writeSystemMute(nextMuted)
            self.showToast(nextMuted ? "系统已静音" : "已取消静音")
        }
    }

    func sleepDisplay() {
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/pmset", args: ["displaysleepnow"])
        }
    }

    // MARK: - Wi-Fi / 蓝牙 / 隔空投送 / 锁屏（原生 CoreWLAN + IOBluetooth，零常驻开销）
    func toggleWiFi() {
        let nextOn = !wifiEnabled
        wifiEnabled = nextOn
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var ok = false
            if let iface = CWWiFiClient.shared().interface() {
                if (try? iface.setPower(nextOn)) != nil {
                    ok = true
                } else if let dev = iface.interfaceName, !dev.isEmpty {
                    let out = ShellRunner.run("/usr/sbin/networksetup", args: ["-setairportpower", dev, nextOn ? "on" : "off"], timeout: 4.0)
                    ok = !out.lowercased().contains("error")
                }
            }
            if !ok {
                let fallbackDev = CWWiFiClient.shared().interface()?.interfaceName ?? "en0"
                _ = ShellRunner.run("/usr/sbin/networksetup", args: ["-setairportpower", fallbackDev, nextOn ? "on" : "off"], timeout: 4.0)
            }
            self?.showToast(nextOn ? "已开启 Wi-Fi" : "已关闭 Wi-Fi")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self?.syncFinderPrefsQuick()
            }
        }
    }

    func toggleBluetooth() {
        let nextOn = !bluetoothEnabled
        bluetoothEnabled = nextOn
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            var switched = false
            if let handle = dlopen("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", RTLD_LAZY),
               let sym = dlsym(handle, "IOBluetoothPreferenceSetControllerPowerState") {
                typealias SetBTFunc = @convention(c) (Int32) -> Void
                let fn = unsafeBitCast(sym, to: SetBTFunc.self)
                fn(nextOn ? 1 : 0)
                switched = true
            }
            if switched {
                self?.showToast(nextOn ? "已开启蓝牙" : "已关闭蓝牙")
            } else {
                self?.openBluetoothSettings()
                self?.showToast("已打开系统蓝牙设置")
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) {
                self?.syncFinderPrefsQuick()
            }
        }
    }

    /// 苹果原生隔空投送开关与可见范围切换（接收关闭 / 仅限联系人 / 所有人）
    func setAirDropMode(_ mode: AirDropMode) {
        if mode != .off {
            lastActiveAirDropMode = mode
        }
        airDropMode = mode
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let domain = "com.apple.sharingd" as CFString
            CFPreferencesSetAppValue("DiscoverableMode" as CFString, mode.rawValue as CFString, domain)
            CFPreferencesAppSynchronize(domain)
            _ = ShellRunner.run("/usr/bin/defaults", args: ["write", "com.apple.sharingd", "DiscoverableMode", "-string", mode.rawValue], timeout: 2.5)
            // 重启 sharingd 使系统控制中心与访达隔空投送立即双向生效
            _ = ShellRunner.run("/usr/bin/killall", args: ["sharingd"], timeout: 2.0)
            self?.showToast("隔空投送：\(mode.title)")
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                self?.syncFinderPrefsQuick()
            }
        }
    }

    func toggleAirDrop() {
        if airDropMode == .off {
            let target = (lastActiveAirDropMode == .off) ? .contactsOnly : lastActiveAirDropMode
            setAirDropMode(target)
        } else {
            setAirDropMode(.off)
        }
    }

    func openAirDrop() {
        openAirDropFinder()
    }

    func openAirDropFinder() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            ShellRunner.run("/usr/bin/osascript", args: [
                "-e", "tell application \"Finder\" to activate",
                "-e", "tell application \"System Events\" to keystroke \"R\" using {command down, shift down}"
            ], timeout: 2.5)
            self?.showToast("已在访达中打开隔空投送")
        }
    }

    func openAirDropSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.AirDrop-Handoff-Settings.extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func lockScreen() {
        DispatchQueue.global(qos: .userInitiated).async {
            // 通过原生 SACLockScreenImmediate 立即安全锁屏（失败回退 Ctrl+Cmd+Q）
            if let handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY),
               let sym = dlsym(handle, "SACLockScreenImmediate") {
                typealias LockFn = @convention(c) () -> Void
                let fn = unsafeBitCast(sym, to: LockFn.self)
                fn()
                return
            }
            ShellRunner.run("/usr/bin/osascript", args: [
                "-e", "tell application \"System Events\" to keystroke \"q\" using {control down, command down}"
            ], timeout: 2.5)
        }
    }

    func openWiFiSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.wifi-settings-extension") {
            NSWorkspace.shared.open(url)
        }
    }

    func openBluetoothSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Wi-Fi 列表扫描与一键切换（CoreWLAN + networksetup 回退）
    private var cachedCWNetworks: [String: CWNetwork] = [:]

    func scanWiFiNetworks() {
        guard !isScanningWiFi else { return }
        DispatchQueue.main.async { self.isScanningWiFi = true }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let iface = CWWiFiClient.shared().interface()
            let powerOn = iface?.powerOn() ?? false
            var currentSSID = iface?.ssid() ?? ""
            if currentSSID.isEmpty, let dev = iface?.interfaceName {
                let sumOut = ShellRunner.run("/usr/sbin/ipconfig", args: ["getsummary", dev], timeout: 2.0)
                for line in sumOut.split(whereSeparator: \.isNewline) {
                    let trimmed = line.trimmingCharacters(in: .whitespaces)
                    if trimmed.hasPrefix("SSID :") {
                        let candidate = trimmed.replacingOccurrences(of: "SSID :", with: "").trimmingCharacters(in: .whitespaces)
                        if !candidate.isEmpty && candidate != "<redacted>" {
                            currentSSID = candidate
                        }
                    }
                }
            }

            var bestBySSID: [String: (rssi: Int, secured: Bool, net: CWNetwork?)] = [:]
            if powerOn, let nets = try? iface?.scanForNetworks(withName: nil) {
                for n in nets {
                    guard let ssid = n.ssid, !ssid.isEmpty else { continue }
                    let secured = n.supportsSecurity(.wpaPersonal) || n.supportsSecurity(.wpa2Personal) || n.supportsSecurity(.wpa3Personal) || n.supportsSecurity(.wpaEnterprise) || n.supportsSecurity(.wpa2Enterprise)
                    if let prev = bestBySSID[ssid] {
                        if n.rssiValue > prev.rssi {
                            bestBySSID[ssid] = (n.rssiValue, secured, n)
                        }
                    } else {
                        bestBySSID[ssid] = (n.rssiValue, secured, n)
                    }
                }
            }

            // 合并系统已保存的偏好 Wi-Fi，精准区分「已知网络」与「其他网络」（还原苹果原生控制中心结构）
            var prefLines: [String] = []
            if let dev = iface?.interfaceName {
                let prefOut = ShellRunner.run("/usr/sbin/networksetup", args: ["-listpreferredwirelessnetworks", dev], timeout: 2.5)
                prefLines = prefOut.split(whereSeparator: \.isNewline).dropFirst().map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                for ssid in prefLines.prefix(12) where bestBySSID[ssid] == nil {
                    bestBySSID[ssid] = (-85, true, nil)
                }
            }
            let prefSet = Set(prefLines)

            // macOS 14+ 未授权定位时会隐藏 iface.ssid()：通过当前关联信道 + 偏好列表自动推断当前已连网络
            let isAssociated = powerOn && (iface?.wlanChannel() != nil || (iface?.transmitRate() ?? 0) > 0)
            if currentSSID.isEmpty && isAssociated {
                if !self.lastConnectedSSID.isEmpty && bestBySSID[self.lastConnectedSSID] != nil {
                    currentSSID = self.lastConnectedSSID
                } else if let activeCh = iface?.wlanChannel()?.channelNumber,
                          let matched = prefLines.first(where: { bestBySSID[$0]?.net?.wlanChannel?.channelNumber == activeCh }) {
                    currentSSID = matched
                } else if let visiblePref = prefLines.first(where: { bestBySSID[$0]?.net != nil }) {
                    currentSSID = visiblePref
                } else if let firstPref = prefLines.first {
                    currentSSID = firstPref
                }
            }

            var cwMap: [String: CWNetwork] = [:]
            var items: [WiFiNetworkItem] = []
            for (ssid, info) in bestBySSID {
                if let net = info.net { cwMap[ssid] = net }
                let isCur = !currentSSID.isEmpty && ssid == currentSSID
                let known = isCur || prefSet.contains(ssid)
                items.append(WiFiNetworkItem(
                    ssid: ssid,
                    rssi: info.rssi,
                    isSecured: info.secured,
                    isCurrent: isCur,
                    isKnown: known
                ))
            }
            items.sort { a, b in
                if a.isCurrent != b.isCurrent { return a.isCurrent }
                if a.isKnown != b.isKnown { return a.isKnown }
                return a.rssi > b.rssi
            }

            DispatchQueue.main.async {
                self.cachedCWNetworks = cwMap
                self.wifiEnabled = powerOn
                if !currentSSID.isEmpty {
                    self.wifiName = currentSSID
                    self.lastConnectedSSID = currentSSID
                } else if !powerOn {
                    self.wifiName = ""
                }
                self.scannedWiFiNetworks = Array(items.prefix(20))
                self.isScanningWiFi = false
            }
        }
    }

    func connectWiFi(ssid: String, password: String? = nil, completion: @escaping (Bool, String) -> Void) {
        DispatchQueue.main.async { self.connectingWiFiSSID = ssid }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let iface = CWWiFiClient.shared().interface()
            if iface?.powerOn() == false {
                try? iface?.setPower(true)
            }
            var ok = false
            var errMsg = ""
            let pwdTrimmed = password?.trimmingCharacters(in: .whitespacesAndNewlines)

            if let net = self.cachedCWNetworks[ssid], let iface = iface {
                do {
                    try iface.associate(to: net, password: (pwdTrimmed?.isEmpty == false) ? pwdTrimmed : nil)
                    ok = true
                } catch {
                    errMsg = error.localizedDescription
                }
            }
            // 回退 networksetup（可自动读取系统钥匙串已保存密码！）
            if !ok, let dev = iface?.interfaceName {
                var args = ["-setairportnetwork", dev, ssid]
                if let p = pwdTrimmed, !p.isEmpty { args.append(p) }
                let out = ShellRunner.run("/usr/sbin/networksetup", args: args, timeout: 10.0)
                if out.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ok = true
                } else {
                    errMsg = out.trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }

            DispatchQueue.main.async {
                self.connectingWiFiSSID = nil
                if ok {
                    self.wifiName = ssid
                    self.lastConnectedSSID = ssid
                    self.showToast("已切换 Wi-Fi：\(ssid)")
                    self.scanWiFiNetworks()
                    completion(true, "已连接到 \(ssid)")
                } else {
                    let hint = errMsg.isEmpty ? "需要密码或信号弱，请输入密码重试" : errMsg
                    self.showToast("连接 \(ssid) 失败")
                    completion(false, hint)
                }
            }
        }
    }

    /// 供桌面小组件直接连接未保存密码的新 Wi-Fi（弹出原生轻量密码框，无需打开主软件面板）
    func connectWiFiFromWidget(ssid: String) {
        connectWiFi(ssid: ssid, password: nil) { [weak self] ok, errMsg in
            guard !ok, let self = self else { return }
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "连接 Wi-Fi「\(ssid)」"
                alert.informativeText = errMsg.isEmpty ? "请输入该 Wi-Fi 密码：" : "\(errMsg)\n请输入密码后重试："
                alert.addButton(withTitle: "连接")
                alert.addButton(withTitle: "取消")
                let input = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
                input.placeholderString = "Wi-Fi 密码"
                alert.accessoryView = input
                alert.window.level = .floating
                NSApp.activate(ignoringOtherApps: true)
                if alert.runModal() == .alertFirstButtonReturn {
                    let pwd = input.stringValue
                    if !pwd.isEmpty {
                        self.connectWiFi(ssid: ssid, password: pwd) { _, _ in }
                    }
                }
            }
        }
    }

    // MARK: - 蓝牙已配对设备列表与一键连接/断开（原生 IOBluetooth + CoreAudio + system_profiler 三重实时防缓存校验）
    private static func normalizeBTName(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{00A0}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func normalizeBTMAC(_ s: String) -> String {
        s.lowercased()
            .replacingOccurrences(of: ":", with: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func refreshPairedBluetoothDevices(batteryDevices: [BluetoothBatteryDevice] = [], connectedAudioNames: [String] = []) {
        btRefreshSeq += 1
        let seq = btRefreshSeq
        let normAudioSet = Set(connectedAudioNames.map { Self.normalizeBTName($0) }.filter { !$0.isEmpty })

        // 1) 主线程极速读取 IOBluetooth（主 RunLoop 持有实时 XPC 通知态）并结合 CoreAudio 在线蓝牙音频设备即时出结果
        let btOn = (IOBluetoothHostController.default()?.powerState.rawValue ?? 1) != 0
        let rawList = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
        var instantResult: [PairedBluetoothItem] = []

        for dev in rawList {
            let addr = dev.addressString ?? ""
            let name = (dev.name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !addr.isEmpty, !name.isEmpty else { continue }
            let lower = name.lowercased()
            let normName = Self.normalizeBTName(name)
            let audioMatched = normAudioSet.contains(where: { $0 == normName || $0.contains(normName) || normName.contains($0) })
            let connected = dev.isConnected() || audioMatched
            let icon = Self.bluetoothIconName(for: lower)

            let bat = batteryDevices.first(where: {
                let bn = Self.normalizeBTName($0.name)
                return bn == normName || bn.contains(normName) || normName.contains(bn)
            })?.primaryPercent

            instantResult.append(PairedBluetoothItem(
                address: addr,
                name: name,
                isConnected: connected,
                icon: icon,
                batteryPercent: (bat ?? -1) >= 0 ? bat : nil
            ))
        }

        instantResult.sort { a, b in
            if a.isConnected != b.isConnected { return a.isConnected }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }

        self.bluetoothEnabled = btOn
        self.pairedBluetoothDevices = instantResult

        // 2) 后台轻量交叉校验 system_profiler SPBluetoothDataType（彻底杜绝长驻进程 IOBluetooth 缓存陈旧，如休眠后/多点切换重连的耳机）
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let out = ShellRunner.run("/usr/sbin/system_profiler", args: ["SPBluetoothDataType", "-json"])
            guard let data = out.data(using: .utf8),
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let arr = root["SPBluetoothDataType"] as? [[String: Any]] else {
                return
            }

            var liveConnectedMACs = Set<String>()
            var liveDisconnectedMACs = Set<String>()
            var liveConnectedNames = Set<String>()
            var liveBatteryByMAC: [String: Int] = [:]

            for section in arr {
                if let connList = section["device_connected"] as? [[String: Any]] {
                    for entry in connList {
                        for (devName, val) in entry {
                            liveConnectedNames.insert(Self.normalizeBTName(devName))
                            if let info = val as? [String: Any] {
                                if let rawAddr = info["device_address"] as? String {
                                    let mac = Self.normalizeBTMAC(rawAddr)
                                    liveConnectedMACs.insert(mac)
                                    if let batStr = info["device_batteryLevelMain"] as? String {
                                        let digits = batStr.filter { $0.isNumber }
                                        if let pct = Int(digits) { liveBatteryByMAC[mac] = pct }
                                    }
                                }
                            }
                        }
                    }
                }
                if let disList = section["device_not_connected"] as? [[String: Any]] {
                    for entry in disList {
                        for (_, val) in entry {
                            if let info = val as? [String: Any], let rawAddr = info["device_address"] as? String {
                                liveDisconnectedMACs.insert(Self.normalizeBTMAC(rawAddr))
                            }
                        }
                    }
                }
            }

            guard !liveConnectedMACs.isEmpty || !liveDisconnectedMACs.isEmpty else { return }

            var merged = instantResult.map { item -> PairedBluetoothItem in
                let mac = Self.normalizeBTMAC(item.address)
                let norm = Self.normalizeBTName(item.name)
                let authoritativeConnected: Bool
                if liveConnectedMACs.contains(mac) || liveConnectedNames.contains(norm) {
                    authoritativeConnected = true
                } else if liveDisconnectedMACs.contains(mac) {
                    authoritativeConnected = normAudioSet.contains(where: { $0 == norm || $0.contains(norm) || norm.contains($0) })
                } else {
                    authoritativeConnected = item.isConnected
                }
                let finalBat = item.batteryPercent ?? liveBatteryByMAC[mac]
                return PairedBluetoothItem(
                    address: item.address,
                    name: item.name,
                    isConnected: authoritativeConnected,
                    icon: item.icon,
                    batteryPercent: finalBat
                )
            }

            merged.sort { a, b in
                if a.isConnected != b.isConnected { return a.isConnected }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }

            DispatchQueue.main.async {
                guard let self = self, self.btRefreshSeq == seq else { return }
                self.pairedBluetoothDevices = merged
            }
        }
    }

    private static func bluetoothIconName(for lower: String) -> String {
        if lower.contains("airpods max") || lower.contains("wh-") || lower.contains("headphone") || lower.contains("耳机") || lower.contains("bose") || lower.contains("beats") {
            return "headphones"
        } else if lower.contains("airpods") || lower.contains("buds") || lower.contains("pods") {
            return "airpodspro"
        } else if lower.contains("keyboard") || lower.contains("键盘") || lower.contains("azoth") || lower.contains("keychron") {
            return "keyboard"
        } else if lower.contains("mouse") || lower.contains("鼠标") || lower.contains("trackpad") {
            return "computermouse.fill"
        } else if lower.contains("iphone") {
            return "iphone"
        } else if lower.contains("ipad") {
            return "ipad"
        } else if lower.contains("speaker") || lower.contains("音箱") || lower.contains("homepod") {
            return "hifispeaker.fill"
        }
        return "dot.radiowaves.left.and.right"
    }

    func toggleBluetoothDeviceConnection(address: String, batteryDevices: [BluetoothBatteryDevice] = []) {
        DispatchQueue.main.async { self.togglingBTAddress = address }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let rawList = (IOBluetoothDevice.pairedDevices() as? [IOBluetoothDevice]) ?? []
            guard let dev = rawList.first(where: { $0.addressString == address }) else {
                DispatchQueue.main.async { self?.togglingBTAddress = nil }
                return
            }
            let devName = dev.name ?? address
            let wasConnected = dev.isConnected()
            if wasConnected {
                _ = dev.closeConnection()
                DispatchQueue.main.async {
                    self?.showToast("已断开蓝牙设备：\(devName)")
                }
            } else {
                let status = dev.openConnection()
                DispatchQueue.main.async {
                    if status == kIOReturnSuccess {
                        self?.showToast("已连接蓝牙设备：\(devName)")
                    } else {
                        self?.showToast("连接「\(devName)」超时，请确认设备已开机在附近")
                    }
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                self?.togglingBTAddress = nil
                self?.refreshPairedBluetoothDevices(batteryDevices: batteryDevices)
            }
        }
    }

    func restartFinder() {
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/killall", args: ["Finder"])
            self.showToast("已重启访达 (Finder)")
        }
    }

    // MARK: - 番茄钟 / 计时器 / 喝水提醒（统一 1s 低功耗主时钟）
    private static func todayKey() -> String {
        SharedFormatters.dayKey()
    }

    private func loadDailyWellnessState() {
        let ud = UserDefaults.standard
        let today = Self.todayKey()
        let savedDay = ud.string(forKey: "VaultBarWellnessDate") ?? ""
        if savedDay == today {
            pomoCompletedToday = ud.integer(forKey: "VaultBarPomoCount")
            waterCupsToday = ud.integer(forKey: "VaultBarWaterCups")
        } else {
            ud.set(today, forKey: "VaultBarWellnessDate")
            ud.set(0, forKey: "VaultBarPomoCount")
            ud.set(0, forKey: "VaultBarWaterCups")
            pomoCompletedToday = 0
            waterCupsToday = 0
        }
        let savedInterval = ud.integer(forKey: "VaultBarWaterInterval")
        waterIntervalMin = savedInterval > 0 ? savedInterval : 45
        if ud.bool(forKey: "VaultBarWaterEnabled") {
            waterEnabled = true
            waterRemainingSec = waterIntervalMin * 60
            ensureSharedTimerRunning()
        }
    }

    private func saveDailyWellnessState() {
        let ud = UserDefaults.standard
        ud.set(Self.todayKey(), forKey: "VaultBarWellnessDate")
        ud.set(pomoCompletedToday, forKey: "VaultBarPomoCount")
        ud.set(waterCupsToday, forKey: "VaultBarWaterCups")
        ud.set(waterIntervalMin, forKey: "VaultBarWaterInterval")
        ud.set(waterEnabled, forKey: "VaultBarWaterEnabled")
    }

    private func ensureSharedTimerRunning() {
        let needTimer = pomoRunning || countdownRunning || stopwatchRunning || waterEnabled
        if needTimer {
            if sharedSecTimer == nil {
                sharedSecTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
                    self?.handleSharedTick()
                }
            }
        } else {
            sharedSecTimer?.invalidate()
            sharedSecTimer = nil
        }
    }

    private func handleSharedTick() {
        var ticked = false

        if pomoRunning && pomoRemainingSec > 0 {
            pomoRemainingSec -= 1
            ticked = true
            if pomoRemainingSec <= 0 {
                pomoRunning = false
                NSSound(named: "Glass")?.play()
                if pomoPhase == "focus" {
                    pomoCompletedToday += 1
                    saveDailyWellnessState()
                    postSystemNotification(title: "🍅 番茄钟专注完成", body: "今日已完成 \(pomoCompletedToday) 个番茄，建议休息 5 分钟！")
                    showToast("🍅 专注完成！今日累计 \(pomoCompletedToday) 个番茄")
                } else {
                    postSystemNotification(title: "🍅 休息结束", body: "精力已恢复，可以开启下一个番茄专注啦！")
                    showToast("休息结束，准备开始下一轮专注")
                }
            }
        }

        if countdownRunning && countdownRemainingSec > 0 {
            countdownRemainingSec -= 1
            ticked = true
            if countdownRemainingSec <= 0 {
                countdownRunning = false
                NSSound(named: "Glass")?.play()
                postSystemNotification(title: "⏱ 倒计时结束", body: "设定的 \(max(1, countdownTotalSec / 60)) 分钟倒计时已完成")
                showToast("⏱ 倒计时已完成")
            }
        }

        if stopwatchRunning {
            stopwatchElapsedSec += 1
            ticked = true
        }

        if waterEnabled {
            if waterRemainingSec > 0 {
                waterRemainingSec -= 1
            }
            if waterRemainingSec <= 0 {
                waterRemainingSec = waterIntervalMin * 60
                NSSound(named: "Purr")?.play()
                postSystemNotification(title: "💧 喝水提醒", body: "该喝口水休息一下眼睛啦！今日已喝 \(waterCupsToday)/\(waterDailyGoal) 杯")
                showToast("💧 该喝口水啦！（今日 \(waterCupsToday)/\(waterDailyGoal) 杯）")
            }
            ticked = true
        }

        if ticked {
            timerTickPulse &+= 1
        }
        ensureSharedTimerRunning()
    }

    // 番茄钟控制
    func startPomodoro(phase: String) {
        pomoPhase = phase
        let mins = phase == "focus" ? 25 : (phase == "shortBreak" ? 5 : 15)
        pomoTotalSec = mins * 60
        pomoRemainingSec = mins * 60
        pomoRunning = true
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
        let label = phase == "focus" ? "25 分钟番茄专注" : (phase == "shortBreak" ? "5 分钟短休" : "15 分钟长休")
        showToast("🍅 已开启 \(label)")
    }

    func togglePomodoroPause() {
        guard pomoRemainingSec > 0 else { return }
        pomoRunning.toggle()
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    func stopPomodoro() {
        pomoRunning = false
        pomoRemainingSec = 0
        pomoTotalSec = 0
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    var pomoPhaseLabel: String {
        switch pomoPhase {
        case "shortBreak": return "短休"
        case "longBreak":  return "长休"
        default:           return "专注"
        }
    }

    var pomoFormatted: String { Self.formatDuration(pomoRemainingSec) }

    // 计时器（正计时 + 快捷倒计时）控制
    func startCountdown(minutes: Int) {
        stopwatchRunning = false
        stopwatchElapsedSec = 0
        let total = max(60, minutes * 60)
        countdownTotalSec = total
        countdownRemainingSec = total
        countdownRunning = true
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
        showToast("⏱ 已开启 \(minutes) 分钟倒计时")
    }

    func toggleCountdownPause() {
        guard countdownRemainingSec > 0 else { return }
        countdownRunning.toggle()
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    func stopCountdown() {
        countdownRunning = false
        countdownRemainingSec = 0
        countdownTotalSec = 0
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    func toggleStopwatch() {
        if countdownRemainingSec > 0 {
            countdownRunning = false
            countdownRemainingSec = 0
            countdownTotalSec = 0
        }
        stopwatchRunning.toggle()
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    func resetStopwatch() {
        stopwatchRunning = false
        stopwatchElapsedSec = 0
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    var countdownFormatted: String { Self.formatDuration(countdownRemainingSec) }
    var stopwatchFormatted: String { Self.formatDuration(stopwatchElapsedSec) }

    // 喝水提醒控制
    func toggleWaterReminder() {
        waterEnabled.toggle()
        if waterEnabled {
            waterRemainingSec = waterIntervalMin * 60
            showToast("💧 已开启喝水提醒（每 \(waterIntervalMin) 分钟）")
        } else {
            waterRemainingSec = 0
            showToast("已关闭喝水提醒")
        }
        saveDailyWellnessState()
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
    }

    func setWaterInterval(_ minutes: Int) {
        waterIntervalMin = minutes
        waterEnabled = true
        waterRemainingSec = minutes * 60
        saveDailyWellnessState()
        timerTickPulse &+= 1
        ensureSharedTimerRunning()
        showToast("💧 喝水提醒已设为每 \(minutes) 分钟")
    }

    func drinkOneCup() {
        waterCupsToday += 1
        if waterEnabled {
            waterRemainingSec = waterIntervalMin * 60
        }
        saveDailyWellnessState()
        timerTickPulse &+= 1
        showToast("💧 +1 杯！今日已喝 \(waterCupsToday)/\(waterDailyGoal) 杯")
    }

    func resetWaterCups() {
        waterCupsToday = 0
        saveDailyWellnessState()
        showToast("已重置今日喝水记录")
    }

    var waterFormatted: String { Self.formatDuration(waterRemainingSec) }

    var activeMenuBarBadge: String? {
        if pomoRemainingSec > 0 {
            return "\(pomoRunning ? "🍅" : "⏸") \(pomoFormatted)"
        }
        if countdownRemainingSec > 0 {
            return "\(countdownRunning ? "⏱" : "⏸") \(countdownFormatted)"
        }
        if stopwatchRunning || stopwatchElapsedSec > 0 {
            return "\(stopwatchRunning ? "⏱" : "⏸") \(stopwatchFormatted)"
        }
        return nil
    }

    static func formatDuration(_ sec: Int) -> String {
        let s = max(0, sec)
        let h = s / 3600
        let m = (s % 3600) / 60
        let r = s % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, r)
        }
        return String(format: "%02d:%02d", m, r)
    }

    // MARK: - 快捷窗口分屏排版（左半屏 / 右半屏 / 居中大窗 / 铺满屏幕）
    enum WindowSnapLayout {
        case leftHalf, rightHalf, centerLarge, maximize
    }

    func snapFrontWindow(_ layout: WindowSnapLayout, onClosePopover: () -> Void) {
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
            guard let self = self else { return }
            let screen = NSScreen.main ?? NSScreen.screens.first
            let fullFrame = screen?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
            let vf = screen?.visibleFrame ?? fullFrame
            // AppleScript 坐标系原点在主屏左上角
            let topY = Int(fullFrame.height - (vf.origin.y + vf.height))
            let leftX = Int(vf.origin.x)
            let w = Int(vf.width)
            let h = Int(vf.height)

            let targetX: Int
            let targetY: Int
            let targetW: Int
            let targetH: Int
            switch layout {
            case .leftHalf:
                targetX = leftX; targetY = topY; targetW = w / 2; targetH = h
            case .rightHalf:
                targetX = leftX + w / 2; targetY = topY; targetW = w - w / 2; targetH = h
            case .centerLarge:
                targetW = Int(Double(w) * 0.78); targetH = Int(Double(h) * 0.84)
                targetX = leftX + (w - targetW) / 2; targetY = topY + (h - targetH) / 2
            case .maximize:
                targetX = leftX; targetY = topY; targetW = w; targetH = h
            }

            DispatchQueue.global(qos: .userInitiated).async {
                let script = """
                tell application "System Events"
                  set frontProc to first application process whose frontmost is true
                  tell frontProc
                    if (count of windows) > 0 then
                      set position of window 1 to {\(targetX), \(targetY)}
                      set size of window 1 to {\(targetW), \(targetH)}
                      return "OK"
                    end if
                  end tell
                end tell
                """
                let out = ShellRunner.run("/usr/bin/osascript", args: ["-e", script], timeout: 3.0)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if out == "OK" {
                    self.showToast("窗口已自动排版")
                } else {
                    self.showToast("请在「系统设置 → 辅助功能」允许 Vault Bar 控制窗口")
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        DispatchQueue.main.async { NSWorkspace.shared.open(url) }
                    }
                }
            }
        }
    }

    func toggleLaunchAtLogin() {
        let next = !launchAtLogin
        if next {
            let appPath = Bundle.main.executablePath ?? ProcessInfo.processInfo.arguments[0]
            let plist = """
            <?xml version="1.0" encoding="UTF-8"?>
            <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
            <plist version="1.0">
            <dict>
              <key>Label</key>
              <string>com.vault.bar</string>
              <key>ProgramArguments</key>
              <array>
                <string>\(appPath)</string>
              </array>
              <key>RunAtLoad</key>
              <true/>
              <key>KeepAlive</key>
              <false/>
            </dict>
            </plist>
            """
            try? FileManager.default.createDirectory(at: launchAgentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? plist.write(to: launchAgentURL, atomically: true, encoding: .utf8)
            launchAtLogin = true
            showToast("已开启开机自启")
        } else {
            try? FileManager.default.removeItem(at: launchAgentURL)
            launchAtLogin = false
            showToast("已关闭开机自启")
        }
    }

    // MARK: - 后台静默预热 Vision OCR ANE 缓存（极小位图 + 用完即释放内存）
    private static func prewarmVisionOCRCache() {
        autoreleasepool {
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: 128,
                height: 48,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return }
            ctx.setFillColor(NSColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 128, height: 48))
            guard let tiny = ctx.makeImage() else { return }
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.recognitionLanguages = ["zh-Hans", "en-US"]
            req.usesLanguageCorrection = false
            if #available(macOS 13.0, *) {
                req.automaticallyDetectsLanguage = false
            }
            let handler = VNImageRequestHandler(cgImage: tiny, options: [:])
            try? handler.perform([req])
        }
        malloc_zone_pressure_relief(nil, 0)
    }

    // MARK: - 极速离线截图 OCR（1280px 智能降采样 + 中英单通道极速首遍 ~250ms，空结果自动兜底多语种）
    private static func fastRecognizeText(from cgImage: CGImage, languages: [String]) -> (text: String, ms: Int) {
        let t0 = CFAbsoluteTimeGetCurrent()
        // 超过 1280px 的高分 Retina 截屏快速缩放到 1280px 以内，识别速度提升 3~4 倍且屏幕数字字体精度无损
        let inputCG: CGImage = {
            let maxDim = max(cgImage.width, cgImage.height)
            guard maxDim > 1280 else { return cgImage }
            let scale = 1280.0 / Double(maxDim)
            let nw = max(1, Int(Double(cgImage.width) * scale))
            let nh = max(1, Int(Double(cgImage.height) * scale))
            let cs = CGColorSpaceCreateDeviceRGB()
            guard let ctx = CGContext(
                data: nil,
                width: nw,
                height: nh,
                bitsPerComponent: 8,
                bytesPerRow: 0,
                space: cs,
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return cgImage }
            ctx.interpolationQuality = .medium
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: nw, height: nh))
            return ctx.makeImage() ?? cgImage
        }()

        func runPass(langs: [String], autoDetect: Bool, correction: Bool) -> String {
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            req.recognitionLanguages = langs
            req.usesLanguageCorrection = correction
            if #available(macOS 13.0, *) {
                req.automaticallyDetectsLanguage = autoDetect
            }
            let handler = VNImageRequestHandler(cgImage: inputCG, options: [:])
            do {
                try handler.perform([req])
                let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
                return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            } catch {
                return ""
            }
        }

        // 首遍仅加载中英双模型且关闭重型语种探测/纠错束搜索，热态 ~250~700ms 极速出结果
        let fastLangs = ["zh-Hans", "en-US"]
        var text = runPass(langs: fastLangs, autoDetect: false, correction: false)
        // 若首遍未识别到（如纯日文/韩文截屏），自动静默兜底多语种识别
        if text.isEmpty && languages.count > 2 {
            text = runPass(langs: languages, autoDetect: true, correction: true)
        }
        let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000))
        return (text, ms)
    }

    private struct OCRProgressHUDContentView: View {
        @ObservedObject var state: OCRProgressHUDState
        let isDark: Bool
        let size: CGSize

        var body: some View {
            HStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.88)
                    .tint(.white)
                Text(state.elapsedSeconds >= 2 ? "\(state.title) (\(state.elapsedSeconds)s)" : state.title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.white)
                    .lineLimit(1)
            }
            .frame(width: size.width, height: size.height)
            .background(
                ObsidianCrystalWidgetBackdrop(
                    isDark: isDark,
                    opacityFactor: 0.96,
                    interactive: false,
                    bezelThickness: 0.0,
                    cornerRadius: size.height * 0.5,
                    isFlyout: true
                )
            )
            .clipShape(Capsule())
            .environment(\.colorScheme, .dark)
        }
    }

    /// 松手 0ms 即显的液态玻璃处理中 HUD（sharingType = .none 截屏自动穿透忽略；显式 preferredContentSize + setFrame 100% 保证可见！）
    private func showOCRProgressHUD(title: String = "正在识别屏幕文字…", nearScreenPoint: NSPoint? = nil) {
        DispatchQueue.main.async {
            self.dismissOCRProgressHUD()
            let screenObj = nearScreenPoint.flatMap { pt in
                NSScreen.screens.first(where: { NSMouseInRect(pt, $0.frame, false) })
            } ?? self.activePointerScreen()
            let screen = screenObj.visibleFrame
            let w: CGFloat = 248
            let h: CGFloat = 46
            let sz = NSSize(width: w, height: h)
            let isDark = self.isDarkAppearance

            let origin: NSPoint
            if let pt = nearScreenPoint {
                let cx = min(max(pt.x - w / 2, screen.minX + 16), screen.maxX - w - 16)
                let cy = min(max(pt.y - h / 2, screen.minY + 16), screen.maxY - h - 16)
                origin = NSPoint(x: round(cx), y: round(cy))
            } else {
                origin = NSPoint(x: round(screen.midX - w / 2), y: round(screen.midY - h / 2))
            }

            let panel = NSPanel(
                contentRect: NSRect(origin: origin, size: sz),
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            panel.isFloatingPanel = true
            panel.level = .screenSaver
            panel.sharingType = .none // 截屏自动忽略此 HUD，松手 0ms 弹出也绝不会截进画面！
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.hasShadow = true
            panel.ignoresMouseEvents = true
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]

            let hudState = OCRProgressHUDState(title: title)
            self.ocrProgressState = hudState
            let hc = NSHostingController(rootView: OCRProgressHUDContentView(state: hudState, isDark: isDark, size: sz))
            if #available(macOS 13.0, *) {
                hc.sizingOptions = []
            }
            hc.preferredContentSize = sz
            panel.contentViewController = hc
            panel.setFrame(NSRect(origin: origin, size: sz), display: true)
            panel.orderFrontRegardless()
            self.ocrProgressPanel = panel

            self.ocrProgressTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak hudState] _ in
                hudState?.elapsedSeconds += 1
            }
        }
    }

    private func dismissOCRProgressHUD() {
        ocrProgressTimer?.invalidate()
        ocrProgressTimer = nil
        ocrProgressState = nil
        if let p = ocrProgressPanel {
            p.orderOut(nil)
            p.contentViewController = nil
            ocrProgressPanel = nil
        }
    }

    /// 通用图像加载（兼容任意 PNG/HEIC/TIFF/Retina 色彩配置，绝不因严格 PNG 解码器失败）
    private static func loadCGImage(fromPath path: String) -> CGImage? {
        guard FileManager.default.fileExists(atPath: path),
              let data = try? Data(contentsOf: URL(fileURLWithPath: path)),
              !data.isEmpty else {
            return nil
        }
        if let src = CGImageSourceCreateWithData(data as CFData, nil),
           let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
            return cg
        }
        if let img = NSImage(data: data),
           let cg = img.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            return cg
        }
        return nil
    }

    func dismissOCRResultPanel() {
        if let mon = ocrKeyMonitor {
            NSEvent.removeMonitor(mon)
            ocrKeyMonitor = nil
        }
        if let p = ocrResultPanel {
            p.orderOut(nil)
            p.contentViewController = nil
            ocrResultPanel = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    private func showOCRResultPanel(text: String, ms: Int, clipboard: ClipboardManager) {
        dismissOCRResultPanel()

        let screen = activePointerScreen().visibleFrame
        let w: CGFloat = 412
        let h: CGFloat = text.isEmpty ? 104 : 284
        let view = OCRResultFloatingView(
            actions: self,
            text: text,
            ms: ms,
            width: w,
            height: h,
            onCopy: { [weak self] currentText in
                clipboard.copyPlain(currentText)
                self?.showToast("已复制 OCR 文本（\(currentText.count) 字）")
            },
            onTranslate: { [weak self] currentText in
                guard let self = self else { return }
                self.dismissOCRResultPanel()
                // 直接弹出独立悬浮快捷翻译窗，无需展开菜单栏或灵动岛！
                self.presentQuickTranslatorPanel(clipboard: clipboard, initialText: currentText, autoTranslate: true)
            },
            onClose: { [weak self] in
                self?.dismissOCRResultPanel()
            }
        )

        let origin = NSPoint(x: round(screen.midX - w / 2), y: round(screen.midY - h / 2))
        let panel = StickyNotePanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.appearance = NSAppearance(named: isDarkAppearance ? .darkAqua : .aqua)
        let hc = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        hc.preferredContentSize = NSSize(width: w, height: h)
        panel.contentViewController = hc
        panel.setContentSize(NSSize(width: w, height: h))
        panel.setFrameOrigin(origin)
        ocrResultPanel = panel

        ocrKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, self?.ocrResultPanel?.isKeyWindow == true {
                self?.dismissOCRResultPanel()
                return nil
            }
            return event
        }

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    /// 独立悬浮快捷翻译弹窗（无需展开菜单栏/灵动岛，关闭立即销毁归还内存）
    func presentQuickTranslatorPanel(
        clipboard: ClipboardManager? = nil,
        initialText: String? = nil,
        autoTranslate: Bool = false
    ) {
        let clipMgr = clipboard ?? defaultClipboard
        if let txt = initialText {
            let trimmed = txt.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                translateFromLang = "auto"
                translateInput = trimmed
                translateOutput = ""
                translateDetectedLabel = ""
                translateLatencyLabel = ""
            }
        } else if translateInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !clip.isEmpty, clip.count <= 600 {
            translateFromLang = "auto"
            translateInput = clip
            translateOutput = ""
            translateDetectedLabel = ""
            translateLatencyLabel = ""
        }

        let shouldTranslateNow = autoTranslate || (!translateInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && translateOutput.isEmpty)

        if let existing = translatorPanel {
            existing.appearance = NSAppearance(named: isDarkAppearance ? .darkAqua : .aqua)
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            if shouldTranslateNow { performTranslate() }
            return
        }

        let w: CGFloat = 424
        let h: CGFloat = 452
        let screen = activePointerScreen().visibleFrame
        let origin = NSPoint(x: round(screen.midX - w / 2), y: round(screen.midY - h / 2))

        let view = QuickTranslatorFloatingView(
            actions: self,
            clipboard: clipMgr,
            width: w,
            height: h,
            onCaptureTranslate: { [weak self] in
                guard let self = self else { return }
                self.captureAndTranslateFloating(clipboard: clipMgr, reopenOnCancel: true)
            },
            onClose: { [weak self] in
                self?.dismissQuickTranslatorPanel()
            }
        )

        let panel = StickyNotePanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.appearance = NSAppearance(named: isDarkAppearance ? .darkAqua : .aqua)

        let hc = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        hc.preferredContentSize = NSSize(width: w, height: h)
        panel.contentViewController = hc
        panel.setContentSize(NSSize(width: w, height: h))
        panel.setFrameOrigin(origin)
        translatorPanel = panel

        translatorKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53, self?.translatorPanel?.isKeyWindow == true {
                self?.dismissQuickTranslatorPanel()
                return nil
            }
            return event
        }

        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)

        if shouldTranslateNow {
            performTranslate()
        }
    }

    func dismissQuickTranslatorPanel() {
        if let mon = translatorKeyMonitor {
            NSEvent.removeMonitor(mon)
            translatorKeyMonitor = nil
        }
        if let p = translatorPanel {
            p.orderOut(nil)
            p.contentViewController = nil
            translatorPanel = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    /// 独立浮窗截屏翻译：隐藏翻译窗 -> 全屏变暗框选提示 -> 150ms Vision OCR -> 自动弹回独立翻译窗并出译文（全程不展开菜单栏）
    func captureAndTranslateFloating(clipboard: ClipboardManager? = nil, reopenOnCancel: Bool = false) {
        guard !isCapturingScreen else { return }
        isCapturingScreen = true
        let clipMgr = clipboard ?? defaultClipboard
        dismissOCRResultPanel()
        translatorPanel?.orderOut(nil)

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self = self else { return }
            let spec = CapturePromptSpec(
                badgeTitle: "截屏翻译",
                instruction: "拖动鼠标框选需要翻译的文字内容",
                releaseHint: "松开立即极速识别并翻译",
                accentColor: NSColor(calibratedRed: 0.42, green: 0.56, blue: 1.0, alpha: 1.0)
            )
            DimmedScreenCaptureOverlay.shared.captureRegion(
                spec: spec,
                onRegionPicked: { [weak self] _ in
                    self?.showOCRProgressHUD(title: "正在识别并翻译…", nearScreenPoint: NSEvent.mouseLocation)
                }
            ) { [weak self] cgImage, _ in
                guard let self = self else { return }
                guard let cgImg = cgImage else {
                    DispatchQueue.main.async {
                        self.dismissOCRProgressHUD()
                        self.isCapturingScreen = false
                        if reopenOnCancel, let existing = self.translatorPanel {
                            NSApp.activate(ignoringOtherApps: true)
                            existing.makeKeyAndOrderFront(nil)
                        }
                    }
                    return
                }
                DispatchQueue.global(qos: .userInteractive).async {
                    let (text, _) = Self.fastRecognizeText(from: cgImg, languages: ["en-US", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR"])
                    DispatchQueue.main.async {
                        self.dismissOCRProgressHUD()
                        self.isCapturingScreen = false
                        if text.isEmpty {
                            self.presentQuickTranslatorPanel(clipboard: clipMgr, autoTranslate: false)
                            self.showToast("截屏区域未识别到文字")
                        } else {
                            self.presentQuickTranslatorPanel(clipboard: clipMgr, initialText: text, autoTranslate: true)
                        }
                    }
                }
            }
        }
    }

    func captureAndOCR(onClosePopover: () -> Void, clipboard: ClipboardManager) {
        guard !isCapturingScreen else { return }
        isCapturingScreen = true
        defaultClipboard = clipboard
        dismissOCRResultPanel()
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self = self else { return }
            let spec = CapturePromptSpec(
                badgeTitle: "截图识字 OCR",
                instruction: "拖动鼠标框选需要识别文字的内容",
                releaseHint: "松开立即极速识字",
                accentColor: NSColor(calibratedRed: 0.24, green: 0.68, blue: 1.0, alpha: 1.0)
            )
            DimmedScreenCaptureOverlay.shared.captureRegion(
                spec: spec,
                onRegionPicked: { [weak self] _ in
                    self?.showOCRProgressHUD(title: "正在识别屏幕文字…", nearScreenPoint: NSEvent.mouseLocation)
                }
            ) { [weak self] cgImage, _ in
                guard let self = self else { return }
                guard let cgImg = cgImage else {
                    DispatchQueue.main.async {
                        self.dismissOCRProgressHUD()
                        self.isCapturingScreen = false
                    }
                    return
                }
                DispatchQueue.global(qos: .userInteractive).async {
                    let (text, ms) = Self.fastRecognizeText(from: cgImg, languages: ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"])
                    DispatchQueue.main.async {
                        self.dismissOCRProgressHUD()
                        self.isCapturingScreen = false
                        if !text.isEmpty {
                            clipboard.copyPlain(text)
                            clipboard.insert(content: text, kind: "text")
                            self.showToast("OCR 完成（\(ms)ms · 已复制 \(text.count) 字）")
                        } else {
                            self.showToast("框选区域未识别到文字")
                        }
                        // 立即在鼠标当前屏幕弹出精致悬浮结果卡（一键复制或直接弹独立翻译窗，绝不展开菜单栏！）
                        self.showOCRResultPanel(text: text, ms: ms, clipboard: clipboard)
                    }
                }
            }
        }
    }

    // MARK: - 快捷区域截图直接存入 Vault 文件库（全屏变暗框选提示）
    func captureToVault(onClosePopover: () -> Void, vault: VaultBridge) {
        guard !isCapturingScreen else { return }
        isCapturingScreen = true
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self = self else { return }
            let spec = CapturePromptSpec(
                badgeTitle: "截图存入 Vault",
                instruction: "拖动鼠标框选需要归档的内容",
                releaseHint: "松开立即保存至 Vault 文件库",
                accentColor: NSColor(calibratedRed: 0.34, green: 0.62, blue: 1.0, alpha: 1.0)
            )
            DimmedScreenCaptureOverlay.shared.captureRegion(spec: spec) { [weak self] cgImage, _ in
                guard let self = self else { return }
                guard let cgImg = cgImage else {
                    DispatchQueue.main.async { self.isCapturingScreen = false }
                    return
                }
                DispatchQueue.global(qos: .userInitiated).async {
                    defer { DispatchQueue.main.async { self.isCapturingScreen = false } }
                    let name = "截图_\(SharedFormatters.fileTimestamp()).png"
                    let tmpURL = URL(fileURLWithPath: "/tmp/\(name)")
                    let rep = NSBitmapImageRep(cgImage: cgImg)
                    guard let pngData = rep.representation(using: .png, properties: [:]) else { return }
                    try? pngData.write(to: tmpURL, options: .atomic)
                    guard FileManager.default.fileExists(atPath: tmpURL.path) else { return }
                    vault.importFiles([tmpURL]) { msg in
                        try? FileManager.default.removeItem(at: tmpURL)
                        self.showToast(msg)
                        self.postSystemNotification(title: "Vault Bar 截图已归档", body: msg)
                    }
                }
            }
        }
    }

    // MARK: - 原生屏幕取色器（NSColorSampler）
    func pickScreenColor(onClosePopover: () -> Void, clipboard: ClipboardManager) {
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
            NSColorSampler().show { [weak self] selected in
                guard let self = self, let color = selected?.usingColorSpace(.sRGB) else { return }
                let r = Int(round(color.redComponent * 255))
                let g = Int(round(color.greenComponent * 255))
                let b = Int(round(color.blueComponent * 255))
                let hex = String(format: "#%02X%02X%02X", r, g, b)
                clipboard.copyPlain(hex)
                clipboard.insert(content: hex, kind: "text")
                self.pickedColors.removeAll { $0 == hex }
                self.pickedColors.insert(hex, at: 0)
                if self.pickedColors.count > 8 { self.pickedColors.removeLast() }
                self.showToast("已取色并复制：\(hex)")
            }
        }
    }

    // MARK: - 极速多语种翻译（0ms 本地缓存 + 直连 Edge v2 与 Google GTX 双路并发竞速，最快 150~400ms 出结果！）
    func scheduleAutoTranslate() {
        translateDebounceWork?.cancel()
        let trimmed = translateInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            translateOutput = ""
            translateDetectedLabel = ""
            translateLatencyLabel = ""
            isTranslating = false
            return
        }
        let work = DispatchWorkItem { [weak self] in
            self?.performTranslate()
        }
        translateDebounceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
    }

    func swapTranslateLanguages() {
        if translateFromLang == "auto" {
            let nextFrom = translateToLang
            let nextTo = (translateToLang == "zh-CN") ? "en" : "zh-CN"
            translateFromLang = nextFrom
            translateToLang = nextTo
        } else {
            let tmp = translateFromLang
            translateFromLang = translateToLang
            translateToLang = tmp
        }
        if !translateOutput.isEmpty {
            let oldOut = translateOutput
            translateInput = oldOut
            translateOutput = ""
            performTranslate()
        }
    }

    private static func bingLangCode(_ code: String) -> String {
        switch code {
        case "auto":  return ""
        case "zh-CN": return "zh-Hans"
        default:      return code
        }
    }

    func performTranslate() {
        translateDebounceWork?.cancel()
        let raw = translateInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            showToast("请先输入或粘贴需要翻译的文本")
            return
        }

        // 自动检测智能翻转：输入含中文且目标默认中文 -> 自动译为英文；否则译为中文
        var target = translateToLang
        if translateFromLang == "auto" {
            let hasChinese = raw.range(of: #"[\u4e00-\u9fff]"#, options: .regularExpression) != nil
            if hasChinese && target == "zh-CN" {
                target = "en"
                translateToLang = "en"
            } else if !hasChinese && target == "en" {
                target = "zh-CN"
                translateToLang = "zh-CN"
            }
        }

        let source = translateFromLang
        let cacheKey = "\(source)|\(target)|\(raw)"
        if let hit = translateCache[cacheKey] {
            translateOutput = hit.output
            translateDetectedLabel = hit.detected
            translateLatencyLabel = "0ms · 缓存"
            isTranslating = false
            return
        }

        translateRequestSeq += 1
        let reqID = translateRequestSeq
        let startAt = CFAbsoluteTimeGetCurrent()
        isTranslating = true
        translateDetectedLabel = ""
        translateLatencyLabel = ""

        let finishLock = NSLock()
        var settled = false
        var remainingEngines = 2

        func deliverSuccess(output: String, detectedCode: String, engineName: String) {
            finishLock.lock()
            if settled {
                finishLock.unlock()
                return
            }
            settled = true
            finishLock.unlock()

            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - startAt) * 1000))
            let detLabel = Self.langDisplayName(for: detectedCode)
            DispatchQueue.main.async { [weak self] in
                guard let self = self, self.translateRequestSeq == reqID else { return }
                self.translateCache[cacheKey] = (output, detLabel)
                if self.translateCache.count > 120 { self.translateCache.removeAll() }
                self.translateOutput = output
                self.translateDetectedLabel = detLabel
                self.translateLatencyLabel = "\(ms)ms · \(engineName)"
                self.isTranslating = false
            }
        }

        func engineFailed() {
            finishLock.lock()
            remainingEngines -= 1
            let shouldFallback = (!settled && remainingEngines <= 0)
            finishLock.unlock()
            if shouldFallback {
                self.fallbackMyMemoryTranslate(raw: raw, source: source == "auto" ? "autodetect" : source, target: target, reqID: reqID, startAt: startAt)
            }
        }

        // 引擎 1（直连无代理，国内/全球极速 150~500ms）：Microsoft Edge Translate v2
        let bingFrom = Self.bingLangCode(source)
        let bingTo = Self.bingLangCode(target)
        if let bingURL = URL(string: "https://edge.microsoft.com/translate/translatetext?from=\(bingFrom)&to=\(bingTo)"),
           let body = try? JSONSerialization.data(withJSONObject: [raw]) {
            var req = URLRequest(url: bingURL, timeoutInterval: 3.8)
            req.httpMethod = "POST"
            req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36", forHTTPHeaderField: "User-Agent")
            req.httpBody = body
            directTranslateSession.dataTask(with: req) { data, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 200, let d = data,
                   let arr = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]],
                   let first = arr.first,
                   let translations = first["translations"] as? [[String: Any]],
                   let txt = translations.first?["text"] as? String,
                   !txt.isEmpty {
                    let det = (first["detectedLanguage"] as? [String: Any])?["language"] as? String ?? ""
                    deliverSuccess(output: txt, detectedCode: det, engineName: "Edge 极速")
                    return
                }
                engineFailed()
            }.resume()
        } else {
            engineFailed()
        }

        // 引擎 2（并发竞速，支持长文与代理加速）：Google GTX POST
        if let gURL = URL(string: "https://translate.googleapis.com/translate_a/single?client=gtx&sl=\(source)&tl=\(target)&dt=t") {
            var req = URLRequest(url: gURL, timeoutInterval: 3.8)
            req.httpMethod = "POST"
            req.setValue("application/x-www-form-urlencoded; charset=utf-8", forHTTPHeaderField: "Content-Type")
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
            let formQ = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            req.httpBody = Data("q=\(formQ)".utf8)
            proxyTranslateSession.dataTask(with: req) { data, resp, _ in
                let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
                if code == 200, let d = data,
                   let arr = try? JSONSerialization.jsonObject(with: d) as? [Any],
                   let segments = arr.first as? [[Any]] {
                    let translated = segments.compactMap { $0.first as? String }.joined()
                    let detectedCode = (arr.count > 2 ? (arr[2] as? String) : nil) ?? ""
                    if !translated.isEmpty {
                        deliverSuccess(output: translated, detectedCode: detectedCode, engineName: "Google")
                        return
                    }
                }
                engineFailed()
            }.resume()
        } else {
            engineFailed()
        }
    }

    private func fallbackMyMemoryTranslate(raw: String, source: String, target: String, reqID: Int, startAt: CFAbsoluteTime) {
        let q = raw.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let pair = "\(source)|\(target)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "en|zh-CN"
        guard let url = URL(string: "https://api.mymemory.translated.net/get?q=\(q)&langpair=\(pair)") else {
            DispatchQueue.main.async {
                guard self.translateRequestSeq == reqID else { return }
                self.isTranslating = false
                self.showToast("翻译请求失败，请检查网络连接")
            }
            return
        }
        directTranslateSession.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self else { return }
            var out = ""
            if let data = data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let resp = obj["responseData"] as? [String: Any],
               let txt = resp["translatedText"] as? String {
                out = txt
            }
            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - startAt) * 1000))
            DispatchQueue.main.async {
                guard self.translateRequestSeq == reqID else { return }
                self.isTranslating = false
                if !out.isEmpty {
                    self.translateOutput = out
                    self.translateLatencyLabel = "\(ms)ms · 备用"
                } else {
                    self.showToast("翻译失败，请检查网络")
                }
            }
        }.resume()
    }

    private static func langDisplayName(for code: String) -> String {
        let lower = code.lowercased()
        if lower.hasPrefix("zh") { return "中文" }
        if lower.hasPrefix("en") { return "英语" }
        if lower.hasPrefix("ja") { return "日语" }
        if lower.hasPrefix("ko") { return "韩语" }
        if lower.hasPrefix("fr") { return "法语" }
        if lower.hasPrefix("de") { return "德语" }
        if lower.hasPrefix("es") { return "西班牙语" }
        if lower.hasPrefix("ru") { return "俄语" }
        return code
    }

    // MARK: - 极速截屏翻译（全屏变暗框选提示 -> 150ms Vision Rev3 OCR -> 并发双路极速译文）
    func captureAndTranslate(onClosePopover: @escaping () -> Void, onReopenTranslator: @escaping () -> Void) {
        guard !isCapturingScreen else { return }
        isCapturingScreen = true
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.10) { [weak self] in
            guard let self = self else { return }
            let spec = CapturePromptSpec(
                badgeTitle: "截屏翻译",
                instruction: "拖动鼠标框选需要翻译的文字内容",
                releaseHint: "松开立即极速识别并翻译",
                accentColor: NSColor(calibratedRed: 0.42, green: 0.56, blue: 1.0, alpha: 1.0)
            )
            DimmedScreenCaptureOverlay.shared.captureRegion(spec: spec) { [weak self] cgImage, _ in
                guard let self = self else { return }
                guard let cgImg = cgImage else {
                    DispatchQueue.main.async { self.isCapturingScreen = false }
                    return
                }
                DispatchQueue.global(qos: .userInteractive).async {
                    let (text, _) = Self.fastRecognizeText(from: cgImg, languages: ["en-US", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR"])
                    DispatchQueue.main.async {
                        self.isCapturingScreen = false
                        NSApp.activate(ignoringOtherApps: true)
                        if text.isEmpty {
                            onReopenTranslator()
                            self.showToast("截屏区域未识别到文字")
                        } else {
                            self.translateFromLang = "auto"
                            self.translateInput = text
                            self.translateOutput = ""
                            onReopenTranslator()
                            self.performTranslate()
                        }
                    }
                }
            }
        }
    }

    /// 对已有图片文件（如剪贴板历史图片）极速 OCR 识字并弹悬浮卡 + 写入剪贴板
    func ocrImageFile(_ url: URL, clipboard: ClipboardManager) {
        showOCRProgressHUD(title: "正在识别图片文字…")
        DispatchQueue.global(qos: .userInteractive).async {
            guard let img = NSImage(contentsOf: url),
                  let cgImage = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                DispatchQueue.main.async {
                    self.dismissOCRProgressHUD()
                    self.showToast("无法读取图片文件")
                }
                return
            }
            let (text, ms) = Self.fastRecognizeText(from: cgImage, languages: ["zh-Hans", "zh-Hant", "en-US"])
            DispatchQueue.main.async {
                self.dismissOCRProgressHUD()
                if !text.isEmpty {
                    clipboard.copyPlain(text)
                    clipboard.insert(content: text, kind: "text")
                    self.showToast("OCR 识别成功（\(ms)ms · 已复制 \(text.count) 字）")
                } else {
                    self.showToast("图片中未识别到文字")
                }
                self.showOCRResultPanel(text: text, ms: ms, clipboard: clipboard)
            }
        }
    }

    /// 对已有图片文件（如剪贴板历史图片）极速 OCR 识字并自动翻译
    func translateImageFile(_ url: URL, onOpenTranslator: @escaping () -> Void) {
        showOCRProgressHUD(title: "正在识别并翻译…")
        DispatchQueue.global(qos: .userInteractive).async {
            guard let img = NSImage(contentsOf: url),
                  let cgImage = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                DispatchQueue.main.async {
                    self.dismissOCRProgressHUD()
                    self.showToast("无法读取图片文件")
                }
                return
            }
            let (text, _) = Self.fastRecognizeText(from: cgImage, languages: ["en-US", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR"])
            DispatchQueue.main.async {
                self.dismissOCRProgressHUD()
                if text.isEmpty {
                    self.showToast("图片中未识别到可翻译文字")
                } else {
                    self.translateFromLang = "auto"
                    self.translateInput = text
                    self.translateOutput = ""
                    onOpenTranslator()
                    self.performTranslate()
                }
            }
        }
    }

    // MARK: - 网络与端口监听速查
    func readLocalIP() -> String {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return "未连接" }
        defer { freeifaddrs(ifaddr) }
        var fallback = "未连接"
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            if let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: current.pointee.ifa_name)
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                let ip = String(cString: host)
                if name == "en0" { return ip }
                if name.hasPrefix("en") && ip != "127.0.0.1" { fallback = ip }
            }
            ptr = current.pointee.ifa_next
        }
        return fallback
    }

    private func readProxySummary() -> String {
        let out = ShellRunner.run("/usr/sbin/scutil", args: ["--proxy"])
        let httpOn = out.contains("HTTPEnable : 1")
        let socksOn = out.contains("SOCKSEnable : 1")
        if httpOn || socksOn {
            if let range = out.range(of: "HTTPPort : ") {
                let tail = out[range.upperBound...].prefix(while: { $0.isNumber })
                if !tail.isEmpty { return "已开启 (:\(tail))" }
            }
            return "已开启"
        }
        return "直连"
    }

    func refreshListeningPorts() {
        DispatchQueue.global(qos: .utility).async {
            // -F pcn 极速机器可读格式，完美支持含空格进程名且速度提升数倍
            let out = ShellRunner.run("/usr/sbin/lsof", args: ["-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcn"], timeout: 10.0)
            var seen = Set<String>()
            var result: [ListeningPort] = []
            var curPid: Int32 = 0
            var curProc: String = ""

            for rawLine in out.split(separator: "\n") {
                guard let prefix = rawLine.first else { continue }
                let val = String(rawLine.dropFirst())
                switch prefix {
                case "p":
                    curPid = Int32(val) ?? 0
                    curProc = ""
                case "c":
                    curProc = val
                case "n":
                    guard curPid > 0, let colonIdx = val.lastIndex(of: ":"),
                          let port = Int(val[val.index(after: colonIdx)...]) else { continue }
                    let addr = String(val[..<colonIdx])
                    let key = "\(curPid)-\(port)"
                    if !seen.contains(key) {
                        seen.insert(key)
                        result.append(ListeningPort(pid: curPid, process: curProc.isEmpty ? "PID \(curPid)" : curProc, port: port, address: addr))
                    }
                default:
                    break
                }
            }
            result.sort { $0.port < $1.port }
            DispatchQueue.main.async {
                self.listeningPorts = Array(result.prefix(24))
            }
        }
    }

    func killPort(pid: Int32) {
        kill(pid, SIGTERM)
        showToast("已终止 PID \(pid)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            self.refreshListeningPorts()
        }
    }

    // MARK: - 迷你开发工具（二维码生成 / 强密码 / JSON 美化）
    func makeQRCodeImage(from text: String) -> NSImage? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let data = trimmed.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 8, y: 8))
        let ciCtx = CIContext(options: nil)
        guard let cgImg = ciCtx.createCGImage(scaled, from: scaled.extent) else { return nil }
        return NSImage(cgImage: cgImg, size: NSSize(width: scaled.extent.width, height: scaled.extent.height))
    }

    func copyImageToPasteboard(_ img: NSImage) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([img])
        showToast("已复制二维码图片，可直接 ⌘V 发送")
    }

    func generateStrongPassword(
        length: Int = 16,
        includeUpper: Bool = true,
        includeLower: Bool = true,
        includeDigits: Bool = true,
        includeSymbols: Bool = true
    ) -> String {
        let upper = Array("ABCDEFGHJKLMNPQRSTUVWXYZ")
        let lower = Array("abcdefghijkmnopqrstuvwxyz")
        let digits = Array("23456789")
        let symbols = Array("!@#$%^&*-_+=?")

        var pools: [[Character]] = []
        if includeUpper { pools.append(upper) }
        if includeLower { pools.append(lower) }
        if includeDigits { pools.append(digits) }
        if includeSymbols { pools.append(symbols) }
        if pools.isEmpty { pools = [lower, digits] }

        let targetLen = max(4, min(64, length))
        var result: [Character] = []
        // 确保每个已勾选的字符类型至少出现 1 位
        for pool in pools.prefix(targetLen) {
            if let ch = pool.randomElement() {
                result.append(ch)
            }
        }
        let merged = pools.flatMap { $0 }
        while result.count < targetLen {
            if let ch = merged.randomElement() {
                result.append(ch)
            }
        }
        return String(result.shuffled())
    }

    private func postSystemNotification(title: String, body: String) {
        let escTitle = title.replacingOccurrences(of: "\"", with: "\\\"")
        let escBody = body.replacingOccurrences(of: "\"", with: "\\\"").replacingOccurrences(of: "\n", with: " ")
        DispatchQueue.global(qos: .utility).async {
            ShellRunner.run("/usr/bin/osascript", args: [
                "-e", "display notification \"\(escBody)\" with title \"\(escTitle)\""
            ])
        }
    }
}

// MARK: - 极速 OCR 悬浮结果卡（识别完成 150ms 即时浮现，同步全局主题与透明度 + 一键弹出独立翻译窗）
struct OCRResultFloatingView: View {
    @ObservedObject var actions: SystemActions
    @ObservedObject var prefs: AppPreferencesManager = .shared
    let text: String
    let ms: Int
    let width: CGFloat
    let height: CGFloat
    var onCopy: (String) -> Void
    var onTranslate: (String) -> Void
    var onClose: () -> Void

    private var isDark: Bool { actions.isDarkAppearance }
    private var ctaFg: Color { prefs.uiTheme.primaryCtaForeground(isDark: isDark) }
    private var ctaFill: LinearGradient { prefs.uiTheme.primaryCtaGradient(isDark: isDark) }
    private var panelRadius: CGFloat { prefs.uiTheme.cardCornerRadius }

    var body: some View {
        let ocrAccent = prefs.uiTheme.fixedAccent ?? Color(red: 0.24, green: 0.64, blue: 1.0)
        let op = prefs.panelOpacity
        ZStack {
            VisualEffectBackdrop(isDark: isDark, cornerRadius: panelRadius)
            (isDark
             ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.92 * op), Color(red: 0.078, green: 0.086, blue: 0.112).opacity(0.92 * op)], startPoint: .top, endPoint: .bottom)
             : LinearGradient(colors: [Color.white.opacity(0.96 * op), Color(red: 0.980, green: 0.984, blue: 0.995).opacity(0.96 * op)], startPoint: .top, endPoint: .bottom))
            RadialGradient(
                colors: [ocrAccent.opacity((isDark ? 0.16 : 0.08) * op), Color.clear],
                center: UnitPoint(x: 0.18, y: 0.0),
                startRadius: 6,
                endRadius: 210
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 9.5) {
                    ZStack {
                        Circle()
                            .fill(ocrAccent.opacity(isDark ? 0.18 : 0.12))
                            .overlay(Circle().stroke(ocrAccent.opacity(0.40), lineWidth: 0.6))
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(ocrAccent)
                    }
                    .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(text.isEmpty ? "未识别到文字" : "截图识字 OCR 完成")
                                .font(.system(size: 13.5, weight: .bold))
                                .foregroundColor(.primary)
                                .fixedSize(horizontal: true, vertical: false)
                            if !text.isEmpty {
                                Text("\(ms)ms")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Color.green.opacity(0.18)))
                                    .foregroundColor(Color(red: 0.22, green: 0.86, blue: 0.58))
                            }
                        }
                        Text(text.isEmpty ? "请框选包含清晰文字的区域重试" : "共 \(text.count) 字 · 已自动写入剪贴板 · Esc 关闭")
                            .font(.system(size: 10.2))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help("关闭窗口 (Esc)")
                }

                if !text.isEmpty {
                    ScrollView {
                        Text(text)
                            .font(.system(size: 12.5))
                            .lineSpacing(3.5)
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10.5)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isDark ? Color(red: 0.056, green: 0.062, blue: 0.082).opacity(0.90) : Color(red: 0.952, green: 0.958, blue: 0.974))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.055), lineWidth: 0.6)
                    )

                    HStack(spacing: 9) {
                        Button {
                            onCopy(text)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.doc.fill").font(.system(size: 11))
                                Text("复制全文").font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .foregroundColor(.primary)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)))
                            .overlay(Capsule().stroke(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.06), lineWidth: 0.55))
                        }
                        .buttonStyle(.plain)

                        Button {
                            onTranslate(text)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "character.bubble.fill").font(.system(size: 11))
                                Text("极速翻译").font(.system(size: 12, weight: .bold)).fixedSize(horizontal: true, vertical: false)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .foregroundColor(ctaFg)
                            .background(Capsule().fill(ctaFill))
                            .shadow(color: .black.opacity(isDark ? 0.28 : 0.16), radius: 7, y: 2.5)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(15)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: panelRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: panelRadius, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isDark ? [Color.white.opacity(0.22), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
                .allowsHitTesting(false)
        )
        .preferredColorScheme(isDark ? .dark : .light)
    }
}

// MARK: - 独立悬浮快捷翻译窗（无需展开菜单栏或灵动岛，直接弹出即译，关闭归零内存）
struct QuickTranslatorFloatingView: View {
    @ObservedObject var actions: SystemActions
    let clipboard: ClipboardManager?
    @ObservedObject var prefs: AppPreferencesManager = .shared
    let width: CGFloat
    let height: CGFloat
    var onCaptureTranslate: () -> Void
    var onClose: () -> Void

    private var isDark: Bool { actions.isDarkAppearance }
    private var ctaFg: Color { prefs.uiTheme.primaryCtaForeground(isDark: isDark) }
    private var ctaFill: LinearGradient { prefs.uiTheme.primaryCtaGradient(isDark: isDark) }
    private var panelRadius: CGFloat { prefs.uiTheme.cardCornerRadius }
    private var wellBg: Color { isDark ? Color(red: 0.056, green: 0.062, blue: 0.082).opacity(0.90) : Color(red: 0.952, green: 0.958, blue: 0.974) }
    private var wellBorder: Color { isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.065) }

    var body: some View {
        let trAccent = prefs.uiTheme.fixedAccent ?? Color(red: 0.34, green: 0.58, blue: 1.0)
        let op = prefs.panelOpacity

        ZStack {
            VisualEffectBackdrop(isDark: isDark, cornerRadius: panelRadius)
            (isDark
             ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.93 * op), Color(red: 0.075, green: 0.084, blue: 0.110).opacity(0.94 * op)], startPoint: .top, endPoint: .bottom)
             : LinearGradient(colors: [Color.white.opacity(0.96 * op), Color(red: 0.972, green: 0.978, blue: 0.992).opacity(0.96 * op)], startPoint: .top, endPoint: .bottom))
            RadialGradient(
                colors: [trAccent.opacity((isDark ? 0.16 : 0.09) * op), Color.clear],
                center: UnitPoint(x: 0.16, y: 0.0),
                startRadius: 6,
                endRadius: 230
            )
            .allowsHitTesting(false)

            VStack(spacing: 11) {
                // 顶栏（可拖动）
                HStack(spacing: 9.5) {
                    ZStack {
                        Circle()
                            .fill(trAccent.opacity(isDark ? 0.20 : 0.12))
                            .overlay(Circle().stroke(trAccent.opacity(0.40), lineWidth: 0.6))
                        Image(systemName: "character.bubble.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(trAccent)
                    }
                    .frame(width: 29, height: 29)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("快捷翻译")
                                .font(.system(size: 13.8, weight: .bold))
                                .foregroundColor(.primary)
                            if !actions.translateLatencyLabel.isEmpty {
                                Text(actions.translateLatencyLabel)
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Color.green.opacity(0.18)))
                                    .foregroundColor(Color(red: 0.22, green: 0.86, blue: 0.58))
                            }
                        }
                        Text(actions.translateDetectedLabel.isEmpty ? "中/英/日/韩/法/德/西/俄 · 输入自动极速译 · Esc 关闭" : "已识别源语言：\(actions.translateDetectedLabel)")
                            .font(.system(size: 9.6))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help("关闭翻译窗 (Esc)")
                }

                // 语言选择栏 + 互换胶囊
                HStack(spacing: 6) {
                    Picker("", selection: $actions.translateFromLang) {
                        ForEach(SystemActions.translateLangs, id: \.code) { item in
                            Text(item.name).tag(item.code)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity)

                    Button {
                        actions.swapTranslateLanguages()
                    } label: {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(.primary)
                            .frame(width: 30, height: 24)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                    .help("互换语言")

                    Picker("", selection: $actions.translateToLang) {
                        ForEach(SystemActions.translateTargetLangs, id: \.code) { item in
                            Text(item.name).tag(item.code)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: .infinity)
                    .onChange(of: actions.translateToLang) { _, _ in
                        if !actions.translateInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            actions.performTranslate()
                        }
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(wellBg))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(wellBorder, lineWidth: 0.6))

                // 原文输入区
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text("原文")
                            .font(.system(size: 10.2, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button("粘贴剪贴板") {
                            if let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !clip.isEmpty {
                                actions.translateInput = clip
                                actions.performTranslate()
                            } else {
                                actions.showToast("剪贴板暂无文本")
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.2, weight: .semibold))
                        .foregroundColor(trAccent)

                        if !actions.translateInput.isEmpty {
                            Button("清空") {
                                actions.translateInput = ""
                                actions.translateOutput = ""
                                actions.translateDetectedLabel = ""
                                actions.translateLatencyLabel = ""
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.2))
                            .foregroundColor(.secondary)
                        }
                    }

                    TextEditor(text: $actions.translateInput)
                        .font(.system(size: 12.5))
                        .scrollContentBackground(.hidden)
                        .padding(8)
                        .frame(height: 104)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(wellBg))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(wellBorder, lineWidth: 0.6))
                        .onChange(of: actions.translateInput) { _, _ in
                            actions.scheduleAutoTranslate()
                        }
                }

                // 截屏翻译 + 立即翻译操作栏
                HStack(spacing: 8) {
                    Button(action: onCaptureTranslate) {
                        HStack(spacing: 5) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 11, weight: .semibold))
                            Text("截屏翻译")
                                .font(.system(size: 11.8, weight: .semibold))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .foregroundColor(.primary)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)))
                        .overlay(Capsule().stroke(isDark ? Color.white.opacity(0.15) : Color.black.opacity(0.06), lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                    .help("框选屏幕任意文字区域，自动识别并翻译")

                    Button {
                        actions.performTranslate()
                    } label: {
                        HStack(spacing: 6) {
                            if actions.isTranslating {
                                ProgressView().scaleEffect(0.58).frame(width: 12, height: 12)
                            } else {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            Text(actions.isTranslating ? "正在翻译…" : "立即翻译")
                                .font(.system(size: 11.8, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundColor(ctaFg)
                        .background(Capsule().fill(ctaFill))
                        .shadow(color: .black.opacity(isDark ? 0.28 : 0.16), radius: 7, y: 2.5)
                    }
                    .buttonStyle(.plain)
                    .disabled(actions.isTranslating)
                }

                // 译文结果区
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text("译文")
                            .font(.system(size: 10.2, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        if !actions.translateOutput.isEmpty {
                            Button {
                                if let cm = clipboard {
                                    cm.copyPlain(actions.translateOutput)
                                    cm.insert(content: actions.translateOutput, kind: "text")
                                } else {
                                    let pb = NSPasteboard.general
                                    pb.clearContents()
                                    pb.setString(actions.translateOutput, forType: .string)
                                }
                                actions.showToast("已复制译文到剪贴板")
                            } label: {
                                HStack(spacing: 3.5) {
                                    Image(systemName: "doc.on.doc.fill").font(.system(size: 9.5))
                                    Text("复制译文").font(.system(size: 10.2, weight: .semibold))
                                }
                                .foregroundColor(trAccent)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ScrollView {
                        if actions.translateOutput.isEmpty {
                            Text(actions.isTranslating ? "双引擎极速翻译中…" : "输入文字或点击「截屏翻译」即刻获取译文")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary.opacity(0.75))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                        } else {
                            Text(actions.translateOutput)
                                .font(.system(size: 12.8))
                                .lineSpacing(3.5)
                                .foregroundColor(.primary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(wellBg))
                    .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(wellBorder, lineWidth: 0.6))
                }
            }
            .padding(16)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: panelRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: panelRadius, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isDark ? [Color.white.opacity(0.24), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
        .preferredColorScheme(isDark ? .dark : .light)
    }
}

// MARK: - 桌面小组件操作轻量悬浮 HUD 提示胶囊（主面板未展开时自动反馈，2.6s 后销毁零内存）
private struct FloatingHUDToastView: View {
    let message: String
    let isDark: Bool

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(Color(red: 0.22, green: 0.88, blue: 0.58))
            Text(message)
                .font(.system(size: 11.8, weight: .semibold))
                .foregroundColor(isDark ? .white : Color(red: 0.10, green: 0.11, blue: 0.14))
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(
            ZStack {
                VisualEffectBackdrop(isDark: isDark, cornerRadius: 999)
                Capsule().fill(isDark ? Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.84) : Color.white.opacity(0.92))
            }
        )
        .overlay(
            Capsule().stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.10), lineWidth: 0.7)
        )
        .fixedSize()
        .preferredColorScheme(isDark ? .dark : .light)
    }
}

// MARK: - 全屏统一变暗截图框选引擎（支持多显示器同步变暗、顶部精致提示胶囊、镂空高亮选区与角标，用完立即释放零内存）
struct CapturePromptSpec {
    let badgeTitle: String
    let instruction: String
    let releaseHint: String
    let accentColor: NSColor
}

private final class DimmedCaptureOverlayWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

private final class DimmedCaptureCanvasView: NSView {
    let spec: CapturePromptSpec
    let isPrimaryPromptScreen: Bool
    var onConfirm: ((CGRect) -> Void)?
    var onCancel: (() -> Void)?

    private var startPoint: CGPoint?
    private var currentPoint: CGPoint?
    private var cancelBtnRect: CGRect = .zero

    init(frame: NSRect, spec: CapturePromptSpec, isPrimaryPromptScreen: Bool) {
        self.spec = spec
        self.isPrimaryPromptScreen = isPrimaryPromptScreen
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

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
        guard let rect = selectedViewRect(), rect.width >= 12, rect.height >= 12,
              let win = window else {
            startPoint = nil
            currentPoint = nil
            needsDisplay = true
            return
        }
        let winRect = win.convertToScreen(rect)
        let primaryHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.screens.first?.frame.height
            ?? (win.screen?.frame.height ?? 900)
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
        // 统一深邃柔暗遮罩，清晰提示用户当前已进入截图框选模式
        NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.05, alpha: 0.44).setFill()
        bounds.fill()

        if let sel = selectedViewRect(), sel.width > 2, sel.height > 2 {
            // 100% 镂空还原真实亮度，方便精准框选文字/内容
            if let ctx = NSGraphicsContext.current?.cgContext {
                ctx.saveGState()
                ctx.setBlendMode(.clear)
                NSColor.clear.setFill()
                sel.fill()
                ctx.restoreGState()
            }

            // 精致高亮边框
            let border = NSBezierPath(rect: sel.insetBy(dx: -1, dy: -1))
            border.lineWidth = 2.0
            spec.accentColor.setStroke()
            border.stroke()

            // 四角 L 型精密取景角标
            let arm = min(13.0, min(sel.width, sel.height) * 0.35)
            if arm >= 5 {
                let cornerPath = NSBezierPath()
                cornerPath.lineWidth = 2.8
                cornerPath.lineCapStyle = .round
                let minX = sel.minX - 1.5, maxX = sel.maxX + 1.5
                let minY = sel.minY - 1.5, maxY = sel.maxY + 1.5
                // 左上
                cornerPath.move(to: NSPoint(x: minX, y: maxY - arm))
                cornerPath.line(to: NSPoint(x: minX, y: maxY))
                cornerPath.line(to: NSPoint(x: minX + arm, y: maxY))
                // 右上
                cornerPath.move(to: NSPoint(x: maxX - arm, y: maxY))
                cornerPath.line(to: NSPoint(x: maxX, y: maxY))
                cornerPath.line(to: NSPoint(x: maxX, y: maxY - arm))
                // 左下
                cornerPath.move(to: NSPoint(x: minX, y: minY + arm))
                cornerPath.line(to: NSPoint(x: minX, y: minY))
                cornerPath.line(to: NSPoint(x: minX + arm, y: minY))
                // 右下
                cornerPath.move(to: NSPoint(x: maxX - arm, y: minY))
                cornerPath.line(to: NSPoint(x: maxX, y: minY))
                cornerPath.line(to: NSPoint(x: maxX, y: minY + arm))
                NSColor.white.withAlphaComponent(0.95).setStroke()
                cornerPath.stroke()
            }

            // 实时尺寸与松手提示胶囊
            let dimText = "\(Int(sel.width)) × \(Int(sel.height)) px  ·  \(spec.releaseHint)"
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold),
                .foregroundColor: NSColor.white
            ]
            let sz = (dimText as NSString).size(withAttributes: attrs)
            let pillW = sz.width + 22
            let pillH = sz.height + 10
            let preferTopY = sel.maxY + 10
            let pillY = (preferTopY + pillH < bounds.height - 96) ? preferTopY : max(14, sel.minY - pillH - 10)
            let pillX = max(14, min(bounds.width - pillW - 14, sel.minX))
            let pillRect = CGRect(x: pillX, y: pillY, width: pillW, height: pillH)
            NSColor(calibratedRed: 0.06, green: 0.075, blue: 0.11, alpha: 0.88).setFill()
            let pPath = NSBezierPath(roundedRect: pillRect, xRadius: 9, yRadius: 9)
            pPath.fill()
            NSColor.white.withAlphaComponent(0.22).setStroke()
            pPath.lineWidth = 0.75
            pPath.stroke()
            (dimText as NSString).draw(at: NSPoint(x: pillRect.minX + 11, y: pillRect.minY + 5), withAttributes: attrs)
        }

        drawTopPromptBanner()
    }

    private func drawTopPromptBanner() {
        let titleFont = NSFont.systemFont(ofSize: 13, weight: .bold)
        let hintFont = NSFont.systemFont(ofSize: 12.5, weight: .medium)
        let cancelFont = NSFont.systemFont(ofSize: 11.5, weight: .semibold)

        let titleAttrs: [NSAttributedString.Key: Any] = [.font: titleFont, .foregroundColor: NSColor.white]
        let hintAttrs: [NSAttributedString.Key: Any] = [.font: hintFont, .foregroundColor: NSColor.white.withAlphaComponent(0.86)]
        let cancelAttrs: [NSAttributedString.Key: Any] = [.font: cancelFont, .foregroundColor: NSColor.white.withAlphaComponent(0.88)]

        let titleSize = (spec.badgeTitle as NSString).size(withAttributes: titleAttrs)
        let hintStr = isPrimaryPromptScreen ? spec.instruction : "也可直接在此屏幕拖动框选"
        let hintSize = (hintStr as NSString).size(withAttributes: hintAttrs)
        let cancelStr = "Esc / 右键取消"
        let cancelSize = (cancelStr as NSString).size(withAttributes: cancelAttrs)

        let barH: CGFloat = 44
        let dotD: CGFloat = 9
        let cancelBtnW = cancelSize.width + 18
        let cancelBtnH: CGFloat = 26
        let totalW = 16 + dotD + 8 + titleSize.width + 14 + 1 + 14 + hintSize.width + 16 + cancelBtnW + 10

        let barRect = CGRect(
            x: round((bounds.width - totalW) / 2),
            y: bounds.height - 86,
            width: totalW,
            height: barH
        )

        NSColor(calibratedRed: 0.075, green: 0.088, blue: 0.125, alpha: 0.92).setFill()
        let bgPath = NSBezierPath(roundedRect: barRect, xRadius: barH / 2, yRadius: barH / 2)
        bgPath.fill()
        NSColor.white.withAlphaComponent(0.24).setStroke()
        bgPath.lineWidth = 0.85
        bgPath.stroke()

        var x = barRect.minX + 16
        // 发光状态圆点
        let dotRect = CGRect(x: x, y: barRect.midY - dotD / 2, width: dotD, height: dotD)
        spec.accentColor.setFill()
        NSBezierPath(ovalIn: dotRect).fill()
        x += dotD + 8

        // 模式标题
        (spec.badgeTitle as NSString).draw(at: NSPoint(x: x, y: barRect.midY - titleSize.height / 2), withAttributes: titleAttrs)
        x += titleSize.width + 14

        // 细分隔线
        NSColor.white.withAlphaComponent(0.20).setFill()
        CGRect(x: x, y: barRect.midY - 8, width: 1, height: 16).fill()
        x += 15

        // 操作引导语
        (hintStr as NSString).draw(at: NSPoint(x: x, y: barRect.midY - hintSize.height / 2), withAttributes: hintAttrs)
        x += hintSize.width + 16

        // 可点击取消胶囊
        let cr = CGRect(x: x, y: barRect.midY - cancelBtnH / 2, width: cancelBtnW, height: cancelBtnH)
        cancelBtnRect = cr
        NSColor.white.withAlphaComponent(0.14).setFill()
        NSBezierPath(roundedRect: cr, xRadius: cancelBtnH / 2, yRadius: cancelBtnH / 2).fill()
        (cancelStr as NSString).draw(at: NSPoint(x: cr.midX - cancelSize.width / 2, y: cr.midY - cancelSize.height / 2), withAttributes: cancelAttrs)
    }
}

final class DimmedScreenCaptureOverlay {
    static let shared = DimmedScreenCaptureOverlay()

    private var overlayWindows: [DimmedCaptureOverlayWindow] = []
    private var keyMonitor: Any?
    private var activeCompletion: ((CGImage?, CGSize) -> Void)?
    private var activeRegionPicked: ((CGRect) -> Void)?

    /// 弹出全屏多显示器统一变暗提示框选层，确认后自动撤除遮罩并精准截取无遮罩高清原图
    func captureRegion(
        spec: CapturePromptSpec,
        onRegionPicked: ((CGRect) -> Void)? = nil,
        onComplete: @escaping (CGImage?, CGSize) -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.dismissOverlays(invokeCancel: false)
            self.activeCompletion = onComplete
            self.activeRegionPicked = onRegionPicked

            let mouseLoc = NSEvent.mouseLocation
            let primaryPromptScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) })
                ?? NSScreen.main
                ?? NSScreen.screens.first

            var primaryWin: DimmedCaptureOverlayWindow?
            var primaryCanvas: DimmedCaptureCanvasView?

            for screen in NSScreen.screens {
                let win = DimmedCaptureOverlayWindow(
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

                let isPrompt = (screen == primaryPromptScreen)
                let canvas = DimmedCaptureCanvasView(
                    frame: NSRect(origin: .zero, size: screen.frame.size),
                    spec: spec,
                    isPrimaryPromptScreen: isPrompt
                )
                canvas.onCancel = { [weak self] in
                    self?.dismissOverlays(invokeCancel: true)
                }
                canvas.onConfirm = { [weak self] cgRect in
                    self?.handleConfirm(cgRect: cgRect)
                }
                win.contentView = canvas
                self.overlayWindows.append(win)
                if isPrompt {
                    primaryWin = win
                    primaryCanvas = canvas
                }
            }

            self.keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                if event.keyCode == 53 { // Esc
                    self?.dismissOverlays(invokeCancel: true)
                    return nil
                }
                return event
            }

            NSApp.activate(ignoringOtherApps: true)
            for w in self.overlayWindows {
                w.orderFrontRegardless()
            }
            if let pw = primaryWin, let pc = primaryCanvas {
                pw.makeKeyAndOrderFront(nil)
                pw.makeFirstResponder(pc)
            }

            // 丝滑 100ms 渐暗入场，给用户极清晰的视觉进入感
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.10
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                for w in self.overlayWindows {
                    w.animator().alphaValue = 1.0
                }
            }
        }
    }

    private func handleConfirm(cgRect: CGRect) {
        let cb = activeCompletion
        let picked = activeRegionPicked
        activeCompletion = nil
        activeRegionPicked = nil
        dismissOverlays(invokeCancel: false)
        // 松手瞬间 0ms 回调，立即显示 sharingType = .none 的等待提示 HUD（不会被截屏拍进去）
        picked?(cgRect)

        // 等待 55ms 确保 WindowServer 完全撤除暗色遮罩，改用无压缩 -t bmp 省去 PNG 压缩延迟
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.055) {
            DispatchQueue.global(qos: .userInteractive).async {
                let tmpPath = "/tmp/vaultbar_cap_\(Int(Date().timeIntervalSince1970 * 1000)).bmp"
                let rArg = "\(Int(cgRect.origin.x)),\(Int(cgRect.origin.y)),\(Int(cgRect.width)),\(Int(cgRect.height))"
                ShellRunner.run("/usr/sbin/screencapture", args: ["-x", "-t", "bmp", "-R", rArg, tmpPath], timeout: 10)
                defer { try? FileManager.default.removeItem(atPath: tmpPath) }

                var captured: CGImage? = nil
                if FileManager.default.fileExists(atPath: tmpPath),
                   let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
                   !data.isEmpty {
                    if let src = CGImageSourceCreateWithData(data as CFData, nil),
                       let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                        captured = cg
                    } else if let nsImg = NSImage(data: data),
                              let cg = nsImg.cgImage(forProposedRect: nil, context: nil, hints: nil) {
                        captured = cg
                    }
                }
                cb?(captured, cgRect.size)
            }
        }
    }

    func dismissOverlays(invokeCancel: Bool) {
        if let mon = keyMonitor {
            NSEvent.removeMonitor(mon)
            keyMonitor = nil
        }
        for w in overlayWindows {
            w.orderOut(nil)
            w.contentView = nil
        }
        overlayWindows.removeAll()
        if invokeCancel {
            let cb = activeCompletion
            activeCompletion = nil
            activeRegionPicked = nil
            cb?(nil, .zero)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}
