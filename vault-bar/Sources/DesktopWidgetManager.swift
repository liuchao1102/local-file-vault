import Cocoa
import QuartzCore
import SwiftUI
import Darwin

enum DesktopWidgetSize: String, CaseIterable, Codable, Identifiable {
    case small  = "small"
    case medium = "medium"
    case large  = "large"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .small:  return "小"
        case .medium: return "中"
        case .large:  return "大"
        }
    }

    var title: String {
        switch self {
        case .small:  return "小尺寸 1×1"
        case .medium: return "中尺寸"
        case .large:  return "大尺寸"
        }
    }
}

enum DesktopWidgetKind: String, CaseIterable, Identifiable, Codable {
    case music         = "music"
    case telemetry     = "telemetry"
    case screenTools   = "screenTools"
    case quickSwitches = "quickSwitches"
    case sliders       = "sliders"
    case wellness      = "wellness"
    case clipboard     = "clipboard"
    case vaultDrop     = "vaultDrop"
    case vaultStarred  = "vaultStarred"
    case lanShare      = "lanShare"
    case appLauncher   = "appLauncher"
    case aiToken       = "aiToken"
    case cleaner       = "cleaner"
    case weather       = "weather"
    case clock         = "clock"
    case calendar      = "calendar"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .music:         return "音乐播放器"
        case .telemetry:     return "系统监控"
        case .screenTools:   return "屏幕效率工具"
        case .quickSwitches: return "快捷控制中心"
        case .sliders:       return "亮度与音量"
        case .wellness:      return "番茄钟与喝水"
        case .clipboard:     return "剪贴板速查"
        case .vaultDrop:     return "Vault 拖放速存"
        case .vaultStarred:  return "Vault 收藏文件"
        case .lanShare:      return "局域网快传"
        case .appLauncher:   return "常用应用速启"
        case .aiToken:       return "AI Token 额度"
        case .cleaner:       return "系统清理助手"
        case .weather:       return "实时天气"
        case .clock:         return "精密时钟"
        case .calendar:      return "今日日历"
        }
    }

    var subtitle: String {
        switch self {
        case .music:         return "波形进度 · 切歌 · 耳机电量"
        case .telemetry:     return "CPU · 内存 · 磁盘 · 实时网速"
        case .screenTools:   return "OCR · 翻译 · 长截图 · 贴图"
        case .quickSwitches: return "Wi-Fi · 蓝牙 · 开关 · 亮度音量"
        case .sliders:       return "Wi-Fi · 蓝牙 · 屏幕亮度与音量"
        case .wellness:      return "专注倒计时 · 喝水打卡"
        case .clipboard:     return "自定义条数 · 历史与收藏 · 独立不叠放"
        case .vaultDrop:     return "拖入文件秒存入 3D Vault"
        case .vaultStarred:  return "一键直达收藏的核心文件 · 点击直接打开"
        case .lanShare:      return "在线用户拖拽直传 · 网页链接"
        case .appLauncher:   return "置顶与常用应用单击启动"
        case .aiToken:       return "Codex · Claude · DeepSeek 余额"
        case .cleaner:       return "缓存扫描 · 一键清理 · 废纸篓清空"
        case .weather:       return "自动定位温湿度 · 未来时段预报"
        case .clock:         return "模拟指针表盘 · 点阵数字 · 世界时区"
        case .calendar:      return "农历星期 · 迷你月历 · 今日日程"
        }
    }

    var icon: String {
        switch self {
        case .music:         return "music.note"
        case .telemetry:     return "cpu"
        case .screenTools:   return "viewfinder"
        case .quickSwitches: return "switch.2"
        case .sliders:       return "sun.max.fill"
        case .wellness:      return "flame.fill"
        case .clipboard:     return "doc.on.clipboard.fill"
        case .vaultDrop:     return "archivebox.fill"
        case .vaultStarred:  return "star.square.on.square.fill"
        case .lanShare:      return "paperplane.fill"
        case .appLauncher:   return "square.grid.2x2.fill"
        case .aiToken:       return "sparkles"
        case .cleaner:       return "sparkles.rectangle.stack.fill"
        case .weather:       return "cloud.sun.fill"
        case .clock:         return "clock.fill"
        case .calendar:      return "calendar"
        }
    }

    var accentColor: Color {
        switch self {
        case .music:         return Color(red: 0.20, green: 0.86, blue: 0.54)
        case .telemetry:     return Color(red: 0.24, green: 0.68, blue: 1.0)
        case .screenTools:   return Color(red: 0.64, green: 0.50, blue: 1.0)
        case .quickSwitches: return Color(red: 0.36, green: 0.76, blue: 1.0)
        case .sliders:       return Color(red: 1.0, green: 0.72, blue: 0.22)
        case .wellness:      return Color(red: 1.0, green: 0.42, blue: 0.36)
        case .clipboard:     return Color(red: 0.30, green: 0.82, blue: 0.94)
        case .vaultDrop:     return Color(red: 0.44, green: 0.64, blue: 1.0)
        case .vaultStarred:  return Color(red: 1.0, green: 0.62, blue: 0.16)
        case .lanShare:      return Color(red: 0.22, green: 0.88, blue: 0.60)
        case .appLauncher:   return Color(red: 0.96, green: 0.54, blue: 0.36)
        case .aiToken:       return Color(red: 0.68, green: 0.50, blue: 1.0)
        case .cleaner:       return Color(red: 0.18, green: 0.84, blue: 0.64)
        case .weather:       return Color(red: 1.0, green: 0.72, blue: 0.24)
        case .clock:         return Color(red: 0.34, green: 0.82, blue: 1.0)
        case .calendar:      return Color(red: 1.0, green: 0.42, blue: 0.46)
        }
    }

    /// 剪贴板支持自定义条数与滚动浏览，设计为独立组件，不可与其他小组件嵌套叠放
    var supportsStacking: Bool {
        self != .clipboard
    }

    /// 仅音乐播放器支持「小 / 中 / 大」三档尺寸，其余小组件维持「小 / 大」两档
    var supportedSizes: [DesktopWidgetSize] {
        self == .music ? [.small, .medium, .large] : [.small, .large]
    }

    var defaultWidgetSize: DesktopWidgetSize {
        self == .music ? .medium : .large
    }

    func normalizedSize(_ size: DesktopWidgetSize) -> DesktopWidgetSize {
        if supportedSizes.contains(size) { return size }
        return size == .medium ? .large : .small
    }

    var defaultSize: NSSize {
        size(for: defaultWidgetSize)
    }

    func size(for widgetSize: DesktopWidgetSize) -> NSSize {
        let resolved = normalizedSize(widgetSize)
        switch resolved {
        case .small:
            // Apple WidgetKit 官方 1:2 Bento 网格规范：2×小(180) + 16pt 间距 = 376，左右边缘严丝合缝对齐
            return NSSize(width: 180, height: 180)
        case .medium:
            return NSSize(width: 376, height: 180)
        case .large:
            if self == .music {
                return NSSize(width: 476, height: 332)
            }
            return NSSize(width: 376, height: 180)
        }
    }
}

struct DesktopWidgetConfig: Codable, Equatable {
    var kind: DesktopWidgetKind
    var x: Double
    var y: Double
    var pinnedOnTop: Bool = false
    var locked: Bool = false
    var opacity: Double = 0.96
    var widgetSize: DesktopWidgetSize = .large

    enum CodingKeys: String, CodingKey {
        case kind, x, y, pinnedOnTop, locked, opacity, widgetSize
    }

