import SwiftUI
import AppKit
import Darwin
import UniformTypeIdentifiers

enum SettingsSection: String, CaseIterable, Identifiable {
    case general    = "general"
    case themes     = "themes"
    case features   = "features"
    case shortcuts  = "shortcuts"
    case notch      = "notch"
    case widgets    = "widgets"
    case aiAndAbout = "aiAndAbout"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general:    return "通用"
        case .themes:     return "外观风格"
        case .features:   return "功能展示"
        case .shortcuts:  return "快捷键"
        case .notch:      return "灵动岛"
        case .widgets:    return "桌面小组件"
        case .aiAndAbout: return "AI 额度与关于"
        }
    }

    var subtitle: String {
        switch self {
        case .general:    return "展示形态、开机自启、系统外观与热更新"
        case .themes:     return "4 套独立结构化界面风格与全局透明度调节"
        case .features:   return "按需显示总览模块与顶部导航标签页"
        case .shortcuts:  return "屏幕效率工具全局热键 · 最高优先级拦截 · 零系统冲突"
        case .notch:      return "4 套灵动岛轮廓与各小模块独立图形样式"
        case .widgets:    return "4 套小组件结构样式与桌面排布管理"
        case .aiAndAbout: return "AI 额度数据源校准与重置默认设置"
        }
    }

    var icon: String {
        switch self {
        case .general:    return "gearshape.fill"
        case .themes:     return "paintbrush.pointed.fill"
        case .features:   return "square.grid.2x2.fill"
        case .shortcuts:  return "command"
        case .notch:      return "capsule.inset.filled"
        case .widgets:    return "rectangle.3.group.fill"
        case .aiAndAbout: return "sparkles"
        }
    }

    var badgeColor: Color {
        switch self {
        case .general:    return Color(red: 0.44, green: 0.47, blue: 0.54)
        case .themes:     return Color(red: 0.04, green: 0.52, blue: 1.0)
        case .features:   return Color(red: 0.36, green: 0.35, blue: 0.90)
        case .shortcuts:  return Color(red: 0.14, green: 0.62, blue: 0.96)
        case .notch:      return Color(red: 0.16, green: 0.78, blue: 0.46)
        case .widgets:    return Color(red: 0.98, green: 0.54, blue: 0.12)
        case .aiAndAbout: return Color(red: 0.68, green: 0.34, blue: 0.94)
        }
    }
}

final class SettingsNavState: ObservableObject {
    @Published var selectedSection: SettingsSection = .general
    @Published var hoveredSection: SettingsSection? = nil
    @Published var currentStorePathDisplay: String = VaultStoreEngine.shared.formatLocalDisplayPath(VaultStoreEngine.shared.storeDir)
    @Published var isExportingBackup: Bool = false
}

/// 原生 macOS 侧边栏毛玻璃材质（与系统设置左侧边栏 100% 同源）
struct NativeSidebarMaterialView: NSViewRepresentable {
    let isDark: Bool

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .sidebar
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = .sidebar
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }
}

/// 独立原生 macOS 系统设置风格窗口控制器（按需创建，关闭即销毁视图树释放全部内存）
final class SettingsWindowController: NSObject, NSWindowDelegate {
    static let shared = SettingsWindowController()

    private var window: NSWindow?
    private let navState = SettingsNavState()
    private var rootViewFactory: ((SettingsNavState) -> AnyView)?

    func configure(factory: @escaping (SettingsNavState) -> AnyView) {
        self.rootViewFactory = factory
    }

    func open(section: SettingsSection? = nil, isDark: Bool) {
        if let sec = section {
            navState.selectedSection = sec
        }
        if let existing = window {
            existing.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
            return
        }
        guard let factory = rootViewFactory else { return }

        let size = NSSize(width: 836, height: 620)
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let origin = NSPoint(
            x: round(vf.midX - size.width / 2.0),
            y: round(vf.midY - size.height / 2.0)
        )

        let win = NSWindow(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        win.title = "Vault Bar 设置"
        win.titlebarAppearsTransparent = true
        win.titleVisibility = .hidden
        win.isMovableByWindowBackground = false
        win.isOpaque = false
        win.backgroundColor = .clear
        win.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        win.isReleasedWhenClosed = false
        win.delegate = self

        let hc = NSHostingController(rootView: factory(navState))
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        hc.preferredContentSize = size
        win.contentViewController = hc
        win.contentMinSize = size
        win.contentMaxSize = size
        win.setFrame(NSRect(origin: origin, size: size), display: true)

        self.window = win
        NSApp.activate(ignoringOtherApps: true)
        win.makeKeyAndOrderFront(nil)
    }

    func applyAppearance(isDark: Bool) {
        window?.appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
    }

    func windowWillClose(_ notification: Notification) {
        GlobalShortcutManager.shared.stopRecording()
        if let win = window {
            win.orderOut(nil)
            win.contentViewController = nil
            win.contentView = nil
            win.delegate = nil
        }
        window = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }
}

// MARK: - 精致苹果原生 macOS 系统设置主视图（真实视觉样式图标 + 实时灵动岛预览）
struct VaultBarSettingsView: View {
    @ObservedObject var nav: SettingsNavState
    @ObservedObject var prefs: AppPreferencesManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var music: MusicPlayerManager
    @ObservedObject var notch: DynamicNotchManager
    @ObservedObject var widgets: DesktopWidgetManager
    @ObservedObject var aiToken: AITokenUsageManager
    @ObservedObject var updater: AppUpdaterManager
    @ObservedObject var uiState: PopoverUIState
    @ObservedObject var shortcuts: GlobalShortcutManager = .shared
    @ObservedObject var vaultSec: VaultSecurityManager = .shared
    var onStatusModeChanged: (StatusDisplayMode) -> Void
    var onOpenPermissions: () -> Void

    private var systemIsDark: Bool { actions.isDarkAppearance }
    private var isDark: Bool { theme == .liquidGlass ? true : systemIsDark }
    private var theme: AppUITheme { prefs.uiTheme }
    private var themeAccent: Color { theme.fixedAccent ?? Color(red: 0.04, green: 0.52, blue: 1.0) }
    private var groupCorner: CGFloat { min(15, max(6, theme.cardCornerRadius * 0.72)) }
    private var btnCorner: CGFloat { min(9, max(4, theme.buttonCornerRadius)) }
    private let appleBlue = Color(red: 0.04, green: 0.52, blue: 1.0)
    private let mint = Color(red: 0.22, green: 0.86, blue: 0.52)
    private let amber = Color(red: 1.0, green: 0.68, blue: 0.20)
    private let coral = Color(red: 1.0, green: 0.36, blue: 0.36)
    private let cyberCyan = Color(red: 0.08, green: 0.94, blue: 0.78)

    private var groupCardBg: Color {
        let op = prefs.panelOpacity
        switch theme {
        case .liquidGlass:
            return isDark ? Color.white.opacity(0.085 * op) : Color.white.opacity(0.46 * op)
        case .opticPebble:
            return isDark ? Color(red: 0.086, green: 0.114, blue: 0.158).opacity(0.78 * op) : Color.white.opacity(0.88 * op)
        case .softClay:
            return isDark ? Color(red: 0.165, green: 0.162, blue: 0.192).opacity(0.94 * op) : Color.white.opacity(0.95 * op)
        case .editorialCard:
            return isDark ? Color(red: 0.118, green: 0.122, blue: 0.138).opacity(0.94 * op) : Color.white.opacity(0.96 * op)
        }
    }

