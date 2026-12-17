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

    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.blendingMode = .behindWindow
        v.state = .active
        v.material = isDark ? .hudWindow : .popover
        v.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = isDark ? .hudWindow : .popover
        nsView.blendingMode = .behindWindow
        nsView.state = .active
        nsView.appearance = NSAppearance(named: isDark ? .vibrantDark : .vibrantLight)
    }
}

// 原生 AppKit 拖放接收视图（100% 可靠接收 Finder / 桌面文件、文件夹与 .app，彻底替代不稳定的 SwiftUI onDrop）
final class NativeFileDropNSView: NSView {
    var onTargetedChange: ((Bool) -> Void)?
    var onDropFiles: (([URL]) -> Void)?

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        registerForDraggedTypes([.fileURL])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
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
    var onDropFiles: ([URL]) -> Void

    func makeNSView(context: Context) -> NativeFileDropNSView {
        let v = NativeFileDropNSView()
        v.onTargetedChange = { targeted in
            if self.isTargeted != targeted {
                self.isTargeted = targeted
            }
        }
        v.onDropFiles = onDropFiles
        return v
    }

    func updateNSView(_ nsView: NativeFileDropNSView, context: Context) {
        nsView.onTargetedChange = { targeted in
            if self.isTargeted != targeted {
                self.isTargeted = targeted
            }
        }
        nsView.onDropFiles = onDropFiles
    }
}