    init(kind: DesktopWidgetKind, x: Double, y: Double, pinnedOnTop: Bool = false, locked: Bool = false, opacity: Double = 0.96, widgetSize: DesktopWidgetSize? = nil) {
        self.kind = kind
        self.x = x
        self.y = y
        self.pinnedOnTop = pinnedOnTop
        self.locked = locked
        self.opacity = opacity
        self.widgetSize = kind.normalizedSize(widgetSize ?? kind.defaultWidgetSize)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.kind = try c.decode(DesktopWidgetKind.self, forKey: .kind)
        self.x = try c.decode(Double.self, forKey: .x)
        self.y = try c.decode(Double.self, forKey: .y)
        self.pinnedOnTop = try c.decodeIfPresent(Bool.self, forKey: .pinnedOnTop) ?? false
        self.locked = try c.decodeIfPresent(Bool.self, forKey: .locked) ?? false
        self.opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.96
        let decodedSize = try c.decodeIfPresent(DesktopWidgetSize.self, forKey: .widgetSize) ?? self.kind.defaultWidgetSize
        self.widgetSize = self.kind.normalizedSize(decodedSize)
    }
}

/// 原生桌面小组件窗口：默认贴附在桌面图标层（不遮挡办公窗口、支持自由跨屏拖动、同尺寸叠放滚轮切换、共享主进程零额外子进程内存）
final class DesktopWidgetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// 当该面板承载 >=2 个叠放小组件时启用滚轮/触控板切卡回调
    var onStackScrollStep: ((Int) -> Void)?
    /// 窗口级长按（0.20s）或非滑块区拖拽回调（120fps 跨屏跟手，零 SwiftUI 手势冲突）
    var isDragLocked: Bool = false
    var isInSliderZone: ((NSPoint, NSSize) -> Bool)?
    var onPanelDragBegan: ((NSPoint) -> Void)?
    var onPanelDragChanged: ((NSPoint) -> Void)?
    var onPanelDragEnded: (() -> Void)?

    private var scrollAccumY: CGFloat = 0
    private var didSwitchInCurrentGesture: Bool = false
    private var lastGestureEventAt: TimeInterval = 0
    private var lastMomentumAt: TimeInterval = 0
    private var lastStackSwitchAt: TimeInterval = 0
    /// 非阶段平滑滚轮（如 MouseBoost Pro / Mos / Logi Options+）波形包络检测：
    /// 单次滚轮拨动的平滑插值帧呈单调衰减（且帧间距 <220ms），新拨动会重新起峰或出现停顿
    private var wheelBurstLocked: Bool = false
    private var lastWheelEventAt: TimeInterval = 0
    private var lastWheelAbsY: CGFloat = 0
    private var lastWheelSign: CGFloat = 0
    private var wheelAccumY: CGFloat = 0

    override func sendEvent(_ event: NSEvent) {
        if event.type == .scrollWheel, let handler = onStackScrollStep {
            let now = ProcessInfo.processInfo.systemUptime

            // 1. 彻底吞掉惯性阶段事件（手离开触控板/妙控鼠标后的惯性余波绝不翻页）
            if event.momentumPhase != [] {
                lastMomentumAt = now
                return
            }

            // 2. 触控板 / 妙控鼠标带阶段手势（含防卡死超时自复位：即使系统漏发 .ended 也绝不锁死）
            if event.phase != [] {
                if (now - lastGestureEventAt) > 0.26 || event.phase.contains(.mayBegin) || event.phase.contains(.began) {
                    scrollAccumY = 0
                    didSwitchInCurrentGesture = false
                }
                lastGestureEventAt = now

                if event.phase.contains(.mayBegin) {
                    return
                }
                if event.phase.contains(.ended) || event.phase.contains(.cancelled) {
                    // 轻划抬手兜底：单次轻划 4~13pt 未及中途阈值时，抬手瞬间补切 1 次
                    if !didSwitchInCurrentGesture && abs(scrollAccumY) >= 4.0 && (now - lastStackSwitchAt) >= 0.22 {
                        let step = scrollAccumY > 0 ? -1 : 1
                        lastStackSwitchAt = now
                        handler(step)
                    }
                    scrollAccumY = 0
                    didSwitchInCurrentGesture = false
                    return
                }
                if event.phase.contains(.stationary) || didSwitchInCurrentGesture {
                    return
                }
                let dy = event.hasPreciseScrollingDeltas ? event.scrollingDeltaY : (event.scrollingDeltaY * 14.0)
                if abs(dy) > 0.15 {
                    if scrollAccumY != 0 && (scrollAccumY > 0) != (dy > 0) {
                        scrollAccumY = 0
                    }
                    scrollAccumY += dy
                    if abs(scrollAccumY) >= 14.0 && (now - lastStackSwitchAt) >= 0.22 {
                        let step = scrollAccumY > 0 ? -1 : 1
                        scrollAccumY = 0
                        didSwitchInCurrentGesture = true
                        lastStackSwitchAt = now
                        handler(step)
                    }
                }
                return
            }

            // 3. 过滤紧随惯性结束后的游离空帧
            if (now - lastMomentumAt) < 0.14 {
                return
            }

            // 4. 无阶段机械滚轮 / 第三方平滑滚轮驱动（如 MouseBoost Pro / Mos / Logi）
            let rawY = event.scrollingDeltaY != 0 ? event.scrollingDeltaY : event.deltaY
            let absY = abs(rawY)
            if absY < 0.01 {
                return
            }
            let sign: CGFloat = rawY > 0 ? 1 : -1
            let idleGap = now - lastWheelEventAt
            lastWheelEventAt = now

            if !event.hasPreciseScrollingDeltas {
                // 纯机械有格滚轮：每拨动一格稳定切换 1 个组件（220ms 轻防抖避免回弹连跳）
                if (now - lastStackSwitchAt) >= 0.22 {
                    lastStackSwitchAt = now
                    handler(rawY > 0 ? -1 : 1)
                }
                return
            }

            // 平滑滚轮驱动（hasPreciseScrollingDeltas == true，无 phase）：
            // 单次拨动的衰减余波保持锁死；只有真正停顿 >= 220ms、反向拨动、或明显重新起峰（新拨一格）才解锁
            if wheelBurstLocked {
                let reversed = (lastWheelSign != 0 && sign != lastWheelSign && absY >= 1.5)
                let newSpike = (absY > max(3.5, lastWheelAbsY * 1.65)) && (now - lastStackSwitchAt) >= 0.24
                if idleGap >= 0.22 || reversed || newSpike {
                    wheelBurstLocked = false
                    wheelAccumY = 0
                } else {
                    lastWheelAbsY = absY
                    return
                }
            } else if idleGap >= 0.22 {
                wheelAccumY = 0
            }

            if wheelAccumY != 0 && (wheelAccumY > 0) != (rawY > 0) {
                wheelAccumY = 0
            }
            wheelAccumY += rawY
            lastWheelAbsY = absY
            lastWheelSign = sign

            if abs(wheelAccumY) >= 2.5 && (now - lastStackSwitchAt) >= 0.22 {
                let step = wheelAccumY > 0 ? -1 : 1
                wheelAccumY = 0
                wheelBurstLocked = true
                lastStackSwitchAt = now
                handler(step)
            }
            return
        }

        // 窗口级专属 .eventTracking 长按/拖拽引擎（抢先于 NSHostingView 事件循环接管，100% 解决拖不动的问题）
        if event.type == .leftMouseDown, onPanelDragChanged != nil, !isDragLocked, event.clickCount <= 1 {
            let downScreen = NSEvent.mouseLocation
            let downInWindow = event.locationInWindow
            let inSlider = isInSliderZone?(downInWindow, frame.size) ?? false
            if inSlider {
                // 滑块与波形进度条热区直接原生透传给 SwiftUI（杜绝 0.20s 拦截吞掉单击或误触发窗口拖动）
                super.sendEvent(event)
                return
            }

            let holdDeadline = Date(timeIntervalSinceNow: 0.20)
            var startedPanelDrag = false
            var replayEvents: [NSEvent] = []
            var sawMouseUp = false

            while Date() < holdDeadline {
                guard let next = NSApp.nextEvent(
                    matching: [.leftMouseDragged, .leftMouseUp],
                    until: holdDeadline,
                    inMode: .eventTracking,
                    dequeue: true
                ) else {
                    startedPanelDrag = true
                    break
                }
                if next.type == .leftMouseUp {
                    sawMouseUp = true
                    replayEvents.append(next)
                    break
                }
                if next.type == .leftMouseDragged {
                    let cur = NSEvent.mouseLocation
                    let dist = hypot(cur.x - downScreen.x, cur.y - downScreen.y)
                    if dist >= 6 {
                        if inSlider {
                            replayEvents.append(next)
                            break
                        } else {
                            startedPanelDrag = true
                            break
                        }
                    }
                }
            }

            if !sawMouseUp && replayEvents.isEmpty {
                startedPanelDrag = true
            }

            if startedPanelDrag {
                NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
                NSCursor.closedHand.set()
                onPanelDragBegan?(downScreen)
                onPanelDragChanged?(NSEvent.mouseLocation)

                while let dragEvt = NSApp.nextEvent(
                    matching: [.leftMouseDragged, .leftMouseUp],
                    until: .distantFuture,
                    inMode: .eventTracking,
                    dequeue: true
                ) {
                    if dragEvt.type == .leftMouseDragged {
                        onPanelDragChanged?(NSEvent.mouseLocation)
                    } else if dragEvt.type == .leftMouseUp {
                        break
                    }
                }
                NSCursor.arrow.set()
                onPanelDragEnded?()
                return
            }

            // 普通轻点或滑块拖动：原样回放给内部 SwiftUI 控件，零误触
            super.sendEvent(event)
            for e in replayEvents {
                super.sendEvent(e)
            }
            return
        }

        super.sendEvent(event)
    }
}

