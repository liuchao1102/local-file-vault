import SwiftUI
import AppKit

enum BarTab: String, CaseIterable, Identifiable {
    case overview = "总览"
    case apps = "应用"
    case cleaner = "清理"
    case clipboard = "剪贴"
    case vault = "Vault"
    case processes = "进程"
    case tools = "工具"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .overview:  return "square.grid.2x2.fill"
        case .apps:      return "square.stack.3d.up.fill"
        case .cleaner:   return "sparkles"
        case .clipboard: return "doc.on.clipboard.fill"
        case .vault:     return "archivebox.fill"
        case .processes: return "waveform.path.ecg"
        case .tools:     return "slider.horizontal.3"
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
            .scaleEffect(configuration.isPressed ? 0.962 : 1.0)
            .brightness(configuration.isPressed ? 0.04 : 0)
            .animation(.spring(response: 0.22, dampingFraction: 0.74), value: configuration.isPressed)
    }
}

struct VisualEffectBackdrop: NSViewRepresentable {
    var isDark: Bool
    var cornerRadius: CGFloat = 0

    final class Coordinator {
        var lastIsDark: Bool?
        var lastCornerRadius: CGFloat?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.state = .active
        v.material = isDark ? .hudWindow : .popover
        v.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        applyCornerMask(to: v)
        context.coordinator.lastIsDark = isDark
        context.coordinator.lastCornerRadius = cornerRadius
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        let darkChanged = (context.coordinator.lastIsDark != isDark)
        let radiusChanged = (context.coordinator.lastCornerRadius != cornerRadius)
        if darkChanged {
            nsView.material = isDark ? .hudWindow : .popover
            nsView.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
            context.coordinator.lastIsDark = isDark
        }
        if radiusChanged {
            applyCornerMask(to: nsView)
            context.coordinator.lastCornerRadius = cornerRadius
        }
    }

    private static var maskCache: [Int: NSImage] = [:]

    private static func roundedMaskImage(cornerRadius r: CGFloat) -> NSImage {
        let key = Int(round(r * 2))
        if let cached = maskCache[key] { return cached }
        let edge = max(4, ceil(r * 2 + 2))
        let img = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: r, yRadius: r).fill()
            return true
        }
        img.capInsets = NSEdgeInsets(top: r, left: r, bottom: r, right: r)
        img.resizingMode = .stretch
        maskCache[key] = img
        return img
    }

    private func applyCornerMask(to v: NSVisualEffectView) {
        v.wantsLayer = true
        if cornerRadius > 0 {
            v.maskImage = Self.roundedMaskImage(cornerRadius: cornerRadius)
            v.layer?.cornerRadius = cornerRadius
            v.layer?.masksToBounds = true
        } else {
            v.maskImage = nil
            v.layer?.cornerRadius = 0
            v.layer?.masksToBounds = false
        }
    }
}

// 原生 AppKit 拖放接收视图（100% 可靠接收 Finder / 桌面文件、文件夹与 .app，并支持首击穿透/原生点击拖拽）
final class NativeFileDropNSView: NSView {
    var onTargetedChange: ((Bool) -> Void)?
    var onDropFiles: (([URL]) -> Void)?
    var onNativeDragChanged: (() -> Void)?
    var onNativeDragEnded: (() -> Void)?

    private var trackingLeftClick: Bool = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    override func mouseDown(with event: NSEvent) {
        if onNativeDragChanged != nil || onNativeDragEnded != nil {
            trackingLeftClick = true
            onNativeDragChanged?()
            return
        }
        super.mouseDown(with: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if trackingLeftClick {
            onNativeDragChanged?()
            return
        }
        super.mouseDragged(with: event)
    }

    override func mouseUp(with event: NSEvent) {
        if trackingLeftClick {
            trackingLeftClick = false
            onNativeDragEnded?()
            return
        }
        super.mouseUp(with: event)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        DispatchQueue.main.async { self.onTargetedChange?(true) }
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        return .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        DispatchQueue.main.async { self.onTargetedChange?(false) }
    }

    override func draggingEnded(_ sender: NSDraggingInfo) {
        DispatchQueue.main.async { self.onTargetedChange?(false) }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        DispatchQueue.main.async { self.onTargetedChange?(false) }
        guard let urls = sender.draggingPasteboard.readObjects(
            forClasses: [NSURL.self],
            options: [.urlReadingFileURLsOnly: true]
        ) as? [URL], !urls.isEmpty else {
            return false
        }
        let cleanURLs = urls.map { $0.standardizedFileURL }
        DispatchQueue.main.async {
            self.onDropFiles?(cleanURLs)
        }
        return true
    }
}

struct NativeFileDropOverlay: NSViewRepresentable {
    @Binding var isTargeted: Bool
    var onNativeDragChanged: (() -> Void)? = nil
    var onNativeDragEnded: (() -> Void)? = nil
    var onDropFiles: ([URL]) -> Void

    func makeNSView(context: Context) -> NativeFileDropNSView {
        let v = NativeFileDropNSView()
        v.onTargetedChange = { targeted in
            if self.isTargeted != targeted {
                self.isTargeted = targeted
            }
        }
        v.onNativeDragChanged = onNativeDragChanged
        v.onNativeDragEnded = onNativeDragEnded
        v.onDropFiles = onDropFiles
        return v
    }

    func updateNSView(_ nsView: NativeFileDropNSView, context: Context) {
        nsView.onTargetedChange = { targeted in
            if self.isTargeted != targeted {
                self.isTargeted = targeted
            }
        }
        nsView.onNativeDragChanged = onNativeDragChanged
        nsView.onNativeDragEnded = onNativeDragEnded
        nsView.onDropFiles = onDropFiles
    }
}

/// 局域网在线用户卡片（v5 烟熏曜石 / 陶瓷微光风格）：支持点击「发文件」或直接把任意格式文件拖拽到此卡片发起高速直传（≤2GB）
struct LANPeerDropCard: View {
    let peer: LANPeer
    let isDark: Bool
    @Binding var dragTargetPeerId: String?
    var onPickFiles: () -> Void
    var onDropFiles: ([URL]) -> Void

    private var isDropTargeted: Bool {
        dragTargetPeerId == peer.id
    }

    var body: some View {
        let targetBinding = Binding<Bool>(
            get: { dragTargetPeerId == peer.id },
            set: { hit in
                if hit {
                    dragTargetPeerId = peer.id
                } else if dragTargetPeerId == peer.id {
                    dragTargetPeerId = nil
                }
            }
        )
        let accent = peer.isWebPeer ? Color(red: 0.24, green: 0.64, blue: 1.0) : Color(red: 0.22, green: 0.84, blue: 0.58)
        let ctaFg: Color = isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white
        let ctaFill: LinearGradient = isDark
            ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.21), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)

        ZStack {
            NativeFileDropOverlay(isTargeted: targetBinding, onDropFiles: onDropFiles)

            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(isDropTargeted ? accent.opacity(0.28) : accent.opacity(isDark ? 0.16 : 0.12))
                        .overlay(Circle().stroke(accent.opacity(isDropTargeted ? 0.65 : 0.28), lineWidth: 0.6))
                    Image(systemName: isDropTargeted ? "tray.and.arrow.down.fill" : (peer.isWebPeer ? "globe" : "laptopcomputer"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(accent)
                }
                .frame(width: 30, height: 30)
                .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 2.5) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(red: 0.22, green: 0.86, blue: 0.56))
                            .frame(width: 5.5, height: 5.5)
                        Text(peer.name)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Text(peer.isWebPeer ? "\(peer.platformLabel)·网页端" : "\(peer.platformLabel)·客户端")
                            .font(.system(size: 8.5, weight: .semibold))
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(accent.opacity(isDark ? 0.18 : 0.12)))
                            .foregroundColor(accent)
                    }
                    Text(isDropTargeted ? "松开立即发送文件给「\(peer.name)」" : "\(peer.host):\(String(peer.port)) · 拖入或点击发文件")
                        .font(.system(size: 9.5, design: isDropTargeted ? .default : .monospaced))
                        .foregroundColor(isDropTargeted ? accent : .secondary)
                        .lineLimit(1)
                }
                .allowsHitTesting(false)

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8.5)
            .padding(.trailing, 76)
        }
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(isDropTargeted
                      ? accent.opacity(isDark ? 0.22 : 0.12)
                      : (isDark ? Color(red: 0.060, green: 0.066, blue: 0.086).opacity(0.90) : Color(red: 0.954, green: 0.960, blue: 0.974)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? accent.opacity(0.85) : (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.055)),
                    style: isDropTargeted ? StrokeStyle(lineWidth: 1.2, dash: [5, 3]) : StrokeStyle(lineWidth: 0.6)
                )
                .allowsHitTesting(false)
        )
        .overlay(alignment: .trailing) {
            Button(action: onPickFiles) {
                HStack(spacing: 3.5) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 8.8, weight: .bold))
                    Text("发文件")
                        .font(.system(size: 10.2, weight: .bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundColor(ctaFg)
                .background(Capsule().fill(ctaFill))
                .shadow(color: .black.opacity(isDark ? 0.22 : 0.12), radius: 4, y: 1.5)
            }
            .buttonStyle(TactilePressStyle())
            .padding(.trailing, 8)
            .help("选择任意格式文件发送给「\(peer.name)」（单文件 ≤ 2GB）")
        }
    }
}

struct VaultVMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY + rect.height * 0.22))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY - rect.height * 0.18))
        p.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.18, y: rect.minY + rect.height * 0.22))
        return p
    }
}

struct PendingConfirmAction {
    let title: String
    let message: String
    let confirmLabel: String
    let isDestructive: Bool
    let onConfirm: () -> Void
}

final class PopoverUIState: ObservableObject {
    @Published var selectedTab: BarTab = .overview
    let tabBarDragState = LiquidDropletTabBarState()
    @Published var wellnessMode: String = "pomodoro" // "pomodoro" | "timer" | "water"
    @Published var cleanerSubTab: String = "caches"  // "caches" | "large" | "tools"
    @Published var showLyricsDrawer: Bool = false
    @Published var showTranslatorModal: Bool = false
    @Published var showStickyNotesModal: Bool = false
    @Published var showKeepAwakeModal: Bool = false
    @Published var showDesktopWidgetsModal: Bool = false
    @Published var showWiFiModal: Bool = false
    @Published var showBluetoothModal: Bool = false
    @Published var showAirDropModal: Bool = false
    let appleFlyoutUI = AppleFlyoutUIState()
    @Published var keepAwakeCustomMinutes: String = "90"
    @Published var pendingConfirm: PendingConfirmAction? = nil
    @Published var clipQuery: String = ""
    @Published var showScratchpad: Bool = false
    @Published var showSnippetEditor: Bool = false
    @Published var newSnippetTitle: String = ""
    @Published var newSnippetBody: String = ""
    @Published var qrInput: String = ""
    @Published var lanSubTab: String = "peers" // "peers" | "mobile"
    @Published var lanSearchQuery: String = ""
    @Published var lanPeerTypeFilter: String = "all" // "all" | "client" | "web"
    @Published var lanEditingNickname: Bool = false
    @Published var lanNicknameDraft: String = ""
    @Published var lanMobileDropTargeted: Bool = false
    @Published var lanDragTargetPeerId: String? = nil
    @Published var generatedPassword: String = ""
    @Published var pwdLength: Int = 16
    @Published var pwdUseUpper: Bool = true
    @Published var pwdUseLower: Bool = true
    @Published var pwdUseDigits: Bool = true
    @Published var pwdUseSymbols: Bool = true
    @Published var isDropTargeted: Bool = false
    @Published var isUninstallDropTargeted: Bool = false
    @Published var isPopoverPinned: Bool = false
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

    // 实测像素高度（零硬编码猜测：总览页无论播放/待机、番茄钟/计时器/喝水提醒 100% 像素级精准贴合底部栏）
    @Published var topChromeHeight: CGFloat = 82
    @Published var bottomChromeHeight: CGFloat = 40
    @Published var overviewBodyHeight: CGFloat = 544

    func beginEditingApp(_ app: InstalledAppItem, meta: AppCustomMeta) {
        editingApp = app
        editAppAlias = meta.alias.isEmpty ? app.localizedName : meta.alias
        editAppCategory = meta.category
        editAppNote = meta.note
        editAppPinned = meta.pinned
    }
}

struct PopoverView: View {
    @Environment(\.colorScheme) var colorScheme
    @Namespace var glassMorphNS
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var cleaner: DiskCleanerManager
    @ObservedObject var uninstaller: AppUninstallerManager
    @ObservedObject var sysData: SystemDataAnalyzer
    @ObservedObject var music: MusicPlayerManager
    @ObservedObject var stickyNotes: StickyNotesManager
    @ObservedObject var lanShare: LANShareManager
    @ObservedObject var audioBT: AudioBluetoothManager
    @ObservedObject var updater: AppUpdaterManager
    @ObservedObject var vault: VaultBridge
    @ObservedObject var appLauncher: AppLauncherManager
    @ObservedObject var aiToken: AITokenUsageManager
    @ObservedObject var notch: DynamicNotchManager
    @ObservedObject var widgets: DesktopWidgetManager
    @ObservedObject var ui: PopoverUIState
    @ObservedObject var prefs: AppPreferencesManager = .shared

    var onClosePopover: () -> Void
    var onOpenPopover: () -> Void
    var onOpenSettings: (SettingsSection?) -> Void = { _ in }
    var onStatusModeChanged: (StatusDisplayMode) -> Void
    var onPreferredHeightChanged: (CGFloat) -> Void = { _ in }
    var onQuit: () -> Void

    var visibleTabs: [BarTab] {
        BarTab.allCases.filter { tab in
            switch tab {
            case .overview:  return true
            case .apps:      return prefs.showTabApps
            case .cleaner:   return prefs.showTabCleaner
            case .clipboard: return prefs.showTabClipboard
            case .vault:     return prefs.showTabVault
            case .processes: return prefs.showTabProcesses
            case .tools:     return prefs.showTabTools
            }
        }
    }

    /// 基于实测像素高度精确计算所需弹窗高度：各菜单页保持与当前总览一致的稳态高度，切换菜单零 setFrame 窗口重算、120fps 瞬时丝滑
    var preferredPopoverHeight: CGFloat {
        let exact = max(340, min(842, ceil(ui.topChromeHeight + ui.overviewBodyHeight + ui.bottomChromeHeight)))
        if ui.showStickyNotesModal || ui.showTranslatorModal || ui.showDesktopWidgetsModal || ui.showWiFiModal || ui.showBluetoothModal || ui.showAirDropModal {
            return max(672, min(780, exact))
        }
        guard ui.selectedTab == .overview else {
            return max(668, min(780, exact))
        }
        return exact
    }

    var isDark: Bool { actions.isDarkAppearance }