/// 局域网在线用户卡片：支持点击「发文件」或直接把任意格式文件拖拽到此卡片发起高速直传（≤2GB）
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
        ZStack {
            NativeFileDropOverlay(isTargeted: targetBinding, onDropFiles: onDropFiles)

            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: isDropTargeted
                                    ? [Color(red: 0.24, green: 0.64, blue: 1.0), Color(red: 0.36, green: 0.44, blue: 1.0)]
                                    : [Color(red: 0.20, green: 0.80, blue: 0.62).opacity(0.28), Color(red: 0.20, green: 0.60, blue: 1.0).opacity(0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    Image(systemName: isDropTargeted ? "tray.and.arrow.down.fill" : (peer.isWebPeer ? "globe" : "laptopcomputer"))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(isDropTargeted ? .white : (peer.isWebPeer ? Color(red: 0.36, green: 0.74, blue: 1.0) : Color(red: 0.30, green: 0.84, blue: 0.72)))
                }
                .frame(width: 30, height: 30)
                .allowsHitTesting(false)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(Color(red: 0.22, green: 0.86, blue: 0.54))
                            .frame(width: 6, height: 6)
                        Text(peer.name)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Text(peer.isWebPeer ? "\(peer.platformLabel)·网页端" : "\(peer.platformLabel)·客户端")
                            .font(.system(size: 8.5, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(
                                    peer.isWebPeer
                                        ? Color.blue.opacity(isDark ? 0.26 : 0.14)
                                        : Color.green.opacity(isDark ? 0.24 : 0.14)
                                )
                            )
                            .foregroundColor(
                                peer.isWebPeer
                                    ? Color(red: 0.38, green: 0.76, blue: 1.0)
                                    : Color(red: 0.24, green: 0.86, blue: 0.60)
                            )
                    }
                    Text(isDropTargeted ? "松开立即发送文件给「\(peer.name)」" : "\(peer.host):\(String(peer.port)) · 可直接拖文件到此发送")
                        .font(.system(size: 9.5, design: isDropTargeted ? .default : .monospaced))
                        .foregroundColor(isDropTargeted ? Color(red: 0.36, green: 0.76, blue: 1.0) : .secondary)
                        .lineLimit(1)
                }
                .allowsHitTesting(false)

                Spacer(minLength: 4)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .padding(.trailing, 74)
        }
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(isDropTargeted
                      ? Color.blue.opacity(isDark ? 0.26 : 0.14)
                      : (isDark ? Color.white.opacity(0.068) : Color.black.opacity(0.036)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .strokeBorder(
                    isDropTargeted ? Color.blue.opacity(0.85) : Color.white.opacity(isDark ? 0.12 : 0.45),
                    style: isDropTargeted ? StrokeStyle(lineWidth: 1.2, dash: [5, 3]) : StrokeStyle(lineWidth: 0.6)
                )
                .allowsHitTesting(false)
        )
        .overlay(alignment: .trailing) {
            Button(action: onPickFiles) {
                HStack(spacing: 3) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 9, weight: .semibold))
                    Text("发文件")
                        .font(.system(size: 10.2, weight: .semibold))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5.5)
                .foregroundColor(.white)
                .background(
                    Capsule().fill(LinearGradient(colors: [Color(red: 0.22, green: 0.58, blue: 1.0), Color(red: 0.38, green: 0.46, blue: 1.0)], startPoint: .leading, endPoint: .trailing))
                )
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
    @Published var wellnessMode: String = "pomodoro" // "pomodoro" | "timer" | "water"
    @Published var cleanerSubTab: String = "caches"  // "caches" | "large" | "tools"
    @Published var showLyricsDrawer: Bool = false
    @Published var showTranslatorModal: Bool = false
    @Published var showStickyNotesModal: Bool = false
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
    @ObservedObject var music: MusicPlayerManager
    @ObservedObject var stickyNotes: StickyNotesManager
    @ObservedObject var lanShare: LANShareManager
    @ObservedObject var audioBT: AudioBluetoothManager
    @ObservedObject var updater: AppUpdaterManager
    @ObservedObject var vault: VaultBridge
    @ObservedObject var appLauncher: AppLauncherManager
    @ObservedObject var ui: PopoverUIState

    var onClosePopover: () -> Void
    var onOpenPopover: () -> Void
    var onStatusModeChanged: (StatusDisplayMode) -> Void
    var onQuit: () -> Void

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

    // 内部磁贴：清透晶面玻璃槽
    private var subCardBg: Color {
        isDark ? Color.white.opacity(0.068) : Color.black.opacity(0.036)
    }

    private var cardStroke: Color {
        isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.075)
    }

    private var hairline: Color {
        isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)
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

    // 统一锁定 NSVisualEffectView(state: .active, blendingMode: .behindWindow) + 轻盈通透玻璃滤镜：
    // 深色通透不发黑、浅色清透如冰，且打开/关闭 Vault 主窗时底色 100% 一致
    @ViewBuilder
    private var liquidPopoverBackdrop: some View {
        ZStack {
            VisualEffectBackdrop(isDark: isDark)
            if isDark {
                Color(red: 0.08, green: 0.095, blue: 0.135).opacity(0.26)
                LinearGradient(
                    colors: [Color.white.opacity(0.06), Color.clear, Color.black.opacity(0.16)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                RadialGradient(
                    colors: [Color(red: 0.36, green: 0.58, blue: 1.0).opacity(0.09), Color.clear],
                    center: UnitPoint(x: 0.86, y: 0.05),
                    startRadius: 4,
                    endRadius: 230
                )
            } else {
                Color(red: 0.95, green: 0.965, blue: 0.99).opacity(0.42)
                LinearGradient(
                    colors: [Color.white.opacity(0.48), Color.white.opacity(0.14)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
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
                    .zIndex(10)

                    GeometryReader { scrollGeo in
                        ScrollView(.vertical, showsIndicators: false) {
                            VStack(spacing: 8.5) {
                                switch ui.selectedTab {
                                case .overview:  overviewTab(viewportHeight: max(500, scrollGeo.size.height - 17))
                                case .apps:      appsTab
                                case .cleaner:   cleanerTab
                                case .clipboard: clipboardTab
                                case .vault:     vaultTab
                                case .processes: processesTab
                                case .tools:     toolsTab
                                }
                            }
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8.5)
                        }
                        .frame(width: scrollGeo.size.width, height: scrollGeo.size.height)
                        .clipShape(Rectangle())
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .zIndex(1)

                    VStack(spacing: 0) {
                        featheredHairline
                        footerBar
                    }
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

            // 删除 / 清理操作确认弹窗（zIndex 60，最高交互层）
            if let confirm = ui.pendingConfirm {
                ZStack {
                    Color.black.opacity(isDark ? 0.64 : 0.32)
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.easeOut(duration: 0.16)) { ui.pendingConfirm = nil }
                        }

                    VStack(spacing: 12) {
                        ZStack {
                            Circle()
                                .fill((confirm.isDestructive ? Color.red : Color.blue).opacity(0.20))
                                .frame(width: 42, height: 42)
                            Image(systemName: confirm.isDestructive ? "trash.fill" : "exclamationmark.triangle.fill")
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundColor(confirm.isDestructive ? Color(red: 1.0, green: 0.42, blue: 0.38) : Color(red: 0.32, green: 0.68, blue: 1.0))
                        }

                        VStack(spacing: 5) {
                            Text(confirm.title)
                                .font(.system(size: 13.5, weight: .semibold))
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
                                    .font(.system(size: 11.5, weight: .medium))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7.5)
                                    .foregroundColor(.primary)
                                    .liquidGlassCapsule(tint: nil, clear: true, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())

                            Button {
                                let handler = confirm.onConfirm
                                withAnimation(.easeOut(duration: 0.16)) { ui.pendingConfirm = nil }
                                handler()
                            } label: {
                                Text(confirm.confirmLabel)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 7.5)
                                    .foregroundColor(.white)
                                    .liquidGlassCapsule(
                                        tint: confirm.isDestructive
                                            ? Color(red: 0.96, green: 0.28, blue: 0.26).opacity(0.90)
                                            : Color(red: 0.16, green: 0.56, blue: 1.0).opacity(0.90),
                                        interactive: true,
                                        isDark: isDark
                                    )
                            }
                            .buttonStyle(TactilePressStyle())
                        }
                    }
                    .padding(18)
                    .frame(width: 316)
                    .background(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .fill(isDark ? Color(red: 0.095, green: 0.105, blue: 0.145).opacity(0.985) : Color.white.opacity(0.98))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(
                                LinearGradient(
                                    colors: isDark ? [Color.white.opacity(0.28), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.75
                            )
                            .allowsHitTesting(false)
                    )
                    .shadow(color: .black.opacity(0.50), radius: 26, y: 12)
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
        .frame(width: 448, height: 676)
        .clipped()
        .preferredColorScheme(actions.isDarkAppearance ? .dark : .light)
        .animation(.easeInOut(duration: 0.22), value: actions.isDarkAppearance)
        .animation(.easeOut(duration: 0.18), value: actions.toastMessage)
        .onChange(of: ui.selectedTab) { _, tab in
            ui.showTranslatorModal = false
            ui.showStickyNotesModal = false
            ui.pendingConfirm = nil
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
        .onAppear {
            actions.onOpenTranslatorRequested = {
                ui.selectedTab = .overview
                ui.showStickyNotesModal = false
                ui.showTranslatorModal = true
                onOpenPopover()
            }
            if ui.generatedPassword.isEmpty {
                regeneratePassword()
            }
            if ui.qrInput.isEmpty && !lanShare.shareURLString.isEmpty {
                ui.qrInput = lanShare.shareURLString
            }
            if ui.lanNicknameDraft.isEmpty {
                ui.lanNicknameDraft = lanShare.nickname
            }
        }
    }

    // MARK: - Header
    private var headerBar: some View {
        HStack(spacing: 10) {
            // Apple 钛金磨砂玻璃徽章图标
            ZStack {
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.24, green: 0.28, blue: 0.38), Color(red: 0.07, green: 0.085, blue: 0.125)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                // 顶部玻璃弧形高光
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.28), Color.white.opacity(0.02), Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )
                RoundedRectangle(cornerRadius: 9.5, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [Color.white.opacity(0.50), Color.white.opacity(0.10)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.75
                    )

                VaultVMarkShape()
                    .stroke(
                        LinearGradient(colors: [Color.white, Color(red: 0.80, green: 0.88, blue: 1.0)], startPoint: .top, endPoint: .bottom),
                        style: StrokeStyle(lineWidth: 2.25, lineCap: .round, lineJoin: .round)
                    )
                    .frame(width: 14.5, height: 14.5)
                    .shadow(color: Color(red: 0.45, green: 0.72, blue: 1.0).opacity(0.55), radius: 3, y: 0.5)

                Circle()
                    .fill(Color.white)
                    .frame(width: 2.6, height: 2.6)
                    .offset(y: -4.2)
                    .shadow(color: .white.opacity(0.8), radius: 2)
            }
            .frame(width: 30, height: 30)
            .shadow(color: .black.opacity(0.38), radius: 6, y: 2.5)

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
                Text("Mac 系统管家 · 内置 3D Vault 文件库")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
            }

            Spacer()

            Button {
                withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                    ui.showTranslatorModal = false
                    ui.showStickyNotesModal.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "note.text")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(Color(red: 1.0, green: 0.72, blue: 0.24))
                    Text("便签")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(-0.1)
                }
                .padding(.horizontal, 9.5)
                .padding(.vertical, 6)
                .foregroundColor(.primary)
                .liquidGlassCapsule(
                    tint: ui.showStickyNotesModal ? Color(red: 1.0, green: 0.72, blue: 0.24).opacity(0.28) : nil,
                    interactive: true,
                    isDark: isDark
                )
            }
            .buttonStyle(TactilePressStyle())
            .help("打开多便签与桌面悬浮便签（共 \(stickyNotes.notes.count) 条）")

            Button {
                vault.openVaultApp()
                onClosePopover()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.forward.app.fill")
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text("Vault")
                        .font(.system(size: 11, weight: .semibold))
                        .tracking(-0.1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .foregroundColor(.primary)
                .liquidGlassCapsule(tint: isDark ? Color(red: 0.14, green: 0.16, blue: 0.24).opacity(0.65) : Color.black.opacity(0.06), interactive: true, isDark: isDark)
            }
            .buttonStyle(TactilePressStyle())
            .help("打开 3D Vault 文件库主窗口")
        }
        .padding(.horizontal, 13)
        .padding(.top, 11)
        .padding(.bottom, 8)
    }

    // MARK: - Apple Native Liquid Glass Segmented Tabs（液态水滴形变滑块 + 全区域点击）
    private var tabBar: some View {
        HStack(spacing: 2) {
            ForEach(BarTab.allCases) { tab in
                let active = ui.selectedTab == tab
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        ui.selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: tab.symbol)
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 9.8, weight: active ? .semibold : .medium))
                            .foregroundColor(active ? .primary : .secondary.opacity(0.85))
                        Text(tab.rawValue)
                            .font(.system(size: 10.4, weight: active ? .semibold : .medium))
                            .tracking(-0.2)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6.5)
                    .liquidGlassMorphThumb(active: active, id: "mainTabThumb", in: glassMorphNS, isDark: isDark)
                    .contentShape(Capsule())
                    .foregroundColor(active ? .primary : .secondary)
                }
                .buttonStyle(TactilePressStyle())
            }
        }
        .padding(3)
        .background(
            Capsule().fill(isDark ? Color.black.opacity(0.24) : Color.black.opacity(0.06))
        )
        .overlay(
            Capsule()
                .strokeBorder(
                    LinearGradient(
                        colors: isDark
                        ? [Color.white.opacity(0.18), Color.white.opacity(0.05)]
                        : [Color.black.opacity(0.08), Color.white.opacity(0.6)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.6
                )
                .allowsHitTesting(false)
        )
        .padding(.horizontal, 13)
        .padding(.bottom, 9)
    }

    // MARK: - Tab 1: 总览（Apple Control Center 质感：4合1仪表带 + 音乐播放器 + 效率快手 + 4x2控制中心 + 三合一专注/计时/喝水，铺满整屏无留白）
    private func overviewTab(viewportHeight: CGFloat) -> some View {
        VStack(spacing: 0) {
            // 1. 紧凑 4 合 1 硬件实时仪表带
            HStack(spacing: 0) {
                compactMetricCell(
                    icon: "cpu",
                    title: "CPU",
                    value: String(format: "%.0f%%", monitor.cpuUsage),
                    sub: monitor.cpuUsage > 70 ? "偏高" : "流畅",
                    progress: monitor.cpuUsage / 100.0,
                    tint: monitor.cpuUsage > 75 ? Color(red: 1.0, green: 0.62, blue: 0.18) : Color(red: 0.26, green: 0.62, blue: 1.0)
                )
                Rectangle().fill(hairline).frame(width: 0.5, height: 40)
                compactMetricCell(
                    icon: "memorychip",
                    title: "内存",
                    value: String(format: "%.1fG", monitor.memUsedGB),
                    sub: String(format: "%.0f%%", monitor.memPercent),
                    progress: monitor.memPercent / 100.0,
                    tint: monitor.memPercent > 82 ? Color(red: 1.0, green: 0.62, blue: 0.18) : Color(red: 0.48, green: 0.52, blue: 1.0)
                )
                Rectangle().fill(hairline).frame(width: 0.5, height: 40)
                Button {
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                        ui.selectedTab = .cleaner
                    }
                } label: {
                    compactMetricCell(
                        icon: "internaldrive",
                        title: "磁盘余",
                        value: String(format: "%.0fG", monitor.diskFreeGB),
                        sub: String(format: "共%.0fG", monitor.diskTotalGB),
                        progress: monitor.diskPercent / 100.0,
                        tint: Color(red: 0.16, green: 0.82, blue: 0.76)
                    )
                }
                .buttonStyle(.plain)
                .help("点击进入磁盘清理与大文件分析")
                Rectangle().fill(hairline).frame(width: 0.5, height: 40)
                compactMetricCell(
                    icon: "arrow.down.circle.fill",
                    title: monitor.batteryLevel != nil ? "电量\(monitor.batteryLevel!)%\(monitor.batteryCharging ? "⚡" : "")" : "网速",
                    value: SystemMonitor.formatSpeed(monitor.netDownBps).replacingOccurrences(of: "/s", with: ""),
                    sub: "↑\(SystemMonitor.formatSpeed(monitor.netUpBps).replacingOccurrences(of: "/s", with: ""))",
                    progress: min(1.0, monitor.netDownBps / 5_000_000.0),
                    tint: Color(red: 0.20, green: 0.84, blue: 0.52)
                )
            }
            .padding(.vertical, 7.5)
            .padding(.horizontal, 4)
            .liquidGlassCard(cornerRadius: 16, isDark: isDark)

            Spacer(minLength: 6)

            // 2. 🎵 Apple Liquid Glass 音乐播放器（Apple Music / 网易云 / QQ 音乐 / Spotify · 封面 · 专辑 · 实时同步歌词）
            musicPlayerCard

            Spacer(minLength: 6)

            // 3. 效率快手 4 列紧凑玻璃带（与下方 4×2 控制中心完美对齐，首屏零滚动）
            HStack(spacing: 6.5) {
                quickMiniTile(icon: "text.viewfinder", title: "截图 OCR", tint: Color(red: 0.30, green: 0.64, blue: 1.0)) {
                    actions.captureAndOCR(onClosePopover: onClosePopover, clipboard: clipboard)
                }
                quickMiniTile(icon: "character.bubble.fill", title: "快捷翻译", tint: Color(red: 0.56, green: 0.44, blue: 1.0)) {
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
                quickMiniTile(icon: "scroll.fill", title: "长截图/录屏", tint: Color(red: 1.0, green: 0.56, blue: 0.24)) {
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
                quickMiniTile(icon: "pin.fill", title: "贴图标注", tint: Color(red: 0.16, green: 0.82, blue: 0.74)) {
                    PinCaptureManager.shared.startCaptureAndPin(onClosePopover: onClosePopover, vault: vault, actions: actions)
                }
                .contextMenu {
                    Button("📌 截图贴在屏幕上 / 全能标注") {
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

            Spacer(minLength: 6)

            // 4. 系统控制中心 4x2 + Apple 经典系统音量 & 屏幕亮度液态玻璃双滑块
            sectionCard(title: "系统控制中心", icon: "switch.2") {
                VStack(spacing: 7) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 6) {
                        controlCenterTile(
                            icon: "cup.and.saucer.fill",
                            title: actions.keepAwakeMode == "off" ? "防休眠" : (actions.keepAwakeMode == "forever" ? "常亮中" : actions.keepAwakeMode),
                            active: actions.keepAwakeMode != "off",
                            tint: .orange
                        ) {
                            actions.setKeepAwake(mode: actions.keepAwakeMode == "off" ? "2h" : "off")
                        }
                        .contextMenu {
                            Button("30 分钟") { actions.setKeepAwake(mode: "30m") }
                            Button("2 小时") { actions.setKeepAwake(mode: "2h") }
                            Button("持续常亮") { actions.setKeepAwake(mode: "forever") }
                            Divider()
                            Button("关闭防休眠") { actions.setKeepAwake(mode: "off") }
                        }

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
                            audioBT.toggleSystemMute()
                        }
                        controlCenterTile(icon: "lock.display", title: "立即息屏", active: false, tint: Color(red: 0.34, green: 0.66, blue: 1.0)) {
                            onClosePopover()
                            actions.sleepDisplay()
                        }
                        controlCenterTile(icon: "arrow.triangle.2.circlepath", title: "重启访达", active: false, tint: Color(red: 0.24, green: 0.78, blue: 0.96)) {
                            actions.restartFinder()
                        }
                        controlCenterTile(icon: "sparkles.rectangle.stack.fill", title: "清Vault缓存", active: false, tint: Color(red: 0.18, green: 0.82, blue: 0.74)) {
                            vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                        }
                    }

                    // Apple Control Center 经典双液态玻璃滑块：屏幕亮度 + 系统音量（拖动/点击 0ms 响应）
                    HStack(spacing: 7) {
                        appleControlSlider(
                            icon: "sun.max.fill",
                            title: "亮度",
                            value: audioBT.screenBrightness,
                            tint: Color(red: 1.0, green: 0.76, blue: 0.24),
                            onIconTap: {
                                audioBT.setScreenBrightness(audioBT.screenBrightness < 0.95 ? 1.0 : 0.65)
                            },
                            onChange: { v in
                                audioBT.setScreenBrightness(v)
                            }
                        )
                        appleControlSlider(
                            icon: audioBT.systemMuted || audioBT.systemVolume <= 0.01 ? "speaker.slash.fill" : (audioBT.systemVolume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.3.fill"),
                            title: "音量",
                            value: audioBT.systemMuted ? 0 : audioBT.systemVolume,
                            tint: Color(red: 0.30, green: 0.64, blue: 1.0),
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
            }

            Spacer(minLength: 6)

            // 5. 番茄钟 · 计时器 · 喝水提醒（三合一高能专注与健康卡片，均支持后台独立运行）
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 5) {
                    ForEach([
                        ("pomodoro", "番茄钟", "flame.fill", actions.pomoRemainingSec > 0, Color(red: 1.0, green: 0.46, blue: 0.38)),
                        ("timer", "计时器", "timer", (actions.countdownRemainingSec > 0 || actions.stopwatchRunning || actions.stopwatchElapsedSec > 0), Color(red: 0.38, green: 0.68, blue: 1.0)),
                        ("water", "喝水提醒", "drop.fill", actions.waterEnabled, Color(red: 0.24, green: 0.82, blue: 0.96))
                    ], id: \.0) { key, title, sym, isLive, dotColor in
                        let selected = ui.wellnessMode == key
                        Button {
                            withAnimation(.easeOut(duration: 0.14)) { ui.wellnessMode = key }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: sym)
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(selected ? dotColor : .secondary)
                                Text(title)
                                    .font(.system(size: 11, weight: selected ? .semibold : .medium))
                                if isLive {
                                    Circle()
                                        .fill(dotColor)
                                        .frame(width: 5, height: 5)
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5.5)
                            .liquidGlassMorphThumb(active: selected, id: "wellnessThumb", in: glassMorphNS, isDark: isDark)
                            .foregroundColor(selected ? .primary : .secondary)
                            .contentShape(Capsule())
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                }
                .padding(3)
                .background(
                    Capsule().fill(isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.055))
                )
                .clipShape(Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(Color.white.opacity(isDark ? 0.14 : 0.55), lineWidth: 0.55)
                        .allowsHitTesting(false)
                )

                if ui.wellnessMode == "pomodoro" {
                    if actions.pomoRemainingSec > 0 {
                        VStack(spacing: 6) {
                            HStack(spacing: 8) {
                                Text(actions.pomoFormatted)
                                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                                    .foregroundColor(actions.pomoPhase == "focus" ? Color(red: 1.0, green: 0.50, blue: 0.42) : Color(red: 0.24, green: 0.84, blue: 0.62))
                                Text(actions.pomoPhaseLabel)
                                    .font(.system(size: 10, weight: .semibold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background((actions.pomoPhase == "focus" ? Color.red : Color.green).opacity(0.18), in: Capsule())
                                    .foregroundColor(actions.pomoPhase == "focus" ? Color(red: 1.0, green: 0.56, blue: 0.48) : Color(red: 0.28, green: 0.86, blue: 0.62))
                                Spacer()
                                Button(actions.pomoRunning ? "暂停" : "继续") {
                                    actions.togglePomodoroPause()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Button("结束") {
                                    actions.stopPomodoro()
                                    actions.showToast("已结束番茄钟")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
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
                            .frame(height: 4)
                        }
                    } else {
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach([("focus", "25m 专注"), ("shortBreak", "5m 短休"), ("longBreak", "15m 长休")], id: \.0) { phase, label in
                                    Button {
                                        actions.startPomodoro(phase: phase)
                                    } label: {
                                        Text(label)
                                            .font(.system(size: 11, weight: .medium))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 5.5)
                                            .foregroundColor(.primary)
                                            .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                    }
                                    .buttonStyle(TactilePressStyle())
                                }
                            }
                            HStack {
                                Text("今日已完成 \(actions.pomoCompletedToday) 个番茄")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Text("结束后响铃并推送通知")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary.opacity(0.75))
                            }
                        }
                    }
                } else if ui.wellnessMode == "timer" {
                    if actions.countdownRemainingSec > 0 {
                        VStack(spacing: 6) {
                            HStack(spacing: 8) {
                                Text(actions.countdownFormatted)
                                    .font(.system(size: 20, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.42, green: 0.74, blue: 1.0))
                                Text("倒计时")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button(actions.countdownRunning ? "暂停" : "继续") {
                                    actions.toggleCountdownPause()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Button("结束") {
                                    actions.stopCountdown()
                                    actions.showToast("已结束倒计时")
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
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
                            .frame(height: 4)
                        }
                    } else {
                        VStack(spacing: 6) {
                            HStack(spacing: 8) {
                                Text(actions.stopwatchFormatted)
                                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                                    .foregroundColor(actions.stopwatchRunning ? Color(red: 0.42, green: 0.74, blue: 1.0) : .primary)
                                Text(actions.stopwatchRunning ? "正计时中" : "秒表")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button(actions.stopwatchRunning ? "暂停" : (actions.stopwatchElapsedSec > 0 ? "继续" : "开始正计时")) {
                                    actions.toggleStopwatch()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                if actions.stopwatchElapsedSec > 0 {
                                    Button("归零") {
                                        actions.resetStopwatch()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            HStack(spacing: 5) {
                                ForEach([(5, "5分钟"), (15, "15分钟"), (30, "30分钟"), (60, "60分钟")], id: \.0) { mins, label in
                                    Button {
                                        actions.startCountdown(minutes: mins)
                                    } label: {
                                        Text(label)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 5)
                                            .foregroundColor(.primary)
                                            .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                    }
                                    .buttonStyle(TactilePressStyle())
                                }
                            }
                        }
                    }
                } else {
                    // 喝水提醒模式
                    VStack(spacing: 7) {
                        HStack(spacing: 8) {
                            Button {
                                actions.toggleWaterReminder()
                            } label: {
                                HStack(spacing: 5) {
                                    Image(systemName: actions.waterEnabled ? "bell.badge.fill" : "bell.slash")
                                        .font(.system(size: 11))
                                    Text(actions.waterEnabled ? "下次 \(actions.waterFormatted)" : "已关闭提醒")
                                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .foregroundColor(actions.waterEnabled ? Color(red: 0.36, green: 0.88, blue: 0.98) : .secondary)
                                .liquidGlassCapsule(tint: actions.waterEnabled ? Color.cyan.opacity(0.32) : nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())

                            Spacer()

                            Text("今日 \(actions.waterCupsToday)/\(actions.waterDailyGoal) 杯")
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(.primary)
                                .contextMenu {
                                    Button("重置今日杯数") { actions.resetWaterCups() }
                                }

                            Button {
                                actions.drinkOneCup()
                            } label: {
                                HStack(spacing: 3) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 9.5, weight: .bold))
                                    Text("喝一杯")
                                        .font(.system(size: 11, weight: .semibold))
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .foregroundColor(.white)
                                .liquidGlassCapsule(tint: Color(red: 0.14, green: 0.72, blue: 0.96).opacity(0.85), interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                        }

                        HStack(spacing: 5) {
                            Text("间隔")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                            ForEach([30, 45, 60, 90], id: \.self) { mins in
                                let active = actions.waterEnabled && actions.waterIntervalMin == mins
                                Button {
                                    actions.setWaterInterval(mins)
                                } label: {
                                    Text("\(mins)分")
                                        .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4.5)
                                        .foregroundColor(active ? Color(red: 0.38, green: 0.90, blue: 1.0) : .secondary)
                                        .liquidGlassCapsule(tint: active ? Color.cyan.opacity(0.34) : nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }
                    }
                }
            }
            .padding(9)
            .liquidGlassCard(cornerRadius: 16, isDark: isDark)

            if !actions.pickedColors.isEmpty {
                Spacer().frame(height: 8.5)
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
        .frame(minHeight: viewportHeight, alignment: .top)
    }

    // MARK: - Apple Liquid Glass Now Playing 音乐卡片（播放中 / 待播放 / 未播放三态精雕美学）
    private var musicPlayerCard: some View {
        let accent = music.hasActiveTrack ? music.artworkAccent : Color(red: 0.96, green: 0.34, blue: 0.50)
        return VStack(spacing: 6.5) {
            if music.hasActiveTrack {
                HStack(spacing: 11) {
                    // 专辑封面 + 播放动态角标 + 播放器来源徽章
                    Button {
                        music.openPlayerApp()
                    } label: {
                        ZStack(alignment: .bottomTrailing) {
                            ZStack(alignment: .topLeading) {
                                Group {
                                    if let art = music.artworkImage {
                                        Image(nsImage: art)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                    } else {
                                        ZStack {
                                            LinearGradient(colors: [accent.opacity(0.95), accent.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                            Image(systemName: "music.note")
                                                .font(.system(size: 19, weight: .semibold))
                                                .foregroundColor(.white)
                                        }
                                    }
                                }
                                .frame(width: 52, height: 52)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(
                                            LinearGradient(colors: [Color.white.opacity(0.42), Color.white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                            lineWidth: 0.75
                                        )
                                )
                                .shadow(color: accent.opacity(isDark ? 0.45 : 0.26), radius: 9, y: 3)

                                if music.isPlaying {
                                    HStack(spacing: 1.5) {
                                        Capsule().fill(Color.white).frame(width: 2, height: 6)
                                        Capsule().fill(Color.white).frame(width: 2, height: 10)
                                        Capsule().fill(Color.white).frame(width: 2, height: 5)
                                    }
                                    .padding(.horizontal, 4.5)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(Color.black.opacity(0.58)))
                                    .padding(4)
                                }
                            }

                            if let appIcon = music.sourceAppIcon() {
                                Image(nsImage: appIcon)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 18, height: 18)
                                    .padding(1.5)
                                    .background(Circle().fill(isDark ? Color(red: 0.10, green: 0.11, blue: 0.15).opacity(0.92) : Color.white.opacity(0.95)))
                                    .clipShape(Circle())
                                    .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                                    .offset(x: 4, y: 4)
                            }
                        }
                    }
                    .buttonStyle(TactilePressStyle())
                    .help("点击打开 \(music.source.rawValue)")

                    // 歌曲名 + 状态胶囊 + 歌手·专辑 + 同步歌词胶囊
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(music.title)
                                .font(.system(size: 13, weight: .semibold))
                                .tracking(-0.2)
                                .foregroundColor(.primary)
                                .lineLimit(1)

                            Text(music.isPlaying ? "播放中" : "待播放")
                                .font(.system(size: 8.5, weight: .semibold))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(music.isPlaying ? accent.opacity(isDark ? 0.26 : 0.16) : (isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06))))
                                .foregroundColor(music.isPlaying ? (isDark ? accent : accent) : .secondary)
                        }

                        Text(music.album.isEmpty ? "\(music.artist) · \(music.source.rawValue)" : "\(music.artist) · \(music.album)")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .lineLimit(1)

                        HStack(spacing: 4) {
                            Image(systemName: "waveform")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundColor(accent.opacity(0.92))
                            Text(music.currentLyricText.isEmpty ? "\(music.source.rawValue) · 点击右侧「词」查看歌词" : music.currentLyricText)
                                .font(.system(size: 10.2, weight: .medium))
                                .foregroundColor(music.currentLyricText.isEmpty ? .secondary : (isDark ? Color.white.opacity(0.90) : .primary.opacity(0.86)))
                                .lineLimit(1)
                                .animation(.easeInOut(duration: 0.25), value: music.currentLyricText)
                        }
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(isDark ? accent.opacity(0.14) : accent.opacity(0.10))
                        )
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    // 精致媒体控制簇 + 歌词开关
                    HStack(spacing: 4) {
                        Button { music.previousTrack() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.primary.opacity(0.85))
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                        }
                        .buttonStyle(TactilePressStyle())

                        Button { music.togglePlayPause() } label: {
                            Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 31, height: 31)
                                .background(
                                    Circle()
                                        .fill(LinearGradient(colors: [accent.opacity(1.0), accent.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                        .overlay(
                                            Circle()
                                                .fill(LinearGradient(colors: [Color.white.opacity(0.32), Color.clear], startPoint: .top, endPoint: .center))
                                        )
                                        .overlay(Circle().stroke(Color.white.opacity(0.42), lineWidth: 0.65))
                                )
                                .shadow(color: accent.opacity(0.46), radius: 7, y: 2.5)
                        }
                        .buttonStyle(TactilePressStyle())

                        Button { music.nextTrack() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.primary.opacity(0.85))
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                        }
                        .buttonStyle(TactilePressStyle())

                        Button {
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                                ui.showLyricsDrawer.toggle()
                            }
                        } label: {
                            Text("词")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(ui.showLyricsDrawer ? .white : .secondary)
                                .frame(width: 22, height: 22)
                                .background(
                                    Circle().fill(ui.showLyricsDrawer ? accent.opacity(0.90) : (isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                                )
                        }
                        .buttonStyle(TactilePressStyle())
                        .help(ui.showLyricsDrawer ? "收起同步歌词" : "展开完整同步歌词")

                        audioBluetoothCompactButton
                    }
                }

                // 精雕交互进度条 + 内联播放器独立音量微滑块（0px 增高，拖动直调 Spotify/Music/网易云音量）
                if music.durationSec > 1 {
                    HStack(spacing: 6) {
                        Text(MusicPlayerManager.formatTime(music.elapsedSec))
                            .font(.system(size: 8.8, weight: .medium, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(width: 28, alignment: .leading)

                        GeometryReader { geo in
                            let ratio = min(1.0, max(0.0, music.elapsedSec / max(1, music.durationSec)))
                            let fillW = max(5, geo.size.width * ratio)
                            ZStack(alignment: .leading) {
                                Capsule().fill(isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.08))
                                    .frame(height: 4)
                                Capsule()
                                    .fill(LinearGradient(colors: [accent.opacity(0.75), accent], startPoint: .leading, endPoint: .trailing))
                                    .frame(width: fillW, height: 4)
                                    .shadow(color: accent.opacity(0.45), radius: 3)
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 8, height: 8)
                                    .shadow(color: accent.opacity(0.65), radius: 3)
                                    .offset(x: max(0, min(geo.size.width - 8, fillW - 4)))
                            }
                            .frame(maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture { loc in
                                let frac = loc.x / max(1, geo.size.width)
                                music.seek(to: frac)
                            }
                        }
                        .frame(height: 11)

                        Text(MusicPlayerManager.formatTime(music.durationSec))
                            .font(.system(size: 8.8, weight: .medium, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(width: 28, alignment: .trailing)

                        Rectangle().fill(hairline).frame(width: 0.6, height: 10)

                        playerInlineVolumeSlider(accent: accent)
                    }
                } else {
                    // 无时长返回时保留视觉等高 + 播放器音量滑块
                    HStack(spacing: 6) {
                        Circle()
                            .fill(music.isPlaying ? accent : Color.secondary.opacity(0.55))
                            .frame(width: 5, height: 5)
                        Text("音源：\(music.source.rawValue)")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.secondary)
                        Spacer()
                        playerInlineVolumeSlider(accent: accent)
                    }
                    .frame(height: 11)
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
                // 未播放精致待机态：极光唱片徽章 + 本机主流音乐 App 快捷启动胶囊带（与播放态保持视觉等高）
                VStack(spacing: 7.5) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(
                                    LinearGradient(
                                        colors: [Color(red: 0.98, green: 0.28, blue: 0.48), Color(red: 0.54, green: 0.36, blue: 1.0)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .overlay(
                                    Circle()
                                        .fill(LinearGradient(colors: [Color.white.opacity(0.36), Color.clear], startPoint: .top, endPoint: .center))
                                )
                                .overlay(Circle().stroke(Color.white.opacity(0.42), lineWidth: 0.7))
                            Image(systemName: "music.note")
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 38, height: 38)
                        .shadow(color: Color(red: 0.96, green: 0.30, blue: 0.52).opacity(0.40), radius: 8, y: 2.5)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 5) {
                                Text("此刻静谧 · 点选音乐即刻播放")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(.primary)
                                Text("待机")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                                    .foregroundColor(.secondary)
                            }
                            Text("支持 Apple Music · 网易云 · QQ音乐 · Spotify 歌词同步")
                                .font(.system(size: 9.6))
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
                                .background(Circle().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.055)))
                        }
                        .buttonStyle(TactilePressStyle())
                        .help("检测正在运行的音乐播放器与蓝牙电量")
                    }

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
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 5)
                                    .padding(.horizontal, 6)
                                    .liquidGlassWell(cornerRadius: 9, isDark: isDark)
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
                        .padding(.vertical, 5.5)
                        .liquidGlassWell(cornerRadius: 9, isDark: isDark)
                    }
                }
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [accent.opacity(isDark ? 0.26 : 0.15), Color.clear],
                            center: UnitPoint(x: 0.14, y: 0.35),
                            startRadius: 4,
                            endRadius: 220
                        )
                    )
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(
                        RadialGradient(
                            colors: [Color(red: 0.44, green: 0.52, blue: 1.0).opacity(isDark ? 0.10 : 0.06), Color.clear],
                            center: UnitPoint(x: 0.88, y: 0.80),
                            startRadius: 4,
                            endRadius: 160
                        )
                    )
            }
            .allowsHitTesting(false)
        )
        .liquidGlassCard(cornerRadius: 17, isDark: isDark)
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
        ZStack {
            Color.black.opacity(isDark ? 0.64 : 0.32)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showTranslatorModal = false }
                }

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.58, green: 0.44, blue: 1.0), Color(red: 0.32, green: 0.56, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "character.bubble.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 26, height: 26)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text("快捷翻译")
                                .font(.system(size: 13, weight: .semibold))
                            if !actions.translateLatencyLabel.isEmpty {
                                Text(actions.translateLatencyLabel)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Color.green.opacity(0.18)))
                                    .foregroundColor(Color(red: 0.28, green: 0.86, blue: 0.62))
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
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                }

                // 语言选择栏 + 一键互换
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
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.primary)
                            .frame(width: 28, height: 24)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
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

                // 输入框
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
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(Color(red: 0.42, green: 0.72, blue: 1.0))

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
                        .padding(6)
                        .frame(height: 82)
                        .liquidGlassWell(cornerRadius: 10, isDark: isDark)
                        .onChange(of: actions.translateInput) { _, _ in
                            actions.scheduleAutoTranslate()
                        }
                }

                // 翻译操作按钮（立即翻译 + 截屏翻译）
                HStack(spacing: 7) {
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
                        .padding(.horizontal, 13)
                        .padding(.vertical, 7.5)
                        .foregroundColor(.primary)
                        .background(
                            Capsule().fill(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.06))
                        )
                        .overlay(
                            Capsule().stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.08), lineWidth: 0.55)
                        )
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
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(actions.isTranslating ? "正在翻译…" : "立即翻译")
                                .font(.system(size: 11.5, weight: .semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
                        .foregroundColor(.white)
                        .background(
                            Capsule().fill(LinearGradient(colors: [Color(red: 0.48, green: 0.40, blue: 1.0), Color(red: 0.22, green: 0.58, blue: 1.0)], startPoint: .leading, endPoint: .trailing))
                        )
                        .shadow(color: Color(red: 0.36, green: 0.50, blue: 1.0).opacity(0.36), radius: 7, y: 2)
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(actions.isTranslating)
                }

                // 译文结果区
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
                                .foregroundColor(Color(red: 0.26, green: 0.84, blue: 0.62))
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
                            .padding(8)
                    }
                    .frame(height: 88)
                    .liquidGlassWell(cornerRadius: 10, isDark: isDark)
                }
            }
            .padding(16)
            .frame(width: 386)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isDark ? Color(red: 0.09, green: 0.10, blue: 0.14).opacity(0.985) : Color.white.opacity(0.98))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isDark ? [Color.white.opacity(0.28), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(0.52), radius: 28, y: 12)
            .transition(.scale(scale: 0.94).combined(with: .opacity))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .transition(.opacity)
    }

    // MARK: - 多便签与桌面悬浮便签工作台弹窗
    private var stickyNotesModalOverlay: some View {
        let activeNote = stickyNotes.selectedNoteId.flatMap { stickyNotes.note(by: $0) } ?? stickyNotes.sortedNotes.first
        let palette = StickyNotePalette.from(activeNote?.colorKey ?? "amber")

        return ZStack {
            Color.black.opacity(isDark ? 0.62 : 0.30)
                .contentShape(Rectangle())
                .onTapGesture {
                    withAnimation(.easeOut(duration: 0.16)) { ui.showStickyNotesModal = false }
                }

            VStack(spacing: 10) {
                // 顶栏：标题 + 新建便签 + 关闭
                HStack(spacing: 8) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(LinearGradient(colors: [palette.accent, palette.accent.opacity(0.68)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        Image(systemName: "note.text")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 26, height: 26)

                    VStack(alignment: .leading, spacing: 1) {
                        Text("随手便签（\(stickyNotes.notes.count)）")
                            .font(.system(size: 13, weight: .semibold))
                        Text("自动本地保存 · 可固定为桌面悬浮便签窗")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    Button {
                        let nextColors = StickyNotePalette.allCases.map(\.rawValue)
                        let pick = nextColors[stickyNotes.notes.count % nextColors.count]
                        _ = stickyNotes.createNote(colorKey: pick)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "plus").font(.system(size: 10, weight: .bold))
                            Text("新建").font(.system(size: 10.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .foregroundColor(.white)
                        .background(Capsule().fill(palette.accent.opacity(0.9)))
                    }
                    .buttonStyle(TactilePressStyle())

                    Button {
                        withAnimation(.easeOut(duration: 0.16)) { ui.showStickyNotesModal = false }
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundColor(.secondary.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                }

                // 多便签自适应 3 列网格（自动换行不截断，超过 9 条支持纵向顺滑滚动）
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
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(p.accent)
                                    .frame(width: 6.5, height: 6.5)
                                if item.pinned {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 7.5))
                                        .foregroundColor(p.accent)
                                }
                                Text(item.title.isEmpty ? "未命名" : item.title)
                                    .font(.system(size: 10.5, weight: selected ? .semibold : .medium))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Spacer(minLength: 0)
                                if itemFloating {
                                    Image(systemName: "macwindow")
                                        .font(.system(size: 8.5, weight: .semibold))
                                        .foregroundColor(p.accent.opacity(0.9))
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5.5)
                            .background(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .fill(selected ? p.accent.opacity(isDark ? 0.28 : 0.20) : (isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(selected ? p.accent.opacity(0.65) : Color.white.opacity(isDark ? 0.08 : 0.4), lineWidth: 0.65)
                            )
                            .foregroundColor(selected ? .primary : .secondary)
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

                    VStack(spacing: 8) {
                        // 标题 + 6 色切换点（使用原生 NSTextField，杜绝中文输入法打字撤回）
                        HStack(spacing: 8) {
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

                            HStack(spacing: 4.5) {
                                ForEach(StickyNotePalette.allCases, id: \.rawValue) { p in
                                    Button {
                                        stickyNotes.updateNote(id: note.id, colorKey: p.rawValue)
                                    } label: {
                                        Circle()
                                            .fill(p.accent)
                                            .frame(width: note.colorKey == p.rawValue ? 11 : 8.5, height: note.colorKey == p.rawValue ? 11 : 8.5)
                                            .overlay(Circle().stroke(Color.white.opacity(note.colorKey == p.rawValue ? 0.9 : 0), lineWidth: 1.2))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Rectangle().fill(palette.accent.opacity(0.26)).frame(height: 0.7)

                        NativeNoteTextView(
                            noteId: note.id,
                            text: note.content,
                            isDark: isDark,
                            fontSize: 12.2
                        ) { newContent in
                            stickyNotes.updateNote(id: note.id, content: newContent)
                        }
                        .frame(height: 192)
                        .padding(4)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(isDark ? Color.black.opacity(0.18) : Color.white.opacity(0.55)))

                        // 底部操作栏：桌面悬浮 / 置顶 / 复制 / 存 Vault / 删除
                        HStack(spacing: 6) {
                            Button {
                                stickyNotes.toggleFloatingWindow(id: note.id)
                                actions.showToast(isFloating ? "已关闭桌面悬浮窗" : "已固定到桌面悬浮显示")
                            } label: {
                                HStack(spacing: 3.5) {
                                    Image(systemName: isFloating ? "macwindow.badge.plus" : "macwindow")
                                        .font(.system(size: 10.5, weight: .semibold))
                                    Text(isFloating ? "取消悬浮" : "桌面悬浮")
                                        .font(.system(size: 10.5, weight: .semibold))
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .foregroundColor(isFloating ? .white : .primary)
                                .background(Capsule().fill(isFloating ? palette.accent : (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))))
                            }
                            .buttonStyle(TactilePressStyle())

                            Button {
                                stickyNotes.togglePin(id: note.id)
                            } label: {
                                Image(systemName: note.pinned ? "pin.fill" : "pin")
                                    .font(.system(size: 10.5))
                                    .foregroundColor(note.pinned ? palette.accent : .secondary)
                                    .frame(width: 26, height: 24)
                                    .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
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
                                    .frame(width: 26, height: 24)
                                    .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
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
                                HStack(spacing: 3) {
                                    Image(systemName: "archivebox.fill").font(.system(size: 9.5))
                                    Text("存Vault").font(.system(size: 10, weight: .medium))
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 5)
                                .foregroundColor(.primary)
                                .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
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
                                    .font(.system(size: 10.5))
                                    .foregroundColor(.red.opacity(0.85))
                                    .frame(width: 26, height: 24)
                                    .background(Capsule().fill(Color.red.opacity(0.14)))
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("删除该便签")
                        }
                    }
                    .padding(11)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(palette.accent.opacity(isDark ? 0.10 : 0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(palette.accent.opacity(0.32), lineWidth: 0.7)
                            .allowsHitTesting(false)
                    )
                }
            }
            .padding(16)
            .frame(width: 400)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isDark ? Color(red: 0.095, green: 0.105, blue: 0.145).opacity(0.985) : Color.white.opacity(0.98))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: isDark ? [Color.white.opacity(0.28), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(0.52), radius: 28, y: 12)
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

            // 4列 × 2行自适应分类网格：选中项使用原生液态玻璃高亮，未选中项清透玻璃槽，100% 灵敏不粘连
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(filterItems, id: \.self) { f in
                    let active = ui.appFilter == f
                    let cnt = appLauncher.count(forFilter: f)
                    Button {
                        withAnimation(.spring(response: 0.24, dampingFraction: 0.82)) {
                            ui.appFilter = f
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(f)
                                .lineLimit(1)
                            if cnt > 0 {
                                Text("\(cnt)")
                                    .font(.system(size: 9.5, weight: active ? .semibold : .regular, design: .monospaced))
                                    .opacity(active ? 0.92 : 0.70)
                            }
                        }
                        .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .foregroundColor(active ? .white : .primary.opacity(0.84))
                        .background(
                            Capsule().fill(
                                active
                                ? Color(red: 0.18, green: 0.54, blue: 1.0).opacity(isDark ? 0.72 : 0.88)
                                : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                            )
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    active
                                    ? Color.white.opacity(0.38)
                                    : (isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.08)),
                                    lineWidth: 0.55
                                )
                                .allowsHitTesting(false)
                        )
                        .shadow(color: active ? Color(red: 0.18, green: 0.54, blue: 1.0).opacity(0.35) : .clear, radius: 5, y: 1.5)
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
            // 1. 顶部磁盘空间总览 + 可一键释放摘要卡片
            VStack(spacing: 8) {
                HStack(alignment: .center, spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.82, blue: 0.78), Color(red: 0.24, green: 0.56, blue: 1.0)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(LinearGradient(colors: [Color.white.opacity(0.36), Color.clear], startPoint: .top, endPoint: .center))
                            )
                        Image(systemName: "internaldrive.fill")
                            .symbolRenderingMode(.hierarchical)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 34, height: 34)
                    .shadow(color: Color(red: 0.20, green: 0.72, blue: 0.90).opacity(0.42), radius: 7, y: 2)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("磁盘可用 \(String(format: "%.1f GB", monitor.diskFreeGB))")
                                .font(.system(size: 13, weight: .semibold, design: .rounded))
                            Text("· 共 \(String(format: "%.0f GB", monitor.diskTotalGB))")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                        }
                        HStack(spacing: 5) {
                            Text(scanning ? "正在扫描磁盘空间…" : "发现可安全清理缓存")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                            if !scanning {
                                Text(SystemMonitor.formatBytes(cleaner.totalReclaimableBytes))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.26, green: 0.86, blue: 0.78))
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
                            Text(scanning ? "扫描中" : "重新扫描")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 5.5)
                        .foregroundColor(.primary)
                        .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(scanning)
                }

                GeometryReader { geo in
                    let usedRatio = min(1.0, max(0.02, monitor.diskPercent / 100.0))
                    ZStack(alignment: .leading) {
                        Capsule().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07))
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: monitor.diskPercent > 88
                                    ? [Color(red: 1.0, green: 0.45, blue: 0.35), Color(red: 1.0, green: 0.66, blue: 0.24)]
                                    : [Color(red: 0.24, green: 0.62, blue: 1.0), Color(red: 0.16, green: 0.84, blue: 0.76)],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(8, geo.size.width * usedRatio))
                            .shadow(color: Color(red: 0.22, green: 0.74, blue: 0.90).opacity(0.38), radius: 3)
                    }
                }
                .frame(height: 5)
            }
            .padding(10.5)
            .liquidGlassCard(cornerRadius: 17, isDark: isDark)

            // 2. 液态玻璃三段切换：一键清缓存 | 大文件排行 | 清理工具
            HStack(spacing: 3) {
                ForEach([
                    ("caches", "一键清缓存", "sparkles"),
                    ("large", "大文件排行", "chart.bar.doc.horizontal.fill"),
                    ("tools", "清理工具", "wrench.and.screwdriver.fill")
                ], id: \.0) { key, label, sym in
                    let active = ui.cleanerSubTab == key
                    Button {
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.80)) {
                            ui.cleanerSubTab = key
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: sym)
                                .symbolRenderingMode(.hierarchical)
                                .font(.system(size: 10, weight: active ? .semibold : .medium))
                            Text(label)
                                .font(.system(size: 11, weight: active ? .semibold : .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .liquidGlassMorphThumb(active: active, id: "cleanerThumb", in: glassMorphNS, isDark: isDark)
                        .foregroundColor(active ? .primary : .secondary)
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
                        VStack(spacing: 5.5) {
                            ForEach(cleaner.categories) { cat in
                                let tint = Color(hexString: cat.tintHex)
                                Button {
                                    cleaner.toggleCategory(cat.id)
                                } label: {
                                    HStack(spacing: 9) {
                                        Image(systemName: cat.selected ? "checkmark.circle.fill" : "circle")
                                            .font(.system(size: 14))
                                            .foregroundColor(cat.selected ? Color(red: 0.26, green: 0.72, blue: 1.0) : .secondary.opacity(0.6))

                                        ZStack {
                                            RoundedRectangle(cornerRadius: 7.5, style: .continuous)
                                                .fill(LinearGradient(colors: [tint.opacity(0.95), tint.opacity(0.68)], startPoint: .topLeading, endPoint: .bottomTrailing))
                                            Image(systemName: cat.symbol)
                                                .symbolRenderingMode(.hierarchical)
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundColor(.white)
                                        }
                                        .frame(width: 24, height: 24)

                                        VStack(alignment: .leading, spacing: 1.5) {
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

                                        Text(SystemMonitor.formatBytes(cat.sizeBytes))
                                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                                            .foregroundColor(cat.sizeBytes > 500_000_000 ? .orange : (cat.sizeBytes > 0 ? .primary : .secondary))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 7)
                                    .liquidGlassWell(cornerRadius: 11, isDark: isDark)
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
                                        .font(.system(size: 12, weight: .semibold))
                                }
                                Text(cleaner.isCleaning
                                     ? "正在安全清理中…"
                                     : "一键清理已选缓存（预计释放 \(SystemMonitor.formatBytes(cleaner.selectedCacheBytes))）")
                                    .font(.system(size: 11.5, weight: .semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .foregroundColor(.white)
                            .liquidGlassCapsule(
                                tint: cleaner.selectedCacheBytes > 0
                                    ? Color(red: 0.16, green: 0.62, blue: 1.0).opacity(0.85)
                                    : Color.secondary.opacity(0.3),
                                interactive: true,
                                isDark: isDark
                            )
                        }
                        .buttonStyle(TactilePressStyle())
                        .disabled(cleaner.isCleaning || cleaner.selectedCacheBytes <= 0)
                        .padding(.top, 4)
                    }
                }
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
                                    .font(.system(size: 9.5, weight: on ? .semibold : .medium, design: .monospaced))
                                    .padding(.horizontal, 6.5)
                                    .padding(.vertical, 2.5)
                                    .foregroundColor(on ? .primary : .secondary)
                                    .liquidGlassCapsule(tint: on ? Color.blue.opacity(0.32) : nil, interactive: true, isDark: isDark)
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
                        VStack(spacing: 5.5) {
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
                        .padding(.horizontal, 9)
                        .padding(.vertical, 7)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
            }

            let filtered = clipboard.history.filter { item in
                ui.clipQuery.isEmpty
                    || item.content.localizedCaseInsensitiveContains(ui.clipQuery)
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
                    VStack(spacing: 5) {
                        ForEach(filtered.prefix(30)) { item in
                            HStack(spacing: 8) {
                                if item.kind == "image" {
                                    // 图片缩略图预览卡片
                                    Group {
                                        if let thumb = clipboard.thumbnail(for: item) {
                                            Image(nsImage: thumb)
                                                .resizable()
                                                .aspectRatio(contentMode: .fill)
                                        } else {
                                            ZStack {
                                                Color.purple.opacity(0.18)
                                                Image(systemName: "photo.fill")
                                                    .font(.system(size: 13))
                                                    .foregroundColor(Color(red: 0.68, green: 0.56, blue: 1.0))
                                            }
                                        }
                                    }
                                    .frame(width: 52, height: 38)
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                                            .stroke(Color.white.opacity(isDark ? 0.18 : 0.6), lineWidth: 0.6)
                                    )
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
                                            Text(item.content.replacingOccurrences(of: "\n", with: " "))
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
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6.5)
                            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(item.pinned ? Color.orange.opacity(0.08) : subCardBg))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(item.pinned ? Color.orange.opacity(0.24) : Color.clear, lineWidth: 0.6))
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
            ZStack {
                // 原生 AppKit 拖放层（铺满整个投放区，支持单文件 / 多文件 / 文件夹 / .app 应用）
                NativeFileDropOverlay(isTargeted: $ui.isDropTargeted) { urls in
                    vault.importFiles(urls) { msg in
                        actions.showToast(msg)
                    }
                }

                VStack(spacing: 7) {
                    ZStack {
                        Circle()
                            .fill((ui.isDropTargeted ? Color.blue : Color.indigo).opacity(0.16))
                            .frame(width: 40, height: 40)
                        Image(systemName: ui.isDropTargeted ? "tray.and.arrow.down.fill" : "square.and.arrow.down.on.square.fill")
                            .font(.system(size: 18))
                            .foregroundColor(ui.isDropTargeted ? .blue : Color(red: 0.52, green: 0.62, blue: 1.0))
                    }
                    Text(ui.isDropTargeted ? "松开手立即存入 Vault 文件库" : "拖放文件/文件夹/应用到此处，或拖到顶部 V 图标")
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
                .allowsHitTesting(false)
                .padding(.vertical, 15)
            }
            .frame(maxWidth: .infinity)
            .liquidGlassInteractiveCard(cornerRadius: 16, tint: ui.isDropTargeted ? Color.blue.opacity(0.32) : nil, isDark: isDark)
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(ui.isDropTargeted ? Color.blue.opacity(0.85) : (isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.12)), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
                    .allowsHitTesting(false)
            )
            .overlay(alignment: .topTrailing) {
                Button {
                    ui.isPopoverPinned.toggle()
                    actions.showToast(ui.isPopoverPinned ? "已钉住窗口，切去访达选文件也不会收起" : "已取消钉住窗口")
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: ui.isPopoverPinned ? "pin.fill" : "pin")
                            .font(.system(size: 8.5, weight: .semibold))
                        Text(ui.isPopoverPinned ? "已钉住" : "钉住")
                            .font(.system(size: 9.5, weight: .medium))
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .foregroundColor(ui.isPopoverPinned ? .white : .secondary)
                    .background(Capsule().fill(ui.isPopoverPinned ? Color.blue.opacity(0.85) : (isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06))))
                }
                .buttonStyle(TactilePressStyle())
                .padding(10)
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
            .liquidGlassWell(cornerRadius: 10, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    // MARK: - Tab 5: 进程与系统维护（支持按内存 / 按 CPU 排序 + 3 项急救维护）
    private var processesTab: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                compactMaintainTile(icon: "trash.fill", title: "清空废纸篓", sub: monitor.trashSizeText, tint: Color(red: 1.0, green: 0.62, blue: 0.26)) {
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
                compactMaintainTile(icon: "sparkles", title: "清Vault缓存", sub: "缩略图预览", tint: Color(red: 0.34, green: 0.66, blue: 1.0)) {
                    vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                }
                compactMaintainTile(icon: "arrow.triangle.2.circlepath", title: "重启访达", sub: "卡死急救", tint: Color(red: 0.2, green: 0.82, blue: 0.76)) {
                    actions.restartFinder()
                }
            }

            sectionCard(title: "高占用进程（Top 12）", icon: "list.bullet.rectangle.fill", trailing: {
                HStack(spacing: 6) {
                    Button {
                        monitor.processSortByCPU.toggle()
                        monitor.refreshTopProcesses()
                    } label: {
                        Text(monitor.processSortByCPU ? "按 CPU" : "按内存")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .foregroundColor(Color(red: 0.42, green: 0.74, blue: 1.0))
                            .liquidGlassCapsule(tint: Color.blue.opacity(0.26), interactive: true, isDark: isDark)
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
                VStack(spacing: 5) {
                    ForEach(monitor.topProcesses) { proc in
                        HStack(spacing: 9) {
                            if let icon = monitor.icon(for: proc) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 24, height: 24)
                            } else {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color.primary.opacity(0.08))
                                    Image(systemName: "terminal.fill")
                                        .font(.system(size: 11))
                                        .foregroundColor(.secondary)
                                }
                                .frame(width: 24, height: 24)
                            }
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
                        .padding(.vertical, 6.5)
                        .liquidGlassWell(cornerRadius: 10, isDark: isDark)
                    }
                }
            }
        }
    }

    // MARK: - Tab 6: 工具（窗口分屏 + 网络端口 + 手机扫码快传 + 极客工具）
    private var toolsTab: some View {
        VStack(spacing: 10) {
            // 1. 窗口快速分屏排版
            sectionCard(title: "当前窗口一键分屏排版", icon: "macwindow.on.rectangle") {
                HStack(spacing: 6) {
                    snapTile(icon: "rectangle.lefthalf.filled", title: "左半屏") {
                        actions.snapFrontWindow(.leftHalf, onClosePopover: onClosePopover)
                    }
                    snapTile(icon: "rectangle.righthalf.filled", title: "右半屏") {
                        actions.snapFrontWindow(.rightHalf, onClosePopover: onClosePopover)
                    }
                    snapTile(icon: "rectangle.center.inset.filled", title: "居中大窗") {
                        actions.snapFrontWindow(.centerLarge, onClosePopover: onClosePopover)
                    }
                    snapTile(icon: "arrow.up.left.and.arrow.down.right", title: "铺满屏幕") {
                        actions.snapFrontWindow(.maximize, onClosePopover: onClosePopover)
                    }
                }
            }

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
                                        .foregroundColor(active ? Color(red: 0.34, green: 0.72, blue: 1.0) : .secondary)
                                    Text(title)
                                        .font(.system(size: 10.8, weight: active ? .semibold : .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5.5)
                                .liquidGlassMorphThumb(active: active, id: "lanSubThumb", in: glassMorphNS, isDark: isDark)
                                .foregroundColor(active ? .primary : .secondary)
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
                                        .font(.system(size: 10, weight: active ? .semibold : .medium))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4)
                                        .foregroundColor(active ? Color(red: 0.36, green: 0.76, blue: 1.0) : .secondary)
                                        .liquidGlassCapsule(tint: active ? Color.blue.opacity(0.24) : nil, interactive: true, isDark: isDark)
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
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundColor(.white)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .liquidGlassCapsule(tint: Color(red: 0.18, green: 0.56, blue: 1.0).opacity(0.88), interactive: true, isDark: isDark)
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
                                        .font(.system(size: 10.5, weight: active ? .semibold : .medium, design: .monospaced))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4.5)
                                        .foregroundColor(active ? Color(red: 0.36, green: 0.74, blue: 1.0) : .secondary)
                                        .liquidGlassCapsule(tint: active ? Color.blue.opacity(0.28) : nil, interactive: true, isDark: isDark)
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
                    .foregroundColor(active ? Color(red: 0.34, green: 0.74, blue: 1.0) : .secondary.opacity(0.6))
                Text(title)
                    .font(.system(size: 9.8, weight: active ? .semibold : .medium))
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .padding(.horizontal, 4)
            .liquidGlassCapsule(tint: active ? Color.blue.opacity(0.24) : nil, interactive: true, isDark: isDark)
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
                .foregroundColor(updater.availableUpdate != nil || updater.isDownloading ? .white : .secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .liquidGlassCapsule(
                    tint: (updater.availableUpdate != nil || updater.isDownloading) ? Color(red: 0.18, green: 0.56, blue: 1.0).opacity(0.88) : nil,
                    interactive: true,
                    isDark: isDark
                )
            }
            .buttonStyle(TactilePressStyle())
            .help(updater.availableUpdate != nil ? "点击一键下载并自动安装最新版本（v\(updater.availableUpdate!.version)）" : "当前版本 v\(updater.currentVersion) · 点击检查新版本")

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
                HStack(spacing: 3.5) {
                    Image(systemName: "menubar.rectangle")
                        .font(.system(size: 10))
                    Text(ui.statusMode.label)
                        .font(.system(size: 10.2, weight: .medium))
                }
                .foregroundColor(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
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
        .padding(.vertical, 9)
    }

    // MARK: - Components (Apple Control Center Liquid Glass)
    private func compactMetricCell(icon: String, title: String, value: String, sub: String, progress: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4.5) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(isDark ? 0.22 : 0.14))
                    Image(systemName: icon)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundColor(tint)
                }
                .frame(width: 16, height: 16)
                Text(title)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .tracking(-0.3)
                .monospacedDigit()
                .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.065))
                    Capsule()
                        .fill(LinearGradient(colors: [tint.opacity(0.75), tint], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(4, geo.size.width * min(1, max(0, progress))))
                        .shadow(color: tint.opacity(isDark ? 0.45 : 0.15), radius: 2.5, y: 0)
                }
            }
            .frame(height: 3.5)
            Text(sub)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundColor(.secondary.opacity(0.85))
                .monospacedDigit()
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 9.5)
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
            HStack(spacing: 9.5) {
                // Apple 晶透立体圆角图标（双层宝石渐变 + 玻璃弧面高光 + 分层白字）
                ZStack {
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint.opacity(1.0), tint.opacity(0.70)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(0.36), Color.white.opacity(0.04), Color.clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                    RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                        .stroke(
                            LinearGradient(colors: [Color.white.opacity(0.55), Color.white.opacity(0.08)], startPoint: .top, endPoint: .bottom),
                            lineWidth: 0.7
                        )
                    Image(systemName: icon)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(.white)
                        .shadow(color: .black.opacity(0.22), radius: 1.5, y: 0.8)
                }
                .frame(width: 29, height: 29)
                .shadow(color: tint.opacity(isDark ? 0.42 : 0.25), radius: 6, y: 2.5)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .tracking(-0.15)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary.opacity(0.88))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8.5)
            .padding(.vertical, 6.5)
            .liquidGlassInteractiveCard(cornerRadius: 12, tint: nil, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    private func compactMaintainTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)
                Text(sub)
                    .font(.system(size: 9.5))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .liquidGlassInteractiveCard(cornerRadius: 13, tint: nil, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    private func snapTile(icon: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .symbolRenderingMode(.hierarchical)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(Color(red: 0.42, green: 0.72, blue: 1.0))
                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .liquidGlassInteractiveCard(cornerRadius: 11, tint: nil, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    private func controlCenterTile(icon: String, title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                // Apple Control Center 立体液态玻璃球形图标
                ZStack {
                    Circle()
                        .fill(
                            active
                            ? AnyShapeStyle(LinearGradient(colors: [tint.opacity(1.0), tint.opacity(0.76)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            : AnyShapeStyle(
                                isDark
                                ? LinearGradient(colors: [Color.white.opacity(0.18), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom)
                                : LinearGradient(colors: [Color.black.opacity(0.08), Color.black.opacity(0.04)], startPoint: .top, endPoint: .bottom)
                            )
                        )
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [Color.white.opacity(active ? 0.36 : (isDark ? 0.16 : 0.45)), Color.clear],
                                startPoint: .top,
                                endPoint: .center
                            )
                        )
                    Circle()
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(active ? 0.56 : (isDark ? 0.28 : 0.65)), Color.white.opacity(0.05)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.65
                        )
                    Image(systemName: icon)
                        .symbolRenderingMode(.hierarchical)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(active ? .white : (isDark ? Color.white.opacity(0.90) : .primary.opacity(0.80)))
                        .shadow(color: active ? .black.opacity(0.22) : .clear, radius: 1.5, y: 0.5)
                }
                .frame(width: 28, height: 28)
                .shadow(color: active ? tint.opacity(0.48) : .black.opacity(isDark ? 0.22 : 0.04), radius: active ? 7 : 3, y: 2)

                Text(title)
                    .font(.system(size: 10, weight: active ? .semibold : .medium))
                    .tracking(-0.1)
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .liquidGlassInteractiveCard(cornerRadius: 12, tint: active ? tint.opacity(0.38) : nil, isDark: isDark)
        }
        .buttonStyle(TactilePressStyle())
    }

    /// 音乐播放器内联独立音量微滑块（点击图标静音/恢复，拖动实时调节播放器音量）
    private func playerInlineVolumeSlider(accent: Color) -> some View {
        HStack(spacing: 4) {
            Button {
                music.setPlayerVolume(music.playerVolume > 0.02 ? 0.0 : 0.72)
            } label: {
                Image(systemName: music.playerVolume <= 0.02 ? "speaker.slash.fill" : (music.playerVolume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(music.playerVolume <= 0.02 ? .secondary : accent)
                    .frame(width: 13)
            }
            .buttonStyle(.plain)
            .help("点击静音/恢复 \(music.source.rawValue) 音量")

            GeometryReader { geo in
                let ratio = min(1.0, max(0.0, music.playerVolume))
                let fillW = max(4, geo.size.width * ratio)
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(isDark ? Color.white.opacity(0.13) : Color.black.opacity(0.09))
                        .frame(height: 4)
                    Capsule()
                        .fill(LinearGradient(colors: [accent.opacity(0.80), accent], startPoint: .leading, endPoint: .trailing))
                        .frame(width: fillW, height: 4)
                    Circle()
                        .fill(Color.white)
                        .frame(width: 8, height: 8)
                        .shadow(color: .black.opacity(0.35), radius: 1.5)
                        .offset(x: max(0, min(geo.size.width - 8, fillW - 4)))
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            let frac = max(0, min(1, val.location.x / max(1, geo.size.width)))
                            music.setPlayerVolume(frac)
                        }
                )
            }
            .frame(width: 56, height: 11)
            .help("拖动调节 \(music.source.rawValue) 音量：\(Int(round(music.playerVolume * 100)))%")
        }
    }

    /// Apple Control Center 液态玻璃宽胶囊滑块（系统音量 / 屏幕亮度，支持点击与顺滑拖动）
    private func appleControlSlider(
        icon: String,
        title: String,
        value: Double,
        tint: Color,
        onIconTap: @escaping () -> Void,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        let clamped = max(0.0, min(1.0, value))
        return GeometryReader { geo in
            let w = geo.size.width
            let fillW = max(24, w * clamped)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.08))
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(isDark ? 0.88 : 0.82), tint.opacity(isDark ? 0.62 : 0.60)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillW)
                Capsule()
                    .stroke(Color.white.opacity(isDark ? 0.22 : 0.65), lineWidth: 0.6)
                    .allowsHitTesting(false)

                HStack(spacing: 5) {
                    Button(action: onIconTap) {
                        Image(systemName: icon)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 18, height: 18)
                    }
                    .buttonStyle(.plain)
                    Text(title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.28), radius: 1.5)
                    Spacer()
                    Text("\(Int(round(clamped * 100)))%")
                        .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                        .foregroundColor(isDark ? .white.opacity(0.92) : .primary.opacity(0.85))
                }
                .padding(.horizontal, 8)
                .allowsHitTesting(false)
            }
            .clipShape(Capsule())
            .contentShape(Capsule())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { val in
                        let frac = max(0.0, min(1.0, val.location.x / max(1, w)))
                        onChange(frac)
                    }
            )
        }
        .frame(height: 25)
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

