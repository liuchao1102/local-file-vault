import SwiftUI
import AppKit

enum BarTab: String, CaseIterable, Identifiable {
    case overview = "总览"
    case apps = "应用"
    case clipboard = "剪贴板"
    case vault = "Vault"
    case processes = "进程"
    case tools = "工具"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .overview:  return "square.grid.2x2.fill"
        case .apps:      return "app.badge.checkmark.fill"
        case .clipboard: return "doc.on.clipboard.fill"
        case .vault:     return "folder.fill"
        case .processes: return "cpu.fill"
        case .tools:     return "wrench.and.screwdriver.fill"
        }
    }
}

enum StatusDisplayMode: String, CaseIterable {
    case iconOnly = "icon"
    case cpuMem = "cpumem"
    case network = "net"

    var label: String {
        switch self {
        case .iconOnly: return "仅图标"
        case .cpuMem:   return "CPU/内存"
        case .network:  return "实时网速"
        }
    }
}

struct TactilePressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? 0.968 : 1.0)
            .opacity(configuration.isPressed ? 0.86 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct VisualEffectBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

// 品牌 V 矢量徽标（与 Vault 文件库统一视觉语言）
struct VaultVMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY + rect.height * 0.22))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.18))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.18, y: rect.minY + rect.height * 0.22))
        return p
    }
}

final class PopoverUIState: ObservableObject {
    @Published var selectedTab: BarTab = .overview
    @Published var clipQuery: String = ""
    @Published var showSnippetEditor: Bool = false
    @Published var newSnippetTitle: String = ""
    @Published var newSnippetBody: String = ""
    @Published var qrInput: String = ""
    @Published var generatedPassword: String = ""
    @Published var isDropTargeted: Bool = false
    @Published var statusMode: StatusDisplayMode = StatusDisplayMode(rawValue: UserDefaults.standard.string(forKey: "VaultBarStatusMode") ?? "cpumem") ?? .cpuMem

    // 应用启动台状态 & 右键编辑态
    @Published var appQuery: String = ""
    @Published var appFilter: String = "全部"
    @Published var appGridMode: Bool = true
    @Published var editingApp: InstalledAppItem? = nil
    @Published var editAppAlias: String = ""
    @Published var editAppCategory: String = ""
    @Published var editAppNote: String = ""
    @Published var editAppPinned: Bool = false

    func beginEditingApp(_ app: InstalledAppItem, meta: AppCustomMeta) {
        editingApp = app
        editAppAlias = meta.alias.isEmpty ? app.localizedName : meta.alias
        editAppCategory = meta.category
        editAppNote = meta.note
        editAppPinned = meta.pinned
    }
}

