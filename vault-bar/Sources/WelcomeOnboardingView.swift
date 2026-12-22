import SwiftUI
import AppKit

/// 公开发布版首次启动 2 步场景化欢迎引导（零冷启动权限轰炸：按需选模块，权限等到实际点击对应功能时再申请）
final class WelcomeOnboardingController {
    static let shared = WelcomeOnboardingController()

    private var window: NSWindow?

    private init() {}

    func showIfNeeded(
        notch: DynamicNotchManager,
        onOpenPermissions: @escaping () -> Void,
        onFinished: @escaping () -> Void
    ) {
        guard !AppPreferencesManager.shared.hasCompletedWelcomeOnboarding else { return }
        present(notch: notch, onOpenPermissions: onOpenPermissions, onFinished: onFinished)
    }

    func present(
        notch: DynamicNotchManager,
        onOpenPermissions: @escaping () -> Void,
        onFinished: @escaping () -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if let existing = self.window, existing.isVisible {
                NSApp.activate(ignoringOtherApps: true)
                existing.makeKeyAndOrderFront(nil)
                return
            }

            let onboardingState = WelcomeOnboardingState()
            let root = WelcomeOnboardingView(
                state: onboardingState,
                notch: notch,
                onOpenPermissions: {
                    onOpenPermissions()
                },
                onComplete: { [weak self] in
                    AppPreferencesManager.shared.hasCompletedWelcomeOnboarding = true
                    PermissionManager.shared.markOnboardingCompleted()
                    self?.close()
                    onFinished()
                }
            )

            let hc = NSHostingController(rootView: root)
            let win = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 540, height: 500),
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

            self.window = win
            NSApp.activate(ignoringOtherApps: true)
            win.makeKeyAndOrderFront(nil)
        }
    }

    func close() {
        window?.close()
        window = nil
    }
}

final class WelcomeOnboardingState: ObservableObject {
    @Published var step: Int = 0
    @Published var useNotch: Bool = true
    @Published var useVault: Bool = true
    @Published var useCleaner: Bool = false
    @Published var useTools: Bool = false
}