    // 深色模式：真正通透的 Apple 曜石磨砂玻璃底（极低不透明度，让背后壁纸/窗口自然透出柔光，杜绝发灰）
    var frostedBackdropOverlay: some View {
        ZStack {
            if isDark {
                // 极薄曜石底膜（0.18 透明度），让原生 NSVisualEffectView 实时背景磨砂通透显现，绝不发灰
                Color(red: 0.025, green: 0.032, blue: 0.055).opacity(0.18)
                // 顶部冷白玻璃折射柔光 + 底部深邃曜石压暗
                LinearGradient(
                    colors: [Color.white.opacity(0.095), Color.white.opacity(0.01), Color.black.opacity(0.24)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                // 右上与左下极柔和冰蓝/星紫光学漫反射，营造苹果级磨砂玻璃层次感
                RadialGradient(
                    colors: [Color(red: 0.42, green: 0.64, blue: 1.0).opacity(0.11), Color.clear],
                    center: UnitPoint(x: 0.88, y: 0.05),
                    startRadius: 8,
                    endRadius: 230
                )
                RadialGradient(
                    colors: [Color(red: 0.54, green: 0.44, blue: 1.0).opacity(0.08), Color.clear],
                    center: UnitPoint(x: 0.12, y: 0.95),
                    startRadius: 8,
                    endRadius: 210
                )
            } else {
                Color(red: 0.96, green: 0.97, blue: 0.99).opacity(0.52)
                LinearGradient(
                    colors: [Color.white.opacity(0.45), Color.white.opacity(0.12)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
    }

    // 卡片层：熏黑磨砂水晶玻璃（通透感 + 顶部高光倒影，彻底去除平淡灰块）
    var cardBg: LinearGradient {
        if isDark {
            return LinearGradient(
                colors: [
                    Color.white.opacity(0.105),
                    Color(red: 0.04, green: 0.048, blue: 0.075).opacity(0.32)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [Color.white.opacity(0.84), Color.white.opacity(0.68)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // 顶部锐利镜面高光玻璃描边（Liquid Glass 核心质感）
    var cardSpecularRim: LinearGradient {
        if isDark {
            return LinearGradient(
                colors: [Color.white.opacity(0.34), Color.white.opacity(0.10), Color.white.opacity(0.035)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [Color.white.opacity(0.95), Color.black.opacity(0.07)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    var tileSpecularRim: LinearGradient {
        if isDark {
            return LinearGradient(
                colors: [Color.white.opacity(0.18), Color.white.opacity(0.03)],
                startPoint: .top,
                endPoint: .bottom
            )
        } else {
            return LinearGradient(
                colors: [Color.white.opacity(0.85), Color.black.opacity(0.05)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }

    // 内部磁贴：v5 烟熏曜石 / 陶瓷微光内槽
    var subCardBg: Color {
        isDark ? Color.white.opacity(0.064) : Color(red: 0.946, green: 0.952, blue: 0.968)
    }

    var cardStroke: Color {
        isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.065)
    }

    var hairline: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)
    }

    // 动态主题主行动前景色 / 背景色（随 5 套整机 UI 皮肤实时切换）
    var primaryCtaFg: Color {
        prefs.uiTheme.primaryCtaForeground(isDark: isDark)
    }

    var primaryCtaFill: LinearGradient {
        prefs.uiTheme.primaryCtaGradient(isDark: isDark)
    }

    // 边缘羽化光学分割线（杜绝硬直灰线割裂液态玻璃连续感）
    var featheredHairline: some View {
        Rectangle()
            .fill(
                LinearGradient(
                    colors: [
                        Color.clear,
                        isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.08),
                        Color.clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .frame(height: 0.5)
            .padding(.horizontal, 16)
    }

    // 全局主题主色（烟熏曜石默认随歌曲封面取色，其余 4 套主题采用专属高级色盘）
    var activeThemeAccent: Color {
        if let fixed = prefs.uiTheme.fixedAccent { return fixed }
        return music.hasActiveTrack ? music.artworkAccent : Color(red: 0.24, green: 0.62, blue: 1.0)
    }

    @ViewBuilder
    var liquidPopoverBackdrop: some View {
        let aura = activeThemeAccent
        let r: CGFloat = prefs.uiTheme.cardCornerRadius + 2
        let op = prefs.panelOpacity
        ZStack {
            if prefs.uiTheme == .liquidGlass {
                NativeLiquidGlassBackdrop(
                    isDark: isDark,
                    cornerRadius: r,
                    clearStyle: true,
                    tintColor: isDark
                        ? NSColor(calibratedRed: 0.05, green: 0.065, blue: 0.095, alpha: 0.64 * op)
                        : NSColor(calibratedRed: 0.90, green: 0.925, blue: 0.96, alpha: 0.72 * op),
                    interactive: false
                )
            } else {
                VisualEffectBackdrop(isDark: isDark, cornerRadius: r)
            }
            prefs.uiTheme.backdropTint(isDark: isDark, opacityFactor: op)

            switch prefs.uiTheme {
            case .liquidGlass:
                RadialGradient(
                    colors: [aura.opacity((isDark ? 0.12 : 0.06) * op), Color.clear],
                    center: UnitPoint(x: 0.50, y: 0.18),
                    startRadius: 16,
                    endRadius: 320
                )
            case .opticPebble:
                // 光纹琉璃外底：深邃蓝灰雾面光景 + 极轻同心微环暗纹
                RadialGradient(
                    colors: [Color(red: 0.44, green: 0.70, blue: 1.0).opacity((isDark ? 0.22 : 0.10) * op), Color.clear],
                    center: UnitPoint(x: 0.18, y: 0.16),
                    startRadius: 10,
                    endRadius: 280
                )
                RadialGradient(
                    colors: [Color(red: 0.74, green: 0.86, blue: 1.0).opacity((isDark ? 0.16 : 0.12) * op), Color.clear],
                    center: UnitPoint(x: 0.82, y: 0.86),
                    startRadius: 10,
                    endRadius: 260
                )
                ZStack {
                    Circle().stroke(Color.white.opacity(isDark ? 0.055 : 0.16), lineWidth: 0.7).frame(width: 240, height: 240)
                    Circle().stroke(Color.white.opacity(isDark ? 0.042 : 0.12), lineWidth: 0.7).frame(width: 390, height: 390)
                }
            case .softClay:
                RadialGradient(
                    colors: [aura.opacity((isDark ? 0.16 : 0.08) * op), Color.clear],
                    center: UnitPoint(x: 0.22, y: 0.12),
                    startRadius: 12,
                    endRadius: 300
                )
            case .editorialCard:
                LinearGradient(
                    colors: [Color.white.opacity(isDark ? 0.04 : 0.35), Color.clear],
                    startPoint: .top,
                    endPoint: UnitPoint(x: 0.5, y: 0.22)
                )
            }
        }
        .animation(.easeInOut(duration: 0.30), value: prefs.uiTheme)
        .animation(.easeInOut(duration: 0.6), value: music.artworkAccent)
        .allowsHitTesting(false)
    }

    // 不再用 GlassEffectContainer 包裹 ScrollView（避免 macOS 26/27 NSGlassEffectView 在 ScrollView 中溢出吞点击）
    @ViewBuilder
    func wrapLiquidGlassContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            liquidPopoverBackdrop
                .zIndex(0)

            wrapLiquidGlassContainer {
                VStack(spacing: 0) {
                    VStack(spacing: 0) {
                        headerBar
                        tabBar
                        featheredHairline
                    }
                    .background(
                        GeometryReader { g in
                            Color.clear.preference(key: PopoverTopChromeHeightKey.self, value: g.size.height)
                        }
                    )
                    .zIndex(10)

                    GeometryReader { scrollGeo in
                        if ui.selectedTab == .overview && !ui.showLyricsDrawer && actions.pickedColors.isEmpty {
                            // 总览页实测真实内容高度，免滚动且与底部栏像素级精确贴合
                            overviewTab(viewportHeight: max(480, scrollGeo.size.height - 14))
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(
                                    GeometryReader { g in
                                        Color.clear.preference(key: PopoverOverviewBodyHeightKey.self, value: g.size.height)
                                    }
                                )
                                .frame(width: scrollGeo.size.width, height: scrollGeo.size.height, alignment: .top)
                        } else {
                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(spacing: 8) {
                                    switch ui.selectedTab {
                                    case .overview:  overviewTab(viewportHeight: max(480, scrollGeo.size.height - 14))
                                    case .apps:      appsTab
                                    case .cleaner:   cleanerTab
                                    case .clipboard: clipboardTab
                                    case .vault:     vaultTab
                                    case .processes: processesTab
                                    case .tools:     toolsTab
                                    }
                                }
                                .padding(.horizontal, 13)
                                .padding(.vertical, 7)
                                .background(
                                    GeometryReader { g in
                                        Color.clear.preference(
                                            key: PopoverOverviewBodyHeightKey.self,
                                            value: ui.selectedTab == .overview ? g.size.height : ui.overviewBodyHeight
                                        )
                                    }
                                )
                            }
                            .frame(width: scrollGeo.size.width, height: scrollGeo.size.height)
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .clipped()
                    .transaction { $0.animation = nil }
                    .zIndex(1)

                    VStack(spacing: 0) {
                        featheredHairline
                        footerBar
                    }
                    .background(
                        GeometryReader { g in
                            Color.clear.preference(key: PopoverBottomChromeHeightKey.self, value: g.size.height)
                        }
                    )
                    .zIndex(10)
                }
            }
            .zIndex(1)

            // 快捷多语种翻译弹窗（zIndex 50，实感磨砂底防止穿透）
            if ui.showTranslatorModal {
                translatorModalOverlay
                    .zIndex(50)
            }

            // 多便签 / 桌面悬浮便签工作台弹窗（zIndex 52）
            if ui.showStickyNotesModal {
                stickyNotesModalOverlay
                    .zIndex(52)
            }

            // 防休眠时长设置弹窗（zIndex 55）
            if ui.showKeepAwakeModal {
                keepAwakeModalOverlay
                    .zIndex(55)
            }

            // 桌面小组件中心弹窗（zIndex 56，可将 11 个核心模块逐一拆出放置到桌面）
            if ui.showDesktopWidgetsModal {
                desktopWidgetsModalOverlay
                    .zIndex(56)
            }

            // Wi-Fi 苹果原生控制中心弹窗（zIndex 57）
            if ui.showWiFiModal {
                appleConnectivityOverlay(kind: .wifi) {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showWiFiModal = false }
                }
                .zIndex(57)
            }

            // 蓝牙苹果原生控制中心弹窗（zIndex 58）
            if ui.showBluetoothModal {
                appleConnectivityOverlay(kind: .bluetooth) {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showBluetoothModal = false }
                }
                .zIndex(58)
            }

            // 隔空投送苹果原生控制中心弹窗（zIndex 59）
            if ui.showAirDropModal {
                appleConnectivityOverlay(kind: .airDrop) {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showAirDropModal = false }
                }
                .zIndex(59)
            }

            // 删除 / 清理操作确认弹窗（zIndex 60，v5 烟熏曜石 / 陶瓷微光实感弹层）
            if let confirm = ui.pendingConfirm {
                let emblemTint: Color = confirm.isDestructive
                    ? Color(red: 1.0, green: 0.36, blue: 0.42)
                    : activeThemeAccent
                ZStack {
                    Color.black.opacity(prefs.uiTheme == .liquidGlass ? (isDark ? 0.34 : 0.16) : (isDark ? 0.62 : 0.30))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.16)) { ui.pendingConfirm = nil }
                        }

                    VStack(spacing: 13) {
                        ZStack {
                            Circle()
                                .fill(emblemTint.opacity(isDark ? 0.18 : 0.12))
                                .overlay(Circle().stroke(emblemTint.opacity(0.40), lineWidth: 0.65))
                                .frame(width: 44, height: 44)
                            Image(systemName: confirm.isDestructive ? "trash.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(emblemTint)
                        }

                        VStack(spacing: 5) {
                            Text(confirm.title)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.primary)
                                .multilineTextAlignment(.center)
                            Text(confirm.message)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        HStack(spacing: 8) {
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) { ui.pendingConfirm = nil }
                            } label: {
                                Text("取消")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .foregroundColor(.primary)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())

                            Button {
                                let handler = confirm.onConfirm
                                withAnimation(.easeOut(duration: 0.16)) { ui.pendingConfirm = nil }
                                handler()
                            } label: {
                                Text(confirm.confirmLabel)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 8)
                                    .foregroundColor(confirm.isDestructive ? .white : primaryCtaFg)
                                    .background(
                                        Group {
                                            if confirm.isDestructive {
                                                Capsule().fill(Color(red: 0.96, green: 0.28, blue: 0.34))
                                            } else {
                                                Capsule().fill(primaryCtaFill)
                                            }
                                        }
                                    )
                                    .shadow(color: (confirm.isDestructive ? Color.red : Color.black).opacity(0.28), radius: 7, y: 2.5)
                            }
                            .buttonStyle(TactilePressStyle())
                        }
                    }
                    .padding(18)
                    .frame(width: 318)
                    .background(
                        Group {
                            if prefs.uiTheme == .liquidGlass {
                                UnifiedLiquidGlassSheetBackdrop(isDark: isDark, cornerRadius: 24, tintAccent: emblemTint, opacityFactor: prefs.panelOpacity)
                            } else {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                                        .fill(
                                            isDark
                                            ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158), Color(red: 0.080, green: 0.088, blue: 0.114)], startPoint: .top, endPoint: .bottom)
                                            : LinearGradient(colors: [Color.white, Color(red: 0.982, green: 0.986, blue: 0.996)], startPoint: .top, endPoint: .bottom)
                                        )
                                    RadialGradient(
                                        colors: [emblemTint.opacity(isDark ? 0.16 : 0.08), Color.clear],
                                        center: .top,
                                        startRadius: 6,
                                        endRadius: 150
                                    )
                                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                }
                            }
                        }
                    )
                    .overlay(
                        Group {
                            if prefs.uiTheme != .liquidGlass {
                                RoundedRectangle(cornerRadius: 22, style: .continuous)
                                    .stroke(
                                        LinearGradient(
                                            colors: isDark ? [Color.white.opacity(0.22), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        ),
                                        lineWidth: 0.75
                                    )
                                    .allowsHitTesting(false)
                            }
                        }
                    )
                    .shadow(color: .black.opacity(isDark ? 0.56 : 0.20), radius: 28, y: 12)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .transition(.opacity)
                .zIndex(60)
            }

            // 顶部浮动 Toast 提示（zIndex 100，始终位于弹窗之上且不拦截点击）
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
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(
                    Capsule().fill(isDark ? Color(red: 0.10, green: 0.115, blue: 0.16).opacity(0.95) : Color.white.opacity(0.96))
                )
                .overlay(Capsule().stroke(isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.08), lineWidth: 0.65))
                .shadow(color: .black.opacity(0.36), radius: 14, y: 6)
                .padding(.bottom, 48)
                .allowsHitTesting(false)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(100)
            }
        }
        .frame(width: 448)
        .frame(minHeight: 600, maxHeight: .infinity, alignment: .top)
        .clipped()
        .onPreferenceChange(PopoverTopChromeHeightKey.self) { h in
            if h > 20 && abs(ui.topChromeHeight - h) > 0.5 {
                ui.topChromeHeight = h
                onPreferredHeightChanged(preferredPopoverHeight)
            }
        }
        .onPreferenceChange(PopoverBottomChromeHeightKey.self) { h in
            if h > 20 && abs(ui.bottomChromeHeight - h) > 0.5 {
                ui.bottomChromeHeight = h
                onPreferredHeightChanged(preferredPopoverHeight)
            }
        }
        .onPreferenceChange(PopoverOverviewBodyHeightKey.self) { h in
            if h > 200 && abs(ui.overviewBodyHeight - h) > 0.5 {
                ui.overviewBodyHeight = h
                onPreferredHeightChanged(preferredPopoverHeight)
            }
        }
        .preferredColorScheme(actions.isDarkAppearance ? .dark : .light)
        .animation(.easeInOut(duration: 0.22), value: actions.isDarkAppearance)
        .animation(.easeOut(duration: 0.18), value: actions.toastMessage)
        .onChange(of: ui.selectedTab) { _, tab in
            // 仅在弹窗实际打开时关闭，彻底消除 8 次无意义 @Published 写入触发的整树连锁重绘！
            if ui.showTranslatorModal { ui.showTranslatorModal = false }
            if ui.showStickyNotesModal { ui.showStickyNotesModal = false }
            if ui.showKeepAwakeModal { ui.showKeepAwakeModal = false }
            if ui.showDesktopWidgetsModal { ui.showDesktopWidgetsModal = false }
            if ui.showWiFiModal { ui.showWiFiModal = false }
            if ui.showBluetoothModal { ui.showBluetoothModal = false }
            if ui.showAirDropModal { ui.showAirDropModal = false }
            if ui.pendingConfirm != nil { ui.pendingConfirm = nil }
            // 延后 60ms 触发后台数据刷新，让首帧切换 0ms 瞬时上屏不卡顿
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                guard ui.selectedTab == tab else { return }
                if tab == .processes { monitor.refreshTopProcesses() }
                if tab == .tools {
                    actions.refreshListeningPorts()
                    lanShare.refreshPeers()
                    if ui.qrInput.isEmpty, !lanShare.shareURLString.isEmpty {
                        ui.qrInput = lanShare.shareURLString
                    }
                }
                if tab == .vault { vault.refresh() }
                if tab == .apps && appLauncher.apps.isEmpty { appLauncher.scanAllApps() }
                if tab == .cleaner && cleaner.lastScanAt == nil { cleaner.scanAll() }
            }
        }
        .onAppear {
            if ui.generatedPassword.isEmpty {
                regeneratePassword()
            }
            if ui.qrInput.isEmpty && !lanShare.shareURLString.isEmpty {
                ui.qrInput = lanShare.shareURLString
            }
            if ui.lanNicknameDraft.isEmpty {
                ui.lanNicknameDraft = lanShare.nickname
            }
            onPreferredHeightChanged(preferredPopoverHeight)
        }
        .onChange(of: preferredPopoverHeight) { _, newH in
            onPreferredHeightChanged(newH)
        }
    }

    // MARK: - Header
    var headerBar: some View {
        HStack(spacing: 10) {
            // v5 高对比象牙白 / 曜石黑精雕 V 品牌徽章（深色象牙白底+曜石黑粗圆体 V，浅色曜石黑底+纯白 V）
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(primaryCtaFill)
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isDark ? [Color.white, Color.white.opacity(0.40)] : [Color.white.opacity(0.28), Color.black.opacity(0.16)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
                Text("V")
                    .font(.system(size: 16.5, weight: .black, design: .rounded))
                    .foregroundColor(primaryCtaFg)
            }
            .frame(width: 28, height: 28)
            .shadow(color: .black.opacity(isDark ? 0.34 : 0.16), radius: 6, y: 2)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text("Vault Bar")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .tracking(-0.2)
                    if actions.keepAwakeMode != "off" {
                        Button {
                            actions.setKeepAwake(mode: "off")
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "cup.and.saucer.fill").font(.system(size: 8.5))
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
                    if let badge = actions.activeMenuBarBadge {
                        Button {
                            ui.selectedTab = .overview
                            ui.wellnessMode = actions.pomoRemainingSec > 0 ? "pomodoro" : "timer"
                        } label: {
                            Text(badge)
                                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.blue.opacity(0.22), in: Capsule())
                                .foregroundColor(Color(red: 0.42, green: 0.72, blue: 1.0))
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                    if actions.waterEnabled {
                        Button {
                            ui.selectedTab = .overview
                            ui.wellnessMode = "water"
                        } label: {
                            HStack(spacing: 2.5) {
                                Image(systemName: "drop.fill").font(.system(size: 8))
                                Text("\(actions.waterCupsToday)/\(actions.waterDailyGoal)")
                                    .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.cyan.opacity(0.2), in: Capsule())
                            .foregroundColor(Color(red: 0.34, green: 0.84, blue: 0.96))
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
                Text("Mac 系统管家 · 3D Vault")
                    .font(.system(size: 10.2))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                    ui.showTranslatorModal = false
                    ui.showStickyNotesModal = false
                    ui.showDesktopWidgetsModal.toggle()
                }
            } label: {
                Image(systemName: "square.grid.2x2.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Color(red: 0.26, green: 0.86, blue: 0.56))
                    .frame(width: 27, height: 27)
                    .liquidGlassCapsule(
                        tint: (ui.showDesktopWidgetsModal || !widgets.activeKinds.isEmpty) ? Color(red: 0.22, green: 0.86, blue: 0.54).opacity(0.20) : nil,
                        interactive: true,
                        isDark: isDark
                    )
            }
            .buttonStyle(TactilePressStyle())
            .help("桌面小组件中心（已开启 \(widgets.activeKinds.count) 个）：将任意功能模块拆分为极低内存桌面小组件")

            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                    ui.showTranslatorModal = false
                    ui.showDesktopWidgetsModal = false
                    ui.showStickyNotesModal.toggle()
                }
            } label: {
                Image(systemName: "note.text")
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 11.2, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.72, blue: 0.24))
                    .frame(width: 27, height: 27)
                    .liquidGlassCapsule(
                        tint: ui.showStickyNotesModal ? Color(red: 1.0, green: 0.72, blue: 0.24).opacity(0.28) : nil,
                        interactive: true,
                        isDark: isDark
                    )
            }
            .buttonStyle(TactilePressStyle())
            .help("打开多便签与桌面悬浮便签（共 \(stickyNotes.notes.count) 条）")

            Button {
                onClosePopover()
                onOpenSettings(nil)
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.86))
                    .frame(width: 27, height: 27)
                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
            }
            .buttonStyle(TactilePressStyle())
            .help("打开 Vault Bar 偏好设置（主题样式 / 功能开关 / 灵动岛与小组件风格）")

            Button {
                vault.openVaultApp()
                onClosePopover()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: (VaultSecurityManager.shared.isLockEnabled && !VaultSecurityManager.shared.isUnlocked) ? "lock.fill" : "cube.fill")
                        .font(.system(size: 9.8, weight: .bold))
                    Text("Vault")
                        .font(.system(size: 10.8, weight: .bold))
                        .tracking(-0.1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .foregroundColor(primaryCtaFg)
                .background(
                    Capsule().fill(primaryCtaFill)
                )
                .shadow(color: .black.opacity(isDark ? 0.24 : 0.14), radius: 5, y: 2)
            }
            .buttonStyle(TactilePressStyle())
            .help("打开 3D Vault 文件库主窗口")
        }
        .padding(.horizontal, 13)
        .padding(.top, 10)
        .padding(.bottom, 6)
    }

    // MARK: - 分段导航栏（独立 120fps 晶莹放大液态水滴透镜，拖动零主视图重绘，松手切页零卡顿）
    var tabBar: some View {
        let tabs = visibleTabs
        return LiquidDropletTabBar(
            tabs: tabs,
            selectedTab: ui.selectedTab,
            theme: prefs.uiTheme,
            isDark: isDark,
            primaryCtaFill: primaryCtaFill,
            primaryCtaFg: primaryCtaFg,
            dragState: ui.tabBarDragState
        ) { targetTab in
            if ui.selectedTab != targetTab {
                ui.selectedTab = targetTab
            }
        }
        .onChange(of: tabs.count) { _, _ in
            if !tabs.contains(ui.selectedTab) {
                ui.selectedTab = .overview
            }
        }
    }

    // MARK: - Tab 1: 总览（v5 音乐主题定稿：紧凑 7.5pt 均距 + 首屏免滚动 + 全模式零遮挡）
    func overviewTab(viewportHeight: CGFloat) -> some View {
        VStack(spacing: 7.5) {
            // 1. 🎵 HERO 音乐播放器（可在偏好设置中自由显隐）
            if prefs.showOverviewMusic {
                musicPlayerCard
            }

            // 2. 📊 4 合 1 精密竖条刻度硬件状态带
            if prefs.showOverviewTelemetry {
            HStack(spacing: 0) {
                Button {
                    monitor.processSortByCPU = true
                    ui.selectedTab = .processes
                } label: {
                    compactMetricCell(
                        icon: "cpu",
                        title: "CPU",
                        value: String(format: "%.0f%%", monitor.cpuUsage),
                        sub: monitor.cpuUsage > 70 ? "偏高" : "流畅",
                        progress: monitor.cpuUsage / 100.0,
                        tint: monitor.cpuUsage > 75 ? Color(red: 1.0, green: 0.62, blue: 0.18) : (isDark ? Color(red: 0.22, green: 0.66, blue: 1.0) : Color(red: 0.08, green: 0.50, blue: 0.96))
                    )
                }
                .buttonStyle(.plain)
                .help("点击查看 CPU 进程排行")

                Rectangle().fill(hairline).frame(width: 0.6, height: 34)

                Button {
                    monitor.processSortByCPU = false
                    ui.selectedTab = .processes
                } label: {
                    compactMetricCell(
                        icon: "memorychip",
                        title: "内存",
                        value: String(format: "%.1fG", monitor.memUsedGB),
                        sub: String(format: "%.0f%%", monitor.memPercent),
                        progress: monitor.memPercent / 100.0,
                        tint: isDark ? Color(red: 1.0, green: 0.64, blue: 0.16) : Color(red: 0.94, green: 0.54, blue: 0.06)
                    )
                }
                .buttonStyle(.plain)
                .help("点击查看内存进程排行")

                Rectangle().fill(hairline).frame(width: 0.6, height: 34)

                Button {
                    ui.selectedTab = .cleaner
                } label: {
                    compactMetricCell(
                        icon: "internaldrive",
                        title: "磁盘余",
                        value: String(format: "%.0fG", monitor.diskFreeGB),
                        sub: String(format: "%.0fG", monitor.diskTotalGB),
                        progress: monitor.diskPercent / 100.0,
                        tint: isDark ? Color(red: 0.20, green: 0.88, blue: 0.58) : Color(red: 0.10, green: 0.72, blue: 0.44)
                    )
                }
                .buttonStyle(.plain)
                .help("点击进入磁盘清理与大文件分析")

                Rectangle().fill(hairline).frame(width: 0.6, height: 34)

                Button {
                    ui.selectedTab = .tools
                } label: {
                    compactMetricCell(
                        icon: "arrow.up.arrow.down",
                        title: monitor.batteryLevel != nil ? "电量\(monitor.batteryLevel!)%" : "网速",
                        value: SystemMonitor.formatSpeed(monitor.netDownBps).replacingOccurrences(of: "/s", with: "").replacingOccurrences(of: " ", with: ""),
                        sub: "↑\(SystemMonitor.formatSpeed(monitor.netUpBps).replacingOccurrences(of: "/s", with: "").replacingOccurrences(of: " ", with: ""))",
                        progress: min(1.0, monitor.netDownBps / 5_000_000.0),
                        tint: isDark ? Color(red: 0.72, green: 0.46, blue: 1.0) : Color(red: 0.56, green: 0.30, blue: 0.94)
                    )
                }
                .buttonStyle(.plain)
                .help("点击打开局域网互传与网络工具")
            }
            .padding(.vertical, 8.5)
            .padding(.horizontal, 3)
            .liquidGlassCard(cornerRadius: 20, isDark: isDark)
            }

            // 3. ⚡ 一体化 4 格精雕效率底座（可在偏好设置中自由显隐）
            if prefs.showOverviewScreenTools {
            HStack(spacing: 0) {
                quickDockTile(icon: "text.viewfinder", title: "截图 OCR", focalTint: nil) {
                    actions.captureAndOCR(onClosePopover: onClosePopover, clipboard: clipboard)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)

                quickDockTile(icon: "character.bubble.fill", title: "快捷翻译", focalTint: nil) {
                    if actions.translateInput.isEmpty,
                       let clip = NSPasteboard.general.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines),
                       !clip.isEmpty, clip.count <= 600 {
                        actions.translateInput = clip
                    }
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        ui.showTranslatorModal = true
                    }
                    if !actions.translateInput.isEmpty && actions.translateOutput.isEmpty {
                        actions.performTranslate()
                    }
                }
                .contextMenu {
                    Button("截屏翻译（框选屏幕文字）") {
                        actions.captureAndTranslate(
                            onClosePopover: onClosePopover,
                            onReopenTranslator: {
                                ui.selectedTab = .overview
                                ui.showTranslatorModal = true
                                onOpenPopover()
                            }
                        )
                    }
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)

                quickDockTile(icon: "rectangle.expand.vertical", title: "长截图/录屏", focalTint: nil) {
                    ScrollingCaptureManager.shared.start(onClosePopover: onClosePopover, vault: vault, actions: actions, initialMode: .scroll)
                }
                .contextMenu {
                    Button("📜 滚动长截图（可标注/保存）") {
                        ScrollingCaptureManager.shared.start(onClosePopover: onClosePopover, vault: vault, actions: actions, initialMode: .scroll)
                    }
                    Button("🎬 区域 / 全屏录制视频 (MP4)") {
                        ScrollingCaptureManager.shared.startVideoRecording(onClosePopover: onClosePopover, vault: vault, actions: actions)
                    }
                    Button("✏️ 框选截图并立即标注") {
                        ScrollingCaptureManager.shared.start(onClosePopover: onClosePopover, vault: vault, actions: actions, initialMode: .annotate)
                    }
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)

                quickDockTile(icon: "pin.fill", title: "贴图标注", focalTint: nil) {
                    PinCaptureManager.shared.startCaptureAndPin(onClosePopover: onClosePopover, vault: vault, actions: actions)
                }
                .contextMenu {
                    Button("📌 截图贴在屏幕上 / 120fps 全能标注") {
                        PinCaptureManager.shared.startCaptureAndPin(onClosePopover: onClosePopover, vault: vault, actions: actions)
                    }
                    Button("🎬 区域 / 全屏录制视频 (MP4)") {
                        ScrollingCaptureManager.shared.startVideoRecording(onClosePopover: onClosePopover, vault: vault, actions: actions)
                    }
                    Button("🖼️ 区域截图直存 Vault") {
                        actions.captureToVault(onClosePopover: onClosePopover, vault: vault)
                    }
                    Button("📜 滚动长截图（自动/手动拼接）") {
                        ScrollingCaptureManager.shared.start(onClosePopover: onClosePopover, vault: vault, actions: actions, initialMode: .scroll)
                    }
                    Divider()
                    Button("关闭全部桌面贴图") {
                        PinCaptureManager.shared.closeAllPins()
                        actions.showToast("已关闭全部桌面贴图")
                    }
                }
            }
            .liquidGlassCard(cornerRadius: 19, isDark: isDark)
            }

            // 4. 🎛️ 系统控制中心（可在偏好设置中自由显隐）
            if prefs.showOverviewControlCenter {
            VStack(spacing: 8.5) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6.5), count: 4), spacing: 6.5) {
                    controlCenterTile(
                        icon: actions.wifiEnabled ? "wifi" : "wifi.slash",
                        title: actions.wifiEnabled ? "Wi-Fi" : "Wi-Fi 关",
                        active: actions.wifiEnabled,
                        tint: .blue
                    ) {
                        ui.appleFlyoutUI.reset()
                        actions.scanWiFiNetworks()
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            ui.showBluetoothModal = false
                            ui.showAirDropModal = false
                            ui.showWiFiModal = true
                        }
                    }
                    .contextMenu {
                        Button(actions.wifiEnabled ? "快速关闭 Wi-Fi" : "快速开启 Wi-Fi") { actions.toggleWiFi() }
                        Button("切换 Wi-Fi 网络…") {
                            ui.appleFlyoutUI.reset()
                            actions.scanWiFiNetworks()
                            ui.showWiFiModal = true
                        }
                        Button("打开系统 Wi-Fi 设置…") { actions.openWiFiSettings() }
                    }

                    controlCenterTile(
                        icon: actions.bluetoothEnabled ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash",
                        title: actions.bluetoothEnabled ? "蓝牙" : "蓝牙关",
                        active: actions.bluetoothEnabled,
                        tint: .blue
                    ) {
                        ui.appleFlyoutUI.reset()
                        audioBT.refreshAll()
                        actions.refreshPairedBluetoothDevices(batteryDevices: audioBT.bluetoothDevices)
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            ui.showWiFiModal = false
                            ui.showAirDropModal = false
                            ui.showBluetoothModal = true
                        }
                    }
                    .contextMenu {
                        Button(actions.bluetoothEnabled ? "快速关闭蓝牙" : "快速开启蓝牙") { actions.toggleBluetooth() }
                        Button("切换已配对蓝牙设备…") {
                            ui.appleFlyoutUI.reset()
                            actions.refreshPairedBluetoothDevices(batteryDevices: audioBT.bluetoothDevices)
                            ui.showBluetoothModal = true
                        }
                        Button("打开系统蓝牙设置…") { actions.openBluetoothSettings() }
                    }

                    controlCenterTile(
                        icon: "airplayaudio",
                        title: "隔空投送",
                        active: actions.airDropEnabled,
                        tint: .cyan
                    ) {
                        ui.appleFlyoutUI.reset()
                        actions.syncFinderPrefsQuick()
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            ui.showWiFiModal = false
                            ui.showBluetoothModal = false
                            ui.showAirDropModal = true
                        }
                    }
                    .help("隔空投送：\(actions.airDropMode.title)")
                    .contextMenu {
                        Button("仅限联系人") { actions.setAirDropMode(.contactsOnly) }
                        Button("所有人") { actions.setAirDropMode(.everyone) }
                        Divider()
                        Button("接收关闭") { actions.setAirDropMode(.off) }
                        Button("在访达中打开隔空投送…") { actions.openAirDropFinder() }
                    }

                    controlCenterTile(icon: "lock.fill", title: "立即锁屏", active: false, tint: .indigo) {
                        actions.lockScreen()
                    }

                    controlCenterTile(
                        icon: "cup.and.saucer.fill",
                        title: actions.keepAwakeMode == "off" ? "防休眠" : (actions.keepAwakeMode == "forever" ? "常亮中" : actions.keepAwakeMode),
                        active: actions.keepAwakeMode != "off",
                        tint: .orange
                    ) {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.85)) {
                            ui.showKeepAwakeModal = true
                        }
                    }
                    .contextMenu {
                        Button("15 分钟") { actions.setKeepAwake(mode: "15m") }
                        Button("30 分钟") { actions.setKeepAwake(mode: "30m") }
                        Button("1 小时") { actions.setKeepAwake(mode: "1h") }
                        Button("2 小时") { actions.setKeepAwake(mode: "2h") }
                        Button("4 小时") { actions.setKeepAwake(mode: "4h") }
                        Button("持续常亮") { actions.setKeepAwake(mode: "forever") }
                        Divider()
                        Button("关闭防休眠") { actions.setKeepAwake(mode: "off") }
                    }

                    controlCenterTile(icon: actions.desktopHidden ? "eye.slash.fill" : "macwindow", title: actions.desktopHidden ? "已藏桌面" : "隐藏桌面", active: actions.desktopHidden, tint: .blue) {
                        actions.toggleDesktopIcons()
                    }
                    controlCenterTile(icon: "doc.badge.gearshape.fill", title: actions.showHiddenFiles ? "隐藏文件开" : "隐藏文件", active: actions.showHiddenFiles, tint: .purple) {
                        actions.toggleHiddenFiles()
                    }
                    controlCenterTile(icon: actions.isDarkAppearance ? "moon.fill" : "sun.max.fill", title: actions.isDarkAppearance ? "深色外观" : "浅色外观", active: true, tint: .blue) {
                        actions.toggleAppearance()
                    }
                    controlCenterTile(icon: actions.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: actions.isMuted ? "已静音" : "系统静音", active: actions.isMuted, tint: .red) {
                        actions.toggleMute()
                        audioBT.toggleSystemMute()
                    }
                    controlCenterTile(icon: "lock.display", title: "立即息屏", active: false, tint: .blue) {
                        onClosePopover()
                        actions.sleepDisplay()
                    }
                    controlCenterTile(icon: "arrow.triangle.2.circlepath", title: "重启访达", active: false, tint: .cyan) {
                        actions.restartFinder()
                    }
                    controlCenterTile(icon: "sparkles.rectangle.stack.fill", title: cleaner.isCleaning ? "清理中…" : "清缓存", active: cleaner.isCleaning, tint: .teal) {
                        triggerQuickCacheCleanConfirm()
                    }
                }

                Rectangle()
                    .fill(hairline)
                    .frame(height: 0.5)
                    .padding(.horizontal, 4)

                // 19 格精密竖条刻度亮度 & 系统音量控制台（支持点击/拖动 0ms 响应 + 点图标快捷切换）
                HStack(spacing: 8) {
                    precisionTickSlider(
                        icon: "sun.max.fill",
                        title: "屏幕亮度",
                        value: audioBT.screenBrightness,
                        glowColor: isDark ? Color(red: 1.0, green: 0.72, blue: 0.22) : Color(red: 0.94, green: 0.58, blue: 0.06),
                        trackEndColor: isDark ? Color(red: 1.0, green: 0.88, blue: 0.56) : Color(red: 0.98, green: 0.72, blue: 0.18),
                        onIconTap: {
                            audioBT.setScreenBrightness(audioBT.screenBrightness < 0.95 ? 1.0 : 0.65)
                        },
                        onChange: { v in
                            audioBT.setScreenBrightness(v)
                        }
                    )
                    precisionTickSlider(
                        icon: audioBT.systemMuted || audioBT.systemVolume <= 0.01 ? "speaker.slash.fill" : (audioBT.systemVolume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"),
                        title: "系统音量",
                        value: audioBT.systemMuted ? 0 : audioBT.systemVolume,
                        glowColor: isDark ? Color(red: 0.26, green: 0.68, blue: 1.0) : Color(red: 0.12, green: 0.50, blue: 0.98),
                        trackEndColor: isDark ? Color.white : Color(red: 0.30, green: 0.68, blue: 1.0),
                        onIconTap: {
                            audioBT.toggleSystemMute()
                            actions.isMuted = audioBT.systemMuted
                        },
                        onChange: { v in
                            audioBT.setSystemVolume(v)
                            actions.isMuted = (v <= 0.005)
                        }
                    )
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 9.5)
            .liquidGlassCard(cornerRadius: 22, isDark: isDark)
            }

            // 5. 🍅 番茄钟 · 计时器 · 喝水提醒（可在偏好设置中自由显隐）
            if prefs.showOverviewWellness {
            VStack(alignment: .leading, spacing: 6.5) {
                HStack(spacing: 4) {
                    ForEach([
                        ("pomodoro", "番茄钟", "flame.fill", actions.pomoRemainingSec > 0, Color(red: 1.0, green: 0.42, blue: 0.36)),
                        ("timer", "计时器", "timer", (actions.countdownRemainingSec > 0 || actions.stopwatchRunning || actions.stopwatchElapsedSec > 0), Color(red: 0.24, green: 0.64, blue: 1.0)),
                        ("water", "喝水提醒", "drop.fill", actions.waterEnabled, Color(red: 0.18, green: 0.80, blue: 0.96))
                    ], id: \.0) { key, title, sym, isLive, dotColor in
                        let selected = ui.wellnessMode == key
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) { ui.wellnessMode = key }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: sym)
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(selected ? dotColor : .secondary)
                                Text(title)
                                    .font(.system(size: 10.5, weight: selected ? .bold : .medium))
                                if isLive {
                                    Circle()
                                        .fill(dotColor)
                                        .frame(width: 4.5, height: 4.5)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 4.8)
                            .background(
                                Capsule().fill(selected ? (isDark ? Color.white.opacity(0.11) : Color.white) : Color.clear)
                            )
                            .shadow(color: (!isDark && selected) ? .black.opacity(0.06) : .clear, radius: 3, y: 1)
                            .foregroundColor(selected ? .primary : .secondary)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
                .padding(2.5)
                .background(
                    Capsule().fill(isDark ? Color.white.opacity(0.06) : Color(red: 0.942, green: 0.950, blue: 0.968))
                )
                .clipShape(Capsule())

                    Group {
                        if ui.wellnessMode == "pomodoro" {
                            if actions.pomoRemainingSec > 0 {
                                VStack(spacing: 7) {
                                    HStack(spacing: 8) {
                                        Text(actions.pomoFormatted)
                                            .font(.system(size: 18, weight: .bold, design: .monospaced))
                                            .foregroundColor(actions.pomoPhase == "focus" ? Color(red: 1.0, green: 0.50, blue: 0.42) : Color(red: 0.24, green: 0.84, blue: 0.62))
                                        Text(actions.pomoPhaseLabel)
                                            .font(.system(size: 10, weight: .semibold))
                                            .padding(.horizontal, 6.5)
                                            .padding(.vertical, 2)
                                            .background((actions.pomoPhase == "focus" ? Color.red : Color.green).opacity(0.18), in: Capsule())
                                            .foregroundColor(actions.pomoPhase == "focus" ? Color(red: 1.0, green: 0.56, blue: 0.48) : Color(red: 0.28, green: 0.86, blue: 0.62))
                                        Spacer()
                                        Button {
                                            actions.togglePomodoroPause()
                                        } label: {
                                            Text(actions.pomoRunning ? "暂停" : "继续")
                                                .font(.system(size: 10.2, weight: .bold))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 4.5)
                                                .foregroundColor(primaryCtaFg)
                                                .background(Capsule().fill(primaryCtaFill))
                                        }
                                        .buttonStyle(TactilePressStyle())
                                        Button {
                                            actions.stopPomodoro()
                                            actions.showToast("已结束番茄钟")
                                        } label: {
                                            Text("结束")
                                                .font(.system(size: 10.2, weight: .semibold))
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 4.5)
                                                .foregroundColor(.primary)
                                                .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                        }
                                        .buttonStyle(TactilePressStyle())
                                    }
                                    GeometryReader { geo in
                                        let ratio = actions.pomoTotalSec > 0 ? Double(actions.pomoRemainingSec) / Double(actions.pomoTotalSec) : 0
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07))
                                            Capsule()
                                                .fill(LinearGradient(colors: actions.pomoPhase == "focus"
                                                    ? [Color(red: 1.0, green: 0.44, blue: 0.36), Color(red: 1.0, green: 0.64, blue: 0.34)]
                                                    : [Color(red: 0.20, green: 0.84, blue: 0.62), Color(red: 0.24, green: 0.78, blue: 0.94)],
                                                    startPoint: .leading, endPoint: .trailing))
                                                .frame(width: max(5, geo.size.width * ratio))
                                        }
                                    }
                                    .frame(height: 4.5)
                                }
                            } else {
                                HStack(spacing: 7) {
                                    ForEach([
                                        ("focus", "25m 专注", "flame.fill", Color(red: 1.0, green: 0.42, blue: 0.36), true),
                                        ("shortBreak", "5m 短休", "cup.and.saucer.fill", Color(red: 0.22, green: 0.86, blue: 0.60), false),
                                        ("longBreak", "15m 长休", "moon.stars.fill", Color(red: 0.64, green: 0.50, blue: 1.0), false)
                                    ], id: \.0) { phase, label, sym, iconColor, isPrimary in
                                        Button {
                                            actions.startPomodoro(phase: phase)
                                        } label: {
                                            HStack(spacing: 4.5) {
                                                Image(systemName: sym)
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundColor(iconColor)
                                                Text(label)
                                                    .font(.system(size: 10.6, weight: isPrimary ? .bold : .semibold))
                                                    .foregroundColor(isPrimary ? primaryCtaFg : .primary)
                                            }
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 6)
                                            .background(
                                                Group {
                                                    if isPrimary {
                                                        Capsule().fill(primaryCtaFill)
                                                    } else {
                                                        Capsule().fill(isDark ? Color.white.opacity(0.08) : Color(red: 0.946, green: 0.954, blue: 0.970))
                                                    }
                                                }
                                            )
                                            .overlay(
                                                Capsule().stroke(isPrimary ? Color.clear : hairline, lineWidth: 0.55)
                                            )
                                        }
                                        .buttonStyle(TactilePressStyle())
                                    }
                                }
                            }
                        } else if ui.wellnessMode == "timer" {
                            if actions.countdownRemainingSec > 0 {
                                VStack(spacing: 7) {
                                    HStack(spacing: 8) {
                                        Text(actions.countdownFormatted)
                                            .font(.system(size: 18, weight: .bold, design: .monospaced))
                                            .foregroundColor(Color(red: 0.42, green: 0.74, blue: 1.0))
                                        Text("倒计时")
                                            .font(.system(size: 10, weight: .medium))
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Button {
                                            actions.toggleCountdownPause()
                                        } label: {
                                            Text(actions.countdownRunning ? "暂停" : "继续")
                                                .font(.system(size: 10.2, weight: .bold))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 4.5)
                                                .foregroundColor(primaryCtaFg)
                                                .background(Capsule().fill(primaryCtaFill))
                                        }
                                        .buttonStyle(TactilePressStyle())
                                        Button {
                                            actions.stopCountdown()
                                            actions.showToast("已结束倒计时")
                                        } label: {
                                            Text("结束")
                                                .font(.system(size: 10.2, weight: .semibold))
                                                .padding(.horizontal, 9)
                                                .padding(.vertical, 4.5)
                                                .foregroundColor(.primary)
                                                .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                        }
                                        .buttonStyle(TactilePressStyle())
                                    }
                                    GeometryReader { geo in
                                        let ratio = actions.countdownTotalSec > 0 ? Double(actions.countdownRemainingSec) / Double(actions.countdownTotalSec) : 0
                                        ZStack(alignment: .leading) {
                                            Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07))
                                            Capsule()
                                                .fill(LinearGradient(colors: [Color(red: 0.32, green: 0.66, blue: 1.0), Color(red: 0.56, green: 0.46, blue: 1.0)], startPoint: .leading, endPoint: .trailing))
                                                .frame(width: max(5, geo.size.width * ratio))
                                        }
                                    }
                                    .frame(height: 4.5)
                                }
                            } else {
                                VStack(spacing: 5.5) {
                                    HStack(spacing: 8) {
                                        Text(actions.stopwatchFormatted)
                                            .font(.system(size: 16.5, weight: .bold, design: .monospaced))
                                            .foregroundColor(actions.stopwatchRunning ? Color(red: 0.42, green: 0.74, blue: 1.0) : .primary)
                                        Text(actions.stopwatchRunning ? "正计时中" : "秒表")
                                            .font(.system(size: 10))
                                            .foregroundColor(.secondary)
                                        Spacer()
                                        Button {
                                            actions.toggleStopwatch()
                                        } label: {
                                            Text(actions.stopwatchRunning ? "暂停" : (actions.stopwatchElapsedSec > 0 ? "继续" : "开始正计时"))
                                                .font(.system(size: 10.2, weight: .bold))
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 4.5)
                                                .foregroundColor(primaryCtaFg)
                                                .background(Capsule().fill(primaryCtaFill))
                                        }
                                        .buttonStyle(TactilePressStyle())
                                        if actions.stopwatchElapsedSec > 0 {
                                            Button {
                                                actions.resetStopwatch()
                                            } label: {
                                                Text("归零")
                                                    .font(.system(size: 10, weight: .semibold))
                                                    .padding(.horizontal, 8.5)
                                                    .padding(.vertical, 4.5)
                                                    .foregroundColor(.primary)
                                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                            }
                                            .buttonStyle(TactilePressStyle())
                                        }
                                    }
                                    HStack(spacing: 5) {
                                        ForEach([(5, "5分钟"), (15, "15分钟"), (30, "30分钟"), (60, "60分钟")], id: \.0) { mins, label in
                                            Button {
                                                actions.startCountdown(minutes: mins)
                                            } label: {
                                                Text(label)
                                                    .font(.system(size: 10.2, weight: .medium))
                                                    .frame(maxWidth: .infinity)
                                                    .padding(.vertical, 4.5)
                                                    .foregroundColor(.primary)
                                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                            }
                                            .buttonStyle(TactilePressStyle())
                                        }
                                    }
                                }
                            }
                        } else {
                            // 喝水提醒模式（v5 紧凑胶囊布局，绝不触底遮挡）
                            VStack(spacing: 5.5) {
                                HStack(spacing: 8) {
                                    Button {
                                        actions.toggleWaterReminder()
                                    } label: {
                                        HStack(spacing: 4.5) {
                                            Image(systemName: actions.waterEnabled ? "bell.badge.fill" : "bell.slash")
                                                .font(.system(size: 10.5))
                                            Text(actions.waterEnabled ? "下次 \(actions.waterFormatted)" : "已关闭提醒")
                                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                        }
                                        .padding(.horizontal, 9.5)
                                        .padding(.vertical, 4.5)
                                        .foregroundColor(actions.waterEnabled ? Color(red: 0.36, green: 0.88, blue: 0.98) : .secondary)
                                        .liquidGlassCapsule(tint: actions.waterEnabled ? Color.cyan.opacity(0.24) : nil, interactive: true, isDark: isDark)
                                    }
                                    .buttonStyle(TactilePressStyle())

                                    Spacer()

                                    Text("今日 \(actions.waterCupsToday)/\(actions.waterDailyGoal) 杯")
                                        .font(.system(size: 10.8, weight: .semibold, design: .monospaced))
                                        .foregroundColor(.primary)
                                        .contextMenu {
                                            Button("重置今日杯数") { actions.resetWaterCups() }
                                        }

                                    Button {
                                        actions.drinkOneCup()
                                    } label: {
                                        HStack(spacing: 3) {
                                            Image(systemName: "plus")
                                                .font(.system(size: 9, weight: .bold))
                                            Text("喝一杯")
                                                .font(.system(size: 10.5, weight: .bold))
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 4.5)
                                        .foregroundColor(primaryCtaFg)
                                        .background(Capsule().fill(primaryCtaFill))
                                    }
                                    .buttonStyle(TactilePressStyle())
                                }

                                HStack(spacing: 5) {
                                    Text("间隔")
                                        .font(.system(size: 9.8))
                                        .foregroundColor(.secondary)
                                    ForEach([30, 45, 60, 90], id: \.self) { mins in
                                        let active = actions.waterEnabled && actions.waterIntervalMin == mins
                                        Button {
                                            actions.setWaterInterval(mins)
                                        } label: {
                                            Text("\(mins)分")
                                                .font(.system(size: 10.2, weight: active ? .bold : .medium))
                                                .frame(maxWidth: .infinity)
                                                .padding(.vertical, 4.5)
                                                .foregroundColor(active ? primaryCtaFg : .secondary)
                                                .background(
                                                    Group {
                                                        if active {
                                                            Capsule().fill(primaryCtaFill)
                                                        } else {
                                                            Capsule().fill(isDark ? Color.white.opacity(0.075) : Color.black.opacity(0.05))
                                                        }
                                                    }
                                                )
                                        }
                                        .buttonStyle(TactilePressStyle())
                                    }
                                }
                            }
                        }
                    }
                }
                .padding(8)
                .liquidGlassCard(cornerRadius: 17, isDark: isDark)
            }

            if !prefs.showOverviewMusic && !prefs.showOverviewTelemetry && !prefs.showOverviewScreenTools && !prefs.showOverviewControlCenter && !prefs.showOverviewWellness {
                VStack(spacing: 8) {
                    Text("已隐藏全部总览模块")
                        .font(.system(size: 12.5, weight: .bold))
                    Button("前往偏好设置开启功能") {
                        onClosePopover()
                        onOpenSettings(.features)
                    }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(primaryCtaFg)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(primaryCtaFill))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 36)
                .liquidGlassCard(cornerRadius: 18, isDark: isDark)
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

    // MARK: - v5 音乐主题核心主卡（真实圆形歌曲封面 + 实时 42 柱律动音乐波形 + 雕塑实心播放盘 + 8格微距音柱音量）
    var musicPlayerCard: some View {
        let accent = activeThemeAccent
        let inkPrimary: Color = isDark ? .white : Color(red: 0.075, green: 0.085, blue: 0.115)
        let wellFill: Color = isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.055)
        let remainingSec = max(0, music.durationSec - music.elapsedSec)

        return VStack(spacing: 8.5) {
            if music.hasActiveTrack {
                // Row 1: 真实圆形歌曲封面 + 歌名/音浪/歌手/歌词胶囊 + 右上 AirPods 电量与「词」圆环
                HStack(spacing: 11) {
                    Button {
                        music.openPlayerApp()
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            Group {
                                if let art = music.artworkImage {
                                    Image(nsImage: art)
                                        .resizable()
                                        .interpolation(.high)
                                        .aspectRatio(contentMode: .fill)
                                } else {
                                    ZStack {
                                        LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                        Image(systemName: "music.note")
                                            .font(.system(size: 18, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                }
                            }
                            .frame(width: 48, height: 48)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .fill(LinearGradient(colors: [Color.white.opacity(0.22), Color.clear], startPoint: .top, endPoint: .center))
                                    .allowsHitTesting(false)
                            )
                            .overlay(
                                Circle().stroke(isDark ? Color.white.opacity(0.32) : Color.white, lineWidth: 1.2)
                            )
                            .shadow(color: accent.opacity(isDark ? 0.50 : 0.34), radius: 11, y: 3)

                            if let appIcon = music.sourceAppIcon() {
                                Image(nsImage: appIcon)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 16, height: 16)
                                    .padding(1.2)
                                    .background(Circle().fill(isDark ? Color(red: 0.09, green: 0.098, blue: 0.125) : Color.white))
                                    .clipShape(Circle())
                                    .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                                    .offset(x: 2, y: 2)
                            }
                        }
                    }
                    .buttonStyle(TactilePressStyle())
                    .help("点击打开 \(music.source.rawValue)")

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 6) {
                            Text(music.title)
                                .font(.system(size: 14.5, weight: .bold))
                                .tracking(-0.3)
                                .foregroundColor(inkPrimary)
                                .lineLimit(1)

                            if music.isPlaying {
                                // 动态实时跳动 5 柱灵动岛微距音浪
                                TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !music.isPlaying)) { ctx in
                                    let t = ctx.date.timeIntervalSinceReferenceDate
                                    HStack(alignment: .bottom, spacing: 1.7) {
                                        ForEach(0..<5, id: \.self) { i in
                                            let wave = 0.5 + 0.5 * sin(t * (5.2 + Double(i) * 1.15) + Double(i) * 1.35)
                                            let h = 3.2 + wave * 7.8
                                            Capsule()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [inkPrimary.opacity(0.95), accent],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .frame(width: 2.0, height: h)
                                        }
                                    }
                                    .frame(height: 11.5, alignment: .bottom)
                                }
                            } else {
                                Text("待播放")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(wellFill))
                                    .foregroundColor(.secondary)
                            }
                        }

                        Text(music.album.isEmpty ? "\(music.artist) · \(music.source.rawValue)" : "\(music.artist) · \(music.album)")
                            .font(.system(size: 10.6, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)

                        HStack(spacing: 5) {
                            Button {
                                withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                    ui.showLyricsDrawer.toggle()
                                }
                            } label: {
                                Text("♪ \(music.currentLyricText.isEmpty ? "\(music.source.rawValue) · 点击查看同步歌词" : music.currentLyricText)")
                                    .font(.system(size: 9.8, weight: .medium))
                                    .foregroundColor(music.currentLyricText.isEmpty ? .secondary : inkPrimary.opacity(0.80))
                                    .lineLimit(1)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(isDark ? Color.white.opacity(0.085) : accent.opacity(0.09)))
                                    .animation(.easeInOut(duration: 0.25), value: music.currentLyricText)
                            }
                            .buttonStyle(.plain)

                            if music.source == .netease && !music.neteaseBackgroundSyncGranted {
                                Button {
                                    music.requestNeteaseHistoryAccess { msg in
                                        actions.showToast(msg)
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "bolt.horizontal.circle.fill")
                                            .font(.system(size: 9))
                                        Text("后台同步")
                                            .font(.system(size: 9.2, weight: .semibold))
                                    }
                                    .foregroundColor(Color(red: 0.96, green: 0.34, blue: 0.38))
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color(red: 0.96, green: 0.34, blue: 0.38).opacity(isDark ? 0.18 : 0.11)))
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("授权读取网易云本地播放记录：关闭网易云主窗口到后台播放时也可实时同步歌名与封面")
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 5.5) {
                        audioBluetoothCompactButton

                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                ui.showLyricsDrawer.toggle()
                            }
                        } label: {
                            Text("词")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundColor(ui.showLyricsDrawer ? (isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white) : inkPrimary.opacity(0.84))
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle().fill(ui.showLyricsDrawer ? (isDark ? Color.white : inkPrimary) : wellFill)
                                )
                                .overlay(
                                    Circle().stroke(isDark ? Color.white.opacity(0.24) : Color.black.opacity(0.15), lineWidth: 0.8)
                                )
                        }
                        .buttonStyle(TactilePressStyle())
                        .help(ui.showLyricsDrawer ? "收起同步歌词" : "展开完整同步歌词")
                    }
                }

                // Row 2: GPU Canvas 42 柱实时律动音乐波形进度条（单次 GPU 渲染 0.08ms 零卡顿 + 点击/拖拽 0ms 精准定位）
                if music.durationSec > 1 {
                    VStack(spacing: 3) {
                        TimelineView(.animation(minimumInterval: 1.0 / 24.0, paused: !music.isPlaying)) { ctx in
                            let t = ctx.date.timeIntervalSinceReferenceDate
                            let ratio = min(1.0, max(0.0, music.elapsedSec / max(1, music.durationSec)))
                            let playing = music.isPlaying
                            let darkMode = isDark
                            GeometryReader { geo in
                                let w = geo.size.width
                                Canvas { context, size in
                                    let barCount = 42
                                    let barW: CGFloat = 2.6
                                    let step = (size.width - barW) / CGFloat(barCount - 1)
                                    let midY = size.height * 0.5
                                    let playedGrad = Gradient(colors: darkMode ? [.white, accent.opacity(0.92)] : [accent, inkPrimary])
                                    let idleColor = darkMode ? Color.white.opacity(0.16) : Color.black.opacity(0.11)

                                    for i in 0..<barCount {
                                        let norm = Double(i) / Double(barCount - 1)
                                        let isPlayed = norm <= ratio
                                        let seed = abs(sin(Double(i) * 0.72 + 0.5) * cos(Double(i) * 0.29 + 1.1))
                                        let baseH = 0.24 + 0.44 * seed
                                        let distToHead = abs(norm - ratio)
                                        let headBoost = max(0.0, 1.0 - distToHead * 4.5) * 0.28
                                        let pulse: Double = playing
                                            ? (0.5 + 0.5 * sin(t * (4.6 + Double(i % 5) * 0.85) - Double(i) * 0.48)) * (isPlayed ? (0.34 + headBoost) : 0.10)
                                            : 0.0
                                        let barH = CGFloat(max(3.0, min(17.5, (baseH + pulse) * 16.5)))
                                        let x = CGFloat(i) * step
                                        let rect = CGRect(x: x, y: midY - barH * 0.5, width: barW, height: barH)
                                        let path = Path(roundedRect: rect, cornerRadius: barW * 0.5)
                                        if isPlayed {
                                            context.fill(path, with: .linearGradient(playedGrad, startPoint: CGPoint(x: x, y: rect.minY), endPoint: CGPoint(x: x, y: rect.maxY)))
                                        } else {
                                            context.fill(path, with: .color(idleColor))
                                        }
                                    }

                                    let headX = max(1.6, min(size.width - 1.6, size.width * CGFloat(ratio)))
                                    let headRect = CGRect(x: headX - 1.6, y: midY - 9, width: 3.2, height: 18)
                                    context.fill(Path(roundedRect: headRect, cornerRadius: 1.6), with: .color(darkMode ? .white : inkPrimary))
                                }
                                .frame(width: w, height: 19)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { val in
                                            let frac = max(0, min(1, val.location.x / max(1, w)))
                                            music.seek(to: frac)
                                        }
                                )
                            }
                            .frame(height: 19)
                        }

                        HStack {
                            Text(MusicPlayerManager.formatTime(music.elapsedSec))
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundColor(.secondary.opacity(0.78))
                            Spacer()
                            Text("-\(MusicPlayerManager.formatTime(remainingSec))")
                                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                .foregroundColor(.secondary.opacity(0.78))
                        }
                    }
                }

                // Row 3: 音源胶囊 + 居中雕塑实心播放圆盘与切歌 + 右下 8 格竖条微距音柱播放器音量
                HStack(spacing: 0) {
                    Button {
                        music.openPlayerApp()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "waveform")
                                .font(.system(size: 9.2, weight: .semibold))
                                .foregroundColor(accent)
                            Text(music.source.rawValue.replacingOccurrences(of: "音乐", with: ""))
                                .font(.system(size: 9.4, weight: .semibold))
                                .foregroundColor(inkPrimary.opacity(0.74))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(wellFill))
                    }
                    .buttonStyle(TactilePressStyle())
                    .frame(width: 86, alignment: .leading)

                    Spacer()

                    HStack(spacing: 20) {
                        Button { music.previousTrack() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(inkPrimary.opacity(0.86))
                                .frame(width: 26, height: 26)
                                .contentShape(Circle())
                        }
                        .buttonStyle(TactilePressStyle())

                        Button { music.togglePlayPause() } label: {
                            ZStack {
                                Circle()
                                    .fill(isDark
                                          ? LinearGradient(colors: [Color.white, Color(white: 0.90)], startPoint: .top, endPoint: .bottom)
                                          : LinearGradient(colors: [Color(red: 0.14, green: 0.15, blue: 0.20), inkPrimary], startPoint: .top, endPoint: .bottom))
                                    .frame(width: 38, height: 38)
                                    .shadow(color: .black.opacity(isDark ? 0.36 : 0.24), radius: 10, y: 4)
                                Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 15, weight: .black))
                                    .foregroundColor(isDark ? Color(red: 0.05, green: 0.06, blue: 0.08) : .white)
                                    .offset(x: music.isPlaying ? 0 : 1)
                            }
                        }
                        .buttonStyle(TactilePressStyle())

                        Button { music.nextTrack() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(inkPrimary.opacity(0.86))
                                .frame(width: 26, height: 26)
                                .contentShape(Circle())
                        }
                        .buttonStyle(TactilePressStyle())
                    }

                    Spacer()

                    playerInlineVolumeSlider(accent: accent)
                        .frame(width: 86, alignment: .trailing)
                }

                // 可展开的多行实时同步歌词面板
                if ui.showLyricsDrawer {
                    Rectangle().fill(hairline).frame(height: 0.5)
                    if !music.lyrics.isEmpty {
                        ScrollViewReader { proxy in
                            ScrollView(.vertical, showsIndicators: false) {
                                VStack(spacing: 5.5) {
                                    ForEach(Array(music.lyrics.enumerated()), id: \.element.id) { idx, line in
                                        let isCurrent = idx == music.currentLyricIndex
                                        Text(line.text)
                                            .font(.system(size: isCurrent ? 12 : 10.5, weight: isCurrent ? .semibold : .regular))
                                            .foregroundColor(isCurrent ? .primary : .secondary.opacity(0.65))
                                            .multilineTextAlignment(.center)
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, isCurrent ? 2 : 0.5)
                                            .id(idx)
                                    }
                                }
                                .padding(.vertical, 6)
                            }
                            .frame(height: 98)
                            .onChange(of: music.currentLyricIndex) { _, newIdx in
                                if newIdx >= 0 {
                                    withAnimation(.easeInOut(duration: 0.35)) {
                                        proxy.scrollTo(newIdx, anchor: .center)
                                    }
                                }
                            }
                            .onAppear {
                                if music.currentLyricIndex >= 0 {
                                    proxy.scrollTo(music.currentLyricIndex, anchor: .center)
                                }
                            }
                        }
                    } else if !music.plainLyrics.isEmpty {
                        ScrollView(.vertical, showsIndicators: false) {
                            Text(music.plainLyrics)
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                                .multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .frame(height: 92)
                    } else {
                        Text(music.isLoadingLyrics ? "正在从曲库匹配同步歌词…" : "暂未匹配到该曲目的在线歌词")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                }
            } else {
                // 未播放精致待机态：精雕黑胶唱片徽章 + 静谧 42 柱声波剪影 + 主流音乐 App 快捷启动胶囊（与播放态同高稳态不跳动）
                VStack(spacing: 9.5) {
                    HStack(spacing: 10.5) {
                        // 精雕 Hi-Fi 黑胶唱片徽章（哑光曜石唱片纹路 + 玻璃斜向反光 + 拉丝银白中心标）
                        ZStack {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: isDark
                                            ? [Color(red: 0.18, green: 0.20, blue: 0.25), Color(red: 0.08, green: 0.09, blue: 0.12), Color(red: 0.05, green: 0.055, blue: 0.075)]
                                            : [Color(red: 0.22, green: 0.24, blue: 0.30), Color(red: 0.10, green: 0.11, blue: 0.15)],
                                        center: .center,
                                        startRadius: 4,
                                        endRadius: 23
                                    )
                                )
                            Circle()
                                .stroke(Color.white.opacity(0.11), lineWidth: 0.55)
                                .frame(width: 37, height: 37)
                            Circle()
                                .stroke(Color.white.opacity(0.075), lineWidth: 0.5)
                                .frame(width: 29, height: 29)
                            Circle()
                                .fill(
                                    AngularGradient(
                                        colors: [Color.clear, Color.white.opacity(0.16), Color.clear, Color.white.opacity(0.10), Color.clear],
                                        center: .center,
                                        angle: .degrees(-35)
                                    )
                                )
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.white.opacity(0.96), Color(white: 0.80)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 18, height: 18)
                                .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
                            Image(systemName: "music.note")
                                .font(.system(size: 8.8, weight: .black))
                                .foregroundColor(Color(red: 0.08, green: 0.09, blue: 0.12))
                        }
                        .frame(width: 46, height: 46)
                        .overlay(
                            Circle()
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.white.opacity(isDark ? 0.28 : 0.65), Color.white.opacity(0.06)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.85
                                )
                        )
                        .shadow(color: .black.opacity(isDark ? 0.38 : 0.18), radius: 7, y: 2.5)

                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 5.5) {
                                Text("此刻静谧 · 点选音乐即刻播放")
                                    .font(.system(size: 12.6, weight: .bold))
                                    .foregroundColor(.primary)
                                Text("待机")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(wellFill))
                                    .foregroundColor(.secondary)
                            }
                            Text("支持 Apple Music · 网易云 · QQ音乐 · Spotify 歌词同步")
                                .font(.system(size: 9.8))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 4)

                        audioBluetoothCompactButton

                        Button {
                            music.refreshNowPlaying()
                            audioBT.refreshAll(forceBT: true)
                            actions.showToast("已重新检测播放器与音频设备")
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.secondary)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(wellFill))
                        }
                        .buttonStyle(TactilePressStyle())
                        .help("检测正在运行的音乐播放器与蓝牙电量")
                    }

                    // 静谧 42 柱低振幅待机声波剪影（与播放态波形区等高呼应，切歌/停播整页稳态零跳动）
                    HStack(alignment: .center, spacing: 0) {
                        ForEach(0..<42, id: \.self) { i in
                            let centerFade = 1.0 - abs(Double(i) - 20.5) / 21.5
                            let seed = abs(sin(Double(i) * 0.65 + 0.4) * cos(Double(i) * 0.31 + 0.9))
                            let h = 3.0 + (4.5 + 8.5 * seed) * (0.35 + 0.65 * centerFade)
                            Capsule()
                                .fill(isDark ? Color.white.opacity(0.11 + 0.11 * centerFade) : Color.black.opacity(0.08 + 0.08 * centerFade))
                                .frame(width: 2.4, height: h)
                            if i < 41 { Spacer(minLength: 0) }
                        }
                    }
                    .frame(height: 22)
                    .padding(.vertical, 5)

                    if !music.installedPlayers.isEmpty {
                        HStack(spacing: 6) {
                            ForEach(music.installedPlayers.prefix(4)) { app in
                                let shortName: String = {
                                    switch app.source {
                                    case .appleMusic: return "Music"
                                    case .netease:    return "网易云"
                                    case .qqMusic:    return "QQ音乐"
                                    case .spotify:    return "Spotify"
                                    case .none:       return ""
                                    }
                                }()
                                Button {
                                    music.openPlayerApp(app.source)
                                } label: {
                                    HStack(spacing: 5) {
                                        Image(nsImage: music.icon(for: app))
                                            .resizable()
                                            .interpolation(.high)
                                            .frame(width: 17, height: 17)
                                        Text(shortName)
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5.5)
                                    .padding(.horizontal, 6)
                                    .background(Capsule().fill(wellFill))
                                    .overlay(Capsule().stroke(hairline, lineWidth: 0.5))
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("启动 \(app.source.rawValue)")
                            }
                        }
                    } else {
                        HStack(spacing: 6) {
                            Image(systemName: "waveform")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                            Text("打开任意音乐 App 播放歌曲后将自动接管封面与歌词")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(wellFill))
                    }
                }
            }
        }
            .padding(.horizontal, 14)
            .padding(.vertical, 9.5)
            .frame(height: ui.showLyricsDrawer ? nil : 156)
        .background(
            Group {
                if prefs.uiTheme == .opticPebble {
                    // 光纹琉璃主界面音乐主焦：自动跟随专辑封面色（无播放时呈星夜暮紫光纹）
                    OpticFlutedGlassSurface(
                        cornerRadius: 28,
                        tint: music.hasActiveTrack ? music.artworkAccent : Color(red: 0.56, green: 0.52, blue: 0.98)
                    )
                } else if prefs.uiTheme == .liquidGlass {
                    ZStack {
                        LinearGradient(
                            colors: isDark
                                ? [Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.42), Color(red: 0.03, green: 0.04, blue: 0.07).opacity(0.50)]
                                : [Color.white.opacity(0.88), Color(red: 0.955, green: 0.968, blue: 0.988).opacity(0.84)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        RadialGradient(
                            colors: [
                                accent.opacity(music.hasActiveTrack ? (isDark ? 0.32 : 0.16) : (isDark ? 0.14 : 0.08)),
                                Color.clear
                            ],
                            center: UnitPoint(x: 0.18, y: 0.20),
                            startRadius: 8,
                            endRadius: 210
                        )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                } else {
                    ZStack {
                        LinearGradient(
                            colors: isDark
                                ? [Color(red: 0.090, green: 0.097, blue: 0.124), Color(red: 0.064, green: 0.070, blue: 0.090)]
                                : [Color.white, Color(red: 0.985, green: 0.988, blue: 0.996)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        RadialGradient(
                            colors: [
                                accent.opacity(music.hasActiveTrack ? (isDark ? 0.52 : 0.23) : (isDark ? 0.16 : 0.08)),
                                accent.opacity(music.hasActiveTrack ? (isDark ? 0.16 : 0.06) : (isDark ? 0.04 : 0.02)),
                                Color.clear
                            ],
                            center: UnitPoint(x: 0.50, y: 1.15),
                            startRadius: 10,
                            endRadius: 210
                        )
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.065 : 0.50), Color.clear],
                            startPoint: .top,
                            endPoint: UnitPoint(x: 0.5, y: 0.30)
                        )
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                }
            }
            .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isDark
                            ? [Color.white.opacity(0.22), Color.white.opacity(0.06), accent.opacity(0.45)]
                            : [Color.white, accent.opacity(0.28)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(isDark ? 0.34 : 0.075), radius: 13, y: 5)
    }

    /// 音频输出一键切换 & AirPods/蓝牙键鼠电量菜单按钮（嵌入音乐卡片，零额外高度）
    var audioBluetoothCompactButton: some View {
        Menu {
            Section("音频输出设备（点击一键切换）") {
                if audioBT.outputDevices.isEmpty {
                    Text("未检测到音频输出设备")
                } else {
                    ForEach(audioBT.outputDevices) { dev in
                        Button {
                            audioBT.selectOutputDevice(dev) { ok in
                                actions.showToast(ok ? "音频输出已切换至：\(dev.name)" : "切换音频输出失败")
                            }
                        } label: {
                            Label(dev.isDefault ? "✓ \(dev.name)" : dev.name, systemImage: dev.symbol)
                        }
                    }
                }
            }

            Divider()

            Section("蓝牙设备实时电量") {
                if audioBT.bluetoothDevices.isEmpty {
                    Text("当前无已连接的带电量蓝牙外设")
                } else {
                    ForEach(audioBT.bluetoothDevices) { bt in
                        Label("\(bt.name) · \(bt.summary)", systemImage: bt.icon)
                    }
                }
            }

            Divider()

            Button {
                audioBT.refreshAll(forceBT: true)
                actions.showToast("已刷新音频输出与蓝牙电量")
            } label: {
                Label("刷新音频与蓝牙电量", systemImage: "arrow.clockwise")
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: audioBT.currentOutputSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(red: 0.36, green: 0.78, blue: 1.0))
                if let badge = audioBT.activeBluetoothBatteryBadge {
                    Text(badge)
                        .font(.system(size: 8.8, weight: .semibold, design: .monospaced))
                        .foregroundColor(Color(red: 0.24, green: 0.86, blue: 0.58))
                }
            }
            .padding(.horizontal, audioBT.activeBluetoothBatteryBadge != nil ? 6 : 0)
            .frame(minWidth: 24, minHeight: 24)
            .background(Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("切换音频输出（当前：\(audioBT.currentOutputName)）· 查看 AirPods/蓝牙键鼠电量")
    }

    /// 紧凑 4 列效率快手磁贴（与下方 4×2 控制中心严格对齐）
    func quickMiniTile(icon: String, title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                ZStack {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(1.0), tint.opacity(0.70)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(0.36), Color.clear], startPoint: .top, endPoint: .center))
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.65)
                    Image(systemName: icon)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.22), radius: 1.5, y: 0.6)
                }
                .frame(width: 26, height: 26)
                .shadow(color: tint.opacity(isDark ? 0.42 : 0.22), radius: 5, y: 2)

                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(-0.1)
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6.5)
            .liquidGlassInteractiveCard(cornerRadius: 13, tint: nil, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    // MARK: - Footer Bar
    var footerBar: some View {
        HStack(spacing: 6) {
            Button {
                actions.toggleLaunchAtLogin()
            } label: {
                HStack(spacing: 4.5) {
                    Circle()
                        .fill(actions.launchAtLogin ? Color(red: 0.22, green: 0.85, blue: 0.56) : Color.secondary.opacity(0.4))
                        .frame(width: 6, height: 6)
                    Text("自启")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(actions.launchAtLogin ? .primary : .secondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .liquidGlassCapsule(tint: actions.launchAtLogin ? Color.green.opacity(0.18) : nil, interactive: true, isDark: isDark)
            }
            .buttonStyle(TactilePressStyle())
            .help("开机自动启动 Vault Bar")

            Button {
                onClosePopover()
                PermissionManager.shared.presentOnboardingWindow { }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 9.5))
                        .foregroundColor(Color(red: 0.34, green: 0.72, blue: 1.0))
                    Text("权限")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 7.5)
                .padding(.vertical, 4.5)
                .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
            }
            .buttonStyle(TactilePressStyle())
            .help("检查并一键开启 Vault Bar 所需系统权限")

            // 一键热更新按钮（有新版时蓝光高亮提示，点击直接下载并自动替换重启）
            Button {
                if updater.isDownloading {
                    updater.cancelDownload()
                } else if updater.availableUpdate != nil {
                    updater.downloadAndInstallUpdate()
                } else {
                    updater.checkForUpdates(silent: false)
                }
            } label: {
                HStack(spacing: 3.5) {
                    if updater.isChecking || updater.isInstalling {
                        ProgressView().scaleEffect(0.45).frame(width: 10, height: 10)
                    } else {
                        Image(systemName: updater.availableUpdate != nil ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(updater.availableUpdate != nil ? .white : Color(red: 0.36, green: 0.76, blue: 1.0))
                    }
                    if updater.isDownloading {
                        Text("\(Int(updater.downloadProgress * 100))%")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    } else if updater.isInstalling {
                        Text("安装中")
                            .font(.system(size: 10, weight: .semibold))
                    } else if let upd = updater.availableUpdate {
                        Text("更新 v\(upd.version)")
                            .font(.system(size: 10, weight: .semibold))
                    } else {
                        Text("更新")
                            .font(.system(size: 10.5, weight: .medium))
                    }
                }
                .foregroundColor(updater.availableUpdate != nil || updater.isDownloading ? primaryCtaFg : .secondary)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4.5)
                .background(
                    Group {
                        if updater.availableUpdate != nil || updater.isDownloading {
                            Capsule().fill(primaryCtaFill)
                        } else {
                            Capsule().fill(Color.clear)
                        }
                    }
                )
                .liquidGlassCapsule(
                    tint: (updater.availableUpdate != nil || updater.isDownloading) ? Color.clear : nil,
                    interactive: true,
                    isDark: isDark
                )
            }
            .buttonStyle(TactilePressStyle())
            .help(updater.availableUpdate != nil ? "点击一键下载并自动安装最新版本（v\(updater.availableUpdate!.version)）" : "当前版本 v\(updater.currentVersion) · 点击检查新版本")

            Spacer()

            Menu {
                Section("展示形态") {
                    Button {
                        notch.setPresentationMode(.menuBar)
                    } label: {
                        HStack {
                            Text("经典菜单栏模式")
                            if notch.presentationMode == .menuBar { Image(systemName: "checkmark") }
                        }
                    }
                    Button {
                        onClosePopover()
                        notch.setPresentationMode(.notch)
                    } label: {
                        HStack {
                            Text("灵动刘海屏模式")
                            if notch.presentationMode == .notch { Image(systemName: "checkmark") }
                        }
                    }
                }
                Divider()
                if notch.presentationMode == .notch {
                    Button("灵动岛设置（尺寸 / 内容 / AI Token）…") {
                        notch.openSizeAdjustPanel()
                    }
                    Button {
                        notch.hoverToExpand.toggle()
                    } label: {
                        HStack {
                            Text("悬停自动展开（防误触）")
                            if notch.hoverToExpand { Image(systemName: "checkmark") }
                        }
                    }
                    Button("重置默认尺寸 (224×34)") {
                        notch.resetIslandDimensions()
                    }
                } else {
                    Section("菜单栏指标") {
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
                    }
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: notch.presentationMode == .notch ? "capsule.fill" : "menubar.rectangle")
                        .font(.system(size: 10))
                        .foregroundColor(notch.presentationMode == .notch ? Color(red: 0.25, green: 0.90, blue: 0.52) : .secondary)
                    Text(notch.presentationMode == .notch ? "刘海屏" : ui.statusMode.label)
                        .font(.system(size: 10.2, weight: .medium))
                }
                .foregroundColor(notch.presentationMode == .notch ? .primary : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .liquidGlassCapsule(tint: notch.presentationMode == .notch ? Color.green.opacity(0.16) : nil, interactive: true, isDark: isDark)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                onQuit()
            } label: {
                Text("退出")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
            }
            .buttonStyle(TactilePressStyle())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: - Components (v5 Smoked-Obsidian & Light-Ceramic Music Design System)
    /// 4 列硬件状态单元格：顶栏（精雕 SF 图标+指标名 与 副状态微胶囊）左右两侧分布；核心大数字与 12 格精密竖条刻度居中对齐
    func compactMetricCell(icon: String, title: String, value: String, sub: String, progress: Double, tint: Color) -> some View {
        let clamped = min(1.0, max(0.0, progress))
        return VStack(alignment: .center, spacing: 4) {
            // 顶栏两侧分布：左侧专属语义图标 + 名称，右侧紧凑副状态
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 9.2, weight: .bold))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 9.2, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.72))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(sub)
                    .font(.system(size: 8.0, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }

            Text(value)
                .font(.system(size: 15.5, weight: .bold, design: .rounded))
                .tracking(-0.35)
                .monospacedDigit()
                .foregroundColor(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.82)

            // 12 格高低错落精密竖条刻度（居中对齐 + 微光层次）
            HStack(spacing: 2.3) {
                ForEach(0..<12, id: \.self) { i in
                    let active = Double(i) / 12.0 < clamped
                    let tall = (i % 3 == 0)
                    Capsule()
                        .fill(active ? tint : (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.09)))
                        .frame(width: 2.2, height: tall ? 7.5 : 4.2)
                        .shadow(color: active ? tint.opacity(isDark ? 0.35 : 0.14) : .clear, radius: 1.5)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.horizontal, 7.5)
        .contentShape(Rectangle())
    }

    /// 一体化 4 格效率快手底座单元
    func quickDockTile(icon: String, title: String, focalTint: Color?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(focalTint != nil
                              ? focalTint!.opacity(isDark ? 0.22 : 0.14)
                              : (isDark ? Color.white.opacity(0.105) : Color.black.opacity(0.06)))
                        .frame(width: 25, height: 25)
                        .overlay(
                            Circle().stroke(focalTint != nil ? focalTint!.opacity(0.45) : hairline, lineWidth: 0.5)
                        )
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(focalTint ?? (isDark ? Color.white.opacity(0.90) : Color(red: 0.08, green: 0.09, blue: 0.12)))
                }
                Text(title)
                    .font(.system(size: 9.8, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.88))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6.8)
            .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle())
    }

    func sectionCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        sectionCard(title: title, icon: icon, trailing: { EmptyView() }, content: content)
    }

    func sectionCard<Trailing: View, Content: View>(
        title: String,
        icon: String,
        @ViewBuilder trailing: () -> Trailing,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.secondary.opacity(0.85))
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .tracking(-0.1)
                    .foregroundColor(.secondary.opacity(0.9))
                Spacer()
                trailing()
            }
            content()
        }
        .padding(9.5)
        .liquidGlassTray(cornerRadius: 17, isDark: isDark)
    }

    func actionTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(isDark ? 0.18 : 0.12))
                        .overlay(Circle().stroke(tint.opacity(0.36), lineWidth: 0.55))
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(tint)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 11.2, weight: .semibold))
                        .tracking(-0.1)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 9.4))
                        .foregroundColor(.secondary.opacity(0.88))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 9.5)
            .padding(.vertical, 7.5)
            .liquidGlassWell(cornerRadius: 12.5, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    func compactMaintainTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(isDark ? 0.18 : 0.12))
                        .overlay(Circle().stroke(tint.opacity(0.36), lineWidth: 0.55))
                        .frame(width: 26, height: 26)
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(tint)
                }
                Text(title)
                    .font(.system(size: 10.6, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 9.2, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle())
    }

    func snapTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4.5) {
                ZStack {
                    Circle()
                        .fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
                        .overlay(Circle().stroke(hairline, lineWidth: 0.5))
                        .frame(width: 26, height: 26)
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(isDark ? Color.white.opacity(0.90) : Color(red: 0.08, green: 0.09, blue: 0.12))
                }
                Text(title)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.88))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(TactilePressStyle())
    }

    /// 系统控制中心按键（随 4 套高审美风格自适应圆角、浮雕光影与高对比层次）
    func controlCenterTile(icon: String, title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        let theme = prefs.uiTheme
        let btnShape = RoundedRectangle(cornerRadius: theme.buttonCornerRadius, style: .continuous)
        let inkDark = Color(red: 0.065, green: 0.075, blue: 0.105)
        if theme == .liquidGlass {
            let deepIconColor: Color = {
                switch tint {
                case .orange: return Color(red: 0.90, green: 0.42, blue: 0.04)
                case .red:    return Color(red: 0.88, green: 0.18, blue: 0.22)
                case .purple, .indigo: return Color(red: 0.36, green: 0.26, blue: 0.90)
                case .teal:   return Color(red: 0.04, green: 0.62, blue: 0.48)
                default:      return Color(red: 0.00, green: 0.45, blue: 0.98)
                }
            }()
            return AnyView(
                Button(action: action) {
                    HStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(
                                    active
                                        ? (isDark ? Color.white : deepIconColor)
                                        : (isDark ? Color.white.opacity(0.16) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.10))
                                )
                                .frame(width: 21, height: 21)
                                .shadow(color: active ? (isDark ? .black.opacity(0.16) : deepIconColor.opacity(0.26)) : .clear, radius: 3, y: 1)
                            Image(systemName: icon)
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(active ? (isDark ? deepIconColor : .white) : (isDark ? Color.white.opacity(0.88) : inkDark.opacity(0.76)))
                        }
                        Text(title)
                            .font(.system(size: 10, weight: active ? .bold : .medium))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 5)
                    .padding(.trailing, 7)
                    .frame(maxWidth: .infinity)
                    .frame(height: 32)
                    .background(
                        Capsule().fill(
                            active
                                ? (isDark ? Color(red: 0.06, green: 0.075, blue: 0.105).opacity(0.42) : Color.white.opacity(0.95))
                                : (isDark ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.34) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.068))
                        )
                    )
                    .overlay(
                        Capsule()
                            .strokeBorder(
                                LinearGradient(
                                    colors: isDark
                                        ? [
                                            Color.white.opacity(active ? 0.56 : 0.34),
                                            Color.white.opacity(0.08),
                                            Color.white.opacity(active ? 0.30 : 0.18)
                                        ]
                                        : [
                                            Color(red: 0.10, green: 0.16, blue: 0.26).opacity(active ? 0.16 : 0.12),
                                            Color(red: 0.10, green: 0.16, blue: 0.26).opacity(active ? 0.10 : 0.08)
                                        ],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: active ? 0.85 : 0.72
                            )
                            .allowsHitTesting(false)
                    )
                    .shadow(color: (!isDark && active) ? Color.black.opacity(0.07) : .clear, radius: 4, y: 1.5)
                    .contentShape(Capsule())
                }
                .buttonStyle(TactilePressStyle())
            )
        }
        return AnyView(Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.6, weight: .semibold))
                    .foregroundColor(
                        active
                            ? primaryCtaFg
                            : (isDark ? Color.white.opacity(0.78) : inkDark.opacity(0.76))
                    )
                Text(title)
                    .font(.system(size: 10, weight: active ? .bold : .medium))
                    .foregroundColor(
                        active
                            ? primaryCtaFg
                            : (isDark ? Color.white.opacity(0.86) : inkDark.opacity(0.86))
                    )
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 31)
            .background(
                Group {
                    if active {
                        btnShape.fill(primaryCtaFill)
                    } else if theme == .opticPebble {
                        btnShape.fill(isDark ? Color.white.opacity(0.088) : Color(red: 0.925, green: 0.942, blue: 0.972))
                    } else if theme == .softClay {
                        btnShape.fill(
                            isDark
                                ? LinearGradient(colors: [Color(red: 0.20, green: 0.20, blue: 0.24), Color(red: 0.14, green: 0.14, blue: 0.18)], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [Color.white, Color(red: 0.92, green: 0.93, blue: 0.96)], startPoint: .top, endPoint: .bottom)
                        )
                    } else if theme == .editorialCard {
                        btnShape.fill(isDark ? Color.white.opacity(0.06) : Color(red: 0.945, green: 0.950, blue: 0.962))
                    } else {
                        btnShape.fill(
                            isDark
                                ? LinearGradient(colors: [Color.white.opacity(0.088), Color.white.opacity(0.048)], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [Color(red: 0.962, green: 0.968, blue: 0.980), Color(red: 0.930, green: 0.940, blue: 0.960)], startPoint: .top, endPoint: .bottom)
                        )
                    }
                }
            )
            .overlay(
                btnShape
                    .stroke(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(active ? 0.42 : (theme == .softClay ? 0.20 : 0.11)), Color.white.opacity(0.03)]
                                : [Color.white, Color.black.opacity(active ? 0.10 : 0.07)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: theme == .softClay ? 0.8 : 0.6
                    )
                    .allowsHitTesting(false)
            )
            .shadow(
                color: active
                    ? Color.black.opacity(isDark ? 0.22 : 0.14)
                    : Color.black.opacity(theme == .softClay ? (isDark ? 0.26 : 0.07) : (isDark ? 0.10 : 0.02)),
                radius: active ? 5 : (theme == .softClay ? 4 : 2),
                y: active ? 2 : (theme == .softClay ? 2 : 1)
            )
            .contentShape(btnShape)
        }
        .buttonStyle(TactilePressStyle()))
    }

    /// 音乐播放器右下 8 格竖条微距音柱音量胶囊（点击喇叭静音/恢复，拖动 8 格竖条实时丝滑调节播放器音量）
    func playerInlineVolumeSlider(accent: Color) -> some View {
        let inkPrimary: Color = isDark ? .white : Color(red: 0.075, green: 0.085, blue: 0.115)
        let ratio = min(1.0, max(0.0, music.playerVolume))
        return HStack(spacing: 4.5) {
            Button {
                music.setPlayerVolume(music.playerVolume > 0.02 ? 0.0 : 0.72)
            } label: {
                Image(systemName: music.playerVolume <= 0.02 ? "speaker.slash.fill" : (music.playerVolume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"))
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(music.playerVolume <= 0.02 ? .secondary : inkPrimary.opacity(0.78))
                    .frame(width: 13)
            }
            .buttonStyle(.plain)
            .help("点击静音/恢复 \(music.source.rawValue) 音量")

            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(0..<8, id: \.self) { i in
                        let lit = Double(i) / 8.0 < ratio && ratio > 0.01
                        Capsule()
                            .fill(lit ? inkPrimary.opacity(0.92) : (isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.14)))
                            .frame(width: 2.3, height: lit ? 8.5 : 5.2)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let frac = max(0, min(1, val.location.x / max(1, geo.size.width)))
                            music.setPlayerVolume(frac)
                        }
                )
            }
            .frame(width: 36, height: 11)
            .help("拖动调节 \(music.source.rawValue) 音量：\(Int(round(ratio * 100)))%")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))
        .overlay(Capsule().stroke(hairline, lineWidth: 0.5).allowsHitTesting(false))
    }

    /// 19 格精密竖条刻度光轨滑块（屏幕亮度 / 系统音量，支持点击图标切换与顺滑拖拽 0ms 响应）
    func precisionTickSlider(
        icon: String,
        title: String,
        value: Double,
        glowColor: Color,
        trackEndColor: Color,
        onIconTap: @escaping () -> Void,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        let clamped = max(0.0, min(1.0, value))
        let inkPrimary: Color = isDark ? .white : Color(red: 0.075, green: 0.085, blue: 0.115)
        let wellBg: Color = prefs.uiTheme == .liquidGlass
            ? (isDark ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.38) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.068))
            : (isDark ? Color(red: 0.060, green: 0.066, blue: 0.086) : Color(red: 0.950, green: 0.958, blue: 0.974))

        return ZStack {
            wellBg
            RadialGradient(
                colors: [glowColor.opacity((isDark ? 0.18 : 0.11) * clamped), Color.clear],
                center: UnitPoint(x: 0.15, y: 1.0),
                startRadius: 2,
                endRadius: 95
            )
            .allowsHitTesting(false)

            VStack(spacing: 5) {
                HStack(spacing: 5) {
                    Button(action: onIconTap) {
                        Image(systemName: icon)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundColor(glowColor)
                    }
                    .buttonStyle(.plain)
                    Text(title)
                        .font(.system(size: 9.8, weight: .semibold))
                        .foregroundColor(inkPrimary.opacity(0.86))
                    Spacer()
                    Text("\(Int(round(clamped * 100)))%")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(inkPrimary)
                }

                GeometryReader { geo in
                    let w = geo.size.width
                    let thumbX = max(5, min(w - 5, w * clamped))
                    ZStack(alignment: .leading) {
                        HStack(spacing: 0) {
                            ForEach(0..<19, id: \.self) { i in
                                let ratio = Double(i) / 18.0
                                let lit = ratio <= clamped
                                let major = (i % 6 == 0)
                                Capsule()
                                    .fill(lit
                                          ? glowColor.opacity(major ? 0.90 : 0.52)
                                          : (isDark ? Color.white.opacity(major ? 0.24 : 0.12) : Color.black.opacity(major ? 0.16 : 0.08)))
                                    .frame(width: major ? 1.8 : 1.3, height: major ? 8 : 5)
                                if i < 18 { Spacer(minLength: 0) }
                            }
                        }

                        Capsule()
                            .fill(LinearGradient(colors: [glowColor, trackEndColor], startPoint: .leading, endPoint: .trailing))
                            .frame(width: thumbX, height: 2.6)
                            .shadow(color: glowColor.opacity(isDark ? 0.72 : 0.25), radius: 4)

                        Circle()
                            .fill(Color.white)
                            .frame(width: 10.5, height: 10.5)
                            .overlay(Circle().stroke(glowColor.opacity(isDark ? 0.60 : 0.95), lineWidth: isDark ? 1.2 : 1.6))
                            .shadow(color: glowColor.opacity(isDark ? 0.75 : 0.20), radius: 4)
                            .shadow(color: .black.opacity(isDark ? 0.45 : 0.18), radius: 2, y: 1)
                            .offset(x: thumbX - 5.25)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                let frac = max(0.0, min(1.0, val.location.x / max(1, w)))
                                onChange(frac)
                            }
                    )
                }
                .frame(height: 12)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
        .frame(height: 39)
        .clipShape(RoundedRectangle(cornerRadius: 13.5, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 13.5, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isDark ? [Color.white.opacity(0.14), glowColor.opacity(0.22)] : [Color.white, Color.black.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.65
                )
                .allowsHitTesting(false)
        )
    }

}