private extension View {
    /// 通透磨砂玻璃浮动卡片（深色通透有层次不发黑，浅色晶莹如冰）
    @ViewBuilder
    func liquidGlassCard(cornerRadius: CGFloat = 17, isDark: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self
            .background {
                ZStack {
                    shape.fill(
                        isDark
                        ? LinearGradient(
                            colors: [
                                Color(red: 0.16, green: 0.175, blue: 0.225).opacity(0.42),
                                Color(red: 0.10, green: 0.115, blue: 0.155).opacity(0.36)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        : LinearGradient(
                            colors: [Color.white.opacity(0.80), Color.white.opacity(0.64)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    // 顶部极细柔和玻璃折光弧
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.075 : 0.35), Color.clear],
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
                        colors: isDark
                        ? [Color.white.opacity(0.24), Color.white.opacity(0.05), Color.white.opacity(0.10)]
                        : [Color.white.opacity(0.92), Color.black.opacity(0.07)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.65
                )
                .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(isDark ? 0.24 : 0.06), radius: 9, y: 2.5)
    }

    /// 轻透玻璃分组托盘（深色轻盈通透，与内部悬浮磁贴形成自然层次）
    @ViewBuilder
    func liquidGlassTray(cornerRadius: CGFloat = 17, isDark: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self
            .background {
                shape.fill(
                    isDark
                    ? LinearGradient(
                        colors: [
                            Color(red: 0.13, green: 0.145, blue: 0.19).opacity(0.32),
                            Color(red: 0.085, green: 0.095, blue: 0.13).opacity(0.28)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                    : LinearGradient(
                        colors: [Color.white.opacity(0.68), Color.white.opacity(0.52)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .allowsHitTesting(false)
            }
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: isDark
                        ? [Color.white.opacity(0.20), Color.white.opacity(0.04), Color.white.opacity(0.08)]
                        : [Color.white.opacity(0.84), Color.black.opacity(0.06)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.6
                )
                .allowsHitTesting(false)
            )
    }

    /// 轻盈水晶玻璃列表槽（用于进程/剪贴板/文件/清理列表项）
    @ViewBuilder
    func liquidGlassWell(cornerRadius: CGFloat = 10, isDark: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self
            .background(
                shape.fill(isDark ? Color.white.opacity(0.075) : Color.white.opacity(0.60))
                    .allowsHitTesting(false)
            )
            .overlay(
                shape.stroke(
                    LinearGradient(
                        colors: isDark
                        ? [Color.white.opacity(0.16), Color.white.opacity(0.03)]
                        : [Color.white.opacity(0.80), Color.black.opacity(0.06)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.5
                )
                .allowsHitTesting(false)
            )
    }

    /// 悬浮交互式液态玻璃磁贴（平衡深透磨砂质感，既不发黑也不发白，全区域 100% 灵敏可点）
    @ViewBuilder
    func liquidGlassInteractiveCard(cornerRadius: CGFloat = 12, tint: Color? = nil, isDark: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        self
            .background {
                ZStack {
                    if let tint = tint {
                        shape.fill(
                            isDark
                            ? Color(red: 0.14, green: 0.155, blue: 0.21).opacity(0.46)
                            : Color.white.opacity(0.76)
                        )
                        shape.fill(tint.opacity(isDark ? 0.42 : 0.24))
                    } else {
                        shape.fill(
                            isDark
                            ? LinearGradient(
                                colors: [
                                    Color(red: 0.18, green: 0.20, blue: 0.26).opacity(0.44),
                                    Color(red: 0.12, green: 0.135, blue: 0.18).opacity(0.38)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            : LinearGradient(
                                colors: [Color.white.opacity(0.86), Color.white.opacity(0.68)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                    }
                    shape.fill(
                        LinearGradient(
                            colors: [Color.white.opacity(isDark ? 0.065 : 0.30), Color.clear],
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
                        colors: tint != nil
                        ? [Color.white.opacity(isDark ? 0.30 : 0.80), Color.white.opacity(0.05)]
                        : [Color.white.opacity(isDark ? 0.22 : 0.85), Color.white.opacity(0.04), Color.white.opacity(isDark ? 0.09 : 0.30)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 0.55
                )
                .allowsHitTesting(false)
            )
            .shadow(color: .black.opacity(isDark ? 0.20 : 0.05), radius: 5, y: 1.5)
            .contentShape(shape)
    }

    /// 晶透玻璃胶囊按钮（平衡通透磨砂质感，深浅双模式自适应）
    @ViewBuilder
    func liquidGlassCapsule(tint: Color? = nil, clear: Bool = false, interactive: Bool = true, isDark: Bool) -> some View {
        self
            .background {
                if let tint = tint {
                    Capsule().fill(tint)
                        .allowsHitTesting(false)
                } else if clear {
                    Capsule().fill(isDark ? Color.black.opacity(0.24) : Color.black.opacity(0.06))
                        .allowsHitTesting(false)
                } else {
                    Capsule().fill(
                        isDark
                        ? LinearGradient(
                            colors: [Color(red: 0.20, green: 0.22, blue: 0.28).opacity(0.56), Color(red: 0.13, green: 0.145, blue: 0.195).opacity(0.50)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        : LinearGradient(colors: [Color.white.opacity(0.88), Color.white.opacity(0.72)], startPoint: .top, endPoint: .bottom)
                    )
                    .allowsHitTesting(false)
                }
            }
            .overlay(
                Capsule()
                    .stroke(
                        LinearGradient(
                            colors: isDark
                            ? [Color.white.opacity(tint != nil ? 0.30 : 0.22), Color.white.opacity(0.04)]
                            : [Color.white.opacity(0.90), Color.black.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.55
                    )
                    .allowsHitTesting(false)
            )
            .contentShape(Capsule())
    }

    /// 分段标签选中滑块（沉稳熏黑高光水晶胶囊，全区域可点且胶囊边缘纯净无竖线）
    @ViewBuilder
    func liquidGlassMorphThumb(active: Bool, id: String, in namespace: Namespace.ID, isDark: Bool) -> some View {
        self
            .background {
                if active {
                    Capsule()
                        .fill(
                            isDark
                            ? LinearGradient(colors: [Color.white.opacity(0.20), Color.white.opacity(0.10)], startPoint: .top, endPoint: .bottom)
                            : LinearGradient(colors: [Color.white, Color.white.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                        )
                        .overlay(
                            Capsule()
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.white.opacity(isDark ? 0.34 : 0.9), Color.white.opacity(0.05)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    ),
                                    lineWidth: 0.6
                                )
                                .allowsHitTesting(false)
                        )
                        .shadow(color: .black.opacity(isDark ? 0.30 : 0.10), radius: 5, y: 1.5)
                        .matchedGeometryEffect(id: id, in: namespace)
                        .allowsHitTesting(false)
                } else {
                    Capsule().fill(Color.clear)
                }
            }
            .contentShape(Capsule())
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
