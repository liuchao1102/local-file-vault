import Foundation
import AppKit
import SwiftUI
import Vision
import IOKit.pwr_mgt
import CoreImage
import Darwin

enum ShellRunner {
    @discardableResult
    static func run(_ executable: String, args: [String] = [], timeout: TimeInterval = 5.0) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            var outputData = Data()
            let readGroup = DispatchGroup()
            readGroup.enter()
            DispatchQueue.global(qos: .utility).async {
                outputData = pipe.fileHandleForReading.readDataToEndOfFile()
                readGroup.leave()
            }
            if readGroup.wait(timeout: .now() + timeout) == .timedOut {
                if proc.isRunning { proc.terminate() }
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

final class SystemActions: ObservableObject {
    @Published var keepAwakeMode: String = "off" // "off" | "30m" | "2h" | "forever"
    @Published var keepAwakeUntil: Date? = nil
    @Published var desktopHidden: Bool = false
    @Published var showHiddenFiles: Bool = false
    @Published var isDarkAppearance: Bool = true
    @Published var isMuted: Bool = false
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

    private var assertionID: IOPMAssertionID = 0
    private var awakeTimer: Timer?
    private var sharedSecTimer: Timer?
    private var toastTimer: Timer?

    private var launchAgentURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/LaunchAgents/com.vault.bar.plist")
    }

    init() {
        loadDailyWellnessState()
        refreshStates()
    }

    deinit {
        disableKeepAwake()
    }

    func showToast(_ msg: String) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.toastMessage = msg
            self.toastTimer?.invalidate()
            self.toastTimer = Timer.scheduledTimer(withTimeInterval: 2.6, repeats: false) { [weak self] _ in
                self?.toastMessage = nil
            }
        }
    }

    func refreshStates() {
        DispatchQueue.global(qos: .utility).async {
            let createDesk = ShellRunner.run("/usr/bin/defaults", args: ["read", "com.apple.finder", "CreateDesktop"])
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let showAll = ShellRunner.run("/usr/bin/defaults", args: ["read", "com.apple.finder", "AppleShowAllFiles"])
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            let dark = ShellRunner.run("/usr/bin/defaults", args: ["read", "-g", "AppleInterfaceStyle"])
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "dark"
            let muted = ShellRunner.run("/usr/bin/osascript", args: ["-e", "output muted of (get volume settings)"])
                .trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "true"
            let lan = self.readLocalIP()
            let proxy = self.readProxySummary()
            let autostart = FileManager.default.fileExists(atPath: self.launchAgentURL.path)

            DispatchQueue.main.async {
                self.desktopHidden = (createDesk == "0" || createDesk == "false")
                self.showHiddenFiles = (showAll == "1" || showAll == "true" || showAll == "yes")
                self.isDarkAppearance = dark
                self.isMuted = muted
                self.localIP = lan
                self.proxyStatus = proxy
                self.launchAtLogin = autostart
            }
        }
    }

    // MARK: - 防休眠（原生 IOKit IOPMAssertion，零子进程）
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
        if mode == "30m" {
            let until = Date().addingTimeInterval(30 * 60)
            keepAwakeUntil = until
            scheduleAwakeStop(seconds: 30 * 60)
            showToast("防休眠已开启：30 分钟")
        } else if mode == "2h" {
            let until = Date().addingTimeInterval(120 * 60)
            keepAwakeUntil = until
            scheduleAwakeStop(seconds: 120 * 60)
            showToast("防休眠已开启：2 小时")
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
        let nextHidden = !desktopHidden
        desktopHidden = nextHidden
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/defaults", args: ["write", "com.apple.finder", "CreateDesktop", "-bool", nextHidden ? "false" : "true"])
            ShellRunner.run("/usr/bin/killall", args: ["Finder"])
            self.showToast(nextHidden ? "已隐藏桌面图标（演示模式）" : "已恢复显示桌面图标")
        }
    }

    func toggleHiddenFiles() {
        let nextShow = !showHiddenFiles
        showHiddenFiles = nextShow
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/defaults", args: ["write", "com.apple.finder", "AppleShowAllFiles", "-bool", nextShow ? "true" : "false"])
            ShellRunner.run("/usr/bin/killall", args: ["Finder"])
            self.showToast(nextShow ? "已显示隐藏文件 (.env / .git)" : "已隐藏系统隐藏文件")
        }
    }

    func toggleAppearance() {
        let nextDark = !isDarkAppearance
        isDarkAppearance = nextDark
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/osascript", args: [
                "-e", "tell application \"System Events\" to tell appearance preferences to set dark mode to \(nextDark ? "true" : "false")"
            ])
            self.showToast(nextDark ? "已切换为深色外观" : "已切换为浅色外观")
        }
    }

    func toggleMute() {
        let nextMuted = !isMuted
        isMuted = nextMuted
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/osascript", args: ["-e", "set volume output muted \(nextMuted ? "true" : "false")"])
            self.showToast(nextMuted ? "系统已静音" : "已取消静音")
        }
    }

    func sleepDisplay() {
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/pmset", args: ["displaysleepnow"])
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
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: Date())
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

    // MARK: - 极速离线截图 OCR（macOS Vision Rev3 智能降采样 ~150ms + 悬浮结果卡即时展示 & 一键翻译）
    private static func fastRecognizeText(from cgImage: CGImage, languages: [String]) -> (text: String, ms: Int) {
        let t0 = CFAbsoluteTimeGetCurrent()
        // 超过 2000px 的超高分 Retina 图先快速缩放到 2000px 以内，识别速度提升 3~5 倍且精度无损
        let inputCG: CGImage = {
            let maxDim = max(cgImage.width, cgImage.height)
            guard maxDim > 2000 else { return cgImage }
            let scale = 2000.0 / Double(maxDim)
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

        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.recognitionLanguages = languages
        req.usesLanguageCorrection = true
        if #available(macOS 13.0, *) {
            req.automaticallyDetectsLanguage = true
        }

        let handler = VNImageRequestHandler(cgImage: inputCG, options: [:])
        do {
            try handler.perform([req])
            let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            let text = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            let ms = max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000))
            return (text, ms)
        } catch {
            return ("", max(1, Int((CFAbsoluteTimeGetCurrent() - t0) * 1000)))
        }
    }

    private func showOCRResultPanel(text: String, ms: Int, clipboard: ClipboardManager) {
        ocrResultPanel?.orderOut(nil)
        ocrResultPanel = nil

        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w: CGFloat = 404
        let h: CGFloat = text.isEmpty ? 94 : 268
        let view = OCRResultFloatingView(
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
                self.ocrResultPanel?.orderOut(nil)
                self.ocrResultPanel = nil
                self.translateFromLang = "auto"
                self.translateInput = currentText
                self.translateOutput = ""
                self.onOpenTranslatorRequested?()
                self.performTranslate()
            },
            onClose: { [weak self] in
                self?.ocrResultPanel?.orderOut(nil)
                self?.ocrResultPanel = nil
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
        let hc = NSHostingController(rootView: view)
        panel.contentViewController = hc
        panel.setContentSize(NSSize(width: w, height: h))
        panel.setFrameOrigin(origin)
        ocrResultPanel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
    }

    func captureAndOCR(onClosePopover: () -> Void, clipboard: ClipboardManager) {
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            DispatchQueue.global(qos: .userInteractive).async {
                let tmpPath = "/tmp/vaultbar_ocr_\(Int(Date().timeIntervalSince1970 * 1000)).png"
                ShellRunner.run("/usr/sbin/screencapture", args: ["-i", "-x", tmpPath], timeout: 60)
                defer { try? FileManager.default.removeItem(atPath: tmpPath) }
                guard FileManager.default.fileExists(atPath: tmpPath),
                      let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
                      let provider = CGDataProvider(data: data as CFData),
                      let cgImage = CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
                    return
                }

                let (text, ms) = Self.fastRecognizeText(from: cgImage, languages: ["zh-Hans", "zh-Hant", "en-US"])
                DispatchQueue.main.async {
                    if !text.isEmpty {
                        clipboard.copyPlain(text)
                        clipboard.insert(content: text, kind: "text")
                        self.showToast("OCR 完成（\(ms)ms · 已复制 \(text.count) 字）")
                    } else {
                        self.showToast("框选区域未识别到文字")
                    }
                    // 立即在屏幕上弹出精致玻璃结果卡（不必再手动点开菜单栏查看，一键复制/翻译！）
                    self.showOCRResultPanel(text: text, ms: ms, clipboard: clipboard)
                }
            }
        }
    }

    // MARK: - 快捷区域截图直接存入 Vault 文件库
    func captureToVault(onClosePopover: () -> Void, vault: VaultBridge) {
        onClosePopover()
        DispatchQueue.global(qos: .userInitiated).async {
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyyMMdd_HHmmss"
            let name = "截图_\(fmt.string(from: Date())).png"
            let tmpURL = URL(fileURLWithPath: "/tmp/\(name)")
            ShellRunner.run("/usr/sbin/screencapture", args: ["-i", "-x", tmpURL.path], timeout: 60)
            guard FileManager.default.fileExists(atPath: tmpURL.path) else { return }
            vault.importFiles([tmpURL]) { msg in
                try? FileManager.default.removeItem(at: tmpURL)
                self.showToast(msg)
                self.postSystemNotification(title: "Vault Bar 截图已归档", body: msg)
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

    // MARK: - 极速截屏翻译（框选区域 -> 150ms Vision Rev3 OCR -> 并发双路极速译文）
    func captureAndTranslate(onClosePopover: @escaping () -> Void, onReopenTranslator: @escaping () -> Void) {
        onClosePopover()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { [weak self] in
            guard let self = self else { return }
            DispatchQueue.global(qos: .userInteractive).async {
                let tmpPath = "/tmp/vaultbar_tr_\(Int(Date().timeIntervalSince1970 * 1000)).png"
                ShellRunner.run("/usr/sbin/screencapture", args: ["-i", "-x", tmpPath], timeout: 60)
                defer { try? FileManager.default.removeItem(atPath: tmpPath) }
                guard FileManager.default.fileExists(atPath: tmpPath),
                      let data = try? Data(contentsOf: URL(fileURLWithPath: tmpPath)),
                      let provider = CGDataProvider(data: data as CFData),
                      let cgImage = CGImage(pngDataProviderSource: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent) else {
                    return
                }

                let (text, _) = Self.fastRecognizeText(from: cgImage, languages: ["en-US", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR"])
                DispatchQueue.main.async {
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

    /// 对已有图片文件（如剪贴板历史图片）极速 OCR 识字并弹悬浮卡 + 写入剪贴板
    func ocrImageFile(_ url: URL, clipboard: ClipboardManager) {
        DispatchQueue.global(qos: .userInteractive).async {
            guard let img = NSImage(contentsOf: url),
                  let cgImage = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                DispatchQueue.main.async { self.showToast("无法读取图片文件") }
                return
            }
            let (text, ms) = Self.fastRecognizeText(from: cgImage, languages: ["zh-Hans", "zh-Hant", "en-US"])
            DispatchQueue.main.async {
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
        DispatchQueue.global(qos: .userInteractive).async {
            guard let img = NSImage(contentsOf: url),
                  let cgImage = img.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                DispatchQueue.main.async { self.showToast("无法读取图片文件") }
                return
            }
            let (text, _) = Self.fastRecognizeText(from: cgImage, languages: ["en-US", "zh-Hans", "zh-Hant", "ja-JP", "ko-KR"])
            DispatchQueue.main.async {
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

// MARK: - 极速 OCR 悬浮结果卡（识别完成 150ms 即时浮现，已自动复制 + 支持一键极速翻译）
struct OCRResultFloatingView: View {
    @Environment(\.colorScheme) private var colorScheme
    let text: String
    let ms: Int
    let width: CGFloat
    let height: CGFloat
    var onCopy: (String) -> Void
    var onTranslate: (String) -> Void
    var onClose: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    var body: some View {
        ZStack {
            VisualEffectBackdrop(isDark: isDark)
            (isDark ? Color(red: 0.08, green: 0.095, blue: 0.14).opacity(0.78) : Color.white.opacity(0.90))

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 9) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.62, blue: 1.0), Color(red: 0.44, green: 0.44, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "text.viewfinder")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(text.isEmpty ? "未识别到文字" : "截图识字 OCR 完成")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                            .fixedSize(horizontal: true, vertical: false)
                        Text(text.isEmpty ? "请框选包含清晰文字的区域重试" : "耗时 \(ms)ms · 共 \(text.count) 字 · 已自动写入剪贴板")
                            .font(.system(size: 10.2))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary.opacity(0.85))
                    }
                    .buttonStyle(.plain)
                    .help("关闭窗口")
                }

                if !text.isEmpty {
                    ScrollView {
                        Text(text)
                            .font(.system(size: 12.5))
                            .lineSpacing(3)
                            .foregroundColor(.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06), lineWidth: 0.6))

                    HStack(spacing: 9) {
                        Button {
                            onCopy(text)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.doc.fill").font(.system(size: 11))
                                Text("复制全文").font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7.5)
                            .foregroundColor(.primary)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.07)))
                        }
                        .buttonStyle(.plain)

                        Button {
                            onTranslate(text)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "character.bubble.fill").font(.system(size: 11))
                                Text("极速翻译").font(.system(size: 12, weight: .semibold)).fixedSize(horizontal: true, vertical: false)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7.5)
                            .foregroundColor(.white)
                            .background(Capsule().fill(LinearGradient(colors: [Color(red: 0.48, green: 0.40, blue: 1.0), Color(red: 0.22, green: 0.58, blue: 1.0)], startPoint: .leading, endPoint: .trailing)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(14)
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.08), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
    }
}