private struct ThemedSurfaceCardModifier: ViewModifier {
    @ObservedObject var prefs: AppPreferencesManager = .shared
    let defaultCornerRadius: CGFloat
    let isDark: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        let theme = prefs.uiTheme
        let op = prefs.panelOpacity
        let r: CGFloat = (theme == .liquidGlass) ? max(22, defaultCornerRadius) : theme.cardCornerRadius
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)

        if theme == .liquidGlass {
            content
                .background {
                    shape.fill(
                        LinearGradient(
                            colors: isDark
                                ? [Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.34 * op), Color(red: 0.03, green: 0.04, blue: 0.07).opacity(0.42 * op)]
                                : [Color.white.opacity(0.86 * op), Color(red: 0.960, green: 0.972, blue: 0.990).opacity(0.82 * op)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .allowsHitTesting(false)
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.46), Color.white.opacity(0.08), Color.white.opacity(0.26)]
                                : [Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.13), Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
                }
                .shadow(color: isDark ? .clear : Color.black.opacity(0.05), radius: 6, y: 2)
        } else {
        content
            .background {
                ZStack {
                    switch theme {
                    case .liquidGlass:
                        EmptyView()

                    case .opticPebble:
                        // 光纹琉璃内盘：清透雾面玻璃 + 柔和内沿白雾光环（零杂乱棱纹）
                        OpticSmokyTrayBackground(cornerRadius: r, isDark: isDark)
                            .opacity(op)

                    case .softClay:
                        shape.fill(
                            isDark
                            ? LinearGradient(
                                colors: [Color(red: 0.172, green: 0.170, blue: 0.198).opacity(0.95 * op), Color(red: 0.125, green: 0.124, blue: 0.148).opacity(0.95 * op)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                              )
                            : LinearGradient(
                                colors: [Color.white.opacity(0.96 * op), Color(red: 0.935, green: 0.940, blue: 0.962).opacity(0.95 * op)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                              )
                        )

                    case .editorialCard:
                        shape.fill(
                            isDark
                                ? Color(red: 0.122, green: 0.126, blue: 0.142).opacity(0.94 * op)
                                : Color.white.opacity(0.96 * op)
                        )
                        // 极简卡片流顶部 1px 精致高光细线
                        VStack {
                            LinearGradient(
                                colors: [Color.clear, Color.white.opacity(isDark ? 0.22 : 0.85), Color.clear],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                            .frame(height: 1)
                            Spacer()
                        }
                        .clipShape(shape)
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay {
                shape.stroke(
                    LinearGradient(
                        colors: {
                            switch theme {
                            case .liquidGlass:
                                return isDark ? [Color.white.opacity(0.18), Color.white.opacity(0.05), Color.white.opacity(0.09)] : [Color.white, Color.black.opacity(0.065)]
                            case .opticPebble:
                                return isDark ? [Color(red: 0.80, green: 0.90, blue: 1.0).opacity(0.22), Color.white.opacity(0.07)] : [Color.white, Color(red: 0.42, green: 0.62, blue: 0.90).opacity(0.14)]
                            case .softClay:
                                return isDark ? [Color.white.opacity(0.24), Color.black.opacity(0.32)] : [Color.white, Color.black.opacity(0.09)]
                            case .editorialCard:
                                return isDark ? [Color.white.opacity(0.14), Color.white.opacity(0.07)] : [Color.black.opacity(0.08), Color.black.opacity(0.08)]
                            }
                        }(),
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: theme == .softClay ? 1.0 : 0.7
                )
                .allowsHitTesting(false)
            }
            .shadow(
                color: theme == .editorialCard
                    ? .black.opacity(isDark ? 0.14 : 0.035)
                    : (theme == .softClay ? .black.opacity(isDark ? 0.34 : 0.10) : .black.opacity(isDark ? 0.22 : 0.05)),
                radius: theme == .softClay ? 12 : (theme == .editorialCard ? 4 : 9),
                y: theme == .softClay ? 5 : (theme == .editorialCard ? 1.5 : 3)
            )
        }
    }
}

struct ConditionalGlassCardModifier: ViewModifier {
    let enabled: Bool
    let cornerRadius: CGFloat
    let isDark: Bool

    func body(content: Content) -> some View {
        if enabled {
            content.liquidGlassCard(cornerRadius: cornerRadius, isDark: isDark)
        } else {
            content
        }
    }
}

struct ThemedWellModifier: ViewModifier {
    let cornerRadius: CGFloat
    let isDark: Bool
    @ObservedObject private var prefs = AppPreferencesManager.shared

    func body(content: Content) -> some View {
        let theme = prefs.uiTheme
        let r: CGFloat = {
            switch theme {
            case .opticPebble:   return min(22, cornerRadius + 5)
            case .softClay:      return cornerRadius + 2
            case .editorialCard: return max(6, cornerRadius - 3)
            case .liquidGlass:   return cornerRadius
            }
        }()
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        return content
            .background {
                ZStack {
                    switch theme {
                    case .opticPebble:
                        shape.fill(
                            isDark
                            ? Color(red: 0.088, green: 0.122, blue: 0.178).opacity(0.68)
                            : Color(red: 0.925, green: 0.948, blue: 0.984).opacity(0.84)
                        )
                    case .softClay:
                        shape.fill(
                            isDark
                            ? Color(red: 0.145, green: 0.142, blue: 0.172).opacity(0.92)
                            : Color(red: 0.925, green: 0.930, blue: 0.955)
                        )
                    case .editorialCard:
                        shape.fill(
                            isDark
                            ? Color(red: 0.095, green: 0.098, blue: 0.114).opacity(0.92)
                            : Color(red: 0.956, green: 0.960, blue: 0.972)
                        )
                    case .liquidGlass:
                        shape.fill(
                            isDark
                            ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.36)
                            : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.065)
                        )
                    }
                }
                .allowsHitTesting(false)
            }
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: {
                            switch theme {
                            case .opticPebble:
                                return isDark
                                    ? [Color(red: 0.80, green: 0.90, blue: 1.0).opacity(0.24), Color.white.opacity(0.06)]
                                    : [Color.white, Color(red: 0.42, green: 0.62, blue: 0.90).opacity(0.16)]
                            case .softClay:
                                return isDark
                                    ? [Color.white.opacity(0.18), Color.black.opacity(0.32)]
                                    : [Color.white, Color.black.opacity(0.07)]
                            case .editorialCard:
                                return isDark
                                    ? [Color.white.opacity(0.13), Color.white.opacity(0.06)]
                                    : [Color.black.opacity(0.08), Color.black.opacity(0.08)]
                            case .liquidGlass:
                                return isDark
                                    ? [Color.white.opacity(0.11), Color.white.opacity(0.03)]
                                    : [Color.black.opacity(0.045), Color.white.opacity(0.65)]
                            }
                        }(),
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: theme == .opticPebble ? 0.75 : 0.55
                )
                .allowsHitTesting(false)
            )
    }
}

struct ThemedInteractiveCardModifier: ViewModifier {
    let cornerRadius: CGFloat
    let tint: Color?
    let isDark: Bool
    @ObservedObject private var prefs = AppPreferencesManager.shared

    @ViewBuilder
    func body(content: Content) -> some View {
        let theme = prefs.uiTheme
        let r: CGFloat = {
            switch theme {
            case .opticPebble:   return min(22, cornerRadius + 5)
            case .softClay:      return cornerRadius + 3
            case .editorialCard: return max(7, cornerRadius - 4)
            case .liquidGlass:   return max(16, cornerRadius + 2)
            }
        }()
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        if theme == .liquidGlass {
            content
                .background {
                    shape.fill(
                        tint != nil
                            ? tint!.opacity(isDark ? 0.34 : 0.18)
                            : (isDark ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.36) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.068))
                    )
                    .allowsHitTesting(false)
                }
                .overlay {
                    shape.strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.44), Color.white.opacity(0.08), Color.white.opacity(0.24)]
                                : [Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.14), Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
                }
                .contentShape(shape)
        } else {
        content
            .background {
                ZStack {
                    if let tint = tint {
                        shape.fill(
                            theme == .opticPebble
                            ? (isDark ? Color(red: 0.095, green: 0.132, blue: 0.192).opacity(0.76) : Color.white.opacity(0.88))
                            : (isDark ? Color(red: 0.115, green: 0.125, blue: 0.160).opacity(0.90) : Color.white)
                        )
                        shape.fill(tint.opacity(isDark ? 0.24 : 0.12))
                    } else {
                        switch theme {
                        case .opticPebble:
                            shape.fill(
                                LinearGradient(
                                    colors: isDark
                                    ? [Color(red: 0.13, green: 0.18, blue: 0.26).opacity(0.66), Color(red: 0.075, green: 0.105, blue: 0.155).opacity(0.74)]
                                    : [Color.white.opacity(0.92), Color(red: 0.91, green: 0.94, blue: 0.98).opacity(0.86)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        case .softClay:
                            shape.fill(
                                LinearGradient(
                                    colors: isDark
                                    ? [Color(red: 0.195, green: 0.192, blue: 0.230), Color(red: 0.140, green: 0.138, blue: 0.168)]
                                    : [Color.white, Color(red: 0.930, green: 0.936, blue: 0.962)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                        case .editorialCard:
                            shape.fill(isDark ? Color(red: 0.112, green: 0.116, blue: 0.134).opacity(0.92) : Color.white.opacity(0.95))
                        case .liquidGlass:
                            shape.fill(
                                isDark
                                ? LinearGradient(colors: [Color.white.opacity(0.088), Color.white.opacity(0.048)], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [Color(red: 0.968, green: 0.973, blue: 0.985), Color(red: 0.942, green: 0.948, blue: 0.966)], startPoint: .top, endPoint: .bottom)
                            )
                        }
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? (theme == .opticPebble ? 0.08 : 0.05) : 0.36), Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                }
                .allowsHitTesting(false)
            }
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: {
                            if let t = tint {
                                return [t.opacity(isDark ? 0.45 : 0.35), Color.white.opacity(0.05)]
                            }
                            switch theme {
                            case .opticPebble:
                                return isDark
                                    ? [Color(red: 0.82, green: 0.91, blue: 1.0).opacity(0.24), Color.white.opacity(0.07)]
                                    : [Color.white, Color(red: 0.42, green: 0.62, blue: 0.90).opacity(0.16)]
                            case .softClay:
                                return isDark ? [Color.white.opacity(0.22), Color.black.opacity(0.30)] : [Color.white, Color.black.opacity(0.08)]
                            case .editorialCard:
                                return isDark ? [Color.white.opacity(0.14), Color.white.opacity(0.06)] : [Color.black.opacity(0.08), Color.black.opacity(0.08)]
                            case .liquidGlass:
                                return isDark ? [Color.white.opacity(0.14), Color.white.opacity(0.04)] : [Color.white, Color.black.opacity(0.06)]
                            }
                        }(),
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: theme == .opticPebble ? 0.75 : 0.6
                )
                .allowsHitTesting(false)
            )
            .contentShape(shape)
        }
    }
}

struct ThemedCapsuleModifier: ViewModifier {
    let tint: Color?
    let clear: Bool
    let isDark: Bool
    @ObservedObject private var prefs = AppPreferencesManager.shared

    @ViewBuilder
    func body(content: Content) -> some View {
        let theme = prefs.uiTheme
        if theme == .liquidGlass {
            content
                .background {
                    Capsule().fill(
                        tint != nil
                            ? tint!
                            : (isDark
                               ? Color(red: 0.04, green: 0.05, blue: 0.08).opacity(clear ? 0.32 : 0.40)
                               : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(clear ? 0.075 : 0.09))
                    )
                    .allowsHitTesting(false)
                }
                .overlay {
                    Capsule().strokeBorder(
                        LinearGradient(
                            colors: isDark
                                ? [Color.white.opacity(0.56), Color.white.opacity(0.10), Color.white.opacity(0.34)]
                                : [Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.16), Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.10)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.8
                    )
                    .allowsHitTesting(false)
                }
                .contentShape(Capsule())
        } else {
        content
            .background {
                if let tint = tint {
                    Capsule().fill(tint)
                        .allowsHitTesting(false)
                } else if theme == .opticPebble {
                    OpticRefractivePillBackground(isDark: isDark)
                        .allowsHitTesting(false)
                } else if clear {
                    Capsule().fill(isDark ? Color(red: 0.055, green: 0.060, blue: 0.080).opacity(0.84) : Color(red: 0.935, green: 0.942, blue: 0.960))
                        .allowsHitTesting(false)
                } else {
                    Capsule().fill(
                        isDark
                        ? LinearGradient(
                            colors: [Color.white.opacity(0.095), Color.white.opacity(0.055)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        : LinearGradient(
                            colors: [Color(red: 0.964, green: 0.970, blue: 0.982), Color(red: 0.934, green: 0.942, blue: 0.962)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .allowsHitTesting(false)
                }
            }
            .overlay(
                Capsule()
                    .stroke(
                        LinearGradient(
                            colors: isDark
                            ? [Color.white.opacity(tint != nil ? 0.24 : (theme == .opticPebble ? 0.24 : 0.15)), Color.white.opacity(0.04)]
                            : [Color.white, Color.black.opacity(0.065)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.58
                    )
                    .allowsHitTesting(false)
            )
            .contentShape(Capsule())
        }
    }
}

extension View {
    /// 全局响应式卡片修饰器（随 4 套主界面设计语言自动切换圆角与材质）
    func liquidGlassCard(cornerRadius: CGFloat = 20, isDark: Bool) -> some View {
        self.modifier(ThemedSurfaceCardModifier(defaultCornerRadius: cornerRadius, isDark: isDark))
    }

    /// 全局响应式分组托盘（与主卡片保持 100% 风格一致）
    func liquidGlassTray(cornerRadius: CGFloat = 19, isDark: Bool) -> some View {
        self.modifier(ThemedSurfaceCardModifier(defaultCornerRadius: cornerRadius, isDark: isDark))
    }

    /// 全局响应式内嵌槽（随 4 套主题自动切换圆角与雾面/雕塑/极简材质）
    func liquidGlassWell(cornerRadius: CGFloat = 11, isDark: Bool) -> some View {
        self.modifier(ThemedWellModifier(cornerRadius: cornerRadius, isDark: isDark))
    }

    /// 全局响应式交互磁贴（用于应用图标卡片 / 清理工具磁贴 / 拖放区）
    func liquidGlassInteractiveCard(cornerRadius: CGFloat = 13, tint: Color? = nil, isDark: Bool) -> some View {
        self.modifier(ThemedInteractiveCardModifier(cornerRadius: cornerRadius, tint: tint, isDark: isDark))
    }

    /// 全局响应式雕塑胶囊按钮（光纹琉璃下自动切换为左亮右雾折射胶囊）
    func liquidGlassCapsule(tint: Color? = nil, clear: Bool = false, interactive: Bool = true, isDark: Bool) -> some View {
        self.modifier(ThemedCapsuleModifier(tint: tint, clear: clear, isDark: isDark))
    }

    /// 分段标签选中滑块（v5 高对比象牙白/曜石黑雕塑胶囊，全区域可点且边缘纯净无竖线）
    @ViewBuilder
    func liquidGlassMorphThumb(active: Bool, id: String, in namespace: Namespace.ID, isDark: Bool) -> some View {
        self
            .background {
                if active {
                    if AppPreferencesManager.shared.uiTheme == .liquidGlass {
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: isDark
                                        ? [Color.white.opacity(0.24), Color.white.opacity(0.12)]
                                        : [Color.white.opacity(0.92), Color.white.opacity(0.76)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .overlay(
                                Capsule()
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [Color.white.opacity(isDark ? 0.68 : 1.0), Color.white.opacity(0.14), Color.white.opacity(isDark ? 0.36 : 0.72)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 0.75
                                    )
                            )
                            .matchedGeometryEffect(id: id, in: namespace)
                            .allowsHitTesting(false)
                    } else {
                        Capsule()
                            .fill(
                                isDark
                                ? LinearGradient(colors: [Color.white, Color(white: 0.92)], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [Color(red: 0.14, green: 0.15, blue: 0.20), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)
                            )
                            .shadow(color: .black.opacity(isDark ? 0.26 : 0.14), radius: 5, y: 1.5)
                            .matchedGeometryEffect(id: id, in: namespace)
                            .allowsHitTesting(false)
                    }
                } else {
                    Capsule().fill(Color.clear)
                }
            }
            .contentShape(Capsule())
    }
}

private struct PopoverTopChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

private struct PopoverBottomChromeHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

private struct PopoverOverviewBodyHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next > 0 { value = next }
    }
}

extension Color {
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
