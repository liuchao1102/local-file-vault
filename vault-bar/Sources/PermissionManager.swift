import Foundation
import AppKit
import SwiftUI
import ApplicationServices
import CoreGraphics

final class PermissionManager: ObservableObject {
    static let shared = PermissionManager()

    @Published var screenRecordingGranted: Bool = false
    @Published var accessibilityGranted: Bool = false
    @Published var foldersGranted: Bool = false
    @Published var automationTriggered: Bool = false

    private var refreshTimer: Timer?
    private var onboardingWindow: NSWindow?

    private let completedKey = "VaultBarOnboardingCompleted_v2"

    var hasCompletedOnboarding: Bool {
        UserDefaults.standard.bool(forKey: completedKey)
    }

    var grantedCount: Int {
        [screenRecordingGranted, accessibilityGranted, foldersGranted, automationTriggered].filter { $0 }.count
    }

    func markOnboardingCompleted() {
        UserDefaults.standard.set(true, forKey: completedKey)
    }

    func refreshStatus() {
        DispatchQueue.global(qos: .utility).async {
            let screenOK = CGPreflightScreenCaptureAccess() || Self.probeLiveScreenRecording()
            let axOK = AXIsProcessTrusted()
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path
            let dlOK = (try? fm.contentsOfDirectory(atPath: "\(home)/Downloads")) != nil
            let deskOK = (try? fm.contentsOfDirectory(atPath: "\(home)/Desktop")) != nil
            let autoOK = Self.checkAutomationPermission(bundleId: "com.apple.systemevents")
                || Self.checkAutomationPermission(bundleId: "com.apple.finder")
                || UserDefaults.standard.bool(forKey: "VaultBarAutomationAuthorized")

            DispatchQueue.main.async {
                self.screenRecordingGranted = screenOK
                self.accessibilityGranted = axOK
                self.foldersGranted = dlOK && deskOK
                self.automationTriggered = autoOK
            }
        }
    }

    /// 实时检测屏幕录制权限（弥补 CGPreflightScreenCaptureAccess 在进程未重启前缓存 false 的延迟）
    private static func probeLiveScreenRecording() -> Bool {
        let myPid = ProcessInfo.processInfo.processIdentifier
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return false
        }
        let systemOwners: Set<String> = ["Window Server", "WindowServer", "Dock", "Control Center", "Notification Center", "SystemUIServer"]
        for win in list {
            guard let pid = win[kCGWindowOwnerPID as String] as? Int32, pid != myPid,
                  let layer = win[kCGWindowLayer as String] as? Int, layer == 0,
                  let owner = win[kCGWindowOwnerName as String] as? String, !systemOwners.contains(owner),
                  let title = win[kCGWindowName as String] as? String, !title.isEmpty else {
                continue
            }
            return true
        }
        return false
    }

    /// 原生无弹窗查询 macOS 自动化（AppleEvents）授权状态
    private static func checkAutomationPermission(bundleId: String) -> Bool {
        let target = NSAppleEventDescriptor(bundleIdentifier: bundleId)
        guard let desc = target.aeDesc else { return false }
        let status = AEDeterminePermissionToAutomateTarget(desc, typeWildCard, typeWildCard, false)
        return status == noErr
    }

    func relaunchApp() {
        let bundlePath = Bundle.main.bundlePath
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/bin/sh")
        proc.arguments = ["-c", "sleep 0.35 && open -n \"\(bundlePath)\""]
        try? proc.run()
        NSApp.terminate(nil)
    }

    func requestScreenRecording() {
        _ = CGRequestScreenCaptureAccess()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.refreshStatus() }
    }

    func requestAccessibility() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { self.refreshStatus() }
    }

    func requestFoldersAccess() {
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path
            // 依次触达桌面、下载、文稿与废纸篓，提前一次性弹出系统文件夹访问授权
            _ = try? fm.contentsOfDirectory(atPath: "\(home)/Desktop")
            _ = try? fm.contentsOfDirectory(atPath: "\(home)/Downloads")
            _ = try? fm.contentsOfDirectory(atPath: "\(home)/Documents")
            _ = try? fm.contentsOfDirectory(atPath: "\(home)/.Trash")
            DispatchQueue.main.async {
                self.refreshStatus()
                if !self.foldersGranted {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
        }
    }

    func requestAutomationAccess() {
        DispatchQueue.global(qos: .userInitiated).async {
            // 一次性触发 System Events（外观/分屏）和常用音乐 App 的自动化授权
            _ = ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"System Events\" to get dark mode of appearance preferences"], timeout: 15)
            let runningBundles = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
            if runningBundles.contains("com.apple.Music") {
                _ = ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Music\" to get player state as text"], timeout: 10)
            }
            if runningBundles.contains("com.spotify.client") {
                _ = ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Spotify\" to get player state as text"], timeout: 10)
            }
            let granted = Self.checkAutomationPermission(bundleId: "com.apple.systemevents")
            if granted {
                UserDefaults.standard.set(true, forKey: "VaultBarAutomationAuthorized")
            } else {
                DispatchQueue.main.async {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
                        NSWorkspace.shared.open(url)
                    }
                }
            }
            DispatchQueue.main.async {
                self.refreshStatus()
            }
        }
    }

    func showOnboardingWindowIfNeeded(onFinished: @escaping () -> Void) {
        refreshStatus()
        guard !hasCompletedOnboarding else { return }
        // 若所有核心权限已开启，则静默完成无需打扰
        let screenOK = CGPreflightScreenCaptureAccess()
        let axOK = AXIsProcessTrusted()
        if screenOK && axOK {
            markOnboardingCompleted()
            return
        }
        presentOnboardingWindow(onFinished: onFinished)
    }

    func presentOnboardingWindow(onFinished: @escaping () -> Void) {
        refreshStatus()

        if let existing = onboardingWindow, existing.isVisible {
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }

        let view = PermissionOnboardingView(manager: self) { [weak self] in
            self?.closeOnboardingWindow()
            onFinished()
        }

        let hc = NSHostingController(rootView: view)
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 492, height: 530),
            styleMask: [.titled, .closable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.titleVisibility = .hidden
        win.titlebarAppearsTransparent = true
        win.isMovableByWindowBackground = true
        win.isReleasedWhenClosed = false
        win.backgroundColor = .clear
        win.isOpaque = false
        win.contentViewController = hc
        win.center()
        win.level = .floating

        onboardingWindow = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)

        refreshTimer?.invalidate()
        refreshTimer = Timer.scheduledTimer(withTimeInterval: 1.4, repeats: true) { [weak self] _ in
            self?.refreshStatus()
        }
    }

    func closeOnboardingWindow() {
        refreshTimer?.invalidate()
        refreshTimer = nil
        onboardingWindow?.close()
        onboardingWindow = nil
    }
}