final class DesktopWidgetManager: ObservableObject {
    @Published var configs: [DesktopWidgetKind: DesktopWidgetConfig] = [:]
    @Published var activeKinds: Set<DesktopWidgetKind> = []
    @Published var hoveredWidgetKind: DesktopWidgetKind? = nil
    /// 叠放组映射：hostKind -> [hostKind, member2, ...]（仅 count >= 2 时存入）
    @Published var stacks: [DesktopWidgetKind: [DesktopWidgetKind]] = [:]
    /// 每个叠放组当前展示的索引
    @Published var stackActiveIndex: [DesktopWidgetKind: Int] = [:]
    /// 每个叠放组最近一次切换方向（+1 向上推入 / -1 向下推入，用于跟手丝滑卡片滑动动画）
    @Published var stackTransitionDirection: [DesktopWidgetKind: Int] = [:]
    /// 拖拽叠放悬停高亮的目标宿主组件
    @Published var stackDropTargetKind: DesktopWidgetKind? = nil
    /// 正在长按/拖拽中的宿主小组件（触发轻微浮起与亮边反馈）
    @Published var draggingHostKind: DesktopWidgetKind? = nil
    /// 剪贴板小组件展示的历史条数（右键可切换：3 / 5 / 8 / 12 / 20）
    @Published var clipboardHistoryLimit: Int = 3
    /// 剪贴板小组件是否仅展示收藏内容（置顶历史 + 常用片段）
    @Published var clipboardShowFavoritesOnly: Bool = false
    /// 大尺寸音乐播放器小组件是否展开同步歌词视图
    @Published var musicWidgetShowLyrics: Bool = false

    var onActiveWidgetsChanged: ((Set<DesktopWidgetKind>) -> Void)?

    private var panels: [DesktopWidgetKind: DesktopWidgetPanel] = [:]
    private var moveObservers: [DesktopWidgetKind: NSObjectProtocol] = [:]
    private var viewFactory: ((DesktopWidgetKind) -> AnyView)?
    private var connectivityFlyoutFactory: ((AppleConnectivityKind, AppleFlyoutUIState, @escaping () -> Void, @escaping () -> Void) -> AnyView)?
    private var flyoutPanel: DesktopWidgetPanel? = nil
    private var activeFlyoutKind: AppleConnectivityKind? = nil
    private var activeFlyoutAnchor: DesktopWidgetKind? = nil
    private var lastFlyoutDismissTime: Date = .distantPast
    private var lastFlyoutDismissKey: (AppleConnectivityKind, DesktopWidgetKind)? = nil
    private var flyoutGlobalMouseMonitor: Any? = nil
    private var flyoutLocalMouseMonitor: Any? = nil
    private var flyoutKeyMonitor: Any? = nil
    private var currentIsDark: Bool = true
    private let defaultsKey = "VaultBarDesktopWidgetsV1"
    private let clipboardLimitKey = "VaultBarWidgetClipboardLimitV1"
    private let clipboardFavOnlyKey = "VaultBarWidgetClipboardFavOnlyV1"
    static let clipboardLimitOptions: [Int] = [3, 5, 8, 12, 20]
    private var dragStartMouse: NSPoint? = nil
    private var dragStartOrigin: NSPoint? = nil
    private var dragTargetKind: DesktopWidgetKind? = nil

    init() {
        let savedLimit = UserDefaults.standard.integer(forKey: clipboardLimitKey)
        if Self.clipboardLimitOptions.contains(savedLimit) {
            self.clipboardHistoryLimit = savedLimit
        }
        self.clipboardShowFavoritesOnly = UserDefaults.standard.bool(forKey: clipboardFavOnlyKey)
        loadSavedConfigs()
    }

    func configure(
        viewFactory: @escaping (DesktopWidgetKind) -> AnyView,
        connectivityFlyoutFactory: ((AppleConnectivityKind, AppleFlyoutUIState, @escaping () -> Void, @escaping () -> Void) -> AnyView)? = nil
    ) {
        self.viewFactory = viewFactory
        self.connectivityFlyoutFactory = connectivityFlyoutFactory
        // 仅在用户之前明确放置了桌面小组件时按需恢复，未放置任何小组件时 0 窗口 0 内存占用
        // 被叠放在其他宿主下的成员不重复创建独立窗口
        let nonHostStacked = Set(stacks.values.flatMap { Array($0.dropFirst()) })
        for kind in DesktopWidgetKind.allCases where activeKinds.contains(kind) && !nonHostStacked.contains(kind) {
            if let cfg = configs[kind] {
                createPanelIfNeeded(for: kind, config: cfg)
            }
        }
        syncAllStackScrollHandlers()
        WidgetLifestyleManager.shared.updateActiveWidgets(activeKinds)
        onActiveWidgetsChanged?(activeKinds)
    }

    /// 在桌面小组件旁弹出苹果原生控制中心风格的 Wi-Fi / 蓝牙 / 隔空投送独立浮窗（无需打开主软件，关闭即销毁零内存）
    func presentConnectivityFlyout(_ kind: AppleConnectivityKind, anchorWidget: DesktopWidgetKind) {
        if activeFlyoutKind == kind && activeFlyoutAnchor == anchorWidget && flyoutPanel != nil {
            dismissConnectivityFlyout()
            return
        }
        // 防抖：若刚在 0.22 秒内因点击同一按钮被外点监听收起，则保持收起状态不再瞬间重弹
        if let last = lastFlyoutDismissKey,
           last.0 == kind && last.1 == anchorWidget && Date().timeIntervalSince(lastFlyoutDismissTime) < 0.22 {
            lastFlyoutDismissKey = nil
            return
        }

        dismissConnectivityFlyout(recordDismiss: false)
        guard let factory = connectivityFlyoutFactory else { return }

        let uiState = AppleFlyoutUIState()
        let p = DesktopWidgetPanel(
            contentRect: NSRect(x: 0, y: 0, width: 292, height: 260),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.acceptsMouseMovedEvents = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.appearance = NSAppearance(named: currentIsDark ? .darkAqua : .aqua)

        let rootView = factory(
            kind,
            uiState,
            { [weak p] in
                NSApp.activate(ignoringOtherApps: true)
                p?.makeKeyAndOrderFront(nil)
            },
            { [weak self] in
                self?.dismissConnectivityFlyout(recordDismiss: false)
            }
        )

        let hc = NSHostingController(rootView: rootView)
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        let fitH: CGFloat
        if #available(macOS 13.0, *) {
            fitH = hc.sizeThatFits(in: NSSize(width: 292, height: 430)).height
        } else {
            fitH = hc.view.fittingSize.height
        }
        let size = NSSize(width: 292, height: max(180, min(430, ceil(fitH))))
        hc.preferredContentSize = size
        p.contentViewController = hc
        let origin = computeFlyoutOrigin(size: size, anchorWidget: anchorWidget)
        p.setFrame(NSRect(origin: origin, size: size), display: true)
        p.orderFront(nil)

        self.flyoutPanel = p
        self.activeFlyoutKind = kind
        self.activeFlyoutAnchor = anchorWidget
        installFlyoutDismissMonitors()
    }