struct PopoverView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var vault: VaultBridge
    @ObservedObject var appLauncher: AppLauncherManager
    @ObservedObject var ui: PopoverUIState

    var onClosePopover: () -> Void
    var onStatusModeChanged: (StatusDisplayMode) -> Void
    var onQuit: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    private var surfaceFill: Color {
        isDark ? Color(red: 0.085, green: 0.092, blue: 0.118).opacity(0.68) : Color(red: 0.96, green: 0.965, blue: 0.98).opacity(0.76)
    }

    private var cardBg: LinearGradient {
        if isDark {
            return LinearGradient(
                colors: [Color.white.opacity(0.072), Color.white.opacity(0.032)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [Color.white.opacity(0.92), Color.white.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    private var subCardBg: Color {
        isDark ? Color.white.opacity(0.05) : Color.black.opacity(0.038)
    }

    private var cardStroke: Color {
        isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.075)
    }

    private var hairline: Color {
        isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            VisualEffectBackdrop()
            surfaceFill

            VStack(spacing: 0) {
                headerBar
                tabBar
                Rectangle().fill(hairline).frame(height: 0.5)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 11) {
                        switch ui.selectedTab {
                        case .overview:  overviewTab
                        case .apps:      appsTab
                        case .clipboard: clipboardTab
                        case .vault:     vaultTab
                        case .processes: processesTab
                        case .tools:     toolsTab
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Rectangle().fill(hairline).frame(height: 0.5)
                footerBar
            }

            if let toast = actions.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Color(red: 0.22, green: 0.85, blue: 0.56))
                    Text(toast)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(isDark ? .white : .primary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 7.5)
                .background(
                    Capsule()
                        .fill(isDark ? Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.96) : Color.white.opacity(0.96))
                )
                .overlay(Capsule().stroke(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.1), lineWidth: 0.8))
                .shadow(color: .black.opacity(0.32), radius: 14, y: 6)
                .padding(.bottom, 48)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: 444, height: 604)
        .clipped()
        .animation(.easeOut(duration: 0.18), value: actions.toastMessage)
        .onChange(of: ui.selectedTab) { _, tab in
            if tab == .processes { monitor.refreshTopProcesses() }
            if tab == .tools { actions.refreshListeningPorts() }
            if tab == .vault { vault.refresh() }
            if tab == .apps && appLauncher.apps.isEmpty { appLauncher.scanAllApps() }
        }
        .onAppear {
            if ui.generatedPassword.isEmpty {
                ui.generatedPassword = actions.generateStrongPassword()
            }
            if ui.qrInput.isEmpty && actions.localIP != "未连接" {
                ui.qrInput = "http://\(actions.localIP):7788"
            }
        }
    }

    // MARK: - Header（Apple 雕塑徽标 + 极简高对比 CTA）
    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.22, green: 0.24, blue: 0.30), Color(red: 0.08, green: 0.09, blue: 0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(Color.white.opacity(0.28), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(0.32), radius: 5, y: 2)

                VaultVMarkShape()
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                    .frame(width: 15, height: 15)

                Circle()
                    .fill(Color.white)
                    .frame(width: 2.5, height: 2.5)
                    .offset(y: -4.2)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text("Vault Bar")
                        .font(.system(size: 13.5, weight: .semibold))
                        .tracking(-0.2)
                    if actions.keepAwakeMode != "off" {
                        Button {
                            actions.setKeepAwake(mode: "off")
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "cup.and.saucer.fill")
                                    .font(.system(size: 8.5))
                                Text(actions.keepAwakeMode == "forever" ? "常亮" : actions.keepAwakeMode)
                                    .font(.system(size: 9.5, weight: .semibold))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.2), in: Capsule())
                            .foregroundColor(.orange)
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
                Text("Mac 效率与系统管家")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                vault.openVaultApp()
                onClosePopover()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.forward.app.fill")
                        .font(.system(size: 10.5))
                    Text("打开 Vault")
                        .font(.system(size: 11, weight: .semibold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(isDark ? Color.white.opacity(0.92) : Color(red: 0.1, green: 0.11, blue: 0.14))
                )
                .foregroundColor(isDark ? Color(red: 0.08, green: 0.09, blue: 0.11) : .white)
                .shadow(color: .black.opacity(isDark ? 0.25 : 0.12), radius: 4, y: 1.5)
            }
            .buttonStyle(TactilePressStyle())
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    // MARK: - Segmented Tabs（macOS Sequoia 磨砂胶囊滑块）
    private var tabBar: some View {
        HStack(spacing: 3) {
            ForEach(BarTab.allCases) { tab in
                let active = ui.selectedTab == tab
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        ui.selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 10, weight: active ? .semibold : .regular))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7)
                    .background(
                        RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                            .fill(active ? (isDark ? Color.white.opacity(0.15) : Color.white) : Color.white.opacity(0.001))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                    .stroke(active ? (isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.06)) : Color.clear, lineWidth: 0.6)
                            )
                            .shadow(color: active ? .black.opacity(isDark ? 0.25 : 0.07) : .clear, radius: 3, y: 1)
                    )
                    .contentShape(RoundedRectangle(cornerRadius: 7.5, style: .continuous))
                    .foregroundColor(active ? .primary : .secondary)
                }
                .buttonStyle(TactilePressStyle())
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.055))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .stroke(isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04), lineWidth: 0.6)
        )
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    // MARK: - Tab 1: Overview
    private var overviewTab: some View {
        VStack(spacing: 11) {
            // 实时硬件指标 2x2 玻璃卡片
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                metricCard(
                    icon: "cpu",
                    title: "CPU 负载",
                    value: String(format: "%.0f%%", monitor.cpuUsage),
                    sub: monitor.cpuUsage > 70 ? "负载偏高" : "运行流畅",
                    progress: monitor.cpuUsage / 100.0,
                    gradient: monitor.cpuUsage > 75
                        ? [Color(red: 1.0, green: 0.62, blue: 0.24), Color(red: 0.96, green: 0.36, blue: 0.26)]
                        : [Color(red: 0.32, green: 0.66, blue: 1.0), Color(red: 0.48, green: 0.44, blue: 0.98)],
                    tint: monitor.cpuUsage > 75 ? .orange : Color(red: 0.38, green: 0.68, blue: 1.0)
                )
                metricCard(
                    icon: "memorychip",
                    title: "内存占用",
                    value: String(format: "%.1f GB", monitor.memUsedGB),
                    sub: String(format: "共 %.0f GB · %.0f%%", monitor.memTotalGB, monitor.memPercent),
                    progress: monitor.memPercent / 100.0,
                    gradient: monitor.memPercent > 82
                        ? [Color(red: 1.0, green: 0.58, blue: 0.28), Color(red: 0.94, green: 0.33, blue: 0.38)]
                        : [Color(red: 0.52, green: 0.54, blue: 1.0), Color(red: 0.72, green: 0.45, blue: 0.98)],
                    tint: monitor.memPercent > 82 ? .orange : Color(red: 0.58, green: 0.56, blue: 1.0)
                )
                metricCard(
                    icon: "internaldrive",
                    title: "磁盘可用",
                    value: String(format: "%.0f GB", monitor.diskFreeGB),
                    sub: String(format: "总容量 %.0f GB", monitor.diskTotalGB),
                    progress: monitor.diskPercent / 100.0,
                    gradient: [Color(red: 0.16, green: 0.82, blue: 0.78), Color(red: 0.22, green: 0.66, blue: 0.98)],
                    tint: Color(red: 0.2, green: 0.82, blue: 0.78)
                )
                metricCard(
                    icon: "arrow.up.arrow.down",
                    title: "实时网速",
                    value: "↓ \(SystemMonitor.formatSpeed(monitor.netDownBps))",
                    sub: "↑ \(SystemMonitor.formatSpeed(monitor.netUpBps))" + (monitor.batteryLevel != nil ? " · \(monitor.batteryLevel!)%\(monitor.batteryCharging ? "⚡" : "")" : ""),
                    progress: min(1.0, monitor.netDownBps / 5_000_000.0),
                    gradient: [Color(red: 0.22, green: 0.86, blue: 0.56), Color(red: 0.18, green: 0.76, blue: 0.74)],
                    tint: Color(red: 0.24, green: 0.86, blue: 0.56)
                )
            }

            // 效率快手工具条
            sectionCard(title: "屏幕与效率工具", icon: "sparkles") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    actionTile(icon: "text.viewfinder", title: "截图识字 OCR", sub: "离线中英精准识别", tint: Color(red: 0.34, green: 0.66, blue: 1.0)) {
                        actions.captureAndOCR(onClosePopover: onClosePopover, clipboard: clipboard)
                    }
                    actionTile(icon: "eyedropper.halffull", title: "屏幕取色器", sub: "吸色复制 HEX", tint: Color(red: 0.68, green: 0.48, blue: 1.0)) {
                        actions.pickScreenColor(onClosePopover: onClosePopover, clipboard: clipboard)
                    }
                    actionTile(icon: "camera.viewfinder", title: "截图直存 Vault", sub: "框选自动归档入库", tint: Color(red: 0.18, green: 0.82, blue: 0.74)) {
                        actions.captureToVault(onClosePopover: onClosePopover, vault: vault)
                    }
                    actionTile(icon: "trash.slash", title: "清空废纸篓", sub: "当前 \(monitor.trashSizeText)", tint: Color(red: 1.0, green: 0.62, blue: 0.26)) {
                        monitor.emptyTrash { msg in actions.showToast(msg) }
                    }
                }
            }

            // 防休眠快捷档位
            sectionCard(title: "防休眠（咖啡因常亮）", icon: "cup.and.saucer.fill") {
                HStack(spacing: 5) {
                    ForEach([("off", "关闭"), ("30m", "30 分钟"), ("2h", "2 小时"), ("forever", "持续常亮")], id: \.0) { code, title in
                        let on = actions.keepAwakeMode == code
                        Button {
                            actions.setKeepAwake(mode: code)
                        } label: {
                            Text(title)
                                .font(.system(size: 11, weight: on ? .semibold : .medium))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(
                                            on
                                            ? (code == "off"
                                               ? (isDark ? Color.white.opacity(0.16) : Color.white)
                                               : Color.orange.opacity(0.24))
                                            : subCardBg
                                        )
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(
                                            on
                                            ? (code == "off" ? cardStroke : Color.orange.opacity(0.45))
                                            : Color.clear,
                                            lineWidth: 0.7
                                        )
                                )
                                .foregroundColor(on ? (code == "off" ? .primary : .orange) : .secondary)
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
            }

            // macOS 控制中心风格开关 3x2 网格
            sectionCard(title: "系统常用开关", icon: "switch.2") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                    controlCenterTile(icon: actions.desktopHidden ? "eye.slash.fill" : "macwindow", title: actions.desktopHidden ? "已藏桌面" : "隐藏桌面", active: actions.desktopHidden, tint: Color(red: 0.34, green: 0.66, blue: 1.0)) {
                        actions.toggleDesktopIcons()
                    }
                    controlCenterTile(icon: "doc.badge.gearshape.fill", title: actions.showHiddenFiles ? "隐藏文件开" : "隐藏文件", active: actions.showHiddenFiles, tint: Color(red: 0.56, green: 0.52, blue: 1.0)) {
                        actions.toggleHiddenFiles()
                    }
                    controlCenterTile(icon: actions.isDarkAppearance ? "moon.fill" : "sun.max.fill", title: actions.isDarkAppearance ? "深色外观" : "浅色外观", active: actions.isDarkAppearance, tint: Color(red: 0.44, green: 0.56, blue: 1.0)) {
                        actions.toggleAppearance()
                    }
                    controlCenterTile(icon: actions.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: actions.isMuted ? "已静音" : "系统静音", active: actions.isMuted, tint: Color(red: 0.96, green: 0.42, blue: 0.42)) {
                        actions.toggleMute()
                    }
                    controlCenterTile(icon: "lock.display", title: "立即息屏", active: false, tint: Color(red: 0.34, green: 0.66, blue: 1.0)) {
                        onClosePopover()
                        actions.sleepDisplay()
                    }
                    controlCenterTile(icon: "sparkles.rectangle.stack.fill", title: "清Vault缓存", active: false, tint: Color(red: 0.18, green: 0.82, blue: 0.74)) {
                        vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                    }
                }
            }

            if !actions.pickedColors.isEmpty {
                sectionCard(title: "最近取色记录", icon: "paintpalette.fill") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(actions.pickedColors, id: \.self) { hex in
                                Button {
                                    clipboard.copyPlain(hex)
                                    actions.showToast("已复制色值 \(hex)")
                                } label: {
                                    HStack(spacing: 5) {
                                        Circle()
                                            .fill(Color(hexString: hex))
                                            .frame(width: 11, height: 11)
                                            .overlay(Circle().stroke(Color.white.opacity(0.35), lineWidth: 0.8))
                                        Text(hex)
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4.5)
                                    .background(subCardBg, in: Capsule())
                                    .overlay(Capsule().stroke(cardStroke, lineWidth: 0.5))
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: 全部应用程序（单击即启动 · 右键可编辑别名/分组/置顶/隐藏）
    private var appsTab: some View {
        let filteredApps = appLauncher.sortedFilteredApps(query: ui.appQuery, filter: ui.appFilter)
        let filterItems = ["全部", "置顶"] + AppLauncherManager.categories

        return VStack(spacing: 10) {
            // 顶部搜索与切换栏
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                    TextField("搜索本机全部应用（共 \(appLauncher.apps.count) 个）…", text: $ui.appQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !ui.appQuery.isEmpty {
                        Button { ui.appQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(cardStroke, lineWidth: 0.6))

                Button {
                    withAnimation(.easeOut(duration: 0.15)) { ui.appGridMode.toggle() }
                } label: {
                    Image(systemName: ui.appGridMode ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .background(cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(cardStroke, lineWidth: 0.6))
                }
                .buttonStyle(TactilePressStyle())
                .help(ui.appGridMode ? "切换列表视图" : "切换图标网格")

                Button {
                    appLauncher.scanAllApps()
                    actions.showToast("已重新扫描本机应用程序")
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .background(cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(cardStroke, lineWidth: 0.6))
                }
                .buttonStyle(TactilePressStyle())
                .help("刷新应用列表")
            }

            // 分组筛选胶囊条
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(filterItems, id: \.self) { f in
                        let active = ui.appFilter == f
                        Button {
                            ui.appFilter = f
                        } label: {
                            Text(f)
                                .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(
                                    Capsule()
                                        .fill(active ? (isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.85)) : subCardBg)
                                )
                                .foregroundColor(active ? (isDark ? .white : .white) : .secondary)
                        }
                        .buttonStyle(TactilePressStyle())
                    }

                    if appLauncher.hiddenCount > 0 {
                        Button {
                            appLauncher.restoreAllHidden()
                            actions.showToast("已恢复全部隐藏应用")
                        } label: {
                            Text("恢复隐藏(\(appLauncher.hiddenCount))")
                                .font(.system(size: 10, weight: .medium))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4.5)
                                .background(Color.orange.opacity(0.16), in: Capsule())
                                .foregroundColor(.orange)
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
            }

            // 右键「编辑别名与分组」弹出内联编辑卡片
            if let editing = ui.editingApp {
                sectionCard(title: "编辑应用：\(editing.localizedName)", icon: "pencil.circle.fill", trailing: {
                    Button {
                        withAnimation(.easeOut(duration: 0.15)) { ui.editingApp = nil }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(.plain)
                }) {
                    VStack(spacing: 8) {
                        HStack(spacing: 9) {
                            Image(nsImage: appLauncher.icon(for: editing.path))
                                .resizable()
                                .interpolation(.high)
                                .frame(width: 34, height: 34)
                            VStack(alignment: .leading, spacing: 4) {
                                TextField("自定义显示名称 / 别名", text: $ui.editAppAlias)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11.5))
                                TextField("备注说明（可选，支持搜索）", text: $ui.editAppNote)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11))
                            }
                        }

                        // 分组选择胶囊
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(["无分组"] + AppLauncherManager.categories, id: \.self) { cat in
                                    let val = cat == "无分组" ? "" : cat
                                    let selected = ui.editAppCategory == val
                                    Button {
                                        ui.editAppCategory = val
                                    } label: {
                                        Text(cat)
                                            .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(selected ? Color.blue.opacity(0.22) : subCardBg, in: Capsule())
                                            .foregroundColor(selected ? Color(red: 0.42, green: 0.72, blue: 1.0) : .secondary)
                                    }
                                    .buttonStyle(TactilePressStyle())
                                }
                            }
                        }

                        HStack(spacing: 8) {
                            Toggle("置顶显示", isOn: $ui.editAppPinned)
                                .toggleStyle(.checkbox)
                                .font(.system(size: 11))
                            Spacer()
                            Button("恢复默认") {
                                appLauncher.resetMeta(for: editing.path)
                                ui.editingApp = nil
                                actions.showToast("已恢复应用默认信息")
                            }
                            .controlSize(.small)
                            Button("保存") {
                                let finalAlias = ui.editAppAlias.trimmingCharacters(in: .whitespacesAndNewlines) == editing.localizedName ? "" : ui.editAppAlias
                                appLauncher.updateMeta(
                                    for: editing.path,
                                    alias: finalAlias,
                                    category: ui.editAppCategory,
                                    note: ui.editAppNote,
                                    pinned: ui.editAppPinned
                                )
                                ui.editingApp = nil
                                actions.showToast("已保存应用编辑")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                }
            }

            // 应用列表主体（单击直接启动 · 右键编辑）
            sectionCard(title: "单击打开 · 右键编辑（\(filteredApps.count)）", icon: "app.dashed") {
                if appLauncher.isScanning && filteredApps.isEmpty {
                    HStack(spacing: 8) {
                        ProgressView().scaleEffect(0.7)
                        Text("正在扫描本机全部应用程序…")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else if filteredApps.isEmpty {
                    Text("没有匹配的应用，试试清空搜索或切换分组")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                } else if ui.appGridMode {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 8) {
                        ForEach(filteredApps) { app in
                            let m = appLauncher.meta(for: app)
                            Button {
                                appLauncher.launch(app)
                                onClosePopover()
                            } label: {
                                VStack(spacing: 5) {
                                    ZStack(alignment: .topTrailing) {
                                        Image(nsImage: appLauncher.icon(for: app.path))
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 36, height: 36)
                                        if m.pinned {
                                            Image(systemName: "pin.fill")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundColor(.orange)
                                                .padding(3)
                                                .background(Circle().fill(isDark ? Color.black.opacity(0.75) : Color.white.opacity(0.92)))
                                                .offset(x: 4, y: -3)
                                        }
                                    }
                                    Text(appLauncher.displayName(for: app))
                                        .font(.system(size: 10.5, weight: .medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                        .truncationMode(.tail)
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 8)
                                .padding(.horizontal, 4)
                                .background(subCardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(m.pinned ? Color.orange.opacity(0.32) : cardStroke.opacity(0.55), lineWidth: 0.6)
                                )
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("\(appLauncher.displayName(for: app))\(m.note.isEmpty ? "" : " · \(m.note)")\n左键单击打开 · 右键可编辑")
                            .contextMenu { appContextMenu(for: app, meta: m) }
                        }
                    }
                } else {
                    VStack(spacing: 5) {
                        ForEach(filteredApps) { app in
                            let m = appLauncher.meta(for: app)
                            Button {
                                appLauncher.launch(app)
                                onClosePopover()
                            } label: {
                                HStack(spacing: 9) {
                                    Image(nsImage: appLauncher.icon(for: app.path))
                                        .resizable()
                                        .interpolation(.high)
                                        .frame(width: 24, height: 24)
                                    VStack(alignment: .leading, spacing: 1) {
                                        HStack(spacing: 4) {
                                            Text(appLauncher.displayName(for: app))
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .lineLimit(1)
                                            if m.pinned {
                                                Image(systemName: "pin.fill")
                                                    .font(.system(size: 8.5))
                                                    .foregroundColor(.orange)
                                            }
                                            if !m.category.isEmpty {
                                                Text(m.category)
                                                    .font(.system(size: 9.5, weight: .medium))
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 1.5)
                                                    .background(Color.blue.opacity(0.15), in: Capsule())
                                                    .foregroundColor(Color(red: 0.42, green: 0.72, blue: 1.0))
                                            }
                                        }
                                        Text(m.note.isEmpty ? app.path : m.note)
                                            .font(.system(size: 9.5))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right")
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary.opacity(0.65))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(TactilePressStyle())
                            .contextMenu { appContextMenu(for: app, meta: m) }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func appContextMenu(for app: InstalledAppItem, meta: AppCustomMeta) -> some View {
        Button {
            appLauncher.launch(app)
            onClosePopover()
        } label: {
            Label("打开应用", systemImage: "play.fill")
        }

        Button {
            appLauncher.togglePin(app)
            actions.showToast(meta.pinned ? "已取消置顶" : "已置顶：\(appLauncher.displayName(for: app))")
        } label: {
            Label(meta.pinned ? "取消置顶" : "置顶到最前", systemImage: meta.pinned ? "pin.slash" : "pin.fill")
        }

        Button {
            withAnimation(.easeOut(duration: 0.16)) {
                ui.beginEditingApp(app, meta: meta)
            }
        } label: {
            Label("编辑名称 / 分组 / 备注…", systemImage: "pencil")
        }

        Divider()

        Button {
            appLauncher.revealInFinder(app)
            onClosePopover()
        } label: {
            Label("在访达中显示", systemImage: "folder")
        }

        Button {
            clipboard.copyPlain(app.path)
            actions.showToast("已复制应用路径")
        } label: {
            Label("复制应用路径", systemImage: "doc.on.doc")
        }

        Divider()

        Button(role: .destructive) {
            appLauncher.hideApp(app)
            actions.showToast("已隐藏：\(appLauncher.displayName(for: app))")
        } label: {
            Label("从列表中隐藏", systemImage: "eye.slash")
        }
    }

    // MARK: - Tab 3: Clipboard & Snippets
    private var clipboardTab: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                    TextField("搜索剪贴板历史…", text: $ui.clipQuery)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                    if !ui.clipQuery.isEmpty {
                        Button { ui.clipQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(cardStroke, lineWidth: 0.6))

                Button {
                    clipboard.clearUnpinned()
                    actions.showToast("已清空未置顶记录")
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .background(cardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(cardStroke, lineWidth: 0.6))
                }
                .buttonStyle(TactilePressStyle())
                .help("清空未置顶剪贴板记录")
            }

            // 常用片段
            sectionCard(title: "常用片段（点一下即复制）", icon: "bolt.fill", trailing: {
                Button {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showSnippetEditor.toggle() }
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: ui.showSnippetEditor ? "minus.circle.fill" : "plus.circle.fill")
                            .font(.system(size: 11.5))
                        Text(ui.showSnippetEditor ? "收起" : "新增")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .foregroundColor(.secondary)
                }
                .buttonStyle(TactilePressStyle())
            }) {
                if ui.showSnippetEditor {
                    VStack(spacing: 7) {
                        TextField("标题（如：测试服务器 SSH）", text: $ui.newSnippetTitle)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5))
                        TextField("内容（点击一键复制）", text: $ui.newSnippetBody)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5))
                        HStack {
                            Spacer()
                            Button("保存片段") {
                                clipboard.addSnippet(title: ui.newSnippetTitle, body: ui.newSnippetBody)
                                ui.newSnippetTitle = ""
                                ui.newSnippetBody = ""
                                ui.showSnippetEditor = false
                                actions.showToast("已添加常用片段")
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                    }
                    .padding(.bottom, 6)
                }

                VStack(spacing: 5) {
                    ForEach(clipboard.snippets) { sn in
                        HStack(spacing: 8) {
                            Button {
                                clipboard.copyPlain(sn.body)
                                actions.showToast("已复制：\(sn.title)")
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(sn.title)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Text(sn.body)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(TactilePressStyle())

                            Button {
                                clipboard.removeSnippet(sn.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundColor(.secondary.opacity(0.65))
                                    .padding(4)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            // 剪贴板历史列表
            let filtered = clipboard.history.filter { item in
                ui.clipQuery.isEmpty || item.content.localizedCaseInsensitiveContains(ui.clipQuery)
            }
            sectionCard(title: "最近复制（\(filtered.count)）", icon: "clock.arrow.circlepath") {
                if filtered.isEmpty {
                    Text("复制任意文字、链接或文件后将自动记录")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                } else {
                    VStack(spacing: 5) {
                        ForEach(filtered.prefix(30)) { item in
                            HStack(spacing: 8) {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill((item.pinned ? Color.orange : Color.blue).opacity(0.14))
                                    Image(systemName: item.kind == "url" ? "link" : (item.kind == "file" ? "doc.fill" : "text.alignleft"))
                                        .font(.system(size: 10))
                                        .foregroundColor(item.pinned ? .orange : Color(red: 0.44, green: 0.72, blue: 1.0))
                                }
                                .frame(width: 22, height: 22)

                                Button {
                                    clipboard.copyPlain(item.content)
                                    actions.showToast("已纯文本复制到剪贴板")
                                } label: {
                                    Text(item.content.replacingOccurrences(of: "\n", with: " "))
                                        .font(.system(size: 11.5))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(TactilePressStyle())

                                Button {
                                    clipboard.togglePin(item.id)
                                } label: {
                                    Image(systemName: item.pinned ? "pin.fill" : "pin")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(item.pinned ? .orange : .secondary.opacity(0.55))
                                        .padding(3)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    clipboard.removeItem(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9.5))
                                        .foregroundColor(.secondary.opacity(0.5))
                                        .padding(3)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6.5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(item.pinned ? Color.orange.opacity(0.08) : subCardBg)
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(item.pinned ? Color.orange.opacity(0.24) : Color.clear, lineWidth: 0.6)
                            )
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Vault Integration & Dropzone
    private var vaultTab: some View {
        VStack(spacing: 11) {
            VStack(spacing: 7) {
                ZStack {
                    Circle()
                        .fill((ui.isDropTargeted ? Color.blue : Color.indigo).opacity(0.16))
                        .frame(width: 40, height: 40)
                    Image(systemName: ui.isDropTargeted ? "tray.and.arrow.down.fill" : "square.and.arrow.down.on.square.fill")
                        .font(.system(size: 18))
                        .foregroundColor(ui.isDropTargeted ? .blue : Color(red: 0.52, green: 0.62, blue: 1.0))
                }
                Text(ui.isDropTargeted ? "松开手立即存入 Vault 文件库" : "拖放文件到此处，或直接拖到顶部菜单栏 V 图标")
                    .font(.system(size: 11.5, weight: .semibold))
                HStack(spacing: 6) {
                    Circle()
                        .fill(vault.isVaultOnline ? Color(red: 0.22, green: 0.85, blue: 0.56) : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(vault.isVaultOnline ? "Vault 在线 · \(vault.activeCount) 个资产 (\(vault.totalSizeText))" : "离线索引 · \(vault.activeCount) 个资产 (\(vault.totalSizeText))")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(ui.isDropTargeted ? Color.blue.opacity(0.16) : (isDark ? Color.white.opacity(0.05) : Color.white.opacity(0.85)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(ui.isDropTargeted ? Color.blue : cardStroke, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )
            .onDrop(of: [.fileURL], isTargeted: $ui.isDropTargeted) { providers in
                handleDroppedProviders(providers)
                return true
            }

            if !vault.starredApps.isEmpty {
                sectionCard(title: "常用应用程序（一键启动）", icon: "square.grid.2x2.fill") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                        ForEach(vault.starredApps) { app in
                            Button {
                                vault.openItem(app)
                                onClosePopover()
                            } label: {
                                HStack(spacing: 8) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                                            .fill(Color.indigo.opacity(0.18))
                                        Image(systemName: "app.fill")
                                            .font(.system(size: 11.5))
                                            .foregroundColor(Color(red: 0.56, green: 0.62, blue: 1.0))
                                    }
                                    .frame(width: 24, height: 24)
                                    Text(app.name.replacingOccurrences(of: ".app", with: ""))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    if app.starred {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 9))
                                            .foregroundColor(.orange)
                                    }
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 7)
                                .background(subCardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(cardStroke.opacity(0.7), lineWidth: 0.5))
                            }
                            .buttonStyle(TactilePressStyle())
                        }
                    }
                }
            }

            if !vault.starredFiles.isEmpty {
                sectionCard(title: "Vault 收藏文件", icon: "star.fill") {
                    VStack(spacing: 5) {
                        ForEach(vault.starredFiles) { item in
                            vaultFileRow(item)
                        }
                    }
                }
            }

            sectionCard(title: "最近更新资产", icon: "clock.fill") {
                if vault.recentFiles.isEmpty {
                    Text("尚未索引到 Vault 文件")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                } else {
                    VStack(spacing: 5) {
                        ForEach(vault.recentFiles) { item in
                            vaultFileRow(item)
                        }
                    }
                }
            }
        }
    }

    private func vaultFileRow(_ item: VaultQuickItem) -> some View {
        Button {
            vault.openItem(item)
            onClosePopover()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: item.starred ? "star.fill" : "doc.text.fill")
                    .font(.system(size: 11))
                    .foregroundColor(item.starred ? .orange : .secondary)
                    .frame(width: 16)
                Text(item.name)
                    .font(.system(size: 11.5, weight: .medium))
                    .lineLimit(1)
                Spacer()
                Text(SystemMonitor.formatBytes(item.size))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(TactilePressStyle())
    }

    // MARK: - Tab 4: Processes & Cleanup
    private var processesTab: some View {
        VStack(spacing: 11) {
            HStack(spacing: 8) {
                actionTile(icon: "trash.fill", title: "清空废纸篓", sub: "当前 \(monitor.trashSizeText)", tint: Color(red: 1.0, green: 0.62, blue: 0.26)) {
                    monitor.emptyTrash { msg in actions.showToast(msg) }
                }
                actionTile(icon: "sparkles", title: "清 Vault 缓存", sub: "清理缩略图预览", tint: Color(red: 0.34, green: 0.66, blue: 1.0)) {
                    vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                }
            }

            sectionCard(title: "高占用进程（Top 10）", icon: "list.bullet.rectangle.fill", trailing: {
                Button {
                    monitor.refreshTopProcesses()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(TactilePressStyle())
            }) {
                VStack(spacing: 5) {
                    ForEach(monitor.topProcesses) { proc in
                        HStack(spacing: 9) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(proc.name)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .lineLimit(1)
                                Text("PID \(proc.pid) · CPU \(String(format: "%.1f%%", proc.cpu))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.0f MB", proc.memMB))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background((proc.memMB > 500 ? Color.orange : Color.primary).opacity(0.1), in: Capsule())
                                .foregroundColor(proc.memMB > 500 ? .orange : .primary)

                            Button {
                                monitor.killProcess(pid: proc.pid)
                                actions.showToast("已发送退出信号：\(proc.name)")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(.red.opacity(0.76))
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("结束进程 \(proc.name)")
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }
        }
    }

    // MARK: - Tab 5: Network, Ports & Dev Toolbox
    private var toolsTab: some View {
        VStack(spacing: 11) {
            sectionCard(title: "网络与代理状态", icon: "wifi") {
                HStack(spacing: 8) {
                    Button {
                        clipboard.copyPlain(actions.localIP)
                        actions.showToast("已复制局域网 IP：\(actions.localIP)")
                    } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("局域网 IP · 点击复制")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                            Text(actions.localIP)
                                .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(9)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                    .buttonStyle(TactilePressStyle())

                    VStack(alignment: .leading, spacing: 3) {
                        Text("系统代理")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                        Text(actions.proxyStatus)
                            .font(.system(size: 12.5, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(9)
                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                }
            }

            sectionCard(title: "本机监听端口（\(actions.listeningPorts.count)）", icon: "antenna.radiowaves.left.and.right", trailing: {
                Button {
                    actions.refreshListeningPorts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(TactilePressStyle())
            }) {
                if actions.listeningPorts.isEmpty {
                    Text("未检测到活跃 TCP 监听端口")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                } else {
                    VStack(spacing: 5) {
                        ForEach(actions.listeningPorts.prefix(12)) { p in
                            HStack(spacing: 8) {
                                Text(":\(p.port)")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.38, green: 0.7, blue: 1.0))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Color.blue.opacity(0.14), in: Capsule())
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.process)
                                        .font(.system(size: 11.5, weight: .semibold))
                                        .lineLimit(1)
                                    Text("PID \(p.pid) · \(p.address)")
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    let url = "http://127.0.0.1:\(p.port)"
                                    clipboard.copyPlain(url)
                                    actions.showToast("已复制 \(url)")
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary)
                                        .padding(4)
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("复制地址")

                                Button {
                                    actions.killPort(pid: p.pid)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13.5))
                                        .foregroundColor(.red.opacity(0.78))
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("释放端口 :\(p.port)")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        }
                    }
                }
            }

            sectionCard(title: "手机扫码快传 · 二维码 & 实用工具", icon: "qrcode") {
                VStack(spacing: 8) {
                    HStack(spacing: 6) {
                        TextField("输入任意链接或文字，手机扫码即传…", text: $ui.qrInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11))
                        Button("粘贴") {
                            let clip = NSPasteboard.general.string(forType: .string) ?? ""
                            if !clip.isEmpty {
                                ui.qrInput = String(clip.prefix(320))
                                actions.showToast("已读取剪贴板生成二维码")
                            } else {
                                actions.showToast("剪贴板暂无文本")
                            }
                        }
                        .controlSize(.small)
                    }

                    if let qrImg = actions.makeQRCodeImage(from: ui.qrInput) {
                        HStack(spacing: 12) {
                            Image(nsImage: qrImg)
                                .interpolation(.none)
                                .resizable()
                                .frame(width: 92, height: 92)
                                .padding(7)
                                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .shadow(color: .black.opacity(0.18), radius: 6, y: 2)

                            VStack(alignment: .leading, spacing: 6) {
                                Text("手机相机 / 微信扫码")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(ui.qrInput)
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                                HStack(spacing: 6) {
                                    Button("复制二维码") {
                                        actions.copyImageToPasteboard(qrImg)
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                    Button("清空") {
                                        ui.qrInput = ""
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(8)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }

                    Rectangle().fill(hairline).frame(height: 0.5)

                    HStack(spacing: 6) {
                        Text(ui.generatedPassword)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        Button {
                            ui.generatedPassword = actions.generateStrongPassword()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button("复制") {
                            clipboard.copyPlain(ui.generatedPassword)
                            actions.showToast("已复制强密码")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }

                    HStack(spacing: 8) {
                        Button {
                            actions.formatClipboardJSON(clipboard: clipboard)
                        } label: {
                            Label("美化剪贴板 JSON", systemImage: "curlybraces")
                                .font(.system(size: 11, weight: .medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)

                        Button {
                            let uuid = UUID().uuidString.lowercased()
                            clipboard.copyPlain(uuid)
                            actions.showToast("已复制 UUID")
                        } label: {
                            Label("生成 UUID", systemImage: "number")
                                .font(.system(size: 11, weight: .medium))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }
            }
        }
    }

    // MARK: - Footer Bar
    private var footerBar: some View {
        HStack(spacing: 10) {
            Button {
                actions.toggleLaunchAtLogin()
            } label: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(actions.launchAtLogin ? Color(red: 0.22, green: 0.85, blue: 0.56) : Color.secondary.opacity(0.4))
                        .frame(width: 6.5, height: 6.5)
                    Text("开机自启")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(actions.launchAtLogin ? .primary : .secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(subCardBg, in: Capsule())
            }
            .buttonStyle(TactilePressStyle())

            Spacer()

            Menu {
                ForEach(StatusDisplayMode.allCases, id: \.self) { m in
                    Button {
                        ui.statusMode = m
                        UserDefaults.standard.set(m.rawValue, forKey: "VaultBarStatusMode")
                        onStatusModeChanged(m)
                    } label: {
                        HStack {
                            Text(m.label)
                            if ui.statusMode == m { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "menubar.rectangle")
                        .font(.system(size: 10.5))
                    Text("顶栏: \(ui.statusMode.label)")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .foregroundColor(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(subCardBg, in: Capsule())
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                onQuit()
            } label: {
                Text("退出")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
            }
            .buttonStyle(TactilePressStyle())
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    // MARK: - Flagship Glass Components
    private func metricCard(icon: String, title: String, value: String, sub: String, progress: Double, gradient: [Color], tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(0.16))
                    Image(systemName: icon)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(tint)
                }
                .frame(width: 20, height: 20)
                Text(title)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                Spacer()
            }
            Text(value)
                .font(.system(size: 18, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07))
                    Capsule()
                        .fill(LinearGradient(colors: gradient, startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(5, geo.size.width * min(1, max(0, progress))))
                }
            }
            .frame(height: 4)
            Text(sub)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .monospacedDigit()
                .lineLimit(1)
        }
        .padding(11)
        .background(cardBg, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(cardStroke, lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(isDark ? 0.2 : 0.045), radius: 6, y: 2)
    }

    private func sectionCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        sectionCard(title: title, icon: icon, trailing: { EmptyView() }, content: content)
    }

    private func sectionCard<Trailing: View, Content: View>(
        title: String,
        icon: String,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(.secondary)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                trailing()
            }
            content()
        }
        .padding(11)
        .background(cardBg, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .stroke(cardStroke, lineWidth: 0.7)
        )
        .shadow(color: .black.opacity(isDark ? 0.18 : 0.04), radius: 6, y: 2)
    }

    private func actionTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(0.26), tint.opacity(0.12)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(tint.opacity(0.32), lineWidth: 0.6)
                        )
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(tint)
                }
                .frame(width: 30, height: 30)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(subCardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(cardStroke.opacity(0.75), lineWidth: 0.5)
            )
        }
        .buttonStyle(TactilePressStyle())
    }

    private func controlCenterTile(icon: String, title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack {
                    Circle()
                        .fill(active ? tint : (isDark ? Color.white.opacity(0.1) : Color.black.opacity(0.07)))
                        .shadow(color: active ? tint.opacity(0.38) : .clear, radius: 6, y: 2)
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(active ? .white : .secondary)
                }
                .frame(width: 28, height: 28)

                Text(title)
                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(active ? tint.opacity(isDark ? 0.16 : 0.1) : subCardBg)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(active ? tint.opacity(0.38) : cardStroke.opacity(0.7), lineWidth: 0.6)
            )
        }
        .buttonStyle(TactilePressStyle())
    }

    private func handleDroppedProviders(_ providers: [NSItemProvider]) {
        let group = DispatchGroup()
        var urls: [URL] = []
        let lock = NSLock()
        for provider in providers {
            if provider.canLoadObject(ofClass: URL.self) {
                group.enter()
                _ = provider.loadObject(ofClass: URL.self) { url, _ in
                    defer { group.leave() }
                    if let url = url {
                        lock.lock(); urls.append(url); lock.unlock()
                    }
                }
            }
        }
        group.notify(queue: .main) {
            guard !urls.isEmpty else { return }
            vault.importFiles(urls) { msg in actions.showToast(msg) }
        }
    }
}

private extension Color {
    init(hexString: String) {
        let hex = hexString.replacingOccurrences(of: "#", with: "")
        var val: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&val)
        let r = Double((val >> 16) & 0xFF) / 255.0
        let g = Double((val >> 8) & 0xFF) / 255.0
        let b = Double(val & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}