struct PermissionOnboardingView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var manager: PermissionManager
    var onComplete: () -> Void

    private var isDark: Bool { colorScheme == .dark }
    private var ctaFg: Color { isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white }
    private var ctaFill: LinearGradient {
        isDark
            ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.21), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let readyColor = manager.grantedCount == 4 ? Color(red: 0.20, green: 0.86, blue: 0.60) : Color(red: 0.24, green: 0.64, blue: 1.0)
        ZStack {
            VisualEffectBackdrop(isDark: isDark)
                .ignoresSafeArea()
            (isDark
             ? Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.84)
             : Color(red: 0.940, green: 0.948, blue: 0.966).opacity(0.88))
                .ignoresSafeArea()
            RadialGradient(
                colors: [readyColor.opacity(isDark ? 0.20 : 0.10), Color.clear],
                center: .top,
                startRadius: 10,
                endRadius: 280
            )
            .ignoresSafeArea()

            VStack(spacing: 14) {
                // 顶部品牌欢迎区
                VStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(ctaFill)
                            .overlay(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .stroke(LinearGradient(colors: isDark ? [Color.white, Color.white.opacity(0.35)] : [Color.white.opacity(0.28), Color.black.opacity(0.15)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                            )
                        Text("V")
                            .font(.system(size: 29, weight: .black, design: .rounded))
                            .foregroundColor(ctaFg)
                    }
                    .frame(width: 54, height: 54)
                    .shadow(color: .black.opacity(isDark ? 0.36 : 0.18), radius: 12, y: 4)

                    Text("欢迎使用 Vault Bar")
                        .font(.system(size: 19, weight: .bold, design: .rounded))
                    Text("首次使用建议一次性开启所需权限，后续功能开箱即用、不再弹窗打扰")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding(.top, 10)

                // 权限进度 16 格精密竖条刻度条
                HStack(spacing: 10) {
                    Text("已就绪 \(manager.grantedCount) / 4 项权限")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(readyColor)
                    HStack(spacing: 3.5) {
                        ForEach(0..<16, id: \.self) { i in
                            let lit = Double(i) / 16.0 < Double(manager.grantedCount) / 4.0
                            let major = (i % 4 == 0)
                            Capsule()
                                .fill(lit ? readyColor : (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.09)))
                                .frame(maxWidth: .infinity)
                                .frame(height: major ? 8.5 : 5.2)
                        }
                    }
                }
                .padding(.horizontal, 6)

                // 4 项核心权限引导列表
                VStack(spacing: 8) {
                    permissionRow(
                        icon: "camera.viewfinder",
                        tint: Color(red: 0.24, green: 0.64, blue: 1.0),
                        title: "屏幕录制权限",
                        desc: "用于截图识字 OCR、屏幕贴图标注、录屏与音乐歌名识别",
                        granted: manager.screenRecordingGranted,
                        buttonLabel: "去系统开启"
                    ) {
                        manager.requestScreenRecording()
                    }

                    permissionRow(
                        icon: "macwindow.on.rectangle",
                        tint: Color(red: 0.62, green: 0.48, blue: 1.0),
                        title: "辅助功能权限",
                        desc: "用于当前窗口一键分屏排版，以及网易云 / QQ 音乐媒体键控制",
                        granted: manager.accessibilityGranted,
                        buttonLabel: "去系统开启"
                    ) {
                        manager.requestAccessibility()
                    }

                    permissionRow(
                        icon: "folder.badge.gearshape",
                        tint: Color(red: 0.16, green: 0.84, blue: 0.72),
                        title: "文件夹与磁盘访问",
                        desc: "用于磁盘大文件排行、残留安装包清理、清空废纸篓与桌面导入 Vault",
                        granted: manager.foldersGranted,
                        buttonLabel: "一键授权"
                    ) {
                        manager.requestFoldersAccess()
                    }

                    permissionRow(
                        icon: "music.note.list",
                        tint: Color(red: 0.98, green: 0.36, blue: 0.50),
                        title: "系统与音乐自动化",
                        desc: "用于深色模式切换、静音控制、以及 Apple Music / Spotify 播放同步",
                        granted: manager.automationTriggered,
                        buttonLabel: "一键授权"
                    ) {
                        manager.requestAutomationAccess()
                    }
                }

                Text("提示：若在系统设置中刚开启或更新版本后仍显示未授权，请在对应项「关→开」重勾一次并点击下方「重启刷新」。")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary.opacity(0.85))
                    .multilineTextAlignment(.center)

                Spacer(minLength: 0)

                // 底部操作按钮（高对比象牙白 / 曜石黑主行动胶囊）
                HStack(spacing: 8) {
                    Button {
                        manager.markOnboardingCompleted()
                        onComplete()
                    } label: {
                        Text("稍后再说")
                            .font(.system(size: 11.5, weight: .semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9.5)
                            .foregroundColor(.secondary)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())

                    if manager.grantedCount < 4 {
                        Button {
                            manager.relaunchApp()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                                Text("重启刷新").font(.system(size: 11.5, weight: .semibold))
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9.5)
                            .foregroundColor(.primary)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)))
                        }
                        .buttonStyle(TactilePressStyle())
                    }

                    Button {
                        manager.markOnboardingCompleted()
                        onComplete()
                    } label: {
                        Text(manager.grantedCount == 4 ? "全部就绪 · 开始使用" : "完成设置 · 开始使用")
                            .font(.system(size: 12, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9.5)
                            .foregroundColor(ctaFg)
                            .background(Capsule().fill(ctaFill))
                            .shadow(color: .black.opacity(isDark ? 0.30 : 0.18), radius: 8, y: 3)
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }
            .padding(.horizontal, 22)
            .padding(.vertical, 18)
        }
        .frame(width: 492, height: 530)
    }

    private func permissionRow(
        icon: String,
        tint: Color,
        title: String,
        desc: String,
        granted: Bool,
        buttonLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 11) {
            ZStack {
                Circle()
                    .fill(tint.opacity(isDark ? 0.18 : 0.12))
                    .overlay(Circle().stroke(tint.opacity(0.36), lineWidth: 0.6))
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(tint)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 12.2, weight: .semibold))
                    .foregroundColor(.primary)
                Text(desc)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 6)

            if granted {
                HStack(spacing: 3.5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5))
                    Text("已授权")
                        .font(.system(size: 10.5, weight: .bold))
                }
                .foregroundColor(Color(red: 0.20, green: 0.86, blue: 0.58))
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(Capsule().fill(Color.green.opacity(isDark ? 0.16 : 0.12)))
            } else {
                Button(action: action) {
                    Text(buttonLabel)
                        .font(.system(size: 10.5, weight: .bold))
                        .foregroundColor(ctaFg)
                        .padding(.horizontal, 11.5)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(ctaFill))
                        .shadow(color: .black.opacity(isDark ? 0.22 : 0.12), radius: 4, y: 1.5)
                }
                .buttonStyle(TactilePressStyle())
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9.5)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(
                    isDark
                    ? LinearGradient(colors: [Color(red: 0.104, green: 0.112, blue: 0.140), Color(red: 0.076, green: 0.082, blue: 0.106)], startPoint: .top, endPoint: .bottom)
                    : LinearGradient(colors: [Color.white, Color(red: 0.985, green: 0.988, blue: 0.996)], startPoint: .top, endPoint: .bottom)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(
                    granted
                    ? Color.green.opacity(isDark ? 0.36 : 0.30)
                    : (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.065)),
                    lineWidth: 0.65
                )
        )
    }
}