    func dismissConnectivityFlyout(recordDismiss: Bool = true) {
        if recordDismiss, let k = activeFlyoutKind, let a = activeFlyoutAnchor {
            lastFlyoutDismissKey = (k, a)
            lastFlyoutDismissTime = Date()
        }
        if let m = flyoutGlobalMouseMonitor { NSEvent.removeMonitor(m); flyoutGlobalMouseMonitor = nil }
        if let m = flyoutLocalMouseMonitor { NSEvent.removeMonitor(m); flyoutLocalMouseMonitor = nil }
        if let m = flyoutKeyMonitor { NSEvent.removeMonitor(m); flyoutKeyMonitor = nil }
        if let p = flyoutPanel {
            p.orderOut(nil)
            p.contentViewController = nil
            p.contentView = nil
            flyoutPanel = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                malloc_zone_pressure_relief(nil, 0)
            }
        }
        activeFlyoutKind = nil
        activeFlyoutAnchor = nil
    }

    private func computeFlyoutOrigin(size: NSSize, anchorWidget: DesktopWidgetKind) -> NSPoint {
        let anchorRect: NSRect
        if let wp = panels[anchorWidget] {
            anchorRect = wp.frame
        } else {
            let m = NSEvent.mouseLocation
            anchorRect = NSRect(x: m.x - 16, y: m.y - 16, width: 32, height: 32)
        }
        let targetScreen = NSScreen.screens.first(where: { $0.frame.intersects(anchorRect) }) ?? activePointerScreen()
        let vf = targetScreen.visibleFrame
        let gap: CGFloat = 10

        // 优先贴合在小组件左侧（桌面小组件默认靠右排布），若左侧空间不足则自动放到右侧
        var x: CGFloat
        if anchorRect.minX - gap - size.width >= vf.minX + 8 {
            x = anchorRect.minX - gap - size.width
        } else if anchorRect.maxX + gap + size.width <= vf.maxX - 8 {
            x = anchorRect.maxX + gap
        } else {
            x = min(max(anchorRect.midX - size.width * 0.5, vf.minX + 10), vf.maxX - size.width - 10)
        }
        // 顶部与小组件顶边齐平，确保在屏幕可见区内不裁切
        var y = anchorRect.maxY - size.height
        y = min(max(y, vf.minY + 12), vf.maxY - size.height - 10)
        return NSPoint(x: round(x), y: round(y))
    }

    private func installFlyoutDismissMonitors() {
        flyoutGlobalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async {
                self?.dismissConnectivityFlyout()
            }
        }
        flyoutLocalMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            guard let self = self, let fp = self.flyoutPanel else { return event }
            let screenPt = NSEvent.mouseLocation
            if !fp.frame.contains(screenPt) {
                self.dismissConnectivityFlyout()
            }
            return event
        }
        flyoutKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if event.keyCode == 53 { // Esc
                self?.dismissConnectivityFlyout()
                return nil
            }
            return event
        }
    }

    func isActive(_ kind: DesktopWidgetKind) -> Bool {
        activeKinds.contains(kind)
    }

    func config(for kind: DesktopWidgetKind) -> DesktopWidgetConfig {
        configs[kind] ?? defaultConfig(for: kind)
    }

    func toggleWidget(_ kind: DesktopWidgetKind) {
        if activeKinds.contains(kind) {
            removeWidget(kind)
        } else {
            addWidget(kind)
        }
    }

    // MARK: - 同尺寸智能叠放（Smart Stack）查询与交互控制
    func hostKind(for kind: DesktopWidgetKind) -> DesktopWidgetKind {
        for (host, members) in stacks where members.contains(kind) {
            return host
        }
        return kind
    }

    func stackMembers(for host: DesktopWidgetKind) -> [DesktopWidgetKind] {
        let h = hostKind(for: host)
        if let m = stacks[h], m.count >= 2 { return m }
        return [h]
    }

    func activeStackIndex(for host: DesktopWidgetKind) -> Int {
        let h = hostKind(for: host)
        let members = stackMembers(for: h)
        let raw = stackActiveIndex[h] ?? 0
        return max(0, min(members.count - 1, raw))
    }

    func visibleKind(for host: DesktopWidgetKind) -> DesktopWidgetKind {
        let h = hostKind(for: host)
        let members = stackMembers(for: h)
        let idx = activeStackIndex(for: h)
        return members[idx]
    }

    func canStack(_ source: DesktopWidgetKind, onto target: DesktopWidgetKind) -> Bool {
        let sHost = hostKind(for: source)
        let tHost = hostKind(for: target)
        guard sHost != tHost else { return false }
        guard sHost.supportsStacking && tHost.supportsStacking else { return false }
        guard activeKinds.contains(sHost), activeKinds.contains(tHost) else { return false }
        guard panels[tHost] != nil else { return false }
        let sSz = effectiveSize(for: sHost, widgetSize: widgetSize(for: sHost))
        let tSz = effectiveSize(for: tHost, widgetSize: widgetSize(for: tHost))
        return abs(sSz.width - tSz.width) < 1 && abs(sSz.height - tSz.height) < 1
    }

    func stackableTargets(for source: DesktopWidgetKind) -> [DesktopWidgetKind] {
        let sHost = hostKind(for: source)
        return DesktopWidgetKind.allCases.filter { candidate in
            panels[candidate] != nil && canStack(sHost, onto: candidate)
        }
    }

    func mergeIntoStack(source: DesktopWidgetKind, target: DesktopWidgetKind) {
        let sHost = hostKind(for: source)
        let tHost = hostKind(for: target)
        guard canStack(sHost, onto: tHost) else { return }

        let sMembers = stackMembers(for: sHost)
        let tMembers = stackMembers(for: tHost)
        var combined = tMembers
        for m in sMembers where !combined.contains(m) {
            combined.append(m)
        }

        // 销毁源小组件的独立面板以释放内存，并入目标宿主叠放组
        if activeFlyoutAnchor == sHost { dismissConnectivityFlyout(recordDismiss: false) }
        if hoveredWidgetKind == sHost { hoveredWidgetKind = nil }
        if let obs = moveObservers.removeValue(forKey: sHost) {
            NotificationCenter.default.removeObserver(obs)
        }
        if let p = panels.removeValue(forKey: sHost) {
            p.orderOut(nil)
            p.contentViewController = nil
            p.contentView = nil
        }

        stacks.removeValue(forKey: sHost)
        stackActiveIndex.removeValue(forKey: sHost)
        stacks[tHost] = combined
        // 将刚拖入的新组件切到最前面方便立即查看
        stackActiveIndex[tHost] = max(0, combined.firstIndex(of: sMembers.first ?? sHost) ?? (combined.count - 1))
        syncPanelFrameToVisibleMember(host: tHost, animated: true)
        syncStackScrollHandler(for: tHost)
        saveConfigs()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    func stepStack(for host: DesktopWidgetKind, delta: Int) {
        let h = hostKind(for: host)
        let members = stackMembers(for: h)
        guard members.count >= 2 else { return }
        let cur = activeStackIndex(for: h)
        let next = (cur + delta % members.count + members.count) % members.count
        selectStackIndex(next, for: h, directionHint: delta >= 0 ? 1 : -1)
    }

    func selectStackIndex(_ index: Int, for host: DesktopWidgetKind, directionHint: Int? = nil) {
        let h = hostKind(for: host)
        let members = stackMembers(for: h)
        guard members.count >= 2 else { return }
        let clamped = max(0, min(members.count - 1, index))
        let cur = activeStackIndex(for: h)
        guard cur != clamped else { return }
        if activeFlyoutAnchor == h { dismissConnectivityFlyout(recordDismiss: false) }
        stackTransitionDirection[h] = directionHint ?? (clamped > cur ? 1 : -1)
        withAnimation(.spring(response: 0.32, dampingFraction: 0.86, blendDuration: 0.10)) {
            stackActiveIndex[h] = clamped
        }
        syncPanelFrameToVisibleMember(host: h, animated: true)
    }

    /// 将叠放组中当前显示的组件移出为独立桌面小组件
    func unstackCurrent(from host: DesktopWidgetKind) {
        let h = hostKind(for: host)
        guard var members = stacks[h], members.count >= 2 else { return }
        let idx = activeStackIndex(for: h)
        let popped = members.remove(at: idx)

        let baseOrigin = panels[h]?.frame.origin ?? NSPoint(x: config(for: h).x, y: config(for: h).y)
        let poppedSize = effectiveSize(for: popped, widgetSize: widgetSize(for: popped))
        let preferredPt = clampedOrigin(NSPoint(x: baseOrigin.x - poppedSize.width - 14, y: baseOrigin.y), size: poppedSize)
        let finalPt = overlapsAnyActiveWidget(rect: NSRect(origin: preferredPt, size: poppedSize))
            ? findNonOverlappingOrigin(for: poppedSize)
            : preferredPt

        if popped == h {
            // 被移出的是原宿主：让剩余首位晋升为新宿主
            let newHost = members[0]
            let oldFrame = panels[h]?.frame
            let oldCfg = config(for: h)

            // 销毁旧宿主面板
            if let obs = moveObservers.removeValue(forKey: h) { NotificationCenter.default.removeObserver(obs) }
            if let p = panels.removeValue(forKey: h) {
                p.orderOut(nil); p.contentViewController = nil; p.contentView = nil
            }
            stacks.removeValue(forKey: h)
            stackActiveIndex.removeValue(forKey: h)

            // 配置新宿主
            var newHostCfg = config(for: newHost)
            newHostCfg.x = Double(round(oldFrame?.origin.x ?? CGFloat(oldCfg.x)))
            newHostCfg.y = Double(round(oldFrame?.origin.y ?? CGFloat(oldCfg.y)))
            newHostCfg.pinnedOnTop = oldCfg.pinnedOnTop
            newHostCfg.locked = oldCfg.locked
            newHostCfg.opacity = oldCfg.opacity
            newHostCfg.widgetSize = newHost.normalizedSize(oldCfg.widgetSize)
            configs[newHost] = newHostCfg
            if members.count >= 2 {
                stacks[newHost] = members
                stackActiveIndex[newHost] = 0
            }
            createPanelIfNeeded(for: newHost, config: newHostCfg)
            syncStackScrollHandler(for: newHost)
        } else {
            if members.count >= 2 {
                stacks[h] = members
                stackActiveIndex[h] = min(idx, members.count - 1)
            } else {
                stacks.removeValue(forKey: h)
                stackActiveIndex.removeValue(forKey: h)
            }
            syncPanelFrameToVisibleMember(host: h, animated: true)
            syncStackScrollHandler(for: h)
        }

        // 为移出的组件创建独立桌面窗口
        var poppedCfg = config(for: popped)
        poppedCfg.x = Double(round(finalPt.x))
        poppedCfg.y = Double(round(finalPt.y))
        configs[popped] = poppedCfg
        createPanelIfNeeded(for: popped, config: poppedCfg)
        saveConfigs()
    }

    /// 一键拆分该叠放组内的全部小组件
    func dissolveStack(for host: DesktopWidgetKind) {
        let h = hostKind(for: host)
        guard let members = stacks[h], members.count >= 2 else { return }
        let others = Array(members.dropFirst())
        stacks.removeValue(forKey: h)
        stackActiveIndex.removeValue(forKey: h)
        syncPanelFrameToVisibleMember(host: h, animated: true)
        syncStackScrollHandler(for: h)

        for k in others {
            let sz = effectiveSize(for: k, widgetSize: widgetSize(for: k))
            let pt = findNonOverlappingOrigin(for: sz)
            var c = config(for: k)
            c.x = Double(round(pt.x))
            c.y = Double(round(pt.y))
            configs[k] = c
            createPanelIfNeeded(for: k, config: c)
        }
        saveConfigs()
    }

    private func syncPanelFrameToVisibleMember(host: DesktopWidgetKind, animated: Bool) {
        guard let p = panels[host] else { return }
        let vis = visibleKind(for: host)
        let targetSz = effectiveSize(for: vis, widgetSize: widgetSize(for: vis))
        guard abs(p.frame.width - targetSz.width) > 0.5 || abs(p.frame.height - targetSz.height) > 0.5 else { return }
        let oldFrame = p.frame
        let newOrigin = clampedOrigin(
            NSPoint(x: oldFrame.maxX - targetSz.width, y: oldFrame.maxY - targetSz.height),
            size: targetSz
        )
        var cfg = config(for: host)
        cfg.x = Double(round(newOrigin.x))
        cfg.y = Double(round(newOrigin.y))
        configs[host] = cfg
        if let hc = p.contentViewController as? NSHostingController<AnyView> {
            hc.preferredContentSize = targetSz
        }
        p.setFrame(NSRect(origin: newOrigin, size: targetSz), display: true, animate: animated)
        p.invalidateShadow()
    }

    private func syncStackScrollHandler(for host: DesktopWidgetKind) {
        guard let p = panels[host] else { return }
        if stackMembers(for: host).count >= 2 {
            p.onStackScrollStep = { [weak self] step in
                DispatchQueue.main.async {
                    self?.stepStack(for: host, delta: step)
                }
            }
        } else {
            p.onStackScrollStep = nil
        }
    }

    private func syncAllStackScrollHandlers() {
        for host in panels.keys {
            syncStackScrollHandler(for: host)
        }
    }

    func widgetSize(for kind: DesktopWidgetKind) -> DesktopWidgetSize {
        let raw = configs[kind]?.widgetSize ?? kind.defaultWidgetSize
        return kind.normalizedSize(raw)
    }

    func effectiveSize(for kind: DesktopWidgetKind, widgetSize: DesktopWidgetSize) -> NSSize {
        let resolved = kind.normalizedSize(widgetSize)
        if kind == .clipboard && resolved == .large {
            let h: CGFloat
            switch clipboardHistoryLimit {
            case ...3:   h = 180
            case 4...5:  h = 282
            case 6...8:  h = 412
            case 9...12: h = 480
            default:     h = 524
            }
            return NSSize(width: 376, height: h)
        }
        return kind.size(for: resolved)
    }

    func setClipboardHistoryLimit(_ limit: Int) {
        let valid = Self.clipboardLimitOptions.contains(limit) ? limit : 3
        guard clipboardHistoryLimit != valid else { return }
        clipboardHistoryLimit = valid
        UserDefaults.standard.set(valid, forKey: clipboardLimitKey)
        if panels[.clipboard] != nil && widgetSize(for: .clipboard) == .large {
            syncPanelFrameToVisibleMember(host: .clipboard, animated: true)
            saveConfigs()
        }
    }

    func setClipboardShowFavoritesOnly(_ favOnly: Bool) {
        clipboardShowFavoritesOnly = favOnly
        UserDefaults.standard.set(favOnly, forKey: clipboardFavOnlyKey)
    }

    func panelSize(for kind: DesktopWidgetKind) -> NSSize {
        let vis = visibleKind(for: kind)
        return effectiveSize(for: vis, widgetSize: widgetSize(for: vis))
    }

    func setWidgetSize(_ newSize: DesktopWidgetSize, for kind: DesktopWidgetKind) {
        let requested = kind.normalizedSize(newSize)
        var host = hostKind(for: kind)
        var members = stackMembers(for: host)

        // 音乐播放器大尺寸（476×332）为独立大卡片尺寸，若正处于叠放组中则先移出为独立组件再切换为大尺寸
        if members.count >= 2 && kind == .music && requested == .large {
            if let idx = members.firstIndex(of: .music) {
                stackActiveIndex[host] = idx
                unstackCurrent(from: host)
                host = hostKind(for: .music)
                members = stackMembers(for: host)
            }
        }

        for m in members {
            var c = config(for: m)
            if members.count >= 2 {
                // 叠放组内成员保持物理尺寸一致（180×180 或 376×180）
                if requested == .small {
                    c.widgetSize = .small
                } else {
                    c.widgetSize = (m == .music) ? .medium : .large
                }
            } else {
                c.widgetSize = m.normalizedSize(requested)
            }
            configs[m] = c
        }
        let vis = visibleKind(for: host)
        let visSize = widgetSize(for: vis)
        let targetSz = effectiveSize(for: vis, widgetSize: visSize)
        if let p = panels[host] {
            let oldFrame = p.frame
            let newOrigin = clampedOrigin(
                NSPoint(x: oldFrame.maxX - targetSz.width, y: oldFrame.maxY - targetSz.height),
                size: targetSz
            )
            var hCfg = config(for: host)
            hCfg.x = Double(round(newOrigin.x))
            hCfg.y = Double(round(newOrigin.y))
            hCfg.widgetSize = widgetSize(for: host)
            configs[host] = hCfg
            if let hc = p.contentViewController as? NSHostingController<AnyView> {
                hc.preferredContentSize = targetSz
            }
            p.setFrame(NSRect(origin: newOrigin, size: targetSz), display: true, animate: true)
            p.invalidateShadow()
        }
        saveConfigs()
    }

    func toggleWidgetSize(_ kind: DesktopWidgetKind) {
        let vis = visibleKind(for: kind)
        let supported = vis.supportedSizes
        let cur = widgetSize(for: vis)
        let idx = supported.firstIndex(of: cur) ?? 0
        let next = supported[(idx + 1) % supported.count]
        setWidgetSize(next, for: vis)
    }

    func addWidget(_ kind: DesktopWidgetKind) {
        guard !activeKinds.contains(kind) else {
            panels[kind]?.orderFront(nil)
            return
        }
        // 自动寻找与当前全部已放置小组件零重叠的空位（若上次记忆位置不重叠则优先复用，若会遮挡则自动排入下一个空槽）
        let wSize = kind.normalizedSize(configs[kind]?.widgetSize ?? kind.defaultWidgetSize)
        let sz = effectiveSize(for: kind, widgetSize: wSize)
        let origin: NSPoint
        if let saved = configs[kind] {
            let savedPt = clampedOrigin(NSPoint(x: saved.x, y: saved.y), size: sz)
            if !overlapsAnyActiveWidget(rect: NSRect(origin: savedPt, size: sz)) {
                origin = savedPt
            } else {
                origin = findNonOverlappingOrigin(for: sz)
            }
        } else {
            origin = findNonOverlappingOrigin(for: sz)
        }
        var cfg = configs[kind] ?? DesktopWidgetConfig(kind: kind, x: Double(origin.x), y: Double(origin.y), pinnedOnTop: false, locked: false, opacity: 0.96, widgetSize: wSize)
        cfg.x = Double(round(origin.x))
        cfg.y = Double(round(origin.y))
        configs[kind] = cfg
        activeKinds.insert(kind)
        createPanelIfNeeded(for: kind, config: cfg)
        saveConfigs()
        WidgetLifestyleManager.shared.updateActiveWidgets(activeKinds)
        onActiveWidgetsChanged?(activeKinds)
    }

    /// 移除小组件时彻底销毁窗口与 SwiftUI 宿主控制器并归还堆内存页（若位于叠放组中则仅移除该成员）
    func removeWidget(_ kind: DesktopWidgetKind) {
        let host = hostKind(for: kind)
        if var members = stacks[host], members.count >= 2, let rmIdx = members.firstIndex(of: kind) {
            activeKinds.remove(kind)
            members.remove(at: rmIdx)
            if kind == host {
                let newHost = members[0]
                let oldFrame = panels[host]?.frame
                let oldCfg = config(for: host)
                if let obs = moveObservers.removeValue(forKey: host) { NotificationCenter.default.removeObserver(obs) }
                if let p = panels.removeValue(forKey: host) {
                    p.orderOut(nil); p.contentViewController = nil; p.contentView = nil
                }
                stacks.removeValue(forKey: host)
                stackActiveIndex.removeValue(forKey: host)

                var nc = config(for: newHost)
                nc.x = Double(round(oldFrame?.origin.x ?? CGFloat(oldCfg.x)))
                nc.y = Double(round(oldFrame?.origin.y ?? CGFloat(oldCfg.y)))
                nc.pinnedOnTop = oldCfg.pinnedOnTop
                nc.locked = oldCfg.locked
                nc.opacity = oldCfg.opacity
                nc.widgetSize = newHost.normalizedSize(oldCfg.widgetSize)
                configs[newHost] = nc
                if members.count >= 2 {
                    stacks[newHost] = members
                    stackActiveIndex[newHost] = 0
                }
                createPanelIfNeeded(for: newHost, config: nc)
                syncStackScrollHandler(for: newHost)
            } else {
                if members.count >= 2 {
                    stacks[host] = members
                    stackActiveIndex[host] = min(activeStackIndex(for: host), members.count - 1)
                } else {
                    stacks.removeValue(forKey: host)
                    stackActiveIndex.removeValue(forKey: host)
                }
                syncPanelFrameToVisibleMember(host: host, animated: true)
                syncStackScrollHandler(for: host)
            }
            saveConfigs()
            onActiveWidgetsChanged?(activeKinds)
            return
        }

        if activeFlyoutAnchor == kind { dismissConnectivityFlyout(recordDismiss: false) }
        if hoveredWidgetKind == kind { hoveredWidgetKind = nil }
        activeKinds.remove(kind)
        if let obs = moveObservers.removeValue(forKey: kind) {
            NotificationCenter.default.removeObserver(obs)
        }
        if let p = panels.removeValue(forKey: kind) {
            p.orderOut(nil)
            p.contentViewController = nil
            p.contentView = nil
        }
        saveConfigs()
        WidgetLifestyleManager.shared.updateActiveWidgets(activeKinds)
        onActiveWidgetsChanged?(activeKinds)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    func removeAllWidgets() {
        dismissConnectivityFlyout(recordDismiss: false)
        hoveredWidgetKind = nil
        stackDropTargetKind = nil
        stacks.removeAll()
        stackActiveIndex.removeAll()
        let current = Array(panels.keys)
        for k in current {
            if let obs = moveObservers.removeValue(forKey: k) {
                NotificationCenter.default.removeObserver(obs)
            }
            if let p = panels.removeValue(forKey: k) {
                p.orderOut(nil)
                p.contentViewController = nil
                p.contentView = nil
            }
        }
        activeKinds.removeAll()
        saveConfigs()
        WidgetLifestyleManager.shared.updateActiveWidgets(activeKinds)
        onActiveWidgetsChanged?(activeKinds)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            malloc_zone_pressure_relief(nil, 0)
        }
    }

    func togglePinned(_ kind: DesktopWidgetKind) {
        var cfg = config(for: kind)
        cfg.pinnedOnTop.toggle()
        configs[kind] = cfg
        applyPanelAttributes(kind: kind, cfg: cfg)
        saveConfigs()
    }

    func toggleLocked(_ kind: DesktopWidgetKind) {
        var cfg = config(for: kind)
        cfg.locked.toggle()
        configs[kind] = cfg
        applyPanelAttributes(kind: kind, cfg: cfg)
        saveConfigs()
    }

    func setOpacity(_ value: Double, for kind: DesktopWidgetKind) {
        var cfg = config(for: kind)
        cfg.opacity = max(0.55, min(1.0, value))
        configs[kind] = cfg
        panels[kind]?.alphaValue = CGFloat(cfg.opacity)
        saveConfigs()
    }

    func applyGlobalOpacity(_ value: Double) {
        let clamped = max(0.55, min(1.0, value))
        for k in activeKinds {
            var cfg = config(for: k)
            cfg.opacity = clamped
            configs[k] = cfg
            panels[k]?.alphaValue = CGFloat(clamped)
        }
        saveConfigs()
    }

    func applyAppearance(isDark: Bool) {
        currentIsDark = isDark
        let app = NSAppearance(named: isDark ? .darkAqua : .aqua)
        for (_, panel) in panels {
            panel.appearance = app
        }
        flyoutPanel?.appearance = app
    }

    /// 按鼠标当前所在的显示器返回目标屏幕（在哪个屏幕点击「放到桌面」或「整齐排列」，就放/排在哪个屏幕）
    private func activePointerScreen() -> NSScreen {
        let mouse = NSEvent.mouseLocation
        if let hit = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) {
            return hit
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    // MARK: - 丝滑跨屏手动拖拽 + 长按触发 + 同尺寸拖拽自动叠放识别
    func handleWidgetDragBegan(kind: DesktopWidgetKind, startScreen: NSPoint? = nil) {
        let host = hostKind(for: kind)
        let cfg = config(for: host)
        guard !cfg.locked, let p = panels[host] else { return }
        if activeFlyoutAnchor == host { dismissConnectivityFlyout(recordDismiss: false) }
        dragTargetKind = host
        dragStartMouse = startScreen ?? NSEvent.mouseLocation
        dragStartOrigin = p.frame.origin
        draggingHostKind = host
    }

    func handleWidgetDragChanged(kind: DesktopWidgetKind, screenMouse: NSPoint? = nil) {
        let host = hostKind(for: kind)
        let cfg = config(for: host)
        guard !cfg.locked, let p = panels[host] else { return }
        if activeFlyoutAnchor == host { dismissConnectivityFlyout(recordDismiss: false) }
        let mouse = screenMouse ?? NSEvent.mouseLocation
        if dragTargetKind != host || dragStartMouse == nil {
            dragTargetKind = host
            dragStartMouse = mouse
            dragStartOrigin = p.frame.origin
            draggingHostKind = host
            return
        }
        guard let startM = dragStartMouse, let startO = dragStartOrigin else { return }
        let nx = round(startO.x + (mouse.x - startM.x))
        let ny = round(startO.y + (mouse.y - startM.y))
        p.setFrameOrigin(NSPoint(x: nx, y: ny))

        // 实时检测拖拽中心是否落入另一同尺寸小组件范围，高亮提示「松手叠放」
        let center = NSPoint(x: p.frame.midX, y: p.frame.midY)
        var hitTarget: DesktopWidgetKind? = nil
        for (otherHost, otherPanel) in panels where canStack(host, onto: otherHost) {
            if otherPanel.frame.insetBy(dx: -8, dy: -8).contains(center) {
                hitTarget = otherHost
                break
            }
        }
        if stackDropTargetKind != hitTarget {
            stackDropTargetKind = hitTarget
        }
    }

    func handleWidgetDragEnded(kind: DesktopWidgetKind) {
        let host = hostKind(for: kind)
        let pendingMerge = stackDropTargetKind
        defer {
            dragTargetKind = nil
            dragStartMouse = nil
            dragStartOrigin = nil
            stackDropTargetKind = nil
            draggingHostKind = nil
        }
        if let target = pendingMerge, canStack(host, onto: target) {
            mergeIntoStack(source: host, target: target)
            return
        }
        guard let p = panels[host] else { return }
        var updated = config(for: host)
        updated.x = Double(round(p.frame.origin.x))
        updated.y = Double(round(p.frame.origin.y))
        configs[host] = updated
        saveConfigs()
    }

    /// 一键按组件尺寸分组整理布局（大尺寸独立成列、小尺寸独立成列，保持叠放组完整且每列边缘严丝合缝）
    func arrangeAllCleanly() {
        let screen = activePointerScreen().visibleFrame
        let activeHosts = DesktopWidgetKind.allCases.filter { panels[$0] != nil }
        guard !activeHosts.isEmpty else { return }

        // 按物理宽度分列（特大音乐卡片 > 标准 2×1 > 小尺寸 1×1），保证同列边缘严丝合缝
        let sortByArea: (DesktopWidgetKind, DesktopWidgetKind) -> Bool = { a, b in
            let sa = self.panelSize(for: a), sb = self.panelSize(for: b)
            if abs(sa.width - sb.width) > 0.5 { return sa.width > sb.width }
            if abs(sa.height - sb.height) > 0.5 { return sa.height > sb.height }
            return false
        }
        let wideHosts = activeHosts.filter { panelSize(for: $0).width > 400 }.sorted(by: sortByArea)
        let standardHosts = activeHosts.filter { let w = panelSize(for: $0).width; return w > 200 && w <= 400 }.sorted(by: sortByArea)
        let smallHosts = activeHosts.filter { panelSize(for: $0).width <= 200 }.sorted(by: sortByArea)
        let sizeGroups: [[DesktopWidgetKind]] = [wideHosts, standardHosts, smallHosts].filter { !$0.isEmpty }

        let edgePad: CGFloat = 20
        let bottomPad: CGFloat = 18
        let gap: CGFloat = 16
        let topEdge = screen.maxY - edgePad
        let rightEdge = screen.maxX - edgePad

        var colOffset: CGFloat = 0
        var targetFrames: [(DesktopWidgetKind, NSRect)] = []

        for group in sizeGroups {
            var colMaxWidth: CGFloat = 0
            var cursorY = topEdge
            var countInCol = 0

            for kind in group {
                let sz = panelSize(for: kind)
                if countInCol > 0 && (cursorY - sz.height < screen.minY + bottomPad) {
                    colOffset += colMaxWidth + gap
                    colMaxWidth = 0
                    cursorY = topEdge
                    countInCol = 0
                }
                let x = round(max(screen.minX + 18, rightEdge - sz.width - colOffset))
                let y = round(max(screen.minY + bottomPad, cursorY - sz.height))
                colMaxWidth = max(colMaxWidth, sz.width)
                cursorY = y - gap
                countInCol += 1

                var cfg = config(for: kind)
                cfg.x = Double(x)
                cfg.y = Double(y)
                configs[kind] = cfg
                targetFrames.append((kind, NSRect(origin: NSPoint(x: x, y: y), size: sz)))
            }

            if colMaxWidth > 0 {
                colOffset += colMaxWidth + gap
            }
        }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            for (kind, frame) in targetFrames {
                if let p = panels[kind] {
                    p.animator().setFrame(frame, display: true)
                }
            }
        }
        saveConfigs()
    }

    // MARK: - Panel Construction, Zero-Overlap Auto-Placement & Persistence
    private func activeWidgetFrames() -> [NSRect] {
        var rects: [NSRect] = []
        for k in activeKinds {
            if let p = panels[k] {
                rects.append(p.frame)
            } else if let c = configs[k] {
                rects.append(NSRect(origin: NSPoint(x: c.x, y: c.y), size: effectiveSize(for: k, widgetSize: c.widgetSize)))
            }
        }
        return rects
    }

    private func overlapsAnyActiveWidget(rect: NSRect, gap: CGFloat = 12) -> Bool {
        let padded = rect.insetBy(dx: -gap * 0.5, dy: -gap * 0.5)
        for existing in activeWidgetFrames() {
            if padded.intersects(existing.insetBy(dx: -gap * 0.5, dy: -gap * 0.5)) {
                return true
            }
        }
        return false
    }

    /// 瀑布流自动寻位：在当前鼠标所在屏幕的右上角逐列向下查找，保证新加入的组件绝不遮挡任何已有组件，且加入后可随时自由拖动位置
    private func findNonOverlappingOrigin(for sz: NSSize) -> NSPoint {
        let screen = activePointerScreen().visibleFrame
        let topPad: CGFloat = 20
        let rightPad: CGFloat = 20
        let colStep: CGFloat = 392
        let yStep: CGFloat = 16

        var col = 0
        while col < 6 {
            let x = round(screen.maxX - rightPad - sz.width - CGFloat(col) * colStep)
            if x < screen.minX + 12 { break }
            var y = round(screen.maxY - topPad - sz.height)
            while y >= screen.minY + 16 {
                let candidate = NSRect(x: x, y: y, width: sz.width, height: sz.height)
                if !overlapsAnyActiveWidget(rect: candidate, gap: 12) {
                    return candidate.origin
                }
                y -= yStep
            }
            col += 1
        }
        // 若所有网格已满，错落微偏移放置避免完全重叠
        let fallbackX = max(screen.minX + 20, screen.maxX - rightPad - sz.width - CGFloat(activeKinds.count % 4) * 28)
        let fallbackY = max(screen.minY + 20, screen.maxY - topPad - sz.height - CGFloat(activeKinds.count % 5) * 28)
        return NSPoint(x: round(fallbackX), y: round(fallbackY))
    }

    private func defaultConfig(for kind: DesktopWidgetKind) -> DesktopWidgetConfig {
        let pt = findNonOverlappingOrigin(for: kind.defaultSize)
        return DesktopWidgetConfig(kind: kind, x: Double(pt.x), y: Double(pt.y), pinnedOnTop: false, locked: false, opacity: 0.96)
    }

    private func createPanelIfNeeded(for kind: DesktopWidgetKind, config cfg: DesktopWidgetConfig) {
        if let existing = panels[kind] {
            existing.orderFront(nil)
            return
        }
        guard let factory = viewFactory else { return }
        let sz = effectiveSize(for: kind, widgetSize: cfg.widgetSize)
        let origin = clampedOrigin(NSPoint(x: cfg.x, y: cfg.y), size: sz)

        let p = DesktopWidgetPanel(
            contentRect: NSRect(origin: origin, size: sz),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.acceptsMouseMovedEvents = true
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.alphaValue = CGFloat(cfg.opacity)
        p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]

        let hc = NSHostingController(rootView: factory(kind))
        hc.preferredContentSize = sz
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        p.contentViewController = hc
        p.setContentSize(sz)
        p.setFrameOrigin(origin)

        panels[kind] = p
        p.isInSliderZone = { [weak self] locInWin, winSize in
            guard let self = self else { return false }
            let visible = self.visibleKind(for: kind)
            switch visible {
            case .sliders:
                return locInWin.y <= winSize.height - 34
            case .quickSwitches:
                return locInWin.y <= 58
            case .music:
                let mSize = self.widgetSize(for: .music)
                if mSize == .large {
                    // 大尺寸右侧：底部音量滑杆（y≈110..154）与中部声波进度条（y≈192..246）直接透传原生点击与拖拽
                    return locInWin.x >= 210 && ((locInWin.y >= 110 && locInWin.y <= 154) || (locInWin.y >= 192 && locInWin.y <= 246))
                } else if mSize == .small {
                    return locInWin.y >= 38 && locInWin.y <= 68
                }
                return (locInWin.y >= 50 && locInWin.y <= 92) || (locInWin.x >= 270 && locInWin.y >= 10 && locInWin.y <= 46)
            default:
                return false
            }
        }
        p.onPanelDragBegan = { [weak self] startPt in
            self?.handleWidgetDragBegan(kind: kind, startScreen: startPt)
        }
        p.onPanelDragChanged = { [weak self] pt in
            self?.handleWidgetDragChanged(kind: kind, screenMouse: pt)
        }
        p.onPanelDragEnded = { [weak self] in
            self?.handleWidgetDragEnded(kind: kind)
        }
        applyPanelAttributes(kind: kind, cfg: cfg)
        syncStackScrollHandler(for: kind)
        p.orderFront(nil)

        let obs = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification,
            object: p,
            queue: .main
        ) { [weak self, weak p] _ in
            guard let self = self, let win = p else { return }
            var updated = self.config(for: kind)
            updated.x = Double(round(win.frame.origin.x))
            updated.y = Double(round(win.frame.origin.y))
            self.configs[kind] = updated
            self.saveConfigs()
        }
        moveObservers[kind] = obs
    }

    private func applyPanelAttributes(kind: DesktopWidgetKind, cfg: DesktopWidgetConfig) {
        guard let p = panels[kind] else { return }
        // 贴桌面层：位于桌面壁纸/图标之上、所有普通应用窗口之下；置顶层：轻悬浮于窗口之上
        let desktopLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        p.level = cfg.pinnedOnTop ? .floating : desktopLevel
        p.isMovableByWindowBackground = false
        p.isDragLocked = cfg.locked
        p.alphaValue = CGFloat(cfg.opacity)
    }

    private func clampedOrigin(_ pt: NSPoint, size: NSSize) -> NSPoint {
        for s in NSScreen.screens {
            let vf = s.visibleFrame
            let expanded = vf.insetBy(dx: -size.width * 0.5, dy: -size.height * 0.5)
            if expanded.contains(pt) {
                let cx = min(max(pt.x, vf.minX - size.width * 0.25), vf.maxX - size.width * 0.75)
                let cy = min(max(pt.y, vf.minY), vf.maxY - size.height)
                return NSPoint(x: round(cx), y: round(cy))
            }
        }
        let vf = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        return NSPoint(x: round(vf.maxX - size.width - 24), y: round(vf.maxY - size.height - 24))
    }

    private struct PersistedState: Codable {
        let active: [DesktopWidgetKind]
        let configs: [DesktopWidgetConfig]
        let stacks: [[DesktopWidgetKind]]?
    }

    private func saveConfigs() {
        let stackGroups = stacks.values.filter { $0.count >= 2 }
        let state = PersistedState(active: Array(activeKinds), configs: Array(configs.values), stacks: stackGroups.isEmpty ? nil : stackGroups)
        if let data = try? JSONEncoder().encode(state) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    private func loadSavedConfigs() {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let state = try? JSONDecoder().decode(PersistedState.self, from: data) else {
            return
        }
        var map: [DesktopWidgetKind: DesktopWidgetConfig] = [:]
        for c in state.configs { map[c.kind] = c }
        self.configs = map
        self.activeKinds = Set(state.active)
        if let savedStacks = state.stacks {
            var stackMap: [DesktopWidgetKind: [DesktopWidgetKind]] = [:]
            for group in savedStacks {
                let valid = group.filter { self.activeKinds.contains($0) && $0.supportsStacking }
                if valid.count >= 2, let host = valid.first {
                    stackMap[host] = valid
                    // 兼容升级：若旧版叠放组内含音乐播放器且其尺寸为 .large，与同组 376×180 对齐为 .medium
                    if valid.contains(.music), var mCfg = self.configs[.music], mCfg.widgetSize == .large {
                        let siblingIsSmall = valid.contains { $0 != .music && (self.configs[$0]?.widgetSize == .small) }
                        mCfg.widgetSize = siblingIsSmall ? .small : .medium
                        self.configs[.music] = mCfg
                    }
                }
            }
            self.stacks = stackMap
        }
    }

    deinit {
        dismissConnectivityFlyout(recordDismiss: false)
        for (_, obs) in moveObservers {
            NotificationCenter.default.removeObserver(obs)
        }
        for (_, p) in panels {
            p.orderOut(nil)
            p.contentViewController = nil
        }
    }
}