struct WelcomeOnboardingView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var state: WelcomeOnboardingState
    @ObservedObject var prefs: AppPreferencesManager = .shared
    @ObservedObject var notch: DynamicNotchManager
    var onOpenPermissions: () -> Void
    var onComplete: () -> Void

    private var isDark: Bool { colorScheme == .dark }
    private let accentBlue = Color(red: 0.04, green: 0.52, blue: 1.0)
    private let mint = Color(red: 0.22, green: 0.86, blue: 0.52)

    private var previewTabNames: [String] {
        var names = ["总览"]
        if state.useVault {
            names.append("剪贴")
            names.append("Vault")
        }
        if state.useCleaner {
            names.append("清理")
            names.append("进程")
        }
        if state.useTools {
            names.append("应用")
            names.append("工具")
        }
        return names
    }

    var body: some View {
        ZStack {
            VisualEffectBackdrop(isDark: isDark, cornerRadius: 20)
                .ignoresSafeArea()
            (isDark ? Color(red: 0.07, green: 0.08, blue: 0.12).opacity(0.68) : Color.white.opacity(0.76))
                .ignoresSafeArea()

            VStack(spacing: 18) {
                // 顶部品牌与步骤进度条
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(LinearGradient(
                                colors: isDark ? [Color.white, Color(white: 0.88)] : [Color(red: 0.14, green: 0.15, blue: 0.20), Color(red: 0.05, green: 0.06, blue: 0.09)],
                                startPoint: .top, endPoint: .bottom
                            ))
                        Text("V")
                            .font(.system(size: 20, weight: .black, design: .rounded))
                            .foregroundColor(isDark ? Color(red: 0.07, green: 0.08, blue: 0.11) : .white)
                    }
                    .frame(width: 42, height: 42)
                    .shadow(color: .black.opacity(0.22), radius: 8, y: 3)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(state.step == 0 ? "欢迎使用 Vault Bar" : "隐私优先 · 随时上手")
                            .font(.system(size: 18, weight: .bold))
                        Text(state.step == 0 ? "先挑选你最常用的功能模块，保持界面清爽不杂乱" : "所有数据 100% 本地离线存储，权限仅在用到时按需申请")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()

                    HStack(spacing: 6) {
                        Capsule()
                            .fill(state.step == 0 ? accentBlue : Color.secondary.opacity(0.3))
                            .frame(width: state.step == 0 ? 22 : 8, height: 6)
                        Capsule()
                            .fill(state.step == 1 ? accentBlue : Color.secondary.opacity(0.3))
                            .frame(width: state.step == 1 ? 22 : 8, height: 6)
                    }
                }
                .padding(.top, 14)

                if state.step == 0 {
                    stepOneContent
                } else {
                    stepTwoContent
                }

                Spacer(minLength: 0)

                // 底部导航操作栏
                HStack(spacing: 10) {
                    if state.step == 0 {
                        Text("将展示 \(previewTabNames.count) 个标签：\(previewTabNames.joined(separator: " · "))")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            applySelection()
                            withAnimation(.easeInOut(duration: 0.2)) { state.step = 1 }
                        } label: {
                            HStack(spacing: 5) {
                                Text("下一步")
                                Image(systemName: "arrow.right")
                                    .font(.system(size: 11, weight: .bold))
                            }
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(accentBlue))
                        }
                        .buttonStyle(.plain)
                    } else {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { state.step = 0 }
                        } label: {
                            Text("上一步")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundColor(.primary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 7.5)
                                .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                        }
                        .buttonStyle(.plain)

                        Button {
                            onOpenPermissions()
                        } label: {
                            Text("可选：检查系统权限…")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 7.5)
                        }
                        .buttonStyle(.plain)

                        Spacer()

                        Button {
                            applySelection()
                            onComplete()
                        } label: {
                            Text("开始使用 Vault Bar")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(.horizontal, 20)
                                .padding(.vertical, 8)
                                .background(Capsule().fill(mint))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(24)
        }
        .frame(width: 540, height: 500)
    }

    private var stepOneContent: some View {
        VStack(spacing: 10) {
            scenarioCard(
                icon: "capsule.inset.filled",
                tint: Color(red: 0.16, green: 0.78, blue: 0.46),
                title: "顶部灵动岛 & 音乐同步",
                desc: "顶部悬浮灵动岛展示音乐封面、实时歌词与硬件状态，全屏看视频自动隐藏",
                isOn: $state.useNotch
            )
            scenarioCard(
                icon: "lock.shield.fill",
                tint: accentBlue,
                title: "本地 3D Vault 保险库 & 剪贴板",
                desc: "拖入文件自动归档与在线预览，支持触控 ID 锁、自定义 iCloud 目录与整库备份",
                isOn: $state.useVault
            )
            scenarioCard(
                icon: "sparkles",
                tint: Color(red: 0.98, green: 0.56, blue: 0.14),
                title: "系统清理 & 进程监控",
                desc: "一键扫描大文件、应用残留清理与高占用进程实时排行",
                isOn: $state.useCleaner
            )
            scenarioCard(
                icon: "camera.viewfinder",
                tint: Color(red: 0.66, green: 0.36, blue: 0.96),
                title: "屏幕效率工具箱",
                desc: "截图 OCR 识字、长截图/录屏、桌面贴图、窗口分屏与局域网免流量快传",
                isOn: $state.useTools
            )
        }
    }

    private var stepTwoContent: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(mint)
                    Text("零后台上传 · 按需授权")
                        .font(.system(size: 13.5, weight: .semibold))
                }
                Text("• 不强制索要录屏或辅助功能权限——仅在你点击「截图 OCR / 贴图 / 录屏」时才由系统按需询问。\n• 可随时在「偏好设置 → Vault 保险库」开启触控 ID 隐私锁、自定义存储位置或导出整库 .zip 备份。\n• 可随时在「偏好设置 → 功能展示」增减任意标签页与桌面小组件。")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .lineSpacing(4)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.04))
            )

            VStack(alignment: .leading, spacing: 8) {
                Text("常用效率捷径（可在设置中自定义）")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.secondary)

                HStack(spacing: 8) {
                    shortcutPill(title: "截图 OCR", keys: "⇧⌘O")
                    shortcutPill(title: "快捷翻译", keys: "⌥T")
                    shortcutPill(title: "贴图标注", keys: "⇧⌘P")
                    shortcutPill(title: "长截图", keys: "⇧⌘S")
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.04))
            )
        }
    }

    private func scenarioCard(icon: String, tint: Color, title: String, desc: String, isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.85)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            HStack(spacing: 13) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(tint.opacity(isOn.wrappedValue ? 0.92 : 0.25))
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundColor(isOn.wrappedValue ? .white : tint)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 2.5) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(desc)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: isOn.wrappedValue ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 18))
                    .foregroundColor(isOn.wrappedValue ? accentBlue : .secondary.opacity(0.4))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isDark ? Color.white.opacity(isOn.wrappedValue ? 0.11 : 0.05) : Color.black.opacity(isOn.wrappedValue ? 0.06 : 0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(isOn.wrappedValue ? accentBlue.opacity(0.55) : Color.white.opacity(0.08), lineWidth: isOn.wrappedValue ? 1.2 : 0.6)
            )
        }
        .buttonStyle(.plain)
    }

    private func shortcutPill(title: String, keys: String) -> some View {
        VStack(spacing: 4) {
            Text(keys)
                .font(.system(size: 12, weight: .bold, design: .monospaced))
                .foregroundColor(.primary)
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isDark ? Color.white.opacity(0.08) : Color.white.opacity(0.8))
        )
    }

    private func applySelection() {
        notch.setPresentationMode(state.useNotch ? .notch : .menuBar)
        prefs.showOverviewMusic = true
        prefs.showOverviewTelemetry = true
        prefs.showOverviewControlCenter = true
        prefs.showOverviewScreenTools = state.useTools
        prefs.showOverviewWellness = false
        prefs.showTabVault = state.useVault
        prefs.showTabClipboard = state.useVault
        prefs.showTabCleaner = state.useCleaner
        prefs.showTabProcesses = state.useCleaner
        prefs.showTabApps = state.useTools
        prefs.showTabTools = state.useTools
    }
}
