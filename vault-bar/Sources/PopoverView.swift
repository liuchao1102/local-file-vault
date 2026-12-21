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
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var glassMorphNS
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

    private var visibleTabs: [BarTab] {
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
    private var preferredPopoverHeight: CGFloat {
        let exact = max(340, min(842, ceil(ui.topChromeHeight + ui.overviewBodyHeight + ui.bottomChromeHeight)))
        if ui.showStickyNotesModal || ui.showTranslatorModal || ui.showDesktopWidgetsModal || ui.showWiFiModal || ui.showBluetoothModal || ui.showAirDropModal {
            return max(672, min(780, exact))
        }
        guard ui.selectedTab == .overview else {
            return max(668, min(780, exact))
        }
        return exact
    }

    private var isDark: Bool { actions.isDarkAppearance }

    // 深色模式：真正通透的 Apple 曜石磨砂玻璃底（极低不透明度，让背后壁纸/窗口自然透出柔光，杜绝发灰）
    private var frostedBackdropOverlay: some View {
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
    private var cardBg: LinearGradient {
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
    private var cardSpecularRim: LinearGradient {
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

    private var tileSpecularRim: LinearGradient {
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
    private var subCardBg: Color {
        isDark ? Color.white.opacity(0.064) : Color(red: 0.946, green: 0.952, blue: 0.968)
    }

    private var cardStroke: Color {
        isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.065)
    }

    private var hairline: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)
    }

    // 动态主题主行动前景色 / 背景色（随 5 套整机 UI 皮肤实时切换）
    private var primaryCtaFg: Color {
        prefs.uiTheme.primaryCtaForeground(isDark: isDark)
    }

    private var primaryCtaFill: LinearGradient {
        prefs.uiTheme.primaryCtaGradient(isDark: isDark)
    }

    // 边缘羽化光学分割线（杜绝硬直灰线割裂液态玻璃连续感）
    private var featheredHairline: some View {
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
    private var activeThemeAccent: Color {
        if let fixed = prefs.uiTheme.fixedAccent { return fixed }
        return music.hasActiveTrack ? music.artworkAccent : Color(red: 0.24, green: 0.62, blue: 1.0)
    }

    @ViewBuilder
    private var liquidPopoverBackdrop: some View {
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
    private func wrapLiquidGlassContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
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
    private var headerBar: some View {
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
                    Image(systemName: "cube.fill")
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
    private var tabBar: some View {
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
    private func overviewTab(viewportHeight: CGFloat) -> some View {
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
    private var musicPlayerCard: some View {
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
    private var audioBluetoothCompactButton: some View {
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
    private func quickMiniTile(icon: String, title: String, tint: Color, action: @escaping () -> Void) -> some View {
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

    // MARK: - 快捷多语种翻译弹窗（高对比曜石磨砂底，杜绝穿透遮挡异常）
    private var translatorModalOverlay: some View {
        let trAccent = Color(red: 0.42, green: 0.58, blue: 1.0)
        return ZStack {
            Color.black.opacity(prefs.uiTheme == .liquidGlass ? (isDark ? 0.34 : 0.16) : (isDark ? 0.62 : 0.30))
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showTranslatorModal = false }
                }

            VStack(spacing: 11) {
                HStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(trAccent.opacity(isDark ? 0.20 : 0.12))
                            .overlay(Circle().stroke(trAccent.opacity(0.38), lineWidth: 0.6))
                        Image(systemName: "character.bubble.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(trAccent)
                    }
                    .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 6) {
                            Text("快捷翻译")
                                .font(.system(size: 13.5, weight: .bold))
                            if !actions.translateLatencyLabel.isEmpty {
                                Text(actions.translateLatencyLabel)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Color.green.opacity(0.18)))
                                    .foregroundColor(Color(red: 0.22, green: 0.86, blue: 0.58))
                            }
                        }
                        Text(actions.translateDetectedLabel.isEmpty ? "支持中/英/日/韩/法/德/西/俄 · 输入自动极速译" : "已识别源语言：\(actions.translateDetectedLabel)")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { ui.showTranslatorModal = false }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())
                }

                // 语言选择栏 + 雕塑互换胶囊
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
                            .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                    }
                    .buttonStyle(TactilePressStyle())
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
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .liquidGlassWell(cornerRadius: 12, isDark: isDark)

                // 原文输入槽
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("原文")
                            .font(.system(size: 10, weight: .semibold))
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
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(trAccent)

                        if !actions.translateInput.isEmpty {
                            Button("清空") {
                                actions.translateInput = ""
                                actions.translateOutput = ""
                                actions.translateDetectedLabel = ""
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                        }
                    }

                    TextEditor(text: $actions.translateInput)
                        .font(.system(size: 12))
                        .scrollContentBackground(.hidden)
                        .padding(7)
                        .frame(height: 82)
                        .liquidGlassWell(cornerRadius: 12, isDark: isDark)
                        .onChange(of: actions.translateInput) { _, _ in
                            actions.scheduleAutoTranslate()
                        }
                }

                // 翻译操作按钮（雕塑截屏翻译胶囊 + 高对比象牙白/曜石黑主行动胶囊）
                HStack(spacing: 8) {
                    Button {
                        actions.captureAndTranslate(
                            onClosePopover: onClosePopover,
                            onReopenTranslator: {
                                ui.selectedTab = .overview
                                ui.showTranslatorModal = true
                                onOpenPopover()
                            }
                        )
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "viewfinder")
                                .font(.system(size: 11, weight: .semibold))
                            Text("截屏翻译")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .foregroundColor(.primary)
                        .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                    }
                    .buttonStyle(TactilePressStyle())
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
                                .font(.system(size: 11.5, weight: .bold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .foregroundColor(primaryCtaFg)
                        .background(Capsule().fill(primaryCtaFill))
                        .shadow(color: .black.opacity(isDark ? 0.28 : 0.16), radius: 7, y: 2.5)
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(actions.isTranslating)
                }

                // 译文结果槽
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("译文")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(.secondary)
                        Spacer()
                        if !actions.translateOutput.isEmpty {
                            Button {
                                clipboard.copyPlain(actions.translateOutput)
                                clipboard.insert(content: actions.translateOutput, kind: "text")
                                actions.showToast("已复制译文到剪贴板")
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "doc.on.doc").font(.system(size: 9.5))
                                    Text("复制译文").font(.system(size: 10, weight: .semibold))
                                }
                                .foregroundColor(Color(red: 0.22, green: 0.86, blue: 0.58))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ScrollView(.vertical, showsIndicators: false) {
                        Text(actions.translateOutput.isEmpty ? "翻译结果将显示在这里…" : actions.translateOutput)
                            .font(.system(size: 12))
                            .foregroundColor(actions.translateOutput.isEmpty ? .secondary.opacity(0.65) : .primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8.5)
                    }
                    .frame(height: 88)
                    .liquidGlassWell(cornerRadius: 12, isDark: isDark)
                }
            }
            .padding(16)
            .frame(width: 392)
            .background(
                Group {
                    if prefs.uiTheme == .liquidGlass {
                        UnifiedLiquidGlassSheetBackdrop(isDark: isDark, cornerRadius: 24, tintAccent: trAccent, opacityFactor: prefs.panelOpacity)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(
                                    isDark
                                    ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158), Color(red: 0.080, green: 0.088, blue: 0.114)], startPoint: .top, endPoint: .bottom)
                                    : LinearGradient(colors: [Color.white, Color(red: 0.982, green: 0.986, blue: 0.996)], startPoint: .top, endPoint: .bottom)
                                )
                            RadialGradient(
                                colors: [trAccent.opacity(isDark ? 0.16 : 0.08), Color.clear],
                                center: UnitPoint(x: 0.2, y: 0.0),
                                startRadius: 8,
                                endRadius: 220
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
            .transition(.scale(scale: 0.94).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    // MARK: - 苹果原生控制中心风格 Wi-Fi / 蓝牙 / 隔空投送 统一弹层（与桌面小组件浮窗 100% 样式一致）
    private func appleConnectivityOverlay(kind: AppleConnectivityKind, onDismiss: @escaping () -> Void) -> some View {
        ZStack {
            Color.black.opacity(prefs.uiTheme == .liquidGlass ? (isDark ? 0.28 : 0.14) : (isDark ? 0.50 : 0.24))
                .contentShape(Rectangle())
                .onTapGesture {
                    onDismiss()
                }

            AppleConnectivityPanelView(
                kind: kind,
                actions: actions,
                audioBT: audioBT,
                uiState: ui.appleFlyoutUI,
                showBackdropShell: true,
                onRequestKeyFocus: {},
                onDismiss: onDismiss
            )
            .shadow(color: .black.opacity(isDark ? 0.56 : 0.20), radius: 26, y: 10)
            .transition(.scale(scale: 0.94).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    // MARK: - 桌面小组件中心弹窗（全部 11 个核心模块：展示真实小组件实时外观预览，所见即所得，未开启 0 内存）
    private var desktopWidgetsModalOverlay: some View {
        let mint = Color(red: 0.22, green: 0.86, blue: 0.54)

        return ZStack {
            Color.black.opacity(prefs.uiTheme == .liquidGlass ? (isDark ? 0.34 : 0.16) : (isDark ? 0.62 : 0.30))
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showDesktopWidgetsModal = false }
                }

            VStack(spacing: 11) {
                HStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(mint.opacity(isDark ? 0.20 : 0.14))
                            .overlay(Circle().stroke(mint.opacity(0.45), lineWidth: 0.65))
                        Image(systemName: "square.grid.2x2.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(mint)
                    }
                    .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("桌面小组件中心")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(.primary)
                        Text("已放置 \(widgets.activeKinds.count) / \(DesktopWidgetKind.allCases.count) 个 · 所见即所得实时预览")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { ui.showDesktopWidgetsModal = false }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())
                }

                ScrollView(showsIndicators: false) {
                    LazyVStack(spacing: 12) {
                        ForEach(DesktopWidgetKind.allCases) { kind in
                            desktopWidgetGalleryItem(kind: kind)
                        }
                    }
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 452)

                HStack(spacing: 8) {
                    Button {
                        widgets.arrangeAllCleanly()
                        actions.showToast("已将桌面小组件整齐靠右排列")
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "rectangle.grid.1x2.fill").font(.system(size: 10))
                            Text("整齐排列").font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(widgets.activeKinds.isEmpty)
                    .opacity(widgets.activeKinds.isEmpty ? 0.45 : 1)

                    Button {
                        widgets.removeAllWidgets()
                        actions.showToast("已清空全部桌面小组件并释放内存")
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash").font(.system(size: 10))
                            Text("全部移除（0 内存）").font(.system(size: 11, weight: .semibold))
                        }
                        .foregroundColor(Color(red: 1.0, green: 0.42, blue: 0.46))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
                        .background(Capsule().fill(Color.red.opacity(isDark ? 0.16 : 0.10)))
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(widgets.activeKinds.isEmpty)
                    .opacity(widgets.activeKinds.isEmpty ? 0.45 : 1)
                }

                Text("提示：下方即为小组件放置到桌面后的真实样式；右键桌面组件可调透明度、锁定位置或置顶悬浮。")
                    .font(.system(size: 9.5))
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(14)
            .frame(width: 416)
            .background(
                Group {
                    if prefs.uiTheme == .liquidGlass {
                        UnifiedLiquidGlassSheetBackdrop(isDark: isDark, cornerRadius: 24, opacityFactor: prefs.panelOpacity)
                    } else {
                        ZStack {
                            VisualEffectBackdrop(isDark: isDark)
                            (isDark
                             ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.92), Color(red: 0.078, green: 0.086, blue: 0.112).opacity(0.92)], startPoint: .top, endPoint: .bottom)
                             : LinearGradient(colors: [Color.white.opacity(0.96), Color(red: 0.980, green: 0.984, blue: 0.995).opacity(0.96)], startPoint: .top, endPoint: .bottom))
                        }
                    }
                }
            )
            .clipShape(RoundedRectangle(cornerRadius: prefs.uiTheme == .liquidGlass ? 24 : 20, style: .continuous))
            .overlay(
                Group {
                    if prefs.uiTheme != .liquidGlass {
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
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
            .transition(.scale(scale: 0.94).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    private func desktopWidgetGalleryItem(kind: DesktopWidgetKind) -> some View {
        let on = widgets.isActive(kind)
        let curSize = widgets.widgetSize(for: kind)
        let sz = kind.size(for: curSize)
        let maxW: CGFloat = 356
        let scale = min(1.0, maxW / sz.width)
        let scaledW = round(sz.width * scale)
        let scaledH = round(sz.height * scale)

        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: kind.icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(kind.accentColor)
                Text(kind.title)
                    .font(.system(size: 11.8, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()

                // 小尺寸 1×1 / 大尺寸 一键切换胶囊
                HStack(spacing: 2) {
                    ForEach(DesktopWidgetSize.allCases) { ws in
                        let sel = (curSize == ws)
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                widgets.setWidgetSize(ws, for: kind)
                            }
                        } label: {
                            Text(ws.shortTitle)
                                .font(.system(size: 9.5, weight: sel ? .bold : .medium))
                                .foregroundColor(sel ? primaryCtaFg : .secondary)
                                .padding(.horizontal, 7.5)
                                .padding(.vertical, 3)
                                .background(
                                    Group {
                                        if sel { Capsule().fill(primaryCtaFill) }
                                        else { Color.clear }
                                    }
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2)
                .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))

                Button {
                    widgets.toggleWidget(kind)
                    actions.showToast(widgets.isActive(kind) ? "已将「\(kind.title)」放到桌面" : "已移除「\(kind.title)」并释放内存")
                } label: {
                    Text(on ? "✓ 已放置" : "+ 放桌面")
                        .font(.system(size: 9.8, weight: .bold))
                        .foregroundColor(on ? primaryCtaFg : kind.accentColor)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            Group {
                                if on {
                                    Capsule().fill(primaryCtaFill)
                                } else {
                                    Capsule().fill(kind.accentColor.opacity(isDark ? 0.18 : 0.13))
                                }
                            }
                        )
                }
                .buttonStyle(TactilePressStyle())
            }

            // 真实桌面小组件实时预览（1:1 复刻实际放置到桌面后的大小与形态，点击卡片亦可快捷切换放置）
            DesktopWidgetCardView(
                kind: kind,
                widgetManager: widgets,
                monitor: monitor,
                music: music,
                actions: actions,
                cleaner: cleaner,
                audioBT: audioBT,
                clipboard: clipboard,
                vault: vault,
                lanShare: lanShare,
                appLauncher: appLauncher,
                aiToken: aiToken,
                onOpenMainPanel: {},
                onOpenTranslator: {},
                onOpenWidgetCenter: {},
                onOpenNotchConfig: {},
                isPreviewMode: true,
                previewSizeOverride: curSize
            )
            .scaleEffect(scale)
            .frame(width: scaledW, height: scaledH)
            .allowsHitTesting(false)
            .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .onTapGesture {
                widgets.toggleWidget(kind)
                actions.showToast(widgets.isActive(kind) ? "已将「\(kind.title)」放到桌面" : "已移除「\(kind.title)」并释放内存")
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isDark ? Color.white.opacity(0.035) : Color.black.opacity(0.028))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(on ? kind.accentColor.opacity(0.55) : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)), lineWidth: on ? 1.0 : 0.6)
                .allowsHitTesting(false)
        )
    }

    // MARK: - 多便签与桌面悬浮便签工作台弹窗（v5 烟熏曜石 / 陶瓷微光实感工作台）
    private var stickyNotesModalOverlay: some View {
        let activeNote = stickyNotes.selectedNoteId.flatMap { stickyNotes.note(by: $0) } ?? stickyNotes.sortedNotes.first
        let palette = StickyNotePalette.from(activeNote?.colorKey ?? "amber")

        return ZStack {
            Color.black.opacity(prefs.uiTheme == .liquidGlass ? (isDark ? 0.34 : 0.16) : (isDark ? 0.62 : 0.30))
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showStickyNotesModal = false }
                }

            VStack(spacing: 10.5) {
                // 顶栏：色标徽章 + 标题 + 高对比新建胶囊 + 关闭圆钮
                HStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(palette.accent.opacity(isDark ? 0.20 : 0.14))
                            .overlay(Circle().stroke(palette.accent.opacity(0.45), lineWidth: 0.65))
                        Image(systemName: "note.text")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(palette.accent)
                    }
                    .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("随手便签（\(stickyNotes.notes.count)）")
                            .font(.system(size: 13.5, weight: .bold))
                        Text("自动本地保存 · 可一键固定为桌面悬浮窗")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button {
                        let nextColors = StickyNotePalette.allCases.map(\.rawValue)
                        let pick = nextColors[stickyNotes.notes.count % nextColors.count]
                        _ = stickyNotes.createNote(colorKey: pick)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                            Text("新建").font(.system(size: 10.5, weight: .bold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .foregroundColor(primaryCtaFg)
                        .background(Capsule().fill(primaryCtaFill))
                        .shadow(color: .black.opacity(isDark ? 0.22 : 0.12), radius: 4, y: 1.5)
                    }
                    .buttonStyle(TactilePressStyle())

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { ui.showStickyNotesModal = false }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())
                }

                // 多便签自适应 3 列胶囊网格（超过 9 条支持纵向顺滑滚动）
                let noteItems = stickyNotes.sortedNotes
                let gridContent = LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3),
                    spacing: 6
                ) {
                    ForEach(noteItems) { item in
                        let p = StickyNotePalette.from(item.colorKey)
                        let selected = item.id == activeNote?.id
                        let itemFloating = stickyNotes.floatingNoteIds.contains(item.id)
                        Button {
                            stickyNotes.selectedNoteId = item.id
                        } label: {
                            HStack(spacing: 4.5) {
                                Circle()
                                    .fill(p.accent)
                                    .frame(width: 6.5, height: 6.5)
                                    .shadow(color: p.accent.opacity(selected ? 0.7 : 0), radius: 3)
                                if item.pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 7.5))
                                        .foregroundColor(selected ? primaryCtaFg.opacity(0.75) : p.accent)
                                }
                                Text(item.title.isEmpty ? "未命名" : item.title)
                                    .font(.system(size: 10.2, weight: selected ? .bold : .medium))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 0)
                                if itemFloating {
                                    Image(systemName: "macwindow")
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundColor(selected ? primaryCtaFg.opacity(0.85) : p.accent)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 6)
                            .background(
                                Group {
                                    if selected {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(primaryCtaFill)
                                    } else {
                                        RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isDark ? Color.white.opacity(0.065) : Color(red: 0.946, green: 0.952, blue: 0.968))
                                    }
                                }
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(selected ? Color.clear : (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.055)), lineWidth: 0.55)
                            )
                            .foregroundColor(selected ? primaryCtaFg : .secondary)
                        }
                        .buttonStyle(TactilePressStyle())
                        .contextMenu {
                            Button(itemFloating ? "取消桌面悬浮" : "固定为桌面悬浮窗") {
                                stickyNotes.toggleFloatingWindow(id: item.id)
                            }
                            Button(item.pinned ? "取消置顶" : "置顶该便签") {
                                stickyNotes.togglePin(id: item.id)
                            }
                            Divider()
                            Button("删除便签", role: .destructive) {
                                stickyNotes.deleteNote(id: item.id)
                                actions.showToast("已删除便签")
                            }
                        }
                    }
                }
                .padding(.vertical, 1)

                if noteItems.count > 9 {
                    ScrollView(.vertical, showsIndicators: true) {
                        gridContent
                    }
                    .frame(height: 98)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    gridContent
                }

                if let note = activeNote {
                    let isFloating = stickyNotes.floatingNoteIds.contains(note.id)

                    VStack(spacing: 8.5) {
                        // 标题 + 6 色精致切换点（原生 NSTextField，杜绝中文输入法打字撤回）
                        HStack(spacing: 8) {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 7.5, height: 7.5)
                                .shadow(color: palette.accent.opacity(0.7), radius: 3)

                            NativeNoteTitleField(
                                noteId: note.id,
                                text: note.title,
                                placeholder: "输入便签标题…",
                                isDark: isDark,
                                fontSize: 13
                            ) { newTitle in
                                stickyNotes.updateNote(id: note.id, title: newTitle)
                            }
                            .frame(height: 22)

                            HStack(spacing: 5) {
                                ForEach(StickyNotePalette.allCases, id: \.rawValue) { p in
                                    Button {
                                        stickyNotes.updateNote(id: note.id, colorKey: p.rawValue)
                                    } label: {
                                        Circle()
                                            .fill(p.accent)
                                            .frame(width: note.colorKey == p.rawValue ? 11.5 : 8.5, height: note.colorKey == p.rawValue ? 11.5 : 8.5)
                                            .overlay(Circle().stroke(Color.white.opacity(note.colorKey == p.rawValue ? 0.95 : 0), lineWidth: 1.4))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Rectangle().fill(palette.accent.opacity(0.28)).frame(height: 0.65)

                        NativeNoteTextView(
                            noteId: note.id,
                            text: note.content,
                            isDark: isDark,
                            fontSize: 12.2
                        ) { newContent in
                            stickyNotes.updateNote(id: note.id, content: newContent)
                        }
                        .frame(height: 188)
                        .padding(5)
                        .liquidGlassWell(cornerRadius: 11, isDark: isDark)

                        // 底部操作栏：桌面悬浮 / 置顶 / 复制 / 存 Vault / 删除
                        HStack(spacing: 6) {
                            Button {
                                stickyNotes.toggleFloatingWindow(id: note.id)
                                actions.showToast(isFloating ? "已关闭桌面悬浮窗" : "已固定到桌面悬浮显示")
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: isFloating ? "macwindow.badge.plus" : "macwindow")
                                        .font(.system(size: 10.5, weight: .bold))
                                    Text(isFloating ? "取消悬浮" : "桌面悬浮")
                                        .font(.system(size: 10.5, weight: .bold))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5.5)
                                .foregroundColor(isFloating ? primaryCtaFg : .primary)
                                .background(
                                    Group {
                                        if isFloating {
                                            Capsule().fill(primaryCtaFill)
                                        } else {
                                            Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06))
                                        }
                                    }
                                )
                            }
                            .buttonStyle(TactilePressStyle())

                            Button {
                                stickyNotes.togglePin(id: note.id)
                            } label: {
                                Image(systemName: note.pinned ? "pin.fill" : "pin")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(note.pinned ? palette.accent : .secondary)
                                    .frame(width: 27, height: 25)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help(note.pinned ? "取消置顶" : "置顶该便签")

                            Button {
                                let txt = [note.title, note.content].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.joined(separator: "\n")
                                clipboard.copyPlain(txt)
                                actions.showToast("已复制便签内容")
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(.primary)
                                    .frame(width: 27, height: 25)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("复制便签全文")

                            Button {
                                let safeTitle = (note.title.isEmpty ? "便签" : note.title)
                                    .replacingOccurrences(of: "/", with: "-")
                                    .replacingOccurrences(of: ":", with: "-")
                                let tmpURL = URL(fileURLWithPath: "/tmp/\(safeTitle).md")
                                let md = "# \(note.title)\n\n\(note.content)\n"
                                try? md.write(to: tmpURL, atomically: true, encoding: .utf8)
                                vault.importFiles([tmpURL]) { msg in
                                    try? FileManager.default.removeItem(at: tmpURL)
                                    actions.showToast("便签已归档至 Vault · \(msg)")
                                }
                            } label: {
                                HStack(spacing: 3.5) {
                                    Image(systemName: "archivebox.fill").font(.system(size: 9.5))
                                    Text("存Vault").font(.system(size: 10, weight: .semibold))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5.5)
                                .foregroundColor(.primary)
                                .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("导出为 Markdown 并存入 Vault 文件库")

                            Spacer()

                            Button {
                                requestConfirm(
                                    title: "确认删除该便签？",
                                    message: "「\(note.title.isEmpty ? "未命名便签" : note.title)」删除后将无法恢复。",
                                    confirmLabel: "删除便签",
                                    isDestructive: true
                                ) {
                                    stickyNotes.deleteNote(id: note.id)
                                    actions.showToast("已删除便签")
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(Color(red: 1.0, green: 0.38, blue: 0.42))
                                    .frame(width: 27, height: 25)
                                    .background(Capsule().fill(Color.red.opacity(isDark ? 0.16 : 0.10)))
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("删除该便签")
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(
                                prefs.uiTheme == .liquidGlass
                                ? (isDark ? Color.white.opacity(0.075) : Color.white.opacity(0.42))
                                : (isDark ? Color(red: 0.080, green: 0.086, blue: 0.112) : Color(red: 0.972, green: 0.976, blue: 0.988))
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .stroke(
                                prefs.uiTheme == .liquidGlass
                                ? Color.white.opacity(isDark ? 0.20 : 0.68)
                                : palette.accent.opacity(isDark ? 0.34 : 0.28),
                                lineWidth: 0.75
                            )
                            .allowsHitTesting(false)
                    )
                }
            }
            .padding(16)
            .frame(width: 404)
            .background(
                Group {
                    if prefs.uiTheme == .liquidGlass {
                        UnifiedLiquidGlassSheetBackdrop(isDark: isDark, cornerRadius: 24, tintAccent: palette.accent, opacityFactor: prefs.panelOpacity)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(
                                    isDark
                                    ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158), Color(red: 0.080, green: 0.088, blue: 0.114)], startPoint: .top, endPoint: .bottom)
                                    : LinearGradient(colors: [Color.white, Color(red: 0.982, green: 0.986, blue: 0.996)], startPoint: .top, endPoint: .bottom)
                                )
                            RadialGradient(
                                colors: [palette.accent.opacity(isDark ? 0.16 : 0.09), Color.clear],
                                center: UnitPoint(x: 0.2, y: 0.0),
                                startRadius: 8,
                                endRadius: 230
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
            .transition(.scale(scale: 0.94).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    // MARK: - Tab 2: 全部应用程序（单击打开 · 右键编辑 / 同步进 Vault）
    private var appsTab: some View {
        let filteredApps = appLauncher.sortedFilteredApps(query: ui.appQuery, filter: ui.appFilter)
        let filterItems = ["全部", "置顶"] + AppLauncherManager.categories

        return VStack(spacing: 10) {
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
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .liquidGlassCapsule(tint: nil, interactive: false, isDark: isDark)

                Button {
                    withAnimation(.easeOut(duration: 0.15)) { ui.appGridMode.toggle() }
                } label: {
                    Image(systemName: ui.appGridMode ? "list.bullet" : "square.grid.2x2")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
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
                        .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                }
                .buttonStyle(TactilePressStyle())
                .help("刷新应用列表")
            }

            // 4列 × 2行 v5 精雕硬件分类胶囊：激活象牙白(深色)/曜石黑(浅色)，100% 灵敏不粘连
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6.5), count: 4), spacing: 6.5) {
                ForEach(filterItems, id: \.self) { f in
                    let active = ui.appFilter == f
                    let cnt = appLauncher.count(forFilter: f)
                    Button {
                        ui.appFilter = f
                    } label: {
                        HStack(spacing: 3) {
                            Text(f)
                                .lineLimit(1)
                            if cnt > 0 {
                                Text("\(cnt)")
                                    .font(.system(size: 9.2, weight: active ? .bold : .regular, design: .monospaced))
                                    .opacity(active ? 0.82 : 0.62)
                            }
                        }
                        .font(.system(size: 10.4, weight: active ? .bold : .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6.2)
                        .foregroundColor(active ? primaryCtaFg : .primary.opacity(0.84))
                        .background(
                            Group {
                                if active {
                                    Capsule().fill(primaryCtaFill)
                                } else {
                                    Capsule().fill(
                                        isDark
                                        ? LinearGradient(colors: [Color.white.opacity(0.088), Color.white.opacity(0.048)], startPoint: .top, endPoint: .bottom)
                                        : LinearGradient(colors: [Color.white, Color(red: 0.96, green: 0.966, blue: 0.98)], startPoint: .top, endPoint: .bottom)
                                    )
                                }
                            }
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    active
                                    ? (isDark ? Color.white.opacity(0.45) : Color.black.opacity(0.10))
                                    : (isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.06)),
                                    lineWidth: 0.58
                                )
                                .allowsHitTesting(false)
                        )
                        .shadow(color: active ? .black.opacity(isDark ? 0.24 : 0.14) : .black.opacity(isDark ? 0.10 : 0.02), radius: active ? 5 : 2, y: 1.5)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }

            if appLauncher.hiddenCount > 0 {
                HStack {
                    Spacer()
                    Button {
                        appLauncher.restoreAllHidden()
                        actions.showToast("已恢复全部隐藏应用")
                    } label: {
                        Text("恢复 \(appLauncher.hiddenCount) 个已隐藏应用")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundColor(.orange)
                    }
                    .buttonStyle(.plain)
                }
            }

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

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 5) {
                                ForEach(["自动(\(editing.autoCategory))"] + AppLauncherManager.categories, id: \.self) { cat in
                                    let val = cat.hasPrefix("自动(") ? "" : cat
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
                                .liquidGlassInteractiveCard(cornerRadius: 12, tint: m.pinned ? Color.orange.opacity(0.24) : nil, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("\(appLauncher.displayName(for: app))\(m.note.isEmpty ? "" : " · \(m.note)")\n左键单击打开 · 右键可编辑")
                            .contextMenu { appContextMenu(for: app, meta: m) }
                        }
                    }
                } else {
                    LazyVStack(spacing: 5) {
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
                                            let effCat = appLauncher.effectiveCategory(for: app)
                                            if !effCat.isEmpty {
                                                Text(effCat)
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
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6.5)
                                .liquidGlassWell(cornerRadius: 10, isDark: isDark)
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

        Button {
            vault.importAppToVault(appPath: app.path) { msg in
                actions.showToast(msg)
            }
        } label: {
            Label("添加到 Vault「应用程序」", systemImage: "folder.badge.plus")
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

        Button {
            ui.selectedTab = .cleaner
            ui.cleanerSubTab = "uninstall"
            uninstaller.inspectApp(at: URL(fileURLWithPath: app.path))
        } label: {
            Label("深度卸载与残留清理…", systemImage: "trash.slash")
        }

        Button(role: .destructive) {
            appLauncher.hideApp(app)
            actions.showToast("已隐藏：\(appLauncher.displayName(for: app))")
        } label: {
            Label("从列表中隐藏", systemImage: "eye.slash")
        }
    }

    // MARK: - Tab 3: 磁盘清理（一键清缓存 · 大文件占用排名 · 常用清理工具）
    private var cleanerTab: some View {
        let scanning = cleaner.isScanningCaches || cleaner.isScanningLarge
        return VStack(spacing: 9) {
            // 1. v5 烟熏曜石 / 陶瓷磁盘空间摘要卡片 + 22 格精密竖条刻度条
            VStack(spacing: 9) {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(Color(red: 0.16, green: 0.84, blue: 0.72).opacity(isDark ? 0.18 : 0.12))
                            .overlay(Circle().stroke(Color(red: 0.16, green: 0.84, blue: 0.72).opacity(0.35), lineWidth: 0.6))
                        Image(systemName: "internaldrive.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(Color(red: 0.16, green: 0.84, blue: 0.72))
                    }
                    .frame(width: 36, height: 36)

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 6) {
                            Text("磁盘可用")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(prefs.uiTheme == .opticPebble ? .white : .primary)
                            if prefs.uiTheme == .opticPebble {
                                OpticDotMatrixText(text: String(format: "%.0fG", monitor.diskFreeGB), dotPitch: 2.1, color: .white)
                            } else {
                                Text(String(format: "%.1f GB", monitor.diskFreeGB))
                                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                                    .monospacedDigit()
                            }
                            Text("· 共 \(String(format: "%.0f GB", monitor.diskTotalGB))")
                                .font(.system(size: 10.2, design: .monospaced))
                                .foregroundColor(prefs.uiTheme == .opticPebble ? Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.74) : .secondary)
                        }
                        HStack(spacing: 5) {
                            Text(scanning ? "正在扫描磁盘空间…" : "发现可安全清理缓存")
                                .font(.system(size: 10.2))
                                .foregroundColor(prefs.uiTheme == .opticPebble ? Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.76) : .secondary)
                            if !scanning {
                                Text(SystemMonitor.formatBytes(cleaner.totalReclaimableBytes))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.18, green: 0.86, blue: 0.72))
                            }
                        }
                    }

                    Spacer()

                    Button {
                        cleaner.scanAll()
                        actions.showToast("正在重新扫描磁盘与大文件…")
                    } label: {
                        HStack(spacing: 4) {
                            if scanning {
                                ProgressView().scaleEffect(0.55).frame(width: 11, height: 11)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10.5, weight: .semibold))
                            }
                            Text(scanning ? "扫描中" : "重扫")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .foregroundColor(.primary)
                        .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(scanning)
                }

                // 24 格精密竖条刻度磁盘容量指示条（与总览页精密竖条基因同源）
                let usedRatio = min(1.0, max(0.04, monitor.diskPercent / 100.0))
                let barColor = monitor.diskPercent > 88
                    ? Color(red: 1.0, green: 0.42, blue: 0.36)
                    : Color(red: 0.16, green: 0.84, blue: 0.72)
                HStack(spacing: 3.5) {
                    ForEach(0..<24, id: \.self) { i in
                        let lit = Double(i) / 24.0 < usedRatio
                        let major = (i % 4 == 0)
                        Capsule()
                            .fill(lit ? barColor : (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.09)))
                            .frame(maxWidth: .infinity)
                            .frame(height: major ? 9 : 5.5)
                    }
                }
                .padding(.horizontal, 2)
            }
            .padding(12)
            .background {
                if prefs.uiTheme == .opticPebble {
                    OpticFlutedGlassSurface(
                        cornerRadius: 26,
                        tint: monitor.diskPercent > 88
                            ? Color(red: 0.98, green: 0.52, blue: 0.36)
                            : Color(red: 0.22, green: 0.84, blue: 0.68)
                    )
                }
            }
            .modifier(ConditionalGlassCardModifier(enabled: prefs.uiTheme != .opticPebble, cornerRadius: 20, isDark: isDark))

            // 2. 液态玻璃五段切换：清缓存 | 系统数据 | 深度卸载 | 大文件 | 工具
            HStack(spacing: 2) {
                ForEach([
                    ("caches", "清缓存", "sparkles"),
                    ("sysdata", "系统数据", "chart.pie.fill"),
                    ("uninstall", "深度卸载", "trash.slash.fill"),
                    ("large", "大文件", "chart.bar.doc.horizontal.fill"),
                    ("tools", "工具", "wrench.and.screwdriver.fill")
                ], id: \.0) { key, label, sym in
                    let active = ui.cleanerSubTab == key
                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            ui.cleanerSubTab = key
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: sym)
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 9.2, weight: active ? .semibold : .medium))
                            Text(label)
                                .font(.system(size: 10.2, weight: active ? .semibold : .medium))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .liquidGlassMorphThumb(active: active, id: "cleanerThumb", in: glassMorphNS, isDark: isDark)
                        .foregroundColor(active ? (isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white) : .secondary)
                        .contentShape(Capsule())
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }
            .padding(3)
            .background(
                Capsule().fill(isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.06))
            )
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(isDark ? 0.16 : 0.55), lineWidth: 0.55)
                    .allowsHitTesting(false)
            )

            if ui.cleanerSubTab == "caches" {
                // 缓存分类勾选清理列表
                sectionCard(title: "安全缓存项（从高到低占用排名）", icon: "checkmark.shield.fill") {
                    if cleaner.categories.isEmpty && cleaner.isScanningCaches {
                        HStack(spacing: 8) {
                            ProgressView().scaleEffect(0.7)
                            Text("正在计算各类缓存占用…")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                    } else {
                        let maxCatBytes = max(1, cleaner.categories.map(\.sizeBytes).max() ?? 1)
                        VStack(spacing: 5.5) {
                            ForEach(cleaner.categories) { cat in
                                let tint = Color(hexString: cat.tintHex)
                                let shareRatio = Double(cat.sizeBytes) / Double(maxCatBytes)
                                Button {
                                    cleaner.toggleCategory(cat.id)
                                } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: cat.selected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 14))
                                            .foregroundColor(cat.selected ? (isDark ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12)) : .secondary.opacity(0.55))

                                        ZStack {
                                            Circle()
                                                .fill(tint.opacity(isDark ? 0.18 : 0.12))
                                                .overlay(Circle().stroke(tint.opacity(0.35), lineWidth: 0.55))
                                            Image(systemName: cat.symbol)
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundColor(tint)
                                        }
                                        .frame(width: 26, height: 26)

                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(cat.name)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundColor(.primary)
                                                .lineLimit(1)
                                            Text("\(cat.subtitle) · \(cat.itemCount) 项")
                                                .font(.system(size: 9.5))
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                        }

                                        Spacer(minLength: 4)

                                        // 8 格迷你精密竖条占比指示
                                        HStack(spacing: 1.8) {
                                            ForEach(0..<8, id: \.self) { i in
                                                let lit = Double(i) / 8.0 < shareRatio && cat.sizeBytes > 0
                                                Capsule()
                                                    .fill(lit ? tint : (isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)))
                                                    .frame(width: 1.8, height: i % 2 == 0 ? 7 : 4.5)
                                            }
                                        }

                                        Text(SystemMonitor.formatBytes(cat.sizeBytes))
                                            .font(.system(size: 10.8, weight: .bold, design: .monospaced))
                                            .foregroundColor(cat.sizeBytes > 500_000_000 ? .orange : (cat.sizeBytes > 0 ? .primary : .secondary))
                                            .frame(minWidth: 56, alignment: .trailing)
                                    }
                                    .padding(.horizontal, 9.5)
                                    .padding(.vertical, 7.5)
                                    .liquidGlassWell(cornerRadius: 12, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }

                        Button {
                            let selected = cleaner.categories.filter { $0.selected && $0.sizeBytes > 0 }
                            let names = selected.map { $0.name }.joined(separator: "、")
                            let sizeText = SystemMonitor.formatBytes(cleaner.selectedCacheBytes)
                            requestConfirm(
                                title: "确认清理已选缓存？",
                                message: "即将清理：\(names)\n预计释放 \(sizeText)，缓存会在应用需要时自动重建。",
                                confirmLabel: "开始清理",
                                isDestructive: false
                            ) {
                                cleaner.cleanSelectedCaches { msg in
                                    actions.showToast(msg)
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                if cleaner.isCleaning {
                                    ProgressView().scaleEffect(0.6).frame(width: 13, height: 13)
                                } else {
                                    Image(systemName: "sparkles")
                                        .font(.system(size: 11.5, weight: .bold))
                                }
                                Text(cleaner.isCleaning
                                     ? "正在安全清理中…"
                                     : "一键清理已选缓存（释放 \(SystemMonitor.formatBytes(cleaner.selectedCacheBytes))）")
                                    .font(.system(size: 11.5, weight: .bold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9.5)
                            .foregroundColor(cleaner.selectedCacheBytes > 0 ? primaryCtaFg : .secondary)
                            .background(
                                Group {
                                    if cleaner.selectedCacheBytes > 0 {
                                        Capsule().fill(primaryCtaFill)
                                    } else {
                                        Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                    }
                                }
                            )
                            .shadow(color: cleaner.selectedCacheBytes > 0 ? .black.opacity(isDark ? 0.28 : 0.16) : .clear, radius: 7, y: 2.5)
                        }
                        .buttonStyle(TactilePressStyle())
                        .disabled(cleaner.isCleaning || cleaner.selectedCacheBytes <= 0)
                        .padding(.top, 5)
                    }
                }
            } else if ui.cleanerSubTab == "sysdata" {
                SystemDataUnpackedSubView(
                    analyzer: sysData,
                    actions: actions,
                    clipboard: clipboard,
                    ui: ui,
                    isDark: isDark
                )
            } else if ui.cleanerSubTab == "uninstall" {
                DeepAppUninstallerSubView(
                    uninstaller: uninstaller,
                    appLauncher: appLauncher,
                    actions: actions,
                    ui: ui,
                    isDark: isDark
                )
            } else if ui.cleanerSubTab == "large" {
                // 大文件占用空间从高到低排名（支持多选批量移至废纸篓 + 访达定位）
                sectionCard(title: "大文件空间排名（共 \(cleaner.largeFiles.count) 个）", icon: "arrow.down.wide.short", trailing: {
                    HStack(spacing: 4) {
                        ForEach([50, 100, 500], id: \.self) { mb in
                            let on = cleaner.minLargeMB == mb
                            Button {
                                cleaner.scanLargeFiles(minMB: mb)
                            } label: {
                                Text(">\(mb)M")
                                    .font(.system(size: 9.5, weight: on ? .bold : .medium, design: .monospaced))
                                    .padding(.horizontal, 7.5)
                                    .padding(.vertical, 3)
                                    .foregroundColor(on ? primaryCtaFg : .secondary)
                                    .background(
                                        Group {
                                            if on {
                                                Capsule().fill(primaryCtaFill)
                                            } else {
                                                Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
                                            }
                                        }
                                    )
                            }
                            .buttonStyle(TactilePressStyle())
                        }
                    }
                }) {
                    if !cleaner.largeFiles.isEmpty {
                        HStack(spacing: 8) {
                            Button {
                                cleaner.toggleSelectAllLarge()
                            } label: {
                                Text(cleaner.selectedLargePaths.count == cleaner.largeFiles.count ? "取消全选" : "全选")
                                    .font(.system(size: 10.5, weight: .medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .foregroundColor(.primary)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())

                            Spacer()

                            if !cleaner.selectedLargePaths.isEmpty {
                                Button {
                                    let paths = Array(cleaner.selectedLargePaths)
                                    let cnt = paths.count
                                    let totalText = SystemMonitor.formatBytes(cleaner.selectedLargeBytes)
                                    requestConfirm(
                                        title: "确认批量删除 \(cnt) 个大文件？",
                                        message: "共占用 \(totalText)，这些文件将被安全移至废纸篓，移入后仍可在访达废纸篓中恢复。",
                                        confirmLabel: "移至废纸篓",
                                        isDestructive: true
                                    ) {
                                        cleaner.trashLargeFiles(paths) { msg in actions.showToast(msg) }
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "trash.fill").font(.system(size: 10))
                                        Text("移至废纸篓 (\(cleaner.selectedLargePaths.count) 项 · \(SystemMonitor.formatBytes(cleaner.selectedLargeBytes)))")
                                            .font(.system(size: 10.5, weight: .semibold))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(.white)
                                    .liquidGlassCapsule(tint: Color.red.opacity(0.75), interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                            } else {
                                Text("删除将移至废纸篓，可随时恢复")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(.bottom, 2)
                    }

                    if cleaner.isScanningLarge && cleaner.largeFiles.isEmpty {
                        HStack(spacing: 8) {
                            ProgressView().scaleEffect(0.7)
                            Text("正在扫描下载/桌面/文稿/影片中的大文件…")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 22)
                    } else if cleaner.largeFiles.isEmpty {
                        Text("未发现大于 \(cleaner.minLargeMB) MB 的个人大文件")
                            .font(.system(size: 11.5))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 22)
                    } else {
                        let maxBytes = max(1, cleaner.largeFiles.first?.sizeBytes ?? 1)
                        LazyVStack(spacing: 5.5) {
                            ForEach(Array(cleaner.largeFiles.enumerated()), id: \.element.id) { idx, file in
                                let checked = cleaner.selectedLargePaths.contains(file.path)
                                let ratio = Double(file.sizeBytes) / Double(maxBytes)
                                let sizeColor: Color = file.sizeBytes >= 1_000_000_000
                                    ? Color(red: 1.0, green: 0.44, blue: 0.40)
                                    : (file.sizeBytes >= 250_000_000 ? .orange : Color(red: 0.38, green: 0.72, blue: 1.0))

                                HStack(spacing: 8) {
                                    Button {
                                        cleaner.toggleLargeSelection(file.path)
                                    } label: {
                                        Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 13.5))
                                            .foregroundColor(checked ? Color(red: 0.26, green: 0.72, blue: 1.0) : .secondary.opacity(0.6))
                                    }
                                    .buttonStyle(.plain)

                                    Text("#\(idx + 1)")
                                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(idx < 3 ? sizeColor : .secondary)
                                        .frame(width: 20, alignment: .leading)

                                    Image(nsImage: cleaner.icon(for: file.path))
                                        .resizable()
                                        .interpolation(.high)
                                        .frame(width: 22, height: 22)

                                    VStack(alignment: .leading, spacing: 2.5) {
                                        Text(file.name)
                                            .font(.system(size: 11, weight: .semibold))
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        HStack(spacing: 5) {
                                            Text("\(file.relativeDir) · \(DiskCleanerManager.shortDate(file.modifiedAt))")
                                                .font(.system(size: 9.5))
                                                .foregroundColor(.secondary)
                                                .lineLimit(1)
                                                .truncationMode(.head)
                                        }
                                        GeometryReader { geo in
                                            ZStack(alignment: .leading) {
                                                Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                                Capsule().fill(sizeColor.opacity(0.88)).frame(width: max(4, geo.size.width * ratio))
                                            }
                                        }
                                        .frame(height: 2.5)
                                    }

                                    Spacer(minLength: 4)

                                    Text(SystemMonitor.formatBytes(file.sizeBytes))
                                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                        .foregroundColor(sizeColor)

                                    Button {
                                        cleaner.revealInFinder(file.path)
                                    } label: {
                                        Image(systemName: "folder")
                                            .font(.system(size: 11))
                                            .foregroundColor(.secondary)
                                            .padding(4)
                                    }
                                    .buttonStyle(TactilePressStyle())
                                    .help("在访达中定位")

                                    Button {
                                        requestConfirm(
                                            title: "确认删除该大文件？",
                                            message: "「\(file.name)」（\(SystemMonitor.formatBytes(file.sizeBytes))）\n位置：\(file.relativeDir)\n\n文件将被安全移至废纸篓，随时可恢复。",
                                            confirmLabel: "移至废纸篓",
                                            isDestructive: true
                                        ) {
                                            cleaner.trashLargeFiles([file.path]) { msg in actions.showToast(msg) }
                                        }
                                    } label: {
                                        Image(systemName: "trash")
                                            .font(.system(size: 11))
                                            .foregroundColor(.red.opacity(0.82))
                                            .padding(4)
                                    }
                                    .buttonStyle(TactilePressStyle())
                                    .help("安全移至废纸篓")
                                }
                                .padding(.horizontal, 8.5)
                                .padding(.vertical, 6.5)
                                .liquidGlassWell(cornerRadius: 11, isDark: isDark)
                            }
                        }
                    }
                }
            } else {
                // 常用清理工具箱
                sectionCard(title: "常用磁盘清理与维护工具", icon: "wand.and.stars") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                        actionTile(
                            icon: "shippingbox.fill",
                            title: "清理残留安装包",
                            sub: cleaner.installerFiles.isEmpty ? "下载目录无 DMG/PKG" : "\(cleaner.installerFiles.count) 个 · \(SystemMonitor.formatBytes(cleaner.totalInstallerBytes))",
                            tint: Color(red: 0.96, green: 0.46, blue: 0.36)
                        ) {
                            if cleaner.installerFiles.isEmpty {
                                actions.showToast("下载目录暂无残留 .dmg / .pkg 安装包")
                            } else {
                                requestConfirm(
                                    title: "确认清理残留安装包？",
                                    message: "将把下载目录中 \(cleaner.installerFiles.count) 个安装包（共 \(SystemMonitor.formatBytes(cleaner.totalInstallerBytes))）安全移至废纸篓。",
                                    confirmLabel: "移至废纸篓",
                                    isDestructive: true
                                ) {
                                    cleaner.cleanInstallersInDownloads { msg in actions.showToast(msg) }
                                }
                            }
                        }

                        actionTile(
                            icon: "doc.badge.ellipsis",
                            title: "清理 .DS_Store",
                            sub: cleaner.dsStoreCount > 0 ? "下载目录 \(cleaner.dsStoreCount) 个冗余项" : "下载目录已整洁",
                            tint: Color(red: 0.56, green: 0.48, blue: 1.0)
                        ) {
                            cleaner.cleanDSStoreInDownloads { msg in actions.showToast(msg) }
                        }

                        actionTile(
                            icon: "trash.slash.fill",
                            title: "清空废纸篓",
                            sub: "当前 \(monitor.trashSizeText)",
                            tint: Color(red: 1.0, green: 0.62, blue: 0.24)
                        ) {
                            requestConfirm(
                                title: "确认永久清空废纸篓？",
                                message: "当前废纸篓共 \(monitor.trashSizeText)，清空后其中的文件将无法恢复。",
                                confirmLabel: "清空废纸篓",
                                isDestructive: true
                            ) {
                                monitor.emptyTrash { msg in
                                    actions.showToast(msg)
                                    cleaner.scanCaches()
                                }
                            }
                        }

                        actionTile(
                            icon: "sparkles.rectangle.stack.fill",
                            title: "清 Vault 缓存",
                            sub: "重建缩略图释放空间",
                            tint: Color(red: 0.18, green: 0.80, blue: 0.74)
                        ) {
                            vault.cleanVaultThumbs { msg in
                                actions.showToast(msg)
                                cleaner.scanCaches()
                            }
                        }

                        actionTile(
                            icon: "network.badge.shield.half.filled",
                            title: "刷新 DNS 缓存",
                            sub: "修复网页解析变慢",
                            tint: Color(red: 0.26, green: 0.64, blue: 1.0)
                        ) {
                            cleaner.flushDNSCache { msg in actions.showToast(msg) }
                        }

                        actionTile(
                            icon: "externaldrive.badge.checkmark",
                            title: "系统储存空间",
                            sub: "打开 macOS 原生分析",
                            tint: Color(red: 0.24, green: 0.84, blue: 0.54)
                        ) {
                            onClosePopover()
                            cleaner.openSystemStorageSettings()
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: 剪贴板 & 随手便签 & 常用片段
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
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .liquidGlassCapsule(tint: nil, interactive: false, isDark: isDark)

                Button {
                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                        ui.showTranslatorModal = false
                        ui.showStickyNotesModal = true
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "note.text")
                            .font(.system(size: 11))
                            .foregroundColor(Color(red: 1.0, green: 0.72, blue: 0.24))
                        Text("便签 (\(stickyNotes.notes.count))")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .padding(.horizontal, 10)
                    .frame(height: 30)
                    .foregroundColor(.primary)
                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                }
                .buttonStyle(TactilePressStyle())

                Button {
                    clipboard.clearUnpinned()
                    actions.showToast("已清空未置顶记录")
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(width: 30, height: 30)
                        .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                }
                .buttonStyle(TactilePressStyle())
                .help("清空未置顶剪贴板记录")
            }

            // 随手便签（自动本地持久化）
            if ui.showScratchpad {
                sectionCard(title: "随手便签（自动保存）", icon: "note.text", trailing: {
                    HStack(spacing: 8) {
                        Button("复制全文") {
                            if !clipboard.scratchpad.isEmpty {
                                clipboard.copyPlain(clipboard.scratchpad)
                                actions.showToast("已复制便签内容")
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(Color(red: 0.42, green: 0.72, blue: 1.0))

                        Button("清空") {
                            clipboard.scratchpad = ""
                            clipboard.saveScratchpadDebounced("")
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                    }
                }) {
                    TextEditor(text: $clipboard.scratchpad)
                        .font(.system(size: 11.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: 86)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .onChange(of: clipboard.scratchpad) { _, newVal in
                            clipboard.saveScratchpadDebounced(newVal)
                        }
                }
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
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 7.5)
                        .liquidGlassWell(cornerRadius: 11, isDark: isDark)
                    }
                }
            }

            let _ = clipboard.thumbRevision
            let filtered: [ClipboardItem] = ui.clipQuery.isEmpty
                ? clipboard.history
                : clipboard.history.filter { item in
                    item.content.localizedCaseInsensitiveContains(ui.clipQuery)
                    || (item.kind == "image" && "图片 screenshot image".localizedCaseInsensitiveContains(ui.clipQuery))
                }
            sectionCard(title: "最近复制（\(filtered.count)）", icon: "clock.arrow.circlepath") {
                if filtered.isEmpty {
                    Text("复制任意文字、图片、链接或文件后将自动记录")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, alignment: .center)
                        .padding(.vertical, 18)
                } else {
                    LazyVStack(spacing: 5) {
                        ForEach(filtered.prefix(30)) { item in
                            HStack(spacing: 8) {
                                if item.kind == "image" {
                                    // 独立响应式缩略图（直接订阅 thumbRevision 杜绝 LazyVStack 占位不刷新，点击可大图预览）
                                    Button {
                                        ClipboardImagePreviewController.shared.present(
                                            item: item,
                                            clipboard: clipboard,
                                            actions: actions,
                                            vault: vault
                                        )
                                    } label: {
                                        ClipboardThumbImageView(
                                            clipboard: clipboard,
                                            item: item,
                                            width: 52,
                                            height: 38,
                                            cornerRadius: 7,
                                            isDark: isDark
                                        )
                                    }
                                    .buttonStyle(.plain)
                                    .help("点击查看大图预览")
                                } else {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill((item.pinned ? Color.orange : Color.blue).opacity(0.14))
                                        Image(systemName: item.kind == "url" ? "link" : (item.kind == "file" ? "doc.fill" : "text.alignleft"))
                                            .font(.system(size: 10))
                                            .foregroundColor(item.pinned ? .orange : Color(red: 0.44, green: 0.72, blue: 1.0))
                                    }
                                    .frame(width: 22, height: 22)
                                }

                                Button {
                                    if item.kind == "image" {
                                        if clipboard.copyImageItem(item) {
                                            actions.showToast("已复制图片到剪贴板，可直接 ⌘V 粘贴")
                                        } else {
                                            actions.showToast("图片文件已失效")
                                        }
                                    } else {
                                        clipboard.copyPlain(item.content)
                                        actions.showToast("已纯文本复制到剪贴板")
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack(spacing: 4) {
                                            if item.kind == "image" {
                                                Text("图片")
                                                    .font(.system(size: 8.5, weight: .semibold))
                                                    .padding(.horizontal, 4.5)
                                                    .padding(.vertical, 1)
                                                    .background(Capsule().fill(Color.purple.opacity(isDark ? 0.28 : 0.16)))
                                                    .foregroundColor(Color(red: 0.72, green: 0.60, blue: 1.0))
                                            }
                                            Text(ClipboardManager.previewText(for: item.content))
                                                .font(.system(size: 11.3, weight: item.kind == "image" ? .medium : .regular))
                                                .foregroundColor(.primary)
                                                .lineLimit(item.kind == "image" ? 1 : 2)
                                        }
                                        Text(ClipboardManager.relativeTime(item.createdAt) + (item.kind == "image" ? " · 点击复制 · 右键存 Vault" : ""))
                                            .font(.system(size: 9.5))
                                            .foregroundColor(.secondary.opacity(0.8))
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .buttonStyle(TactilePressStyle())

                                if item.kind == "image", let imgURL = clipboard.imageURL(for: item) {
                                    Button {
                                        vault.importFiles([imgURL]) { msg in actions.showToast(msg) }
                                    } label: {
                                        Image(systemName: "archivebox")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(Color(red: 0.34, green: 0.72, blue: 1.0))
                                            .padding(3)
                                    }
                                    .buttonStyle(.plain)
                                    .help("一键存入 Vault 文件库")
                                }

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
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .liquidGlassWell(cornerRadius: 11, isDark: isDark)
                            .overlay(
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .stroke(item.pinned ? Color.orange.opacity(0.38) : Color.clear, lineWidth: 0.75)
                                    .allowsHitTesting(false)
                            )
                            .contextMenu {
                                if item.kind == "image", let imgURL = clipboard.imageURL(for: item) {
                                    Button("复制图片") {
                                        if clipboard.copyImageItem(item) {
                                            actions.showToast("已复制图片到剪贴板")
                                        }
                                    }
                                    Button("贴在屏幕上 / 红框箭头马赛克标注") {
                                        onClosePopover()
                                        PinCaptureManager.shared.pinImageFile(at: imgURL, vault: vault, actions: actions)
                                    }
                                    Divider()
                                    Button("OCR 识别图中文字") {
                                        actions.ocrImageFile(imgURL, clipboard: clipboard)
                                    }
                                    Button("截图翻译（识别并翻译图中文字）") {
                                        actions.translateImageFile(imgURL) {
                                            ui.showStickyNotesModal = false
                                            ui.showTranslatorModal = true
                                        }
                                    }
                                    Menu("发给局域网在线用户") {
                                        if lanShare.peers.isEmpty {
                                            Button("暂无在线用户（点击前往发现）") {
                                                ui.selectedTab = .tools
                                                ui.lanSubTab = "peers"
                                                lanShare.refreshPeers()
                                            }
                                        } else {
                                            ForEach(lanShare.peers) { peer in
                                                Button("\(peer.name) (\(peer.isWebPeer ? peer.platformLabel : peer.host))") {
                                                    lanShare.sendFiles([imgURL], to: peer)
                                                }
                                            }
                                        }
                                    }
                                    Divider()
                                    Button("存入 Vault 文件库") {
                                        vault.importFiles([imgURL]) { msg in actions.showToast(msg) }
                                    }
                                    Button("打开大图预览") {
                                        NSWorkspace.shared.open(imgURL)
                                    }
                                    Button("在访达中显示") {
                                        NSWorkspace.shared.activateFileViewerSelecting([imgURL])
                                    }
                                    Divider()
                                } else {
                                    Button("复制纯文本") {
                                        clipboard.copyPlain(item.content)
                                        actions.showToast("已复制到剪贴板")
                                    }
                                    Button("快捷翻译") {
                                        actions.translateFromLang = "auto"
                                        actions.translateInput = item.content
                                        actions.translateOutput = ""
                                        ui.showStickyNotesModal = false
                                        ui.showTranslatorModal = true
                                        actions.performTranslate()
                                    }
                                    Button("转为便签") {
                                        let firstLine = item.content.split(separator: "\n").first.map(String.init) ?? "剪贴便签"
                                        let title = String(firstLine.trimmingCharacters(in: .whitespaces).prefix(14))
                                        let note = stickyNotes.createNote(colorKey: "amber")
                                        stickyNotes.updateNote(id: note.id, title: title.isEmpty ? "剪贴便签" : title, content: item.content)
                                        ui.showTranslatorModal = false
                                        ui.showStickyNotesModal = true
                                        actions.showToast("已转为新便签")
                                    }
                                    Button("转为桌面悬浮便签") {
                                        let firstLine = item.content.split(separator: "\n").first.map(String.init) ?? "剪贴便签"
                                        let title = String(firstLine.trimmingCharacters(in: .whitespaces).prefix(14))
                                        let note = stickyNotes.createNote(colorKey: "blue")
                                        stickyNotes.updateNote(id: note.id, title: title.isEmpty ? "剪贴便签" : title, content: item.content)
                                        stickyNotes.openFloatingWindow(id: note.id)
                                        actions.showToast("已创建桌面悬浮便签")
                                    }
                                    Divider()
                                }
                                Button(item.pinned ? "取消置顶" : "置顶该记录") {
                                    clipboard.togglePin(item.id)
                                }
                                Button("删除", role: .destructive) {
                                    clipboard.removeItem(item.id)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 4: Vault Integration & Dropzone
    private var vaultTab: some View {
        VStack(spacing: 11) {
            // v5 烟熏曜石 / 陶瓷拖放投放区（支持文件/文件夹/.app，拖入时亮起主题光晕）
            ZStack {
                NativeFileDropOverlay(isTargeted: $ui.isDropTargeted) { urls in
                    vault.importFiles(urls) { msg in
                        actions.showToast(msg)
                    }
                }

                if ui.isDropTargeted {
                    RadialGradient(
                        colors: [activeThemeAccent.opacity(isDark ? 0.28 : 0.16), Color.clear],
                        center: .center,
                        startRadius: 8,
                        endRadius: 180
                    )
                    .allowsHitTesting(false)
                }

                VStack(spacing: 8) {
                    ZStack {
                        Circle()
                            .fill((ui.isDropTargeted ? activeThemeAccent : (isDark ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12))).opacity(ui.isDropTargeted ? 0.22 : (isDark ? 0.10 : 0.06)))
                            .overlay(Circle().stroke(ui.isDropTargeted ? activeThemeAccent.opacity(0.60) : hairline, lineWidth: 0.6))
                            .frame(width: 42, height: 42)
                        Image(systemName: ui.isDropTargeted ? "tray.and.arrow.down.fill" : "square.and.arrow.down.on.square.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(ui.isDropTargeted ? activeThemeAccent : .primary)
                    }
                    Text(ui.isDropTargeted ? "松开手立即存入 Vault 文件库" : "拖放文件 / 文件夹 / 应用到此处，或拖到顶部 V 图标")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(prefs.uiTheme == .opticPebble ? .white : .primary)
                    HStack(spacing: 6) {
                        Circle()
                            .fill(vault.isVaultOnline ? Color(red: 0.22, green: 0.86, blue: 0.56) : Color.secondary)
                            .frame(width: 6, height: 6)
                        if prefs.uiTheme == .opticPebble {
                            Text(vault.isVaultOnline ? "Vault 在线 ·" : "离线索引 ·")
                                .font(.system(size: 10.2))
                                .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.78))
                            OpticDotMatrixText(text: "\(vault.activeCount)", dotPitch: 1.6, color: .white)
                            Text("个资产 (\(vault.totalSizeText))")
                                .font(.system(size: 10.2, design: .monospaced))
                                .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.78))
                        } else {
                            Text(vault.isVaultOnline ? "Vault 在线 · \(vault.activeCount) 个资产 (\(vault.totalSizeText))" : "离线索引 · \(vault.activeCount) 个资产 (\(vault.totalSizeText))")
                                .font(.system(size: 10.2, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .allowsHitTesting(false)
                .padding(.vertical, 16)
            }
            .frame(maxWidth: .infinity)
            .background {
                if prefs.uiTheme == .opticPebble {
                    OpticFlutedGlassSurface(
                        cornerRadius: 26,
                        tint: ui.isDropTargeted
                            ? Color(red: 0.28, green: 0.78, blue: 1.0)
                            : Color(red: 0.58, green: 0.50, blue: 0.98)
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: prefs.uiTheme == .opticPebble ? 26 : 20, style: .continuous))
            .modifier(ConditionalGlassCardModifier(enabled: prefs.uiTheme != .opticPebble, cornerRadius: 20, isDark: isDark))
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        ui.isDropTargeted ? activeThemeAccent.opacity(0.85) : (isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)),
                        style: StrokeStyle(lineWidth: ui.isDropTargeted ? 1.2 : 0.85, dash: [5, 4])
                    )
                    .allowsHitTesting(false)
            )
            .overlay(alignment: .topTrailing) {
                Button {
                    ui.isPopoverPinned.toggle()
                    actions.showToast(ui.isPopoverPinned ? "已钉住窗口，切去访达选文件也不会收起" : "已取消钉住窗口")
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: ui.isPopoverPinned ? "pin.fill" : "pin")
                            .font(.system(size: 8.5, weight: .bold))
                        Text(ui.isPopoverPinned ? "已钉住" : "钉住")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .foregroundColor(ui.isPopoverPinned ? primaryCtaFg : .secondary)
                    .background(
                        Group {
                            if ui.isPopoverPinned {
                                Capsule().fill(primaryCtaFill)
                            } else {
                                Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055))
                            }
                        }
                    )
                }
                .buttonStyle(TactilePressStyle())
                .padding(11)
                .help("钉住弹窗，方便在访达中切换文件夹连续拖入文件")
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
            vault.previewItemStandalone(item)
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
            .liquidGlassWell(cornerRadius: 10, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
        .contextMenu {
            Button("独立预览 / 编辑（Vault 预览页）") {
                vault.previewItemStandalone(item)
                onClosePopover()
            }
            Button("用系统默认应用打开") {
                vault.openItem(item)
                onClosePopover()
            }
            Button("在访达中显示") {
                vault.revealItemInFinder(item)
                onClosePopover()
            }
        }
    }

    // MARK: - Tab 5: 进程与系统维护（v5 一体化 3 格维护底座 + 8 格竖条刻度进程榜）
    private var processesTab: some View {
        VStack(spacing: 10) {
            // 一体化 3 格系统急救维护底座（与总览页 4 格底座同源材质）
            HStack(spacing: 0) {
                compactMaintainTile(icon: "trash.fill", title: "清空废纸篓", sub: monitor.trashSizeText, tint: Color(red: 1.0, green: 0.62, blue: 0.24)) {
                    requestConfirm(
                        title: "确认永久清空废纸篓？",
                        message: "当前废纸篓共 \(monitor.trashSizeText)，清空后其中的文件将无法恢复。",
                        confirmLabel: "清空废纸篓",
                        isDestructive: true
                    ) {
                        monitor.emptyTrash { msg in
                            actions.showToast(msg)
                            cleaner.scanCaches()
                        }
                    }
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 34)
                compactMaintainTile(icon: "sparkles", title: "清Vault缓存", sub: "缩略图预览", tint: Color(red: 0.28, green: 0.66, blue: 1.0)) {
                    vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 34)
                compactMaintainTile(icon: "arrow.triangle.2.circlepath", title: "重启访达", sub: "卡死急救", tint: Color(red: 0.18, green: 0.84, blue: 0.72)) {
                    actions.restartFinder()
                }
            }
            .padding(.vertical, 2)
            .liquidGlassCard(cornerRadius: 20, isDark: isDark)

            sectionCard(title: "高占用进程（Top 12）", icon: "waveform.path.ecg", trailing: {
                HStack(spacing: 6) {
                    Button {
                        monitor.processSortByCPU.toggle()
                        monitor.refreshTopProcesses()
                    } label: {
                        Text(monitor.processSortByCPU ? "按 CPU" : "按内存")
                            .font(.system(size: 9.8, weight: .bold))
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3.5)
                            .foregroundColor(primaryCtaFg)
                            .background(Capsule().fill(primaryCtaFill))
                    }
                    .buttonStyle(TactilePressStyle())

                    Button {
                        monitor.refreshTopProcesses()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }) {
                let maxMem = max(256.0, monitor.topProcesses.map(\.memMB).max() ?? 1024.0)
                VStack(spacing: 5.5) {
                    ForEach(monitor.topProcesses) { proc in
                        let loadRatio = monitor.processSortByCPU
                            ? min(1.0, max(0.06, proc.cpu / 100.0))
                            : min(1.0, max(0.06, proc.memMB / maxMem))
                        let meterColor: Color = (monitor.processSortByCPU ? proc.cpu > 45 : proc.memMB > 800)
                            ? Color(red: 1.0, green: 0.56, blue: 0.24)
                            : Color(red: 0.24, green: 0.64, blue: 1.0)

                        HStack(spacing: 9) {
                            if let icon = monitor.icon(for: proc) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 24, height: 24)
                            } else {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                    Image(systemName: "terminal.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary)
                                }
                                .frame(width: 24, height: 24)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(proc.name)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .lineLimit(1)
                                Text("PID \(proc.pid) · CPU \(String(format: "%.1f%%", proc.cpu))")
                                    .font(.system(size: 9.6, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            Spacer(minLength: 4)

                            // 8 格迷你精密竖条负载刻度
                            HStack(spacing: 1.8) {
                                ForEach(0..<8, id: \.self) { i in
                                    let lit = Double(i) / 8.0 < loadRatio
                                    Capsule()
                                        .fill(lit ? meterColor : (isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)))
                                        .frame(width: 1.8, height: i % 2 == 0 ? 7.2 : 4.4)
                                }
                            }

                            Text(String(format: "%.0f MB", proc.memMB))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background((proc.memMB > 500 ? Color.orange : Color.primary).opacity(isDark ? 0.14 : 0.08), in: Capsule())
                                .foregroundColor(proc.memMB > 500 ? Color(red: 1.0, green: 0.64, blue: 0.24) : .primary)

                            Button {
                                monitor.killProcess(pid: proc.pid)
                                actions.showToast("已发送退出信号：\(proc.name)")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(red: 1.0, green: 0.38, blue: 0.42).opacity(0.82))
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("结束进程 \(proc.name)")
                        }
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 7)
                        .liquidGlassWell(cornerRadius: 12, isDark: isDark)
                    }
                }
            }
        }
    }

    // MARK: - Tab 6: 工具（v5 一体化分屏底座 + 网络端口 + 局域网高速互传 + 随机密码）
    private var toolsTab: some View {
        VStack(spacing: 10) {
            // 1. 一体化 4 格窗口快速分屏底座（与总览页 4 格底座同源视觉语言）
            HStack(spacing: 0) {
                snapTile(icon: "rectangle.lefthalf.filled", title: "左半屏") {
                    actions.snapFrontWindow(.leftHalf, onClosePopover: onClosePopover)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)
                snapTile(icon: "rectangle.righthalf.filled", title: "右半屏") {
                    actions.snapFrontWindow(.rightHalf, onClosePopover: onClosePopover)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)
                snapTile(icon: "rectangle.center.inset.filled", title: "居中大窗") {
                    actions.snapFrontWindow(.centerLarge, onClosePopover: onClosePopover)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)
                snapTile(icon: "arrow.up.left.and.arrow.down.right", title: "铺满屏幕") {
                    actions.snapFrontWindow(.maximize, onClosePopover: onClosePopover)
                }
            }
            .padding(.vertical, 2)
            .liquidGlassCard(cornerRadius: 20, isDark: isDark)

            // 2. 网络与端口监听
            sectionCard(title: "网络与本机监听端口（\(actions.listeningPorts.count)）", icon: "wifi", trailing: {
                Button {
                    actions.refreshStates()
                    actions.refreshListeningPorts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(TactilePressStyle())
            }) {
                HStack(spacing: 8) {
                    Button {
                        clipboard.copyPlain(actions.localIP)
                        actions.showToast("已复制局域网 IP：\(actions.localIP)")
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("局域网 IP · 点击复制")
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                            Text(actions.localIP)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(TactilePressStyle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("系统代理")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                        Text(actions.proxyStatus)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if actions.listeningPorts.isEmpty {
                    Text("未检测到活跃 TCP 监听端口")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 4) {
                        ForEach(actions.listeningPorts.prefix(8)) { p in
                            HStack(spacing: 8) {
                                Text(":\(p.port)")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.38, green: 0.7, blue: 1.0))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Color.blue.opacity(0.14), in: Capsule())
                                Text(p.process)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                Text("PID \(p.pid)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button {
                                    let url = "http://127.0.0.1:\(p.port)"
                                    clipboard.copyPlain(url)
                                    actions.showToast("已复制 \(url)")
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary)
                                        .padding(3)
                                }
                                .buttonStyle(TactilePressStyle())

                                Button {
                                    actions.killPort(pid: p.pid)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundColor(.red.opacity(0.78))
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            }

            // 3. 局域网高速互传（同网段用户发现 + 昵称 + 隐身 + 拖拽/选择发文件 ≤2GB + 手机扫码快传）
            sectionCard(title: "局域网互传 · 用户直传 & 手机扫码", icon: "dot.radiowaves.left.and.right", trailing: {
                HStack(spacing: 5) {
                    Circle()
                        .fill(lanShare.isRunning ? Color(red: 0.22, green: 0.85, blue: 0.56) : Color.orange)
                        .frame(width: 6, height: 6)
                    Text(lanShare.isRunning ? ":\(String(lanShare.listenPort))" : "启动中")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(.secondary)

                    Button {
                        lanShare.refreshPeers()
                        actions.showToast("正在扫描同局域网 Vault Bar 用户…")
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(TactilePressStyle())
                    .help("重新扫描局域网在线设备")
                }
            }) {
                VStack(spacing: 8.5) {
                    // 顶部 2 项切换：局域网用户互传 / 手机扫码快传
                    HStack(spacing: 4) {
                        ForEach([
                            ("peers", "局域网用户 (\(lanShare.peers.count))", "person.2.wave.2.fill"),
                            ("mobile", "手机扫码快传", "qrcode")
                        ], id: \.0) { key, title, sym in
                            let active = ui.lanSubTab == key
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    ui.lanSubTab = key
                                    if key == "mobile" && ui.qrInput.isEmpty && !lanShare.shareURLString.isEmpty {
                                        ui.qrInput = lanShare.shareURLString
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: sym)
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(title)
                                        .font(.system(size: 10.8, weight: active ? .bold : .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5.8)
                                .liquidGlassMorphThumb(active: active, id: "lanSubThumb", in: glassMorphNS, isDark: isDark)
                                .foregroundColor(active ? primaryCtaFg : .secondary)
                                .contentShape(Capsule())
                            }
                            .buttonStyle(TactilePressStyle())
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.055)))
                    .clipShape(Capsule())

                    // 来件确认横幅（如果此时弹窗正好打开，弹窗内也可直接选择保存位置并接收/拒绝）
                    if let offer = lanShare.pendingOffer {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: offer.isAppBundle ? "app.badge.fill" : "arrow.down.doc.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(offer.isAppBundle ? Color(red: 0.72, green: 0.56, blue: 1.0) : Color(red: 0.34, green: 0.74, blue: 1.0))
                                Text("「\(offer.senderName)」请求发送：\(offer.fileName)")
                                    .font(.system(size: 10.8, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteCountFormatter.string(fromByteCount: offer.fileSize, countStyle: .file))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            HStack(spacing: 5) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(Color(red: 0.34, green: 0.74, blue: 1.0))
                                Text("保存到：\(lanShare.offerSaveDirectory.lastPathComponent)")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                if offer.isAppBundle {
                                    Button("应用程序") {
                                        lanShare.setOfferSaveDirectoryToApplications()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                Button("选择位置…") {
                                    lanShare.pickSaveDirectoryForPendingOffer()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                            HStack(spacing: 6) {
                                Button("拒绝") {
                                    lanShare.respondToPendingOffer(accept: false)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Button(offer.isAppBundle ? "接收应用" : "接收文件") {
                                    lanShare.respondToPendingOffer(accept: true)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.blue.opacity(isDark ? 0.16 : 0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.blue.opacity(0.40), lineWidth: 0.7))
                    }

                    if ui.lanSubTab == "peers" {
                        // 本机昵称设置 + 隐身（隐藏设备）/ 钉住 / 自动接收 控制条
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(lanShare.isDiscoverable ? Color(red: 0.24, green: 0.84, blue: 0.62) : .secondary)

                                if ui.lanEditingNickname {
                                    TextField("输入我的局域网昵称…", text: $ui.lanNicknameDraft)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 11))
                                        .onSubmit {
                                            lanShare.updateNickname(ui.lanNicknameDraft)
                                            ui.lanEditingNickname = false
                                        }
                                    Button("保存") {
                                        lanShare.updateNickname(ui.lanNicknameDraft)
                                        ui.lanEditingNickname = false
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                } else {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("我的昵称：\(lanShare.nickname)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .lineLimit(1)
                                        Text(lanShare.isDiscoverable ? "本机地址 \(lanShare.localIP):\(String(lanShare.listenPort)) · 不限格式 ≤2GB" : "已隐藏本机 · 其他设备无法搜索到你")
                                            .font(.system(size: 9.2, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    Button("改昵称") {
                                        ui.lanNicknameDraft = lanShare.nickname
                                        ui.lanEditingNickname = true
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                            // 快捷状态开关：隐藏设备 / 免确认自动接收 / 钉住防拖放收起
                            HStack(spacing: 5) {
                                Button {
                                    lanShare.setDiscoverable(!lanShare.isDiscoverable)
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: lanShare.isDiscoverable ? "eye.fill" : "eye.slash.fill")
                                            .font(.system(size: 9.5))
                                        Text(lanShare.isDiscoverable ? "本机可见" : "已隐藏设备")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(lanShare.isDiscoverable ? Color(red: 0.24, green: 0.86, blue: 0.62) : .orange)
                                    .liquidGlassCapsule(tint: lanShare.isDiscoverable ? Color.green.opacity(0.18) : Color.orange.opacity(0.22), interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("切换隐藏后，同局域网其他设备将无法发现本机")

                                Button {
                                    lanShare.setAutoAccept(!lanShare.autoAcceptIncoming)
                                    actions.showToast(lanShare.autoAcceptIncoming ? "已开启自动接收来件" : "已切换为接收前弹窗确认")
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: lanShare.autoAcceptIncoming ? "checkmark.seal.fill" : "hand.raised.fill")
                                            .font(.system(size: 9.5))
                                        Text(lanShare.autoAcceptIncoming ? "自动接收" : "接收需确认")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(lanShare.autoAcceptIncoming ? Color(red: 0.36, green: 0.74, blue: 1.0) : .secondary)
                                    .liquidGlassCapsule(tint: lanShare.autoAcceptIncoming ? Color.blue.opacity(0.22) : nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())

                                Button {
                                    if !lanShare.shareURLString.isEmpty {
                                        clipboard.copyPlain(lanShare.shareURLString)
                                        actions.showToast("已复制网页互传链接：\(lanShare.shareURLString)")
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 9.2))
                                        Text("网页链接")
                                            .font(.system(size: 9.8, weight: .medium))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(.primary)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("复制链接发给同事或手机，浏览器直接打开即可双向互发现与互传文件")

                                Button {
                                    ui.isPopoverPinned.toggle()
                                    actions.showToast(ui.isPopoverPinned ? "已钉住窗口，方便拖拽多个文件发送" : "已取消钉住")
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: ui.isPopoverPinned ? "pin.fill" : "pin")
                                            .font(.system(size: 9))
                                        Text(ui.isPopoverPinned ? "已钉住" : "钉住")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(ui.isPopoverPinned ? .white : .secondary)
                                    .liquidGlassCapsule(tint: ui.isPopoverPinned ? Color.blue.opacity(0.82) : nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }

                        // 搜索同局域网用户 / 输入对方 IP 回车直连
                        HStack(spacing: 6) {
                            HStack(spacing: 5) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                TextField("搜索昵称 / 客户端 / 网页端，或输入 IP 直连…", text: $ui.lanSearchQuery)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 10.8))
                                    .onSubmit {
                                        let q = ui.lanSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if q.contains(".") {
                                            lanShare.addManualPeer(input: q) { ok, msg in
                                                actions.showToast(msg)
                                                if ok { ui.lanSearchQuery = "" }
                                            }
                                        }
                                    }
                                if !ui.lanSearchQuery.isEmpty {
                                    Button {
                                        ui.lanSearchQuery = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .liquidGlassCapsule(tint: nil, interactive: false, isDark: isDark)

                            if ui.lanSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).contains(".") {
                                Button("连接 IP") {
                                    let q = ui.lanSearchQuery
                                    lanShare.addManualPeer(input: q) { ok, msg in
                                        actions.showToast(msg)
                                        if ok { ui.lanSearchQuery = "" }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }

                        // 实时传输进度条 + 速率 + 一键取消（取消自动清理对端 .part 临时文件）
                        if lanShare.isSending {
                            VStack(spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(lanShare.transferStatus)
                                        .font(.system(size: 10.2, weight: .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if !lanShare.sendSpeedText.isEmpty {
                                        Text(lanShare.sendSpeedText)
                                            .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                                            .foregroundColor(Color(red: 0.34, green: 0.78, blue: 1.0))
                                    }
                                    Text("\(Int(lanShare.sendProgress * 100))%")
                                        .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                                        .foregroundColor(.secondary)
                                    Button("取消") {
                                        lanShare.cancelCurrentTransfer()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
                                        Capsule()
                                            .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.62, blue: 1.0), Color(red: 0.20, green: 0.86, blue: 0.68)], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: max(4, geo.size.width * lanShare.sendProgress))
                                    }
                                }
                                .frame(height: 5)
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.blue.opacity(isDark ? 0.14 : 0.08)))
                        }

                        // 端类型快捷筛选（全部 / 客户端 / 网页端）
                        let clientCount = lanShare.peers.filter { !$0.isWebPeer }.count
                        let webCount = lanShare.peers.filter { $0.isWebPeer }.count
                        HStack(spacing: 5) {
                            ForEach([
                                ("all", "全部 \(lanShare.peers.count)"),
                                ("client", "客户端 \(clientCount)"),
                                ("web", "网页端 \(webCount)")
                            ], id: \.0) { key, label in
                                let active = ui.lanPeerTypeFilter == key
                                Button {
                                    withAnimation(.easeOut(duration: 0.14)) { ui.lanPeerTypeFilter = key }
                                } label: {
                                    Text(label)
                                        .font(.system(size: 10, weight: active ? .bold : .medium))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4.5)
                                        .foregroundColor(active ? primaryCtaFg : .secondary)
                                        .background(
                                            Group {
                                                if active {
                                                    Capsule().fill(primaryCtaFill)
                                                } else {
                                                    Capsule().fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                                                }
                                            }
                                        )
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }

                        // 发现的局域网用户列表（每个用户卡片支持「点击发文件」或「直接拖放文件到此卡片发送」）
                        let filteredPeers = lanShare.peers.filter { p in
                            if ui.lanPeerTypeFilter == "client" && p.isWebPeer { return false }
                            if ui.lanPeerTypeFilter == "web" && !p.isWebPeer { return false }
                            let q = ui.lanSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                            if q.isEmpty { return true }
                            let typeTag = p.isWebPeer ? "网页端 web" : "客户端 client"
                            return p.name.localizedCaseInsensitiveContains(q)
                                || p.host.contains(q)
                                || p.platformLabel.localizedCaseInsensitiveContains(q)
                                || typeTag.localizedCaseInsensitiveContains(q)
                        }

                        if filteredPeers.isEmpty {
                            VStack(spacing: 5) {
                                Image(systemName: "wifi.exclamationmark")
                                    .font(.system(size: 16))
                                    .foregroundColor(.secondary.opacity(0.7))
                                Text(lanShare.peers.isEmpty ? "正在发现同一 Wi-Fi / 局域网下的 Vault Bar 用户…" : "没有匹配的在线用户")
                                    .font(.system(size: 10.8, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text("对方打开 Vault Bar 后 5 秒内自动出现，或在上方直接输入对方 IP 连接")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary.opacity(0.75))
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            VStack(spacing: 6) {
                                ForEach(filteredPeers) { peer in
                                    LANPeerDropCard(
                                        peer: peer,
                                        isDark: isDark,
                                        dragTargetPeerId: $ui.lanDragTargetPeerId,
                                        onPickFiles: { lanShare.pickAndSendFiles(to: peer) },
                                        onDropFiles: { urls in lanShare.sendFiles(urls, to: peer) }
                                    )
                                }
                            }
                        }

                        // 最近收到记录 + 打开接收目录
                        if !lanShare.receivedItems.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text("最近收到（\(lanShare.receivedItems.count)）")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Button("打开接收目录") {
                                        NSWorkspace.shared.open(lanShare.receiveDirectory)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(Color(red: 0.36, green: 0.72, blue: 1.0))
                                }

                                ForEach(lanShare.receivedItems.prefix(4)) { rec in
                                    HStack(spacing: 7) {
                                        Image(systemName: rec.kind == "file" ? "doc.fill" : "text.bubble.fill")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(Color(red: 0.24, green: 0.84, blue: 0.62))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(rec.title)
                                                .font(.system(size: 10.8, weight: .medium))
                                                .lineLimit(1)
                                            Text("来自 \(rec.sender) · \(ByteCountFormatter.string(fromByteCount: rec.size, countStyle: .file))\(rec.sha256 != nil ? " · SHA256✓" : "")")
                                                .font(.system(size: 9.2))
                                                .foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        if let path = rec.filePath {
                                            Button("访达") {
                                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        } else if let txt = rec.textContent {
                                            Button("复制") {
                                                clipboard.copyPlain(txt)
                                                actions.showToast("已复制收到的文本")
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }
                    } else {
                        // 手机扫码快传模式（真正可连接的 0.0.0.0:7789 局域网服务）
                        HStack(spacing: 6) {
                            TextField("输入链接或文字生成二维码…", text: $ui.qrInput)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11))
                            Button("快传页") {
                                if !lanShare.shareURLString.isEmpty {
                                    ui.qrInput = lanShare.shareURLString
                                    actions.showToast("已切换为手机扫码快传地址")
                                }
                            }
                            .controlSize(.small)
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

                        let activeQRText = ui.qrInput.isEmpty ? lanShare.shareURLString : ui.qrInput
                        if let qrImg = actions.makeQRCodeImage(from: activeQRText) {
                            ZStack {
                                NativeFileDropOverlay(isTargeted: $ui.lanMobileDropTargeted) { urls in
                                    lanShare.addSharedFiles(urls)
                                }
                                HStack(spacing: 11) {
                                    Image(nsImage: qrImg)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: 84, height: 84)
                                        .padding(6)
                                        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                                        .allowsHitTesting(false)

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(ui.lanMobileDropTargeted ? "松开添加到手机下载列表" : "手机相机 / 微信扫码互传")
                                            .font(.system(size: 11.5, weight: .semibold))
                                        Text(activeQRText)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .lineLimit(2)
                                        HStack(spacing: 5) {
                                            Button("分享给手机") {
                                                lanShare.pickAndShareFilesForMobile()
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .controlSize(.small)
                                            Button("复制二维码") {
                                                actions.copyImageToPasteboard(qrImg)
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(8)
                            }
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ui.lanMobileDropTargeted ? Color.blue.opacity(0.22) : subCardBg))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(ui.lanMobileDropTargeted ? Color.blue.opacity(0.75) : Color.clear, lineWidth: 1))
                        }

                        if !lanShare.sharedFiles.isEmpty {
                            VStack(spacing: 4) {
                                ForEach(lanShare.sharedFiles) { f in
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.up.doc.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(Color(red: 0.34, green: 0.72, blue: 1.0))
                                        Text(f.name)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(ByteCountFormatter.string(fromByteCount: f.size, countStyle: .file))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(.secondary)
                                        Button {
                                            lanShare.removeSharedFile(id: f.id)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9))
                                                .foregroundColor(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                            }
                        }
                    }

                    Rectangle().fill(hairline).frame(height: 0.5)

                    // 随机密码生成器（可自由勾选 大写/小写/数字/特殊字符 + 密码长度）
                    VStack(spacing: 7) {
                        HStack(spacing: 6) {
                            Image(systemName: "key.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(Color(red: 0.34, green: 0.72, blue: 1.0))
                            Text("随机密码生成器")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.primary)

                            let strength = passwordStrengthInfo
                            Text(strength.label)
                                .font(.system(size: 9, weight: .semibold))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(strength.color.opacity(isDark ? 0.22 : 0.14)))
                                .foregroundColor(strength.color)

                            Spacer()

                            Text("\(ui.pwdLength) 位")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundColor(.secondary)
                        }

                        // 密码展示框 + 刷新 + 复制
                        HStack(spacing: 6) {
                            Button {
                                clipboard.copyPlain(ui.generatedPassword)
                                actions.showToast("已复制随机密码")
                            } label: {
                                Text(ui.generatedPassword)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6.5)
                                    .liquidGlassWell(cornerRadius: 8, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("点击直接复制随机密码")

                            Button {
                                regeneratePassword()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .frame(width: 28, height: 28)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("重新生成随机密码")

                            Button {
                                clipboard.copyPlain(ui.generatedPassword)
                                actions.showToast("已复制随机密码")
                            } label: {
                                Text("复制")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(primaryCtaFg)
                                    .padding(.horizontal, 11)
                                    .frame(height: 28)
                                    .background(Capsule().fill(primaryCtaFill))
                                    .shadow(color: .black.opacity(isDark ? 0.22 : 0.12), radius: 4, y: 1.5)
                            }
                            .buttonStyle(TactilePressStyle())
                        }

                        // 字符类型组合开关（至少保留 1 项）
                        HStack(spacing: 5) {
                            passwordOptionToggle(title: "大写 A-Z", active: ui.pwdUseUpper) {
                                togglePwdOption(\.pwdUseUpper)
                            }
                            passwordOptionToggle(title: "小写 a-z", active: ui.pwdUseLower) {
                                togglePwdOption(\.pwdUseLower)
                            }
                            passwordOptionToggle(title: "数字 0-9", active: ui.pwdUseDigits) {
                                togglePwdOption(\.pwdUseDigits)
                            }
                            passwordOptionToggle(title: "字符 !@#", active: ui.pwdUseSymbols) {
                                togglePwdOption(\.pwdUseSymbols)
                            }
                        }

                        // 密码位数快捷档位（8位 / 12位 / 16位）
                        HStack(spacing: 6) {
                            Text("位数")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                            ForEach([8, 12, 16], id: \.self) { len in
                                let active = ui.pwdLength == len
                                Button {
                                    ui.pwdLength = len
                                    regeneratePassword()
                                } label: {
                                    Text("\(len) 位")
                                        .font(.system(size: 10.5, weight: active ? .bold : .medium, design: .monospaced))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5)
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
    }

    private func regeneratePassword() {
        ui.generatedPassword = actions.generateStrongPassword(
            length: ui.pwdLength,
            includeUpper: ui.pwdUseUpper,
            includeLower: ui.pwdUseLower,
            includeDigits: ui.pwdUseDigits,
            includeSymbols: ui.pwdUseSymbols
        )
    }

    private func togglePwdOption(_ keyPath: ReferenceWritableKeyPath<PopoverUIState, Bool>) {
        let enabledCount = [ui.pwdUseUpper, ui.pwdUseLower, ui.pwdUseDigits, ui.pwdUseSymbols].filter { $0 }.count
        if ui[keyPath: keyPath] && enabledCount <= 1 {
            actions.showToast("至少保留一种字符类型")
            return
        }
        ui[keyPath: keyPath].toggle()
        regeneratePassword()
    }

    private var passwordStrengthInfo: (label: String, color: Color) {
        let kinds = [ui.pwdUseUpper, ui.pwdUseLower, ui.pwdUseDigits, ui.pwdUseSymbols].filter { $0 }.count
        let score = ui.pwdLength + kinds * 4
        if score >= 28 && kinds >= 3 {
            return ("极强", Color(red: 0.22, green: 0.85, blue: 0.56))
        } else if score >= 20 && kinds >= 2 {
            return ("强", Color(red: 0.32, green: 0.70, blue: 1.0))
        } else if score >= 14 {
            return ("中", Color(red: 1.0, green: 0.72, blue: 0.24))
        } else {
            return ("基础", Color(red: 0.98, green: 0.44, blue: 0.42))
        }
    }

    private func passwordOptionToggle(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(active ? (isDark ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12)) : .secondary.opacity(0.55))
                Text(title)
                    .font(.system(size: 9.8, weight: active ? .semibold : .medium))
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5.2)
            .padding(.horizontal, 4)
            .liquidGlassCapsule(
                tint: active ? (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.085)) : nil,
                interactive: true,
                isDark: isDark
            )
        }
        .buttonStyle(TactilePressStyle())
    }

    // MARK: - Footer Bar
    private var footerBar: some View {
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
    private func compactMetricCell(icon: String, title: String, value: String, sub: String, progress: Double, tint: Color) -> some View {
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
    private func quickDockTile(icon: String, title: String, focalTint: Color?, action: @escaping () -> Void) -> some View {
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

    private func sectionCard<Content: View>(title: String, icon: String, @ViewBuilder content: () -> Content) -> some View {
        sectionCard(title: title, icon: icon, trailing: { EmptyView() }, content: content)
    }

    private func sectionCard<Trailing: View, Content: View>(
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

    private func actionTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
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

    private func compactMaintainTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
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

    private func snapTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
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
    private func controlCenterTile(icon: String, title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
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
    private func playerInlineVolumeSlider(accent: Color) -> some View {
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
    private func precisionTickSlider(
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

    // MARK: - 防休眠时长设置弹窗（v5 烟熏曜石 / 陶瓷微光实感弹层）
    private var keepAwakeModalOverlay: some View {
        let amber = Color(red: 1.0, green: 0.66, blue: 0.22)
        let presets: [(String, String)] = [
            ("15m", "15 分钟"),
            ("30m", "30 分钟"),
            ("1h", "1 小时"),
            ("2h", "2 小时"),
            ("4h", "4 小时"),
            ("forever", "持续常亮")
        ]
        return ZStack {
            Color.black.opacity(prefs.uiTheme == .liquidGlass ? (isDark ? 0.34 : 0.16) : (isDark ? 0.62 : 0.30))
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showKeepAwakeModal = false }
                }

            VStack(spacing: 12) {
                HStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(amber.opacity(isDark ? 0.20 : 0.14))
                            .overlay(Circle().stroke(amber.opacity(0.42), lineWidth: 0.65))
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(amber)
                    }
                    .frame(width: 30, height: 30)

                    VStack(alignment: .leading, spacing: 1.5) {
                        Text("防休眠时长设置")
                            .font(.system(size: 13.5, weight: .bold))
                            .foregroundColor(.primary)
                        Text(actions.keepAwakeRemainingText)
                            .font(.system(size: 10, weight: .medium, design: .monospaced))
                            .foregroundColor(actions.keepAwakeMode == "off" ? .secondary : amber)
                    }
                    Spacer()
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { ui.showKeepAwakeModal = false }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())
                }

                // 3×2 预设时长胶囊网格
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 3), spacing: 7) {
                    ForEach(presets, id: \.0) { code, label in
                        let active = actions.keepAwakeMode == code
                        Button {
                            actions.setKeepAwake(mode: code)
                            withAnimation(.easeOut(duration: 0.16)) { ui.showKeepAwakeModal = false }
                        } label: {
                            Text(label)
                                .font(.system(size: 11, weight: active ? .bold : .semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 7.5)
                                .foregroundColor(active ? primaryCtaFg : .primary)
                                .background(
                                    Group {
                                        if active {
                                            Capsule().fill(primaryCtaFill)
                                        } else {
                                            Capsule().fill(isDark ? Color.white.opacity(0.08) : Color(red: 0.946, green: 0.954, blue: 0.970))
                                        }
                                    }
                                )
                                .overlay(Capsule().stroke(active ? Color.clear : hairline, lineWidth: 0.55))
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }

                // 自定义分钟时长输入
                HStack(spacing: 7) {
                    Text("自定义")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary)
                    TextField("分钟", text: $ui.keepAwakeCustomMinutes)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .frame(width: 58)
                        .padding(.vertical, 5.5)
                        .liquidGlassWell(cornerRadius: 9, isDark: isDark)
                    Text("分钟")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button {
                        let mins = Int(ui.keepAwakeCustomMinutes.trimmingCharacters(in: .whitespaces)) ?? 60
                        actions.setKeepAwakeCustomMinutes(mins)
                        withAnimation(.easeOut(duration: 0.16)) { ui.showKeepAwakeModal = false }
                    } label: {
                        Text("开启定时")
                            .font(.system(size: 10.8, weight: .bold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .foregroundColor(primaryCtaFg)
                            .background(Capsule().fill(primaryCtaFill))
                    }
                    .buttonStyle(TactilePressStyle())
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .liquidGlassWell(cornerRadius: 12, isDark: isDark)

                if actions.keepAwakeMode != "off" {
                    Button {
                        actions.setKeepAwake(mode: "off")
                        withAnimation(.easeOut(duration: 0.16)) { ui.showKeepAwakeModal = false }
                    } label: {
                        Text("关闭防休眠")
                            .font(.system(size: 11.5, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .foregroundColor(.white)
                            .background(Capsule().fill(Color(red: 0.96, green: 0.28, blue: 0.34)))
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }
            .padding(16)
            .frame(width: 332)
            .background(
                Group {
                    if prefs.uiTheme == .liquidGlass {
                        UnifiedLiquidGlassSheetBackdrop(isDark: isDark, cornerRadius: 24, tintAccent: amber, opacityFactor: prefs.panelOpacity)
                    } else {
                        ZStack {
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .fill(
                                    isDark
                                    ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158), Color(red: 0.080, green: 0.088, blue: 0.114)], startPoint: .top, endPoint: .bottom)
                                    : LinearGradient(colors: [Color.white, Color(red: 0.982, green: 0.986, blue: 0.996)], startPoint: .top, endPoint: .bottom)
                                )
                            RadialGradient(
                                colors: [amber.opacity(isDark ? 0.16 : 0.09), Color.clear],
                                center: .top,
                                startRadius: 6,
                                endRadius: 170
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
    }

    /// 总览页「清缓存」联动磁盘清理默认选中安全缓存项，并在清理前弹出确认窗
    private func triggerQuickCacheCleanConfirm() {
        let presentDialog: () -> Void = {
            let selected = cleaner.categories.filter { $0.selected && $0.sizeBytes > 0 }
            guard !selected.isEmpty else {
                actions.showToast("当前暂无可清理的已选缓存")
                return
            }
            let names = selected.map { $0.name }.joined(separator: "、")
            let sizeText = SystemMonitor.formatBytes(cleaner.selectedCacheBytes)
            requestConfirm(
                title: "确认清理已选缓存？",
                message: "即将清理：\(names)\n预计释放 \(sizeText)，缓存会在应用需要时自动重建。",
                confirmLabel: "开始清理",
                isDestructive: false
            ) {
                cleaner.cleanSelectedCaches { msg in
                    actions.showToast(msg)
                }
            }
        }

        if cleaner.lastScanAt == nil || cleaner.categories.isEmpty {
            actions.showToast("正在扫描可安全清理缓存…")
            cleaner.scanCaches {
                presentDialog()
            }
        } else {
            presentDialog()
        }
    }

    private func requestConfirm(
        title: String,
        message: String,
        confirmLabel: String,
        isDestructive: Bool,
        onConfirm: @escaping () -> Void
    ) {
        withAnimation(.spring(response: 0.24, dampingFraction: 0.84)) {
            ui.pendingConfirm = PendingConfirmAction(
                title: title,
                message: message,
                confirmLabel: confirmLabel,
                isDestructive: isDestructive,
                onConfirm: onConfirm
            )
        }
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