    private var groupCardBorder: Color {
        switch theme {
        case .liquidGlass:   return isDark ? Color.white.opacity(0.22) : Color.white.opacity(0.72)
        case .opticPebble:   return isDark ? Color(red: 0.78, green: 0.88, blue: 1.0).opacity(0.20) : Color(red: 0.42, green: 0.62, blue: 0.90).opacity(0.16)
        case .softClay:      return isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.085)
        case .editorialCard: return isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.085)
        }
    }

    private var dividerColor: Color {
        isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.065)
    }

    var body: some View {
        ZStack {
            // 与桌面小组件 100% 同源的常亮水润液态玻璃背景（始终清透可见动态壁纸、不发黑不发灰、文字清晰锐利）
            if theme == .liquidGlass {
                let op = max(0.45, min(1.0, prefs.panelOpacity))
                AlwaysActiveLiquidBackdrop(
                    isDark: systemIsDark,
                    cornerRadius: 0,
                    blurAlpha: CGFloat((systemIsDark ? 0.48 : 0.40) * op)
                )
                .ignoresSafeArea()

                LinearGradient(
                    colors: systemIsDark
                        ? [
                            Color(red: 0.07, green: 0.08, blue: 0.11).opacity(0.36 * op),
                            Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.42 * op)
                          ]
                        : [
                            Color(red: 0.10, green: 0.11, blue: 0.14).opacity(0.28 * op),
                            Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.34 * op)
                          ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)

                RadialGradient(
                    colors: [
                        Color.white.opacity((systemIsDark ? 0.12 : 0.18) * op),
                        Color.white.opacity(0.02),
                        Color.clear
                    ],
                    center: UnitPoint(x: 0.22, y: 0.04),
                    startRadius: 8,
                    endRadius: 420
                )
                .ignoresSafeArea()
                .allowsHitTesting(false)
            } else {
                VisualEffectBackdrop(isDark: systemIsDark, cornerRadius: 0)
                    .ignoresSafeArea()
                theme.backdropTint(isDark: systemIsDark, opacityFactor: prefs.panelOpacity)
                    .ignoresSafeArea()
                if theme == .softClay {
                    RadialGradient(
                        colors: [themeAccent.opacity((systemIsDark ? 0.12 : 0.06) * prefs.panelOpacity), .clear],
                        center: UnitPoint(x: 0.25, y: 0.12),
                        startRadius: 18,
                        endRadius: 420
                    )
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                }
            }

            HStack(spacing: 0) {
                // 左侧同步主风格的通透侧边栏（纯液态玻璃下悬浮起边于红黄绿交通灯按钮下方 y=38，绝不穿切按钮！）
                if theme == .liquidGlass {
                    let sideShape = RoundedRectangle(cornerRadius: 18, style: .continuous)
                    sidebarContent
                        .frame(width: 210)
                        .background(
                            sideShape
                                .fill(Color.black.opacity(systemIsDark ? 0.24 : 0.17))
                                .allowsHitTesting(false)
                        )
                        .overlay(
                            sideShape
                                .strokeBorder(
                                    LinearGradient(
                                        colors: [
                                            Color.white.opacity(systemIsDark ? 0.36 : 0.46),
                                            Color.white.opacity(0.10),
                                            Color.white.opacity(systemIsDark ? 0.24 : 0.32)
                                        ],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.85
                                )
                                .allowsHitTesting(false)
                        )
                        .clipShape(sideShape)
                        .padding(.top, 38)
                        .padding(.bottom, 12)
                        .padding(.leading, 12)
                        .padding(.trailing, 4)
                } else {
                    ZStack {
                        (isDark ? Color.black.opacity(0.30) : Color.black.opacity(0.035))
                            .ignoresSafeArea()
                        sidebarContent
                    }
                    .frame(width: 222)

                    Rectangle()
                        .fill(dividerColor)
                        .frame(width: 0.8)
                        .ignoresSafeArea()
                }

                // 右侧内容画布
                VStack(spacing: 0) {
                    // 顶部粘性标题区（精致苹果宝石方徽 + 清晰层次）
                    HStack(alignment: .center, spacing: 13) {
                        jewelIconBadge(
                            icon: nav.selectedSection.icon,
                            tint: nav.selectedSection.badgeColor,
                            size: 36,
                            iconSize: 15.5
                        )

                        VStack(alignment: .leading, spacing: 2) {
                            Text(nav.selectedSection.title)
                                .font(.system(size: 17, weight: .bold, design: theme.prefersMonospacedFont ? .monospaced : .default))
                                .foregroundColor(.primary)
                            Text(nav.selectedSection.subtitle)
                                .font(.system(size: 11.2))
                                .foregroundColor(.secondary)
                        }

                        Spacer()

                        if nav.selectedSection == .shortcuts {
                            HStack(spacing: 5) {
                                Circle()
                                    .fill(shortcuts.isHighPriorityTapActive ? mint : amber)
                                    .frame(width: 6.5, height: 6.5)
                                Text(shortcuts.isHighPriorityTapActive ? "最高优先级拦截" : "标准热键模式")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(shortcuts.isHighPriorityTapActive ? mint : amber)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule().fill((shortcuts.isHighPriorityTapActive ? mint : amber).opacity(isDark ? 0.16 : 0.12))
                            )
                            .overlay(
                                Capsule().stroke((shortcuts.isHighPriorityTapActive ? mint : amber).opacity(0.32), lineWidth: 0.6)
                            )
                        }
                    }
                    .padding(.horizontal, 26)
                    .padding(.top, 16)
                    .padding(.bottom, 14)

                    Rectangle()
                        .fill(dividerColor)
                        .frame(height: 0.6)

                    ScrollView(.vertical, showsIndicators: true) {
                        VStack(alignment: .leading, spacing: 20) {
                            switch nav.selectedSection {
                            case .general:    generalSection
                            case .themes:     themesSection
                            case .features:   featuresSection
                            case .shortcuts:  shortcutsSection
                            case .notch:      notchSection
                            case .widgets:    widgetsSection
                            case .aiAndAbout: aiAndAboutSection
                            }
                        }
                        .padding(.horizontal, 26)
                        .padding(.vertical, 20)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea(.all, edges: .top)
        .animation(.easeInOut(duration: 0.26), value: prefs.uiTheme)
        .preferredColorScheme(isDark ? .dark : .light)
    }

    // MARK: - 左侧原生毛玻璃侧边栏
    private var sidebarContent: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isDark
                                    ? [Color.white, Color(white: 0.88)]
                                    : [Color(red: 0.16, green: 0.17, blue: 0.22), Color(red: 0.06, green: 0.07, blue: 0.10)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    Text("V")
                        .font(.system(size: 16, weight: .black, design: .rounded))
                        .foregroundColor(isDark ? Color(red: 0.07, green: 0.08, blue: 0.11) : .white)
                }
                .frame(width: 34, height: 34)
                .shadow(color: .black.opacity(isDark ? 0.30 : 0.16), radius: 5, y: 2)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text("Vault Bar")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundColor(.primary)
                    Text("Mac 系统管家 · v\(updater.currentVersion)")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, theme == .liquidGlass ? 14 : 42)
            .padding(.bottom, 14)

            ForEach(SettingsSection.allCases) { sec in
                let selected = (nav.selectedSection == sec)
                let hovered = (nav.hoveredSection == sec && !selected)
                Button {
                    shortcuts.stopRecording()
                    withAnimation(.easeInOut(duration: 0.14)) {
                        nav.selectedSection = sec
                    }
                } label: {
                    HStack(spacing: 10.5) {
                        jewelIconBadge(
                            icon: sec.icon,
                            tint: sec.badgeColor,
                            size: 24,
                            iconSize: 11.2,
                            emphasizeRim: selected
                        )

                        Text(sec.title)
                            .font(.system(size: 13, weight: selected ? .semibold : .medium, design: theme.prefersMonospacedFont ? .monospaced : .default))
                            .foregroundColor(selected ? theme.primaryCtaForeground(isDark: isDark) : .primary)

                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6.5)
                    .background(
                        Group {
                            if selected {
                                RoundedRectangle(cornerRadius: max(8, btnCorner), style: .continuous)
                                    .fill(theme.primaryCtaGradient(isDark: isDark))
                                    .shadow(color: .black.opacity(isDark ? 0.28 : 0.14), radius: 6, y: 2)
                            } else if hovered {
                                RoundedRectangle(cornerRadius: max(8, btnCorner), style: .continuous)
                                    .fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
                            } else {
                                Color.clear
                            }
                        }
                    )
                    .foregroundColor(selected ? theme.primaryCtaForeground(isDark: isDark) : .primary)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { h in
                    nav.hoveredSection = h ? sec : (nav.hoveredSection == sec ? nil : nav.hoveredSection)
                }
                .padding(.horizontal, 10)
            }

            Spacer()

            // 底部精简风格速览卡片
            VStack(alignment: .leading, spacing: 5.5) {
                HStack(spacing: 5) {
                    Circle().fill(mint).frame(width: 6, height: 6)
                    Text("当前风格方案")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                }
                sidebarSummaryLine("主界面", prefs.uiTheme.title)
                sidebarSummaryLine("灵动岛", prefs.notchStyle.title)
                sidebarSummaryLine("小组件", prefs.widgetStyle.title)
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isDark ? Color.white.opacity(0.055) : Color.black.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05), lineWidth: 0.5)
            )
            .padding(.horizontal, 12)
            .padding(.bottom, 14)
        }
    }

    private func sidebarSummaryLine(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 10.5)).foregroundColor(.secondary)
            Spacer()
            Text(v).font(.system(size: 10.5, weight: .semibold)).foregroundColor(.primary)
        }
    }

    // MARK: - 1. 通用
    private var generalSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            appleGroup(header: "展示形态") {
                appleRow(icon: "capsule.fill", tint: mint, title: "应用展示形态", subtitle: "在顶部灵动刘海屏与经典菜单栏图标之间切换") {
                    Picker("", selection: Binding(
                        get: { notch.presentationMode },
                        set: { notch.setPresentationMode($0) }
                    )) {
                        Text("灵动刘海屏").tag(BarPresentationMode.notch)
                        Text("经典菜单栏").tag(BarPresentationMode.menuBar)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 198)
                }

                if notch.presentationMode == .menuBar {
                    rowDivider
                    appleRow(icon: "menubar.rectangle", tint: appleBlue, title: "菜单栏指标", subtitle: "菜单栏图标右侧显示的实时硬件数据") {
                        Picker("", selection: Binding(
                            get: { uiState.statusMode },
                            set: { m in
                                uiState.statusMode = m
                                UserDefaults.standard.set(m.rawValue, forKey: "VaultBarStatusMode")
                                onStatusModeChanged(m)
                            }
                        )) {
                            ForEach(StatusDisplayMode.allCases, id: \.self) { m in
                                Text(m.label).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 214)
                    }
                }
            }

            appleGroup(header: "启动与外观") {
                appleToggleRow(
                    icon: "power.circle.fill",
                    tint: mint,
                    title: "登录时自动打开",
                    subtitle: "开机后静默常驻，随时即点即用",
                    isOn: Binding(get: { actions.launchAtLogin }, set: { _ in actions.toggleLaunchAtLogin() })
                )
                rowDivider
                appleToggleRow(
                    icon: actions.isDarkAppearance ? "moon.fill" : "sun.max.fill",
                    tint: Color(red: 0.36, green: 0.48, blue: 1.0),
                    title: "深色外观",
                    subtitle: "与 macOS 系统外观实时双向同步",
                    isOn: Binding(get: { actions.isDarkAppearance }, set: { _ in actions.toggleAppearance() })
                )
            }

            appleGroup(header: "系统权限与热更新") {
                appleRow(icon: "checkmark.shield.fill", tint: appleBlue, title: "屏幕录制与辅助功能权限", subtitle: "截图 OCR、贴图标注、录屏与 Spotify/Music 播控所需") {
                    appleSecondaryButton("检查与开启…") { onOpenPermissions() }
                }
                rowDivider
                appleRow(
                    icon: "music.note.house.fill",
                    tint: Color(red: 0.92, green: 0.24, blue: 0.28),
                    title: "网易云音乐后台同步",
                    subtitle: music.neteaseBackgroundSyncGranted
                        ? "已授权 · 关闭网易云主窗口到后台播放也可秒级实时同步歌名与高清封面"
                        : "授权读取网易云本地播放记录，关闭主窗口到后台播放时也能实时更新歌名、封面与歌词"
                ) {
                    if music.neteaseBackgroundSyncGranted {
                        HStack(spacing: 7) {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10.5))
                                Text("已开启")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(mint)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(mint.opacity(isDark ? 0.16 : 0.12)))

                            appleSecondaryButton("重新授权") {
                                music.requestNeteaseHistoryAccess { msg in
                                    actions.showToast(msg)
                                }
                            }
                        }
                    } else {
                        applePrimaryButton("一键开启") {
                            music.requestNeteaseHistoryAccess { msg in
                                actions.showToast(msg)
                            }
                        }
                    }
                }
                rowDivider
                appleRow(icon: "arrow.down.circle.fill", tint: mint, title: "软件版本与热更新", subtitle: "当前版本 v\(updater.currentVersion) · 支持一键无感升级") {
                    applePrimaryButton(updater.availableUpdate != nil ? "更新至 v\(updater.availableUpdate!.version)" : "检查更新") {
                        if updater.availableUpdate != nil {
                            updater.downloadAndInstallUpdate()
                        } else {
                            updater.checkForUpdates(silent: false)
                        }
                    }
                }
            }

            appleGroup(header: "Vault 保险库安全、存储与备份") {
                appleRow(
                    icon: "lock.shield.fill",
                    tint: Color(red: 0.34, green: 0.44, blue: 0.96),
                    title: "保险库隐私锁（\(vaultSec.biometryDisplayName)）",
                    subtitle: vaultSec.isLockEnabled ? "已开启 · 打开 3D Vault 或单文件预览需验证身份" : "开启后需通过 \(vaultSec.biometryDisplayName) 验证才能访问文件库"
                ) {
                    appleCapsuleToggle(isOn: Binding(
                        get: { vaultSec.isLockEnabled },
                        set: { wantOn in
                            vaultSec.setLockEnabledWithVerification(wantOn) { ok in
                                if ok {
                                    actions.showToast(wantOn ? "已开启 Vault 保险库隐私锁" : "已关闭 Vault 保险库隐私锁")
                                }
                            }
                        }
                    ))
                }

                if vaultSec.isLockEnabled {
                    rowDivider
                    appleRow(icon: "timer", tint: amber, title: "自动重新锁定", subtitle: "关闭 Vault 窗口后何时要求再次验证身份") {
                        Picker("", selection: $vaultSec.autoLockMinutes) {
                            Text("关窗即锁").tag(0)
                            Text("5 分钟").tag(5)
                            Text("15 分钟").tag(15)
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                        .frame(width: 210)
                    }
                }

                rowDivider
                appleRow(icon: "externaldrive.fill", tint: appleBlue, title: "Vault 存储目录", subtitle: nav.currentStorePathDisplay) {
                    HStack(spacing: 6) {
                        appleSecondaryButton("更改目录…") {
                            chooseCustomVaultStoreDir()
                        }
                        if UserDefaults.standard.string(forKey: VaultStoreEngine.customStoreDirDefaultsKey) != nil {
                            appleSecondaryButton("恢复默认") {
                                VaultStoreEngine.shared.resetStoreDirectoryToDefault()
                                nav.currentStorePathDisplay = VaultStoreEngine.shared.formatLocalDisplayPath(VaultStoreEngine.shared.storeDir)
                                actions.showToast("已恢复默认 Vault 存储目录")
                            }
                        }
                    }
                }

                rowDivider
                appleRow(icon: "archivebox.fill", tint: mint, title: "整库备份与恢复（.zip）", subtitle: "导出全部文件与目录索引，或从历史 .zip 备份包一键还原（自动保留恢复前快照）") {
                    HStack(spacing: 6) {
                        appleSecondaryButton("从备份恢复…") {
                            restoreFullVaultBackup()
                        }
                        applePrimaryButton(nav.isExportingBackup ? "打包中…" : "导出备份…") {
                            exportFullVaultBackup()
                        }
                    }
                }

                rowDivider
                appleToggleRow(
                    icon: "checklist",
                    tint: Color(red: 0.68, green: 0.34, blue: 0.94),
                    title: "QA 测试专家模式",
                    subtitle: "默认关闭（通用文件按格式简洁分类）；开启后启用 4 阶段测试文档链路与测试样本自动归类",
                    isOn: $prefs.qaExpertMode
                )

                rowDivider
                appleRow(icon: "hand.wave.fill", tint: appleBlue, title: "新手场景引导", subtitle: "重新按使用场景一键挑选精简功能模块") {
                    appleSecondaryButton("重新运行引导") {
                        WelcomeOnboardingController.shared.present(
                            notch: notch,
                            onOpenPermissions: onOpenPermissions,
                            onFinished: {}
                        )
                    }
                }
            }
        }
    }

    private func chooseCustomVaultStoreDir() {
        let panel = NSOpenPanel()
        panel.title = "选择 Vault 文件库存储目录（支持 iCloud Drive 或外置硬盘）"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let alert = NSAlert()
        alert.messageText = "迁移现有 Vault 文件到新目录？"
        alert.informativeText = "新目录：\(url.path)\n\n选择「迁移现有文件」将安全复制当前文件库到新目录（保留原目录不删除）；选择「直接切换」则直接读取新目录。"
        alert.addButton(withTitle: "迁移现有文件")
        alert.addButton(withTitle: "直接切换")
        alert.addButton(withTitle: "取消")
        let resp = alert.runModal()
        guard resp != .alertThirdButtonReturn else { return }
        let migrate = (resp == .alertFirstButtonReturn)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try VaultStoreEngine.shared.switchStoreDirectory(to: url.path, migrateExisting: migrate)
                DispatchQueue.main.async {
                    nav.currentStorePathDisplay = VaultStoreEngine.shared.formatLocalDisplayPath(VaultStoreEngine.shared.storeDir)
                    actions.showToast(migrate ? "已迁移并切换 Vault 存储目录" : "已切换 Vault 存储目录")
                }
            } catch {
                DispatchQueue.main.async {
                    actions.showToast("切换存储目录失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func exportFullVaultBackup() {
        guard !nav.isExportingBackup else { return }
        let panel = NSSavePanel()
        panel.title = "导出完整 Vault 文件库备份"
        panel.nameFieldStringValue = "Vault_Backup_\(VaultStoreEngine.formatDateCompact()).zip"
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        nav.isExportingBackup = true
        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let bytes = try VaultStoreEngine.shared.exportFullBackupZip(to: destURL)
                DispatchQueue.main.async {
                    nav.isExportingBackup = false
                    actions.showToast("已导出完整备份（\(SystemMonitor.formatBytes(bytes))）")
                    NSWorkspace.shared.activateFileViewerSelecting([destURL])
                }
            } catch {
                DispatchQueue.main.async {
                    nav.isExportingBackup = false
                    actions.showToast("导出备份失败：\(error.localizedDescription)")
                }
            }
        }
    }

    private func restoreFullVaultBackup() {
        let panel = NSOpenPanel()
        panel.title = "选择要恢复的 Vault 备份压缩包（.zip）"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.zip]
        guard panel.runModal() == .OK, let srcURL = panel.url else { return }

        let alert = NSAlert()
        alert.messageText = "确认从备份恢复整个 Vault 文件库？"
        alert.informativeText = "备份包：\(srcURL.lastPathComponent)\n\n当前文件库会自动先备份到同级 `_pre_restore_` 目录，绝不丢失现有数据。"
        alert.addButton(withTitle: "确认恢复")
        alert.addButton(withTitle: "取消")
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                let count = try VaultStoreEngine.shared.restoreFromBackupZip(from: srcURL)
                DispatchQueue.main.async {
                    actions.showToast("已成功恢复 Vault 备份（共 \(count) 项资产）")
                }
            } catch {
                DispatchQueue.main.async {
                    actions.showToast("恢复备份失败：\(error.localizedDescription)")
                }
            }
        }
    }

    // MARK: - 2. 外观风格（4 套真正不同设计语言的主界面样式）
    private var themesSection: some View {
        let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        return VStack(alignment: .leading, spacing: 18) {
            appleGroup(header: "主界面结构风格（实时改变圆角、材质纹理、导航栏与按键形态）") {
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(AppUITheme.allCases) { item in
                        let selected = (prefs.uiTheme == item)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                prefs.uiTheme = item
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 9) {
                                uiThemeMockupPreview(item)
                                    .frame(height: 108)
                                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .stroke(selected ? appleBlue : groupCardBorder, lineWidth: selected ? 2.2 : 0.8)
                                    )
                                    .shadow(color: selected ? appleBlue.opacity(0.24) : .black.opacity(0.08), radius: selected ? 8 : 3, y: 2)

                                HStack(spacing: 6) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(item.title)
                                            .font(.system(size: 13, weight: .semibold))
                                            .foregroundColor(.primary)
                                        Text(item.subtitle)
                                            .font(.system(size: 10.5))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 16))
                                        .foregroundColor(selected ? appleBlue : .secondary.opacity(0.35))
                                }
                            }
                            .padding(4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }

            appleGroup(header: "全局透明度调节（实时生效）") {
                VStack(spacing: 8) {
                    HStack {
                        Text("主面板与设置窗口透明度").font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int(round(prefs.panelOpacity * 100)))%").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundColor(.secondary)
                    }
                    Slider(value: $prefs.panelOpacity, in: 0.55...1.0, step: 0.01)
                }
                .padding(.vertical, 4)

                rowDivider

                VStack(spacing: 8) {
                    HStack {
                        Text("桌面小组件整体透明度").font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int(round(prefs.widgetOpacity * 100)))%").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundColor(.secondary)
                    }
                    Slider(value: $prefs.widgetOpacity, in: 0.55...1.0, step: 0.01)
                }
                .padding(.vertical, 4)

                rowDivider

                VStack(spacing: 8) {
                    HStack {
                        Text("灵动岛透明度").font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int(round(prefs.notchOpacity * 100)))%").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundColor(.secondary)
                    }
                    Slider(value: $prefs.notchOpacity, in: 0.65...1.0, step: 0.01)
                }
                .padding(.vertical, 4)
            }
        }
    }

    @ViewBuilder
    private func uiThemeMockupPreview(_ item: AppUITheme) -> some View {
        let cr = min(11, item.cardCornerRadius * 0.55)
        let btnR = min(8, item.buttonCornerRadius)
        if item == .opticPebble {
            // 光纹琉璃微缩预览：左侧冰蓝棱纹主焦 + 右侧瓷白/雾面双鹅卵石
            ZStack {
                Color(red: 0.05, green: 0.08, blue: 0.13)
                RadialGradient(colors: [Color(red: 0.48, green: 0.74, blue: 1.0).opacity(0.32), .clear], center: .bottomLeading, startRadius: 4, endRadius: 90)
                HStack(spacing: 7) {
                    ZStack {
                        OpticFlutedGlassSurface(cornerRadius: 14, ridgePitch: 3.6)
                        VStack(spacing: 3) {
                            OpticDotMatrixText(text: "64%", dotPitch: 1.8, color: .white)
                            Text("光纹主焦")
                                .font(.system(size: 6.5, weight: .semibold))
                                .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.8))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white)
                            .overlay(
                                HStack(spacing: 3) {
                                    Image(systemName: "wifi").font(.system(size: 7, weight: .bold))
                                    Text("开启").font(.system(size: 7.5, weight: .bold))
                                }
                                .foregroundColor(Color(red: 0.08, green: 0.14, blue: 0.24))
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.white.opacity(0.14))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 0.6))
                            .overlay(
                                HStack(spacing: 3) {
                                    Image(systemName: "moon.fill").font(.system(size: 7, weight: .semibold))
                                    Text("雾面").font(.system(size: 7.5, weight: .medium))
                                }
                                .foregroundColor(.white.opacity(0.88))
                            )
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .frame(width: 64)
                }
                .padding(8)
            }
        } else {
        ZStack(alignment: .topLeading) {
            LinearGradient(
                colors: item == .softClay
                    ? [Color(red: 0.16, green: 0.15, blue: 0.21), Color(red: 0.10, green: 0.10, blue: 0.14)]
                    : (item == .editorialCard
                       ? [Color(red: 0.09, green: 0.095, blue: 0.115), Color(red: 0.06, green: 0.065, blue: 0.08)]
                       : [Color(red: 0.14, green: 0.17, blue: 0.26), Color(red: 0.09, green: 0.10, blue: 0.15)]),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            if item == .liquidGlass {
                RadialGradient(colors: [Color(red: 0.26, green: 0.62, blue: 1.0).opacity(0.45), .clear], center: .topTrailing, startRadius: 4, endRadius: 110)
            } else if item == .softClay {
                RadialGradient(colors: [Color(red: 0.44, green: 0.46, blue: 0.98).opacity(0.32), .clear], center: .topLeading, startRadius: 4, endRadius: 100)
            }

            VStack(alignment: .leading, spacing: 7) {
                // 导航栏预览：胶囊 vs 下划线 vs 立体浮雕条
                HStack(spacing: 6) {
                    if item == .editorialCard {
                        VStack(spacing: 2) {
                            Text("总览").font(.system(size: 8.5, weight: .bold)).foregroundColor(.white)
                            Rectangle().fill(Color.white).frame(width: 22, height: 1.8)
                        }
                        Text("应用").font(.system(size: 8.5)).foregroundColor(.white.opacity(0.45))
                        Text("清理").font(.system(size: 8.5)).foregroundColor(.white.opacity(0.45))
                        Spacer()
                    } else {
                        RoundedRectangle(cornerRadius: btnR).fill(item.primaryCtaGradient(isDark: true)).frame(width: 34, height: 12)
                        RoundedRectangle(cornerRadius: btnR).fill(Color.white.opacity(0.16)).frame(width: 26, height: 12)
                        RoundedRectangle(cornerRadius: btnR).fill(Color.white.opacity(0.10)).frame(width: 26, height: 12)
                        Spacer()
                    }
                }

                // 模拟音乐主卡 + 波形
                HStack(spacing: 7) {
                    Circle()
                        .fill(LinearGradient(colors: [item.fixedAccent ?? appleBlue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 3) {
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.88)).frame(width: 72, height: 4.5)
                        HStack(spacing: 2) {
                            ForEach(0..<12, id: \.self) { i in
                                Capsule()
                                    .fill(i < 7 ? (item.fixedAccent ?? .white) : Color.white.opacity(0.22))
                                    .frame(width: 2, height: i % 3 == 0 ? 7 : 4)
                            }
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: cr, style: .continuous)
                        .fill(item == .softClay ? Color.white.opacity(0.14) : Color.white.opacity(0.09))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: cr, style: .continuous)
                        .stroke(
                            LinearGradient(colors: [Color.white.opacity(item == .softClay ? 0.34 : 0.18), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                            lineWidth: item == .softClay ? 0.95 : 0.7
                        )
                )

                // 底部 3 枚控制按键预览
                HStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: btnR).fill(item.primaryCtaGradient(isDark: true)).frame(height: 15)
                    RoundedRectangle(cornerRadius: btnR).fill(Color.white.opacity(0.14)).frame(height: 15)
                    RoundedRectangle(cornerRadius: btnR).fill(Color.white.opacity(0.14)).frame(height: 15)
                }
            }
            .padding(11)
        }
        }
    }

    // MARK: - 3. 功能展示
    private var featuresSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            appleGroup(header: "快捷预设") {
                appleRow(icon: "slider.horizontal.3", tint: appleBlue, title: "一键切换功能组合", subtitle: "隐藏不常用模块后，总览高度自动紧凑收拢") {
                    HStack(spacing: 8) {
                        appleSecondaryButton("极简轻量化") {
                            withAnimation(.easeInOut(duration: 0.16)) { prefs.applyCompactPreset() }
                        }
                        applePrimaryButton("全部开启") {
                            withAnimation(.easeInOut(duration: 0.16)) { prefs.applyFullPreset() }
                        }
                    }
                }
            }

            appleGroup(header: "总览页核心卡片") {
                appleToggleRow(icon: "music.note", tint: Color(red: 0.96, green: 0.30, blue: 0.50), title: "音乐播放器", subtitle: "歌曲封面、42 柱动态波形、同步歌词与独立音量", isOn: $prefs.showOverviewMusic)
                rowDivider
                appleToggleRow(icon: "cpu", tint: appleBlue, title: "硬件监控四格", subtitle: "CPU、内存、磁盘余量与实时上下行网速", isOn: $prefs.showOverviewTelemetry)
                rowDivider
                appleToggleRow(icon: "viewfinder", tint: Color(red: 0.62, green: 0.44, blue: 1.0), title: "屏幕效率工具条", subtitle: "截图 OCR、快捷翻译、长截图/录屏、贴图标注", isOn: $prefs.showOverviewScreenTools)
                rowDivider
                appleToggleRow(icon: "switch.2", tint: mint, title: "系统控制中心", subtitle: "Wi-Fi、蓝牙、隔空投送、防休眠与亮度音量双轨", isOn: $prefs.showOverviewControlCenter)
                rowDivider
                appleToggleRow(icon: "flame.fill", tint: coral, title: "番茄钟与喝水提醒", subtitle: "专注倒计时、计时器与每日饮水打卡", isOn: $prefs.showOverviewWellness)
            }

            appleGroup(header: "顶部导航标签页（「总览」始终保留）") {
                appleToggleRow(icon: "square.grid.2x2.fill", tint: amber, title: "应用", subtitle: "全机应用检索、置顶与右键深度卸载", isOn: $prefs.showTabApps)
                rowDivider
                appleToggleRow(icon: "sparkles.rectangle.stack.fill", tint: mint, title: "清理", subtitle: "缓存清理、系统数据透视、透明压缩与深度卸载", isOn: $prefs.showTabCleaner)
                rowDivider
                appleToggleRow(icon: "doc.on.clipboard.fill", tint: .cyan, title: "剪贴", subtitle: "文本/图片剪贴板历史、OCR 与常用片段", isOn: $prefs.showTabClipboard)
                rowDivider
                appleToggleRow(icon: "archivebox.fill", tint: appleBlue, title: "Vault", subtitle: "本地 3D Vault 文件库速存与统计", isOn: $prefs.showTabVault)
                rowDivider
                appleToggleRow(icon: "waveform.path.ecg", tint: coral, title: "进程", subtitle: "高占用进程监控与快捷结束", isOn: $prefs.showTabProcesses)
                rowDivider
                appleToggleRow(icon: "wrench.and.screwdriver.fill", tint: .purple, title: "工具", subtitle: "局域网互传、端口管理、二维码与强密码", isOn: $prefs.showTabTools)
            }
        }
    }

    // MARK: - 3.5 全局快捷键（最高优先级 CGEventTap 拦截 + 系统快捷键冲突保护）
    private var shortcutsSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            appleGroup(header: "拦截优先级引擎") {
                appleRow(
                    icon: shortcuts.isHighPriorityTapActive ? "bolt.shield.fill" : "exclamationmark.shield.fill",
                    tint: shortcuts.isHighPriorityTapActive ? mint : amber,
                    title: shortcuts.isHighPriorityTapActive ? "最高优先级事件流拦截已激活" : "当前为标准热键模式（建议提升优先级）",
                    subtitle: shortcuts.isHighPriorityTapActive
                        ? "通过 macOS CGEventTap 队列头部抢先拦截并吞掉按键，优先级高于微信、钉钉、浏览器、Snipaste 等其他软件快捷键"
                        : "授予「辅助功能」权限后，将自动升级为 CGEventTap 最高优先级拦截，确保压过所有第三方软件快捷键"
                ) {
                    if shortcuts.isHighPriorityTapActive {
                        appleSecondaryButton("重新检测") {
                            shortcuts.refreshEnginePriority()
                            actions.showToast("最高优先级快捷键引擎运行正常")
                        }
                    } else {
                        HStack(spacing: 7) {
                            appleSecondaryButton("刷新") {
                                shortcuts.refreshEnginePriority()
                            }
                            applePrimaryButton("开启最高优先级") {
                                shortcuts.requestAccessibilityForHighPriority()
                            }
                        }
                    }
                }
            }

            if let warn = shortcuts.conflictWarning, !warn.isEmpty {
                HStack(spacing: 9) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(coral)
                    Text(warn)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.primary)
                    Spacer()
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            shortcuts.conflictWarning = nil
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 20, height: 20)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(coral.opacity(isDark ? 0.18 : 0.10))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(coral.opacity(0.45), lineWidth: 0.8)
                )
                .transition(.opacity.combined(with: .move(edge: .top)))
            }

            appleGroup(header: "屏幕效率工具全局快捷键（点击右侧按键胶囊即可自定义录制，自动屏蔽系统冲突键）") {
                ForEach(ShortcutAction.allCases) { act in
                    let cur = shortcuts.shortcut(for: act)
                    let isRec = (shortcuts.recordingAction == act)
                    HStack(spacing: 12) {
                        jewelIconBadge(icon: act.icon, tint: act.tintColor, size: 28, iconSize: 12.5)

                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(act.title)
                                .font(.system(size: 12.6, weight: .semibold))
                                .foregroundColor(.primary)
                            Text(act.subtitle)
                                .font(.system(size: 10.3))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 10)

                        Button {
                            if isRec {
                                shortcuts.stopRecording()
                            } else {
                                shortcuts.startRecording(for: act)
                            }
                        } label: {
                            if isRec {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(appleBlue)
                                        .frame(width: 6, height: 6)
                                    Text("按下组合键… (Esc 取消)")
                                        .font(.system(size: 10.8, weight: .semibold))
                                        .foregroundColor(appleBlue)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(appleBlue.opacity(isDark ? 0.20 : 0.12))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(appleBlue.opacity(0.75), lineWidth: 1.0)
                                )
                            } else {
                                HStack(spacing: 3.5) {
                                    ForEach(Array(cur.displayTokens.enumerated()), id: \.offset) { _, token in
                                        Text(token)
                                            .font(.system(size: 11, weight: .semibold, design: .rounded))
                                            .foregroundColor(cur.enabled ? .primary : .secondary)
                                            .frame(minWidth: token.count > 1 ? 26 : 21, minHeight: 21)
                                            .padding(.horizontal, token.count > 1 ? 5 : 2)
                                            .background(
                                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                                    .fill(
                                                        LinearGradient(
                                                            colors: isDark
                                                                ? [Color.white.opacity(cur.enabled ? 0.15 : 0.06), Color.white.opacity(cur.enabled ? 0.08 : 0.03)]
                                                                : [Color.white, Color(white: 0.94)],
                                                            startPoint: .top,
                                                            endPoint: .bottom
                                                        )
                                                    )
                                            )
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                                                    .stroke(isDark ? Color.white.opacity(cur.enabled ? 0.24 : 0.09) : Color.black.opacity(0.14), lineWidth: 0.65)
                                            )
                                            .shadow(color: .black.opacity(isDark ? 0.25 : 0.08), radius: 1, y: 1)
                                    }
                                }
                                .opacity(cur.enabled ? 1.0 : 0.48)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                            }
                        }
                        .buttonStyle(.plain)
                        .help(isRec ? "请按下新的快捷键组合，按 Esc 取消，按 Backspace 禁用" : "点击重新录制「\(act.title)」的全局快捷键")

                        appleCapsuleToggle(
                            isOn: Binding(
                                get: { cur.enabled },
                                set: { shortcuts.setEnabled($0, for: act) }
                            )
                        )
                    }
                    .padding(.vertical, 6.5)

                    if act != ShortcutAction.allCases.last {
                        rowDivider
                    }
                }
            }

            appleGroup(header: "冲突防护与默认预设") {
                appleRow(
                    icon: "checkmark.seal.fill",
                    tint: Color(red: 0.20, green: 0.78, blue: 0.56),
                    title: "内置 macOS 系统快捷键防护",
                    subtitle: "已自动避让 ⌘Space / ⇧⌘3~5 / ⌃Space / ⌃⌘Q / ⌘C~Z 等系统保留键；默认采用 ⌃⌥ + 字母组合"
                ) {
                    appleSecondaryButton("恢复推荐默认") {
                        shortcuts.resetToDefaults()
                        actions.showToast("已恢复全部推荐快捷键（⌃⌥ + O/T/E/S/R/A）")
                    }
                }
            }
        }
        .animation(.easeInOut(duration: 0.18), value: shortcuts.conflictWarning)
    }

    // MARK: - 4. 灵动岛（实时大预览 + 4 套轮廓 + 每个小模块真实图形样式图标选择）
    private var notchSection: some View {
        let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        return VStack(alignment: .leading, spacing: 18) {
            // 实时壁纸大预览条：任何形态或小模块图标切换即刻实时呈现！
            liveNotchPreviewStage

            appleGroup(header: "灵动岛形态轮廓（4 套不同几何外形）") {
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(NotchIslandStyle.allCases) { st in
                        let selected = (prefs.notchStyle == st)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                prefs.notchStyle = st
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack(alignment: st == .notchEar ? .top : .center) {
                                    settingsWallpaperBackdrop
                                    notchStylePreviewSilhouette(st)
                                }
                                .frame(height: 68)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(selected ? appleBlue : groupCardBorder, lineWidth: selected ? 2.2 : 0.8)
                                )
                                .shadow(color: selected ? appleBlue.opacity(0.22) : .clear, radius: 7, y: 2)

                                HStack {
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(st.title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.primary)
                                        Text(st.subtitle).font(.system(size: 10.2)).foregroundColor(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 15))
                                        .foregroundColor(selected ? appleBlue : .secondary.opacity(0.35))
                                }
                            }
                            .padding(3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }

            // 灵动岛各小模块真实图形图标样式选择器（非文字，所见即所得真实图标 + 实时健康色阶说明）
            appleGroup(header: "灵动岛小模块图形样式（实景自动按负载高低、电量余量、网速快慢动态变色）") {
                // 动态状态色阶图例条
                HStack(spacing: 12) {
                    semanticLegendDot(color: DynamicNotchRootView.cpuSemanticColor(20), text: "健康 / 高电量")
                    semanticLegendDot(color: DynamicNotchRootView.cpuSemanticColor(60), text: "中等 / 中电量")
                    semanticLegendDot(color: DynamicNotchRootView.cpuSemanticColor(85), text: "高占 / 低电告警")
                    Spacer()
                    HStack(spacing: 4) {
                        Text("网速:")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.secondary)
                        Circle().fill(DynamicNotchRootView.netSpeedSemanticColor(50_000)).frame(width: 6, height: 6)
                        Circle().fill(DynamicNotchRootView.netSpeedSemanticColor(800_000)).frame(width: 6, height: 6)
                        Circle().fill(DynamicNotchRootView.netSpeedSemanticColor(4_000_000)).frame(width: 6, height: 6)
                        Circle().fill(DynamicNotchRootView.netSpeedSemanticColor(18_000_000)).frame(width: 6, height: 6)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.045) : Color.black.opacity(0.035))
                )
                .padding(.top, 2)
                .padding(.bottom, 4)

                // 4 套图形风格一键统一视觉卡片
                HStack(spacing: 10) {
                    ForEach(NotchMetricStyle.allCases) { ms in
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                prefs.applyAllNotchMetricStyle(ms)
                            }
                        } label: {
                            VStack(spacing: 6) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color(red: 0.055, green: 0.060, blue: 0.085))
                                    realMetricGlyphPreview(style: ms, color: DynamicNotchRootView.batterySemanticColor(86), sampleNum: "86", icon: "bolt.fill", progress: 0.86, dialSize: 38)
                                }
                                .frame(height: 50)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color.white.opacity(0.14), lineWidth: 0.65)
                                )
                                Text("全部·\(ms.title)")
                                    .font(.system(size: 10.2, weight: .medium))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("将全部 6 个灵动岛小模块一键切换为「\(ms.title)」")
                    }
                }
                .padding(.vertical, 6)

                rowDivider

                notchMetricVisualIconRow(title: "电脑电量", icon: "battery.100", color: DynamicNotchRootView.batterySemanticColor(86), sampleNum: "86", progress: 0.86, selection: $prefs.notchBatteryStyle)
                rowDivider
                notchMetricVisualIconRow(title: "CPU 负载", icon: "cpu", color: DynamicNotchRootView.cpuSemanticColor(32), sampleNum: "32", progress: 0.32, selection: $prefs.notchCpuStyle)
                rowDivider
                notchMetricVisualIconRow(title: "内存占用", icon: "memorychip", color: DynamicNotchRootView.memSemanticColor(68), sampleNum: "68", progress: 0.68, selection: $prefs.notchMemStyle)
                rowDivider
                notchMetricVisualIconRow(title: "实时网速", icon: "arrow.down", color: DynamicNotchRootView.netSpeedSemanticColor(4_500_000), sampleNum: "4.5M", progress: 0.66, selection: $prefs.notchNetStyle)
                rowDivider
                notchMetricVisualIconRow(title: "AI 额度", icon: "sparkles", color: DynamicNotchRootView.aiQuotaSemanticColor(0.64), sampleNum: "64", progress: 0.64, selection: $prefs.notchAiStyle)
                rowDivider
                notchMetricVisualIconRow(title: "蓝牙电量", icon: "airpodspro", color: DynamicNotchRootView.batterySemanticColor(18), sampleNum: "18", progress: 0.18, selection: $prefs.notchBtStyle)
            }

            appleGroup(header: "尺寸、位置与显示槽") {
                VStack(spacing: 8) {
                    HStack {
                        Text("长度（水平宽）").font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int(notch.islandWidth)) px").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundColor(.secondary)
                    }
                    Slider(value: $notch.islandWidth, in: DynamicNotchManager.minWidth...DynamicNotchManager.maxWidth, step: 2)
                }
                .padding(.vertical, 4)

                rowDivider

                VStack(spacing: 8) {
                    HStack {
                        Text("宽度（垂直高）").font(.system(size: 12.5))
                        Spacer()
                        Text("\(Int(notch.islandHeight)) px").font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundColor(.secondary)
                    }
                    Slider(value: $notch.islandHeight, in: DynamicNotchManager.minHeight...DynamicNotchManager.maxHeight, step: 1)
                }
                .padding(.vertical, 4)

                rowDivider

                VStack(alignment: .leading, spacing: 8) {
                    Text("位置模式（可直接按住灵动岛自由拖动）").font(.system(size: 12.5))
                    Picker("", selection: $notch.positionMode) {
                        ForEach(NotchPositionMode.allCases) { m in
                            Text(m.label).tag(m)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                }
                .padding(.vertical, 4)

                rowDivider

                appleRow(icon: "arrow.left.to.line", tint: appleBlue, title: "左侧槽显示内容", subtitle: nil) {
                    Picker("", selection: $notch.leftSlot) {
                        ForEach(NotchLeftSlot.allCases) { s in Text(s.label).tag(s) }
                    }
                    .labelsHidden()
                    .frame(width: 158)
                }
                rowDivider
                appleRow(icon: "arrow.right.to.line", tint: mint, title: "右侧槽显示内容", subtitle: nil) {
                    Picker("", selection: $notch.rightSlot) {
                        ForEach(NotchRightSlot.allCases) { s in Text(s.label).tag(s) }
                    }
                    .labelsHidden()
                    .frame(width: 158)
                }
                rowDivider
                appleToggleRow(icon: "music.note", tint: .pink, title: "播放音乐时在封面后显示歌名", subtitle: "锁定灵动岛长度不变，歌名清晰展示", isOn: $prefs.showNotchMusicTitle)
                rowDivider
                appleToggleRow(icon: "cursorarrow.motionlines", tint: amber, title: "悬停自动展开", subtitle: "关闭后仅单击展开，避免路过误触", isOn: $notch.hoverToExpand)
                rowDivider
                appleToggleRow(icon: "rectangle.inset.filled.and.person.filled", tint: appleBlue, title: "全屏应用自动隐藏", subtitle: "全屏观看视频、演示 PPT 或游戏时自动隐身，绝不遮挡画面（覆盖刘海屏与外接屏）", isOn: $prefs.autoHideNotchInFullScreen)
                rowDivider
                appleRow(icon: "arrow.counterclockwise", tint: .secondary, title: "快捷复位", subtitle: "恢复默认 196×34 尺寸或顶部居中位置") {
                    HStack(spacing: 8) {
                        appleSecondaryButton("重置尺寸") { notch.resetIslandDimensions() }
                        appleSecondaryButton("重置位置") { notch.resetIslandPositions() }
                    }
                }
            }
        }
    }

    /// 灵动岛实时可视化效果预览舞台（切换形态或小模块图标时即刻变化）
    private var liveNotchPreviewStage: some View {
        ZStack(alignment: prefs.notchStyle == .notchEar ? .top : .center) {
            settingsWallpaperBackdrop
            VStack {
                Spacer()
                HStack {
                    Text("实时预览 · \(prefs.notchStyle.title) · \(Int(notch.islandWidth))×\(Int(notch.islandHeight))")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.82))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.35)))
                    Spacer()
                }
                .padding(8)
            }

            // 实时模拟当前灵动岛（左 V 图标 + 右当前选中电量模块真实样式）
            let pillW = min(280, max(172, notch.islandWidth))
            let pillH = min(40, max(28, notch.islandHeight))
            let inner = HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(Color.white.opacity(0.94))
                    .frame(width: 18, height: 18)
                    .overlay(Text("V").font(.system(size: 11, weight: .black, design: .rounded)).foregroundColor(.black))
                Spacer()
                realMetricGlyphPreview(style: prefs.notchBatteryStyle, color: mint, sampleNum: "96", icon: "battery.100", progress: 0.96)
            }
            .padding(.horizontal, 10)

            Group {
                switch prefs.notchStyle {
                case .applePill:
                    inner
                        .frame(width: pillW, height: pillH)
                        .background(Capsule().fill(Color(red: 0.04, green: 0.05, blue: 0.07)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.26), lineWidth: 0.75))
                case .notchEar:
                    inner
                        .frame(width: pillW, height: pillH)
                        .background(TopAttachedNotchShape(bottomRadius: 15).fill(Color.black))
                        .overlay(TopAttachedNotchShape(bottomRadius: 15).stroke(Color.white.opacity(0.14), lineWidth: 0.6))
                case .frostedBar:
                    inner
                        .frame(width: pillW, height: pillH)
                        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.white.opacity(0.28)))
                        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.white.opacity(0.68), lineWidth: 0.95))
                case .minimalSilk:
                    ZStack(alignment: .bottom) {
                        inner
                            .frame(width: pillW, height: pillH)
                        Capsule()
                            .fill(themeAccent.opacity(0.82))
                            .frame(width: 38, height: 2)
                            .padding(.bottom, 2.5)
                    }
                    .frame(width: pillW, height: pillH)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(LinearGradient(colors: [Color(red: 0.11, green: 0.115, blue: 0.135), Color(red: 0.055, green: 0.06, blue: 0.075)], startPoint: .top, endPoint: .bottom)))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.26), lineWidth: 0.75))
                }
            }
            .opacity(prefs.notchOpacity)
            .shadow(color: .black.opacity(0.36), radius: 10, y: 4)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: prefs.notchStyle)
            .animation(.spring(response: 0.28, dampingFraction: 0.82), value: prefs.notchBatteryStyle)
        }
        .frame(height: 92)
        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(groupCardBorder, lineWidth: 0.8))
    }

    private func semanticLegendDot(color: Color, text: String) -> some View {
        HStack(spacing: 4.5) {
            Circle()
                .fill(color)
                .frame(width: 6.5, height: 6.5)
                .shadow(color: color.opacity(0.65), radius: 2.5)
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(.secondary)
        }
    }

    /// 单一指标模块的 4 枚真实图形图标按钮行（告别纯文字，点选真实样式图标！）
    private func notchMetricVisualIconRow(
        title: String,
        icon: String,
        color: Color,
        sampleNum: String,
        progress: Double,
        selection: Binding<NotchMetricStyle>
    ) -> some View {
        HStack(spacing: 11) {
            jewelIconBadge(icon: icon, tint: color, size: 28, iconSize: 12.2)

            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .frame(width: 68, alignment: .leading)

            Spacer(minLength: 6)

            HStack(spacing: 7) {
                ForEach(NotchMetricStyle.allCases) { ms in
                    let active = (selection.wrappedValue == ms)
                    Button {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            selection.wrappedValue = ms
                        }
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(red: 0.055, green: 0.060, blue: 0.085))
                            realMetricGlyphPreview(style: ms, color: color, sampleNum: sampleNum, icon: icon, progress: progress, dialSize: 34)
                        }
                        .frame(width: 78, height: 44)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(active ? appleBlue : Color.white.opacity(0.14), lineWidth: active ? 2.0 : 0.65)
                        )
                        .shadow(color: active ? appleBlue.opacity(0.32) : .clear, radius: 5)
                    }
                    .buttonStyle(.plain)
                    .help("\(title)：\(ms.title)")
                }
            }
        }
        .padding(.vertical, 5)
    }

    /// 渲染复刻图3的四套灵动岛圆形表盘图形（与灵动岛实景 100% 同源组件，各模块保持自身语义配色）
    private func realMetricGlyphPreview(
        style: NotchMetricStyle,
        color: Color,
        sampleNum: String,
        icon: String,
        progress: Double,
        dialSize: CGFloat = 24
    ) -> some View {
        let sub: String = {
            if icon == "arrow.down" { return "↓" }
            if icon == "bolt.fill" { return "bolt" }
            return "%"
        }()
        return NotchReplicaDialView(
            style: style,
            progress: progress,
            centerText: sampleNum,
            bottomSymbol: sub,
            color: color,
            size: dialSize
        )
    }

    @ViewBuilder
    private func notchStylePreviewSilhouette(_ st: NotchIslandStyle) -> some View {
        let inner = HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4.5, style: .continuous)
                .fill(Color.white.opacity(0.94))
                .frame(width: 16, height: 16)
                .overlay(Text("V").font(.system(size: 9.5, weight: .black)).foregroundColor(.black))
            Spacer()
            realMetricGlyphPreview(style: prefs.notchBatteryStyle, color: mint, sampleNum: "96", icon: "battery.100", progress: 0.96)
        }
        .padding(.horizontal, 9)

        switch st {
        case .applePill:
            inner
                .frame(width: 158, height: 30)
                .background(Capsule().fill(Color(red: 0.04, green: 0.05, blue: 0.07)))
                .overlay(Capsule().stroke(Color.white.opacity(0.26), lineWidth: 0.7))
        case .notchEar:
            inner
                .frame(width: 166, height: 30)
                .background(TopAttachedNotchShape(bottomRadius: 14).fill(Color.black))
        case .frostedBar:
            inner
                .frame(width: 162, height: 30)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.white.opacity(0.30)))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.white.opacity(0.68), lineWidth: 0.9))
        case .minimalSilk:
            ZStack(alignment: .bottom) {
                inner.frame(width: 162, height: 30)
                Capsule().fill(themeAccent.opacity(0.85)).frame(width: 34, height: 2).padding(.bottom, 2)
            }
            .frame(width: 162, height: 30)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(LinearGradient(colors: [Color(red: 0.11, green: 0.115, blue: 0.135), Color(red: 0.055, green: 0.06, blue: 0.075)], startPoint: .top, endPoint: .bottom)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Color.white.opacity(0.24), lineWidth: 0.75))
        }
    }

    // MARK: - 5. 桌面小组件
    private var widgetsSection: some View {
        let cols = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
        return VStack(alignment: .leading, spacing: 18) {
            appleGroup(header: "桌面小组件结构样式（4 套独立形态与材质）") {
                LazyVGrid(columns: cols, spacing: 14) {
                    ForEach(DesktopWidgetStyle.allCases) { st in
                        let selected = (prefs.widgetStyle == st)
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                prefs.widgetStyle = st
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ZStack {
                                    settingsWallpaperBackdrop
                                    widgetStyleArchitecturalPreview(st)
                                }
                                .frame(height: 82)
                                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .stroke(selected ? appleBlue : groupCardBorder, lineWidth: selected ? 2.2 : 0.8)
                                )
                                .shadow(color: selected ? appleBlue.opacity(0.22) : .clear, radius: 7, y: 2)

                                HStack {
                                    VStack(alignment: .leading, spacing: 1.5) {
                                        Text(st.title).font(.system(size: 12.5, weight: .semibold)).foregroundColor(.primary)
                                        Text(st.subtitle).font(.system(size: 10.2)).foregroundColor(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .font(.system(size: 15))
                                        .foregroundColor(selected ? appleBlue : .secondary.opacity(0.35))
                                }
                            }
                            .padding(3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
            }

            appleGroup(header: "交互与桌面排布") {
                appleToggleRow(
                    icon: "eye.slash.fill",
                    tint: appleBlue,
                    title: "仅鼠标移入时显示置顶与关闭按钮",
                    subtitle: "平时隐藏右上角控制圆点，保持桌面纯粹美观",
                    isOn: $prefs.widgetHoverControlsOnly
                )
                rowDivider
                appleRow(icon: "rectangle.3.group.fill", tint: amber, title: "批量整理桌面小组件", subtitle: "自动无遮挡排布到当前屏幕（快捷键 \(shortcuts.shortcut(for: .arrangeWidgets).displayString)），或全部移除释放内存") {
                    HStack(spacing: 8) {
                        Button {
                            nav.selectedSection = .shortcuts
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "command").font(.system(size: 9.5, weight: .bold))
                                Text(shortcuts.shortcut(for: .arrangeWidgets).displayString)
                                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            }
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))
                        }
                        .buttonStyle(.plain)
                        .help("点击前往「快捷键」自定义整理排列快捷键")
                        appleSecondaryButton("整齐排列") { widgets.arrangeAllCleanly() }
                        appleDestructiveButton("全部移除") { widgets.removeAllWidgets() }
                    }
                }
            }

            appleGroup(header: "小组件模块与尺寸（已放置 \(widgets.activeKinds.count) / \(DesktopWidgetKind.allCases.count) · 音乐播放器支持小/中/大，其余支持小/大）") {
                ForEach(DesktopWidgetKind.allCases) { k in
                    let on = widgets.isActive(k)
                    let curSize = widgets.widgetSize(for: k)
                    HStack(spacing: 12) {
                        jewelIconBadge(icon: k.icon, tint: k.accentColor, size: 28, iconSize: 12.2)
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(k.title).font(.system(size: 12.5, weight: .medium))
                            Text(k.subtitle).font(.system(size: 10.5)).foregroundColor(.secondary).lineLimit(1)
                        }
                        Spacer()
                        HStack(spacing: 2) {
                            ForEach(k.supportedSizes) { ws in
                                let sel = (curSize == ws)
                                Button {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        widgets.setWidgetSize(ws, for: k)
                                    }
                                } label: {
                                    Text(ws.shortTitle)
                                        .font(.system(size: 10.5, weight: sel ? .semibold : .regular))
                                        .foregroundColor(sel ? .white : .secondary)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 3.5)
                                        .background(
                                            Group {
                                                if sel { Capsule().fill(appleBlue) }
                                                else { Color.clear }
                                            }
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(2)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                        .help(k == .music ? "切换「\(k.title)」小组件尺寸（小尺寸 1×1 / 中尺寸 / 大尺寸）" : "切换「\(k.title)」小组件尺寸（小尺寸 1×1 方卡 / 大尺寸）")

                        appleCapsuleToggle(isOn: Binding(get: { on }, set: { _ in widgets.toggleWidget(k) }))
                    }
                    .padding(.vertical, 5)
                    if k != DesktopWidgetKind.allCases.last { rowDivider }
                }
            }
        }
    }

    @ViewBuilder
    private func widgetStyleArchitecturalPreview(_ st: DesktopWidgetStyle) -> some View {
        let r: CGFloat = min(14, st.cornerRadius * 0.65)
        ZStack(alignment: .top) {
            switch st {
            case .liquidGlass:
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.14, green: 0.15, blue: 0.20).opacity(0.88), Color(red: 0.08, green: 0.09, blue: 0.12).opacity(0.92)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(Color.white.opacity(0.28), lineWidth: 0.7))
            case .opticPebble:
                OpticFlutedGlassSurface(cornerRadius: 16, ridgePitch: 3.6)
            case .softClay:
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(LinearGradient(colors: [Color(red: 0.19, green: 0.19, blue: 0.24), Color(red: 0.12, green: 0.12, blue: 0.16)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius: r, style: .continuous).stroke(LinearGradient(colors: [Color.white.opacity(0.38), Color.black.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1.0))
            case .editorialCard:
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(red: 0.10, green: 0.105, blue: 0.125))
                    .overlay(alignment: .top) {
                        LinearGradient(colors: [.clear, Color.white.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing)
                            .frame(height: 1)
                    }
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.16), lineWidth: 0.7))
            }

            if st == .opticPebble {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 3) {
                        OpticDotMatrixText(text: "64%", dotPitch: 1.85, color: .white)
                        Text("光纹琉璃")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.85))
                    }
                    Spacer()
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Color.white)
                        .frame(width: 28, height: 24)
                        .overlay(Image(systemName: "sparkles").font(.system(size: 10.5, weight: .bold)).foregroundColor(Color(red: 0.08, green: 0.14, blue: 0.24)))
                }
                .padding(.horizontal, 13)
                .padding(.top, 14)
            } else {
                HStack(spacing: 9) {
                    Circle()
                        .fill(st == .softClay ? Color(red: 0.44, green: 0.46, blue: 0.98) : appleBlue)
                        .frame(width: 22, height: 22)
                    VStack(alignment: .leading, spacing: 3.5) {
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.88)).frame(width: 68, height: 4.5)
                        RoundedRectangle(cornerRadius: 2).fill(Color.white.opacity(0.38)).frame(width: 44, height: 3.5)
                    }
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.top, 16)
            }
        }
        .frame(width: 170, height: 54)
        .opacity(prefs.widgetOpacity)
        .shadow(color: .black.opacity(0.24), radius: 6, y: 2)
    }

    // MARK: - 6. AI 额度与关于
    private var aiAndAboutSection: some View {
        VStack(alignment: .leading, spacing: 18) {
            appleGroup(header: "AI 软件 Token / 额度数据源") {
                appleRow(icon: "sparkles", tint: Color(red: 0.68, green: 0.48, blue: 1.0), title: "当前数据源", subtitle: aiToken.lastError.isEmpty ? "\(aiToken.compactBadgeText) · \(aiToken.detailText)" : aiToken.lastError) {
                    Picker("", selection: $aiToken.provider) {
                        ForEach(AIProviderPreset.allCases) { p in
                            Text(p.title).tag(p)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 204)
                }

                rowDivider

                if aiToken.provider == .antigravityLocal {
                    appleRow(icon: "gauge.with.needle.fill", tint: mint, title: "周剩余额度基准校准（%）", subtitle: "Antigravity 未开放本地云额度接口，输入当前剩余 % 后自动学习速率并实时扣减") {
                        HStack(spacing: 8) {
                            TextField("30", text: $aiToken.agyCalibrateInputText)
                                .textFieldStyle(.roundedBorder)
                                .frame(width: 68)
                                .onSubmit {
                                    if let v = Double(aiToken.agyCalibrateInputText.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                        aiToken.calibrateAntigravityWeeklyPercent(v)
                                        actions.showToast("已校准 Antigravity 周剩余额度为 \(Int(round(max(0, min(100, v)))))%")
                                    }
                                }
                            applePrimaryButton("校准") {
                                NSApp.keyWindow?.makeFirstResponder(nil)
                                if let v = Double(aiToken.agyCalibrateInputText.trimmingCharacters(in: .whitespacesAndNewlines)) {
                                    aiToken.calibrateAntigravityWeeklyPercent(v)
                                    actions.showToast("已校准 Antigravity 周剩余额度为 \(Int(round(max(0, min(100, v)))))%")
                                }
                            }
                        }
                    }
                } else if aiToken.provider == .codexLocal || aiToken.provider == .claudeLocal {
                    appleRow(icon: "chart.bar.fill", tint: appleBlue, title: "月度 Token 额度（百万 M）", subtitle: "本地统计近 30 天使用量占比") {
                        TextField("20", value: $aiToken.budgetTotal, format: .number)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 78)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        SecureField("输入 API Key（仅保存在本机）", text: $aiToken.apiKey)
                            .textFieldStyle(.roundedBorder)
                        if aiToken.provider == .customAPI {
                            TextField("自定义余额查询 URL", text: $aiToken.customEndpoint)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    .padding(.vertical, 5)
                }

                rowDivider

                appleRow(icon: "arrow.clockwise", tint: mint, title: "手动同步额度", subtitle: "立即刷新灵动岛与小组件的 AI 剩余量显示") {
                    appleSecondaryButton(aiToken.isRefreshing ? "刷新中…" : "立即刷新") {
                        aiToken.refreshNow()
                    }
                }
            }

            appleGroup(header: "重置与恢复") {
                appleRow(icon: "arrow.counterclockwise.circle.fill", tint: coral, title: "恢复全部默认设置", subtitle: "还原主界面风格、灵动岛形态、小组件样式与功能开关") {
                    appleDestructiveButton("恢复默认") {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            prefs.resetAllToDefaults()
                            notch.resetIslandDimensions()
                            notch.resetIslandPositions()
                        }
                        actions.showToast("已恢复全部默认设置")
                    }
                }
            }
        }
    }

    // MARK: - 苹果原生分组列表与控件原语
    private var settingsWallpaperBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: isDark
                    ? [Color(red: 0.16, green: 0.22, blue: 0.36), Color(red: 0.12, green: 0.13, blue: 0.22), Color(red: 0.22, green: 0.16, blue: 0.28)]
                    : [Color(red: 0.56, green: 0.74, blue: 0.96), Color(red: 0.68, green: 0.72, blue: 0.94), Color(red: 0.84, green: 0.76, blue: 0.90)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [Color.white.opacity(isDark ? 0.12 : 0.35), .clear],
                center: UnitPoint(x: 0.25, y: 0.2),
                startRadius: 4,
                endRadius: 120
            )
        }
    }

    private func appleGroup<Content: View>(header: String, @ViewBuilder content: () -> Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: groupCorner, style: .continuous)
        return VStack(alignment: .leading, spacing: 7) {
            Text(header)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(.secondary)
                .padding(.horizontal, 4)

            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .padding(.horizontal, 15)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                if theme == .liquidGlass {
                    ZStack {
                        shape.fill(Color.black.opacity(systemIsDark ? 0.24 : 0.17))
                        shape.strokeBorder(
                            LinearGradient(
                                colors: [
                                    Color.white.opacity(systemIsDark ? 0.34 : 0.44),
                                    Color.white.opacity(0.09),
                                    Color.white.opacity(systemIsDark ? 0.22 : 0.30)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 0.8
                        )
                    }
                    .allowsHitTesting(false)
                } else {
                    ZStack {
                        shape.fill(groupCardBg)
                        if theme == .editorialCard {
                            VStack {
                                LinearGradient(colors: [.clear, Color.white.opacity(isDark ? 0.20 : 0.85), .clear], startPoint: .leading, endPoint: .trailing)
                                    .frame(height: 1)
                                Spacer()
                            }
                            .clipShape(shape)
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
            .overlay {
                if theme != .liquidGlass {
                    shape.stroke(groupCardBorder, lineWidth: theme == .softClay ? 0.95 : 0.7)
                        .allowsHitTesting(false)
                }
            }
            .shadow(color: .black.opacity(theme == .softClay ? (isDark ? 0.28 : 0.08) : (isDark ? 0.16 : 0.04)), radius: theme == .softClay ? 10 : 6, y: theme == .softClay ? 4 : 2)
        }
    }

    /// macOS Sequoia 精致玻璃宝石方徽图标（多层立体渐变 + 顶部光学高光 + 精雕内描边 + 柔光外影）
    private func jewelIconBadge(
        icon: String,
        tint: Color,
        size: CGFloat = 28,
        iconSize: CGFloat = 12.5,
        emphasizeRim: Bool = false
    ) -> some View {
        let cr = round(size * 0.28)
        let shape = RoundedRectangle(cornerRadius: cr, style: .continuous)
        return ZStack {
            shape.fill(
                LinearGradient(
                    colors: [tint.opacity(0.96), tint.opacity(0.74)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            shape.fill(
                LinearGradient(
                    colors: [Color.white.opacity(0.36), Color.white.opacity(0.05), Color.clear],
                    startPoint: .top,
                    endPoint: .center
                )
            )
            shape.stroke(
                LinearGradient(
                    colors: [
                        Color.white.opacity(emphasizeRim ? 0.78 : 0.50),
                        Color.white.opacity(emphasizeRim ? 0.24 : 0.08)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: emphasizeRim ? 0.9 : 0.65
            )
            Image(systemName: icon)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: Color.black.opacity(0.24), radius: 1.2, y: 0.6)
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(isDark ? 0.36 : 0.22), radius: 4, y: 1.6)
    }

    private func appleRow<Trailing: View>(icon: String, tint: Color, title: String, subtitle: String?, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack(spacing: 12) {
            jewelIconBadge(icon: icon, tint: tint, size: 28, iconSize: 12.5)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(title)
                    .font(.system(size: 12.6, weight: .medium))
                    .foregroundColor(.primary)
                if let sub = subtitle, !sub.isEmpty {
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 10)
            trailing()
        }
        .padding(.vertical, 6.5)
    }

    private func appleToggleRow(icon: String, tint: Color, title: String, subtitle: String, isOn: Binding<Bool>) -> some View {
        appleRow(icon: icon, tint: tint, title: title, subtitle: subtitle) {
            appleCapsuleToggle(isOn: isOn)
        }
    }

    /// 苹果原生蓝色胶囊开关（在任何窗口状态下均保持鲜明系统蓝，绝不发灰）
    private func appleCapsuleToggle(isOn: Binding<Bool>) -> some View {
        Button {
            withAnimation(.spring(response: 0.22, dampingFraction: 0.82)) {
                isOn.wrappedValue.toggle()
            }
        } label: {
            ZStack(alignment: isOn.wrappedValue ? .trailing : .leading) {
                Capsule()
                    .fill(isOn.wrappedValue ? themeAccent : (isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.16)))
                    .frame(width: 36, height: 20)
                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: Color.black.opacity(0.22), radius: 1.5, y: 0.6)
                    .padding(2)
            }
        }
        .buttonStyle(.plain)
    }

    private var rowDivider: some View {
        Rectangle()
            .fill(dividerColor)
            .frame(height: 0.5)
            .padding(.leading, 40)
            .padding(.vertical, 2)
    }

    private func applePrimaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(theme.primaryCtaForeground(isDark: isDark))
                .padding(.horizontal, 13)
                .padding(.vertical, 5.5)
                .background(RoundedRectangle(cornerRadius: btnCorner, style: .continuous).fill(theme.primaryCtaGradient(isDark: isDark)))
        }
        .buttonStyle(.plain)
    }

    private func appleSecondaryButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundColor(.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5.5)
                .background(RoundedRectangle(cornerRadius: btnCorner, style: .continuous).fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.055)))
                .overlay(RoundedRectangle(cornerRadius: btnCorner, style: .continuous).stroke(groupCardBorder, lineWidth: 0.65))
        }
        .buttonStyle(.plain)
    }

    private func appleDestructiveButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(coral)
                .padding(.horizontal, 12)
                .padding(.vertical, 5.5)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(coral.opacity(isDark ? 0.18 : 0.11)))
        }
        .buttonStyle(.plain)
    }
}
