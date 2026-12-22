import Cocoa
import SwiftUI
import Combine
import QuartzCore

enum BarPresentationMode: String, CaseIterable {
    case menuBar = "menubar"
    case notch = "notch"

    var label: String {
        switch self {
        case .menuBar: return "菜单栏"
        case .notch:   return "刘海屏"
        }
    }
}

enum NotchPositionMode: String, CaseIterable, Identifiable {
    case centerTop    = "center_top"
    case belowMenuBar = "below_menubar"
    case freeDrag     = "free_drag"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .centerTop:    return "顶部居中"
        case .belowMenuBar: return "菜单栏下方"
        case .freeDrag:     return "手动拖动位置"
        }
    }
}

enum NotchLeftSlot: String, CaseIterable, Identifiable {
    case brandIcon = "brand_icon"
    case cpuMem    = "cpu_mem"
    case cpuOnly   = "cpu"
    case aiToken   = "ai_token"
    case netSpeed  = "net"
    case clock     = "clock"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .brandIcon: return "应用图标（默认）"
        case .cpuMem:    return "CPU · 内存"
        case .cpuOnly:   return "CPU 占用"
        case .aiToken:   return "AI 额度剩余"
        case .netSpeed:  return "下载网速"
        case .clock:     return "实时时间"
        }
    }
}

enum NotchRightSlot: String, CaseIterable, Identifiable {
    case macBattery = "mac_battery"
    case aiToken    = "ai_token"
    case netSpeed   = "net_speed"
    case memRing    = "mem_ring"
    case btBattery  = "bt_battery"
    case clock      = "clock"
    case pomodoro   = "pomodoro"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .macBattery: return "电脑电量圆环（默认）"
        case .aiToken:    return "AI 额度剩余"
        case .netSpeed:   return "实时网速"
        case .memRing:    return "内存占用"
        case .btBattery:  return "蓝牙耳机电量"
        case .clock:      return "实时时间"
        case .pomodoro:   return "番茄钟/计时"
        }
    }
}

struct NotchTransientHUD: Equatable {
    let icon: String
    let title: String
    let detail: String
    let progress: Double?
    let tintHex: String
}

/// 顶置无边框灵动岛悬浮面板（重写 constrainFrameRect 防止 macOS 自动偏移坐标）
final class DynamicNotchPanel: NSPanel {
    var allowKeyFocus: Bool = false
    override var canBecomeKey: Bool { allowKeyFocus }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect {
        return frameRect
    }
}

final class DynamicNotchManager: ObservableObject {
    static let defaultWidth: CGFloat = 196
    static let defaultHeight: CGFloat = 34
    static let minWidth: CGFloat = 144
    static let maxWidth: CGFloat = 360
    static let minHeight: CGFloat = 26
    static let maxHeight: CGFloat = 52

    static let shadowPadX: CGFloat = 18
    static let shadowPadBottom: CGFloat = 22
    static let shadowPadTop: CGFloat = 6
    static let extrudedGap: CGFloat = 8

    @Published var presentationMode: BarPresentationMode {
        didSet {
            UserDefaults.standard.set(presentationMode.rawValue, forKey: "VaultBarPresentationMode")
            applyPresentationMode()
        }
    }
    @Published var positionMode: NotchPositionMode {
        didSet {
            UserDefaults.standard.set(positionMode.rawValue, forKey: "VaultBarNotchPositionModeV2")
            repositionAllPanels(animated: true)
        }
    }
    @Published var leftSlot: NotchLeftSlot {
        didSet {
            UserDefaults.standard.set(leftSlot.rawValue, forKey: "VaultBarNotchLeftSlotV2")
            onDisplaySlotsChanged?()
        }
    }
    @Published var rightSlot: NotchRightSlot {
        didSet {
            UserDefaults.standard.set(rightSlot.rawValue, forKey: "VaultBarNotchRightSlotV2")
            onDisplaySlotsChanged?()
        }
    }
    @Published var hoverToExpand: Bool {
        didSet {
            UserDefaults.standard.set(hoverToExpand, forKey: "VaultBarNotchHoverExpand")
        }
    }
    @Published var islandWidth: CGFloat {
        didSet {
            let clamped = min(Self.maxWidth, max(Self.minWidth, round(islandWidth)))
            if abs(clamped - islandWidth) > 0.1 {
                islandWidth = clamped
                return
            }
            UserDefaults.standard.set(Double(clamped), forKey: "VaultBarNotchWidth")
            if presentationMode == .notch {
                updateAllCompactFrames(animated: false)
                repositionSizeAdjustPanel()
            }
        }
    }
    @Published var islandHeight: CGFloat {
        didSet {
            let clamped = min(Self.maxHeight, max(Self.minHeight, round(islandHeight)))
            if abs(clamped - islandHeight) > 0.1 {
                islandHeight = clamped
                return
            }
            UserDefaults.standard.set(Double(clamped), forKey: "VaultBarNotchHeight")
            if presentationMode == .notch {
                updateAllCompactFrames(animated: false)
                repositionSizeAdjustPanel()
            }
        }
    }

    @Published var isExpanded: Bool = false
    @Published var isExpandedMounted: Bool = false
    @Published var pillTapPulse: Bool = false
    @Published var expandedScreenKey: String? = nil
    @Published var isDragTrayOpen: Bool = false
    @Published var dragTrayScreenKey: String? = nil
    @Published var isDropOverVault: Bool = false
    @Published var isDropOverLAN: Bool = false
    @Published var isDropOverTrayBackdrop: Bool = false
    @Published var dropOverPeerID: String? = nil
    @Published var transientHUD: NotchTransientHUD? = nil
    @Published var expandedContentHeight: CGFloat = 668

    var onExpandStateChanged: ((Bool) -> Void)?
    var onModeChanged: ((BarPresentationMode) -> Void)?
    var onDisplaySlotsChanged: (() -> Void)?

    // 多屏灵动岛胶囊面板（完全独立且高度恒定：展开/收起/面板高度变化时胶囊 0.00px 绝对不动！）
    private var panelsByScreen: [String: DynamicNotchPanel] = [:]
    // 独立的下方吐出内容抽屉面板（仅展开期间存在，收回后彻底销毁释放内存）
    private var drawerPanel: DynamicNotchPanel?
    private var anchorsByScreen: [String: (centerX: CGFloat, topY: CGFloat, droppedBelow: Bool)] = [:]
    private var customPositionsByScreen: [String: [Double]] = [:] // key -> [centerX, topY]
    private var activeDragStartMouse: NSPoint? = nil
    private var activeDragStartAnchor: (centerX: CGFloat, topY: CGFloat)? = nil
    private var activeDragMoved: Bool = false
    private var hiddenFullscreenScreens = Set<String>()
    private var sizeAdjustPanel: NSPanel?
    private var sizeAdjustAnchorScreenKey: String?

    private var rootViewFactory: ((String) -> AnyView)?
    private var drawerViewFactory: (() -> AnyView)?
    private var sizeAdjustViewFactory: (() -> AnyView)?
    private var outsideClickMonitor: Any?
    private var outsideLocalClickMonitor: Any?
    /// 当用户在 Vault / 局域网快传等页面点击「钉住」时返回 true，阻止点击外部（如切去访达拖文件）自动收起抽屉
    var isPinnedProvider: (() -> Bool)?
    private var keyMonitor: Any?
    private var hudDismissWork: DispatchWorkItem?
    private var hoverExpandWork: DispatchWorkItem?
    private var hoverTargetScreenKey: String?
    private var collapseShrinkWork: DispatchWorkItem?
    private var dragExitWork: DispatchWorkItem?
    private var dragWatchdogTimer: Timer?
    private var shadowInvalidateWork: DispatchWorkItem?
    private var menuDodgeTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private var appActivateObserver: NSObjectProtocol?

    private var lastMusicPlaying: Bool = false
    private var lastTransferring: Bool = false

    init() {
        let saved = UserDefaults.standard.string(forKey: "VaultBarPresentationMode") ?? "menubar"
        self.presentationMode = BarPresentationMode(rawValue: saved) ?? .menuBar
        let savedPos = UserDefaults.standard.string(forKey: "VaultBarNotchPositionModeV2") ?? NotchPositionMode.centerTop.rawValue
        self.positionMode = NotchPositionMode(rawValue: savedPos) ?? .centerTop
        let savedLeft = UserDefaults.standard.string(forKey: "VaultBarNotchLeftSlotV2") ?? NotchLeftSlot.brandIcon.rawValue
        self.leftSlot = NotchLeftSlot(rawValue: savedLeft) ?? .brandIcon
        let savedRight = UserDefaults.standard.string(forKey: "VaultBarNotchRightSlotV2") ?? NotchRightSlot.macBattery.rawValue
        self.rightSlot = NotchRightSlot(rawValue: savedRight) ?? .macBattery
        self.hoverToExpand = UserDefaults.standard.bool(forKey: "VaultBarNotchHoverExpand")
        let savedW = UserDefaults.standard.double(forKey: "VaultBarNotchWidth")
        let savedH = UserDefaults.standard.double(forKey: "VaultBarNotchHeight")
        self.islandWidth = savedW >= Double(Self.minWidth) && savedW <= Double(Self.maxWidth) ? CGFloat(savedW) : Self.defaultWidth
        self.islandHeight = savedH >= Double(Self.minHeight) && savedH <= Double(Self.maxHeight) ? CGFloat(savedH) : Self.defaultHeight
        if let savedCustom = UserDefaults.standard.dictionary(forKey: "VaultBarNotchCustomPositions") as? [String: [Double]] {
            self.customPositionsByScreen = savedCustom
        }
    }

    func configure(
        rootViewFactory: @escaping (String) -> AnyView,
        drawerViewFactory: @escaping () -> AnyView,
        sizeAdjustViewFactory: @escaping () -> AnyView
    ) {
        self.rootViewFactory = rootViewFactory
        self.drawerViewFactory = drawerViewFactory
        self.sizeAdjustViewFactory = sizeAdjustViewFactory
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.syncScreensAndPanels(animated: false)
        }
        appActivateObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, self.presentationMode == .notch else { return }
            self.updateAllCompactFrames(animated: true)
        }
        applyPresentationMode()
    }

    func setPresentationMode(_ mode: BarPresentationMode) {
        guard presentationMode != mode else { return }
        presentationMode = mode
    }

    func togglePresentationMode() {
        setPresentationMode(presentationMode == .notch ? .menuBar : .notch)
    }

    func resetIslandDimensions() {
        islandWidth = Self.defaultWidth
        islandHeight = Self.defaultHeight
    }

    func resetIslandPositions() {
        customPositionsByScreen.removeAll()
        UserDefaults.standard.removeObject(forKey: "VaultBarNotchCustomPositions")
        positionMode = .centerTop
        repositionAllPanels(animated: true)
    }

    // MARK: - 手动拖拽灵动岛位置（区分拖拽 >4pt 与单击展开，自动按屏幕持久化坐标）
    func handlePillDragChanged(onScreenKey key: String) {
        let mouse = NSEvent.mouseLocation
        if activeDragStartMouse == nil {
            activeDragStartMouse = mouse
            activeDragStartAnchor = anchorsByScreen[key].map { ($0.centerX, $0.topY) }
            activeDragMoved = false
            return
        }
        guard let startM = activeDragStartMouse, let startA = activeDragStartAnchor else { return }
        let dx = mouse.x - startM.x
        let dy = mouse.y - startM.y
        if !activeDragMoved && hypot(dx, dy) < 4.5 {
            return
        }
        activeDragMoved = true
        if positionMode != .freeDrag {
            positionMode = .freeDrag
        }
        guard let scr = screen(forKey: key), let p = panelsByScreen[key] else { return }
        let sf = scr.frame
        let cSize = compactContentSize(forScreenKey: key)
        let newCenterX = round(max(sf.minX + cSize.width / 2.0 + 8, min(sf.maxX - cSize.width / 2.0 - 8, startA.centerX + dx)))
        let newTopY = round(max(sf.minY + cSize.height + 12, min(sf.maxY - 6, startA.topY + dy)))
        anchorsByScreen[key] = (newCenterX, newTopY, true)
        customPositionsByScreen[key] = [Double(newCenterX), Double(newTopY)]

        let frame = windowFrame(forContentSize: cSize, on: scr, anchorCenterX: newCenterX, anchorTopY: newTopY)
        p.setFrame(frame, display: true)
        if (isExpanded || isExpandedMounted), expandedScreenKey == key {
            repositionDrawerPanel(forScreenKey: key)
        }
    }

    func handlePillDragEnded(onScreenKey key: String) {
        let wasDrag = activeDragMoved
        activeDragStartMouse = nil
        activeDragStartAnchor = nil
        activeDragMoved = false
        if wasDrag {
            UserDefaults.standard.set(customPositionsByScreen, forKey: "VaultBarNotchCustomPositions")
            repositionSizeAdjustPanel()
        } else {
            toggleExpand(onScreenKey: key)
        }
    }

    func applyPresentationMode() {
        if presentationMode == .notch {
            syncScreensAndPanels(animated: false)
            startMenuDodgeAndFullscreenMonitor()
        } else {
            dismissSizeAdjustPanel()
            collapse(animated: false)
            teardownAllPanels()
            stopMenuDodgeAndFullscreenMonitor()
        }
        onModeChanged?(presentationMode)
    }

    // MARK: - Multi-Screen Helpers & Physical Notch Detection
    func screenKey(for screen: NSScreen) -> String {
        if let num = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
            return "disp-\(num.uint32Value)"
        }
        return "disp-\(Int(screen.frame.origin.x))-\(Int(screen.frame.origin.y))"
    }

    private func screen(forKey key: String) -> NSScreen? {
        NSScreen.screens.first(where: { screenKey(for: $0) == key })
    }

    private func preferredActiveScreenKey() -> String? {
        let mouseLoc = NSEvent.mouseLocation
        if let hovered = NSScreen.screens.first(where: { NSMouseInRect(mouseLoc, $0.frame, false) }) {
            return screenKey(for: hovered)
        }
        if let main = NSScreen.main ?? NSScreen.screens.first {
            return screenKey(for: main)
        }
        return nil
    }

    private func screenNotchWidth(_ screen: NSScreen) -> CGFloat {
        if #available(macOS 12.0, *) {
            guard let left = screen.auxiliaryTopLeftArea,
                  let right = screen.auxiliaryTopRightArea,
                  left.width > 0, right.width > 0 else {
                return 0
            }
            let w = screen.frame.width - left.width - right.width
            return w > 40 ? round(w) : 0
        }
        return 0
    }

    /// 计算灵动岛锚点：默认顶部居中且上方保留 10pt 轻盈呼吸距（不贴死顶边），也支持菜单栏下方与自由手动拖动位置
    private func computeSafeAnchor(on screen: NSScreen, pillWidth: CGFloat, pillHeight: CGFloat) -> (centerX: CGFloat, topY: CGFloat, droppedBelow: Bool) {
        let sf = screen.frame
        let vf = screen.visibleFrame
        let key = screenKey(for: screen)

        if positionMode == .freeDrag, let saved = customPositionsByScreen[key], saved.count == 2 {
            let cx = max(sf.minX + pillWidth / 2.0 + 8, min(sf.maxX - pillWidth / 2.0 - 8, CGFloat(saved[0])))
            let ty = max(sf.minY + pillHeight + 12, min(sf.maxY - 6, CGFloat(saved[1])))
            return (round(cx), round(ty), true)
        }

        if positionMode == .belowMenuBar {
            return (round(sf.midX), round(vf.maxY - 8), true)
        }

        // 贴顶真刘海模式（notchEar）紧贴屏幕上边缘 0pt 物理融合，其余悬浮岛保留 10pt 呼吸留白
        let topGap: CGFloat = (AppPreferencesManager.shared.notchStyle == .notchEar) ? 0 : 10
        return (round(sf.midX), round(sf.maxY - topGap), false)
    }

    func compactContentSize(forScreenKey key: String) -> NSSize {
        var w = islandWidth
        if let scr = screen(forKey: key) {
            let nw = screenNotchWidth(scr)
            let dropped = anchorsByScreen[key]?.droppedBelow ?? false
            if nw > 0 && !dropped {
                w = max(w, nw + 92)
            }
        }
        let h = islandHeight
        if lastTransferring {
            w = min(Self.maxWidth + 24, max(w + 20, 224))
        } else if transientHUD != nil {
            w = min(Self.maxWidth + 16, max(w + 14, 212))
        }
        return NSSize(width: round(w), height: round(h))
    }

    var currentExtrudedPanelHeight: CGFloat {
        max(340, min(842, ceil(expandedContentHeight)))
    }

    /// 结合当前展开屏幕灵动岛下方真实可用高度，确保抽屉窗口顶边永远严格锁死在灵动岛下方 8pt、绝不顶出屏幕或向上弹出遮挡灵动岛
    func resolvedDrawerHeight(forScreenKey key: String? = nil) -> CGFloat {
        let targetKey = key ?? expandedScreenKey ?? preferredActiveScreenKey()
        guard let k = targetKey, let scr = screen(forKey: k) else {
            return currentExtrudedPanelHeight
        }
        let sf = scr.frame
        let vf = scr.visibleFrame
        let cSize = compactContentSize(forScreenKey: k)
        let pillTopY: CGFloat
        if let pillWin = panelsByScreen[k] {
            pillTopY = pillWin.frame.maxY - Self.shadowPadTop
        } else {
            let anchor = anchorsByScreen[k] ?? (centerX: sf.midX, topY: sf.maxY - 10, droppedBelow: false)
            pillTopY = anchor.topY
        }
        let drawerTopY = pillTopY - cSize.height - Self.extrudedGap
        let bottomLimit = max(sf.minY + 12, vf.minY + 6)
        let maxAvailH = max(360, floor(drawerTopY - bottomLimit))
        return min(currentExtrudedPanelHeight, maxAvailH)
    }

    func expandedContentSize(forScreenKey key: String) -> NSSize {
        let pillH = compactContentSize(forScreenKey: key).height
        return NSSize(width: 448, height: pillH + Self.extrudedGap + resolvedDrawerHeight(forScreenKey: key))
    }

    func dragTrayContentSize(forScreenKey key: String) -> NSSize {
        let w = max(420, compactContentSize(forScreenKey: key).width + 64)
        return NSSize(width: w, height: 152)
    }

    private func drawerWindowFrame(forScreenKey key: String) -> NSRect {
        let scr = screen(forKey: key) ?? NSScreen.main ?? NSScreen.screens.first
        let sf = scr?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let cSize = compactContentSize(forScreenKey: key)
        // 直接以屏幕上实际渲染的灵动岛胶囊物理像素底边为绝对基准，精确贴合卡片真实尺寸（0px 多余画布，顶边 0.00px 绝对锁死！）
        let pillTopY: CGFloat
        let centerX: CGFloat
        if let pillWin = panelsByScreen[key] {
            pillTopY = pillWin.frame.maxY - Self.shadowPadTop
            centerX = pillWin.frame.midX
        } else {
            let anchor = anchorsByScreen[key] ?? (centerX: sf.midX, topY: sf.maxY - 10, droppedBelow: false)
            pillTopY = anchor.topY
            centerX = anchor.centerX
        }
        let pillBottomY = pillTopY - cSize.height
        let drawerTopY = round(pillBottomY - Self.extrudedGap)
        let panelW: CGFloat = 448
        let panelH: CGFloat = round(resolvedDrawerHeight(forScreenKey: key))
        var x = round(centerX - panelW / 2.0)
        x = max(sf.minX + 8, min(sf.maxX - panelW - 8, x))
        let y = drawerTopY - panelH
        return NSRect(x: x, y: y, width: panelW, height: panelH)
    }

    private func repositionDrawerPanel(forScreenKey key: String) {
        guard let dp = drawerPanel else { return }
        let frame = drawerWindowFrame(forScreenKey: key)
        dp.setFrame(frame, display: true)
    }

    private func teardownDrawerPanel() {
        if let dp = drawerPanel {
            dp.orderOut(nil)
            dp.contentViewController = nil
            dp.contentView = nil
        }
        drawerPanel = nil
    }

    /// 空闲内存回收时彻底销毁闲置的抽屉面板释放 SwiftUI 视图树；常规收起仅 orderOut 保持二次秒开 120fps 丝滑无卡顿
    func reclaimIdleDrawerPanel() {
        guard !isExpanded && !isExpandedMounted else { return }
        teardownDrawerPanel()
    }

    private func windowFrame(forContentSize contentSize: NSSize, on screen: NSScreen, anchorCenterX: CGFloat, anchorTopY: CGFloat) -> NSRect {
        let sf = screen.frame
        let winW = contentSize.width + Self.shadowPadX * 2
        let winH = contentSize.height + Self.shadowPadTop + Self.shadowPadBottom
        var x = round(anchorCenterX - winW / 2.0)
        x = max(sf.minX + 4, min(sf.maxX - winW - 4, x))
        let y = round(anchorTopY - contentSize.height - Self.shadowPadBottom)
        return NSRect(x: x, y: y, width: winW, height: winH)
    }

    // MARK: - Multi-Screen Panel Lifecycle（所有外接屏 + 内置屏自动同步挂载/拔出清理）
    func syncScreensAndPanels(animated: Bool) {
        guard presentationMode == .notch, let factory = rootViewFactory else { return }
        let liveScreens = NSScreen.screens
        let liveKeys = Set(liveScreens.map { screenKey(for: $0) })

        for (oldKey, oldPanel) in panelsByScreen where !liveKeys.contains(oldKey) {
            oldPanel.orderOut(nil)
            oldPanel.contentViewController = nil
            panelsByScreen.removeValue(forKey: oldKey)
            anchorsByScreen.removeValue(forKey: oldKey)
            hiddenFullscreenScreens.remove(oldKey)
            if expandedScreenKey == oldKey {
                collapse(animated: false)
            }
        }

        for scr in liveScreens {
            let key = screenKey(for: scr)
            let cSize = compactContentSize(forScreenKey: key)
            let anchor = computeSafeAnchor(on: scr, pillWidth: cSize.width, pillHeight: cSize.height)
            anchorsByScreen[key] = anchor

            if let existing = panelsByScreen[key] {
                let targetSize = (key == dragTrayScreenKey && isDragTrayOpen) ? dragTrayContentSize(forScreenKey: key) : cSize
                let f = windowFrame(forContentSize: targetSize, on: scr, anchorCenterX: anchor.centerX, anchorTopY: anchor.topY)
                existing.contentViewController?.preferredContentSize = f.size
                existing.setFrame(f, display: true)
                if !hiddenFullscreenScreens.contains(key) {
                    existing.orderFrontRegardless()
                }
                if key == expandedScreenKey && (isExpanded || isExpandedMounted) {
                    repositionDrawerPanel(forScreenKey: key)
                }
                continue
            }

            let frame = windowFrame(forContentSize: cSize, on: scr, anchorCenterX: anchor.centerX, anchorTopY: anchor.topY)
            let p = DynamicNotchPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            p.isFloatingPanel = true
            p.hidesOnDeactivate = false
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = false
            // 胶囊永远位于抽屉面板之上（+4 > +3），展开/高度变化时胶囊绝不动弹
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 4)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            p.ignoresMouseEvents = false
            p.isMovable = false

            let hc = NSHostingController(rootView: factory(key))
            hc.preferredContentSize = frame.size
            if #available(macOS 13.0, *) {
                hc.sizingOptions = []
            }
            p.contentViewController = hc
            p.setFrame(frame, display: true)
            p.orderFrontRegardless()
            panelsByScreen[key] = p
        }
    }

    private func teardownAllPanels() {
        collapseShrinkWork?.cancel()
        collapseShrinkWork = nil
        hoverExpandWork?.cancel()
        hoverExpandWork = nil
        removeMonitors()
        teardownDrawerPanel()
        for (_, p) in panelsByScreen {
            p.orderOut(nil)
            p.contentViewController = nil
        }
        panelsByScreen.removeAll()
        anchorsByScreen.removeAll()
        hiddenFullscreenScreens.removeAll()
    }

    func repositionAllPanels(animated: Bool) {
        updateAllCompactFrames(animated: animated)
        if let ek = expandedScreenKey, (isExpanded || isExpandedMounted) {
            repositionDrawerPanel(forScreenKey: ek)
        }
    }

    private func updateAllCompactFrames(animated: Bool) {
        guard presentationMode == .notch else { return }
        for scr in NSScreen.screens {
            let key = screenKey(for: scr)
            if isDragTrayOpen && dragTrayScreenKey == key { continue }
            guard let p = panelsByScreen[key] else { continue }
            let cSize = compactContentSize(forScreenKey: key)
            let anchor = computeSafeAnchor(on: scr, pillWidth: cSize.width, pillHeight: cSize.height)
            anchorsByScreen[key] = anchor
            let frame = windowFrame(forContentSize: cSize, on: scr, anchorCenterX: anchor.centerX, anchorTopY: anchor.topY)
            if abs(p.frame.origin.x - frame.origin.x) < 0.8 &&
               abs(p.frame.origin.y - frame.origin.y) < 0.8 &&
               abs(p.frame.width - frame.width) < 0.8 &&
               abs(p.frame.height - frame.height) < 0.8 {
                continue
            }
            p.contentViewController?.preferredContentSize = frame.size
            if animated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.22
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    p.animator().setFrame(frame, display: true)
                }
            } else {
                p.setFrame(frame, display: true)
            }
        }
    }

    func syncSize(isMusicPlaying: Bool, isTransferring: Bool, animated: Bool = true) {
        lastMusicPlaying = isMusicPlaying
        lastTransferring = isTransferring
        guard presentationMode == .notch else { return }
        updateAllCompactFrames(animated: animated)
    }

    // MARK: - 丝滑「常驻灵动岛 + 下方吐出 / 吸回」多屏展开与收回动画
    func toggleExpand(onScreenKey key: String? = nil) {
        let targetKey = key ?? expandedScreenKey ?? preferredActiveScreenKey()
        guard let tk = targetKey else { return }
        if isExpanded && expandedScreenKey == tk {
            collapse(animated: true)
        } else {
            expand(onScreenKey: tk)
        }
    }

    func expand(onScreenKey key: String? = nil) {
        guard presentationMode == .notch, let dFactory = drawerViewFactory else { return }
        guard let targetKey = key ?? preferredActiveScreenKey(),
              panelsByScreen[targetKey] != nil else { return }

        if let prevKey = expandedScreenKey, prevKey != targetKey, (isExpanded || isExpandedMounted) {
            collapse(animated: false)
        }

        collapseShrinkWork?.cancel()
        collapseShrinkWork = nil
        dismissSizeAdjustPanel()
        hoverExpandWork?.cancel()
        guard !(isExpanded && expandedScreenKey == targetKey) else { return }

        // 轻量触觉按压微回弹，点击灵动岛即刻有物理反馈（0px 位置偏移）
        withAnimation(.easeOut(duration: 0.08)) { self.pillTapPulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { [weak self] in
            withAnimation(.spring(response: 0.24, dampingFraction: 0.72)) {
                self?.pillTapPulse = false
            }
        }

        self.isDragTrayOpen = false
        self.dragTrayScreenKey = nil
        self.expandedScreenKey = targetKey
        self.isExpandedMounted = true

        // 创建或复用已预热的独立下方抽屉面板（先写好 expandedScreenKey 与 isExpandedMounted，确保首次挂载测量高度时立即同步窗口尺寸，绝不裁切上下圆角！）
        let frame = drawerWindowFrame(forScreenKey: targetKey)
        let wasWarm = (drawerPanel != nil)
        if let existing = drawerPanel {
            existing.ignoresMouseEvents = false
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            existing.setFrame(frame, display: true)
            existing.invalidateShadow()
            CATransaction.commit()
            existing.allowKeyFocus = true
            NSApp.activate(ignoringOtherApps: true)
            existing.makeKeyAndOrderFront(nil)
        } else {
            let dp = DynamicNotchPanel(
                contentRect: frame,
                styleMask: [.borderless, .nonactivatingPanel],
                backing: .buffered,
                defer: false
            )
            dp.isFloatingPanel = true
            dp.hidesOnDeactivate = false
            dp.isOpaque = false
            dp.backgroundColor = .clear
            dp.hasShadow = true
            dp.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
            dp.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            dp.allowKeyFocus = true
            dp.isMovable = false

            let hc = NSHostingController(rootView: dFactory())
            if #available(macOS 13.0, *) {
                hc.sizingOptions = []
            }
            hc.view.wantsLayer = true
            hc.view.layer?.backgroundColor = NSColor.clear.cgColor
            hc.view.autoresizingMask = [.width, .height]
            hc.view.frame = NSRect(origin: .zero, size: frame.size)
            dp.contentViewController = hc
            dp.setFrame(frame, display: true)
            dp.invalidateShadow()
            drawerPanel = dp
            NSApp.activate(ignoringOtherApps: true)
            dp.makeKeyAndOrderFront(nil)
        }

        // 等 CoreAnimation 与首帧高度测量完成后，再次对齐最终窗口高度再开启展开弹簧，彻底消除首次展开裁切与跳闪
        let startDelay: TimeInterval = wasWarm ? 0.010 : 0.025
        DispatchQueue.main.asyncAfter(deadline: .now() + startDelay) { [weak self] in
            guard let self = self, self.isExpandedMounted, let dp = self.drawerPanel else { return }
            let syncedFrame = self.drawerWindowFrame(forScreenKey: targetKey)
            if abs(dp.frame.height - syncedFrame.height) > 0.5 || abs(dp.frame.maxY - syncedFrame.maxY) > 0.5 {
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                dp.setFrame(syncedFrame, display: true)
                dp.invalidateShadow()
                CATransaction.commit()
            }
            withAnimation(.spring(response: 0.40, dampingFraction: 0.80, blendDuration: 0.05)) {
                self.isExpanded = true
            }
        }
        onExpandStateChanged?(true)
        installOutsideMonitors()
    }

    func collapse(animated: Bool = true) {
        hoverExpandWork?.cancel()
        collapseShrinkWork?.cancel()
        collapseShrinkWork = nil
        guard isExpanded || isExpandedMounted || isDragTrayOpen || (drawerPanel?.isVisible == true) else { return }
        isDropOverVault = false
        isDropOverLAN = false
        isDropOverTrayBackdrop = false
        dropOverPeerID = nil
        dragExitWork?.cancel()
        dragExitWork = nil
        drawerPanel?.allowKeyFocus = false
        drawerPanel?.ignoresMouseEvents = true
        removeMonitors()

        if animated {
            withAnimation(.spring(response: 0.30, dampingFraction: 0.88, blendDuration: 0.04)) {
                self.isExpanded = false
                self.isDragTrayOpen = false
            }
            onExpandStateChanged?(false)
            let work = DispatchWorkItem { [weak self] in
                guard let self = self, !self.isExpanded else { return }
                self.isExpandedMounted = false
                self.expandedScreenKey = nil
                self.dragTrayScreenKey = nil
                // 常规收起仅隐藏窗口保留热视图树（二次点击 0ms 瞬滑），20 秒空闲回收时再彻底销毁释放内存
                self.drawerPanel?.orderOut(nil)
            }
            collapseShrinkWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.34, execute: work)
        } else {
            isExpanded = false
            isExpandedMounted = false
            expandedScreenKey = nil
            isDragTrayOpen = false
            dragTrayScreenKey = nil
            onExpandStateChanged?(false)
            drawerPanel?.orderOut(nil)
        }
    }

    /// 高度变化时严禁修改 preferredContentSize（避免 AppKit 以底边为锚点反向向上推窗！），在同一事务中绝对锁死顶边同步伸缩底边；阴影刷新延后防抖不阻塞点击首帧
    func updateExpandedHeight(_ h: CGFloat) {
        let clamped = max(340, min(842, ceil(h)))
        guard abs(expandedContentHeight - clamped) > 0.8 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        expandedContentHeight = clamped
        if let key = expandedScreenKey, let dp = drawerPanel, (isExpanded || isExpandedMounted) {
            let nextFrame = drawerWindowFrame(forScreenKey: key)
            if abs(dp.frame.height - nextFrame.height) > 0.5 || abs(dp.frame.origin.y - nextFrame.origin.y) > 0.5 {
                dp.setFrame(nextFrame, display: true)
                shadowInvalidateWork?.cancel()
                let work = DispatchWorkItem { [weak dp] in
                    dp?.invalidateShadow()
                }
                shadowInvalidateWork = work
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: work)
            }
        }
        CATransaction.commit()
    }

    func handleHoverChange(_ hovering: Bool, onScreenKey key: String) {
        hoverTargetScreenKey = hovering ? key : nil
        hoverExpandWork?.cancel()
        hoverExpandWork = nil
        guard hoverToExpand, !isExpanded, !isDragTrayOpen else { return }
        if hovering {
            let work = DispatchWorkItem { [weak self] in
                guard let self = self, self.hoverTargetScreenKey == key, !self.isExpanded else { return }
                self.expand(onScreenKey: key)
            }
            hoverExpandWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: work)
        }
    }

    func closeDragTrayImmediately(isMusicPlaying: Bool, isTransferring: Bool) {
        dragExitWork?.cancel()
        dragExitWork = nil
        dragWatchdogTimer?.invalidate()
        dragWatchdogTimer = nil
        isDropOverVault = false
        isDropOverLAN = false
        isDropOverTrayBackdrop = false
        dropOverPeerID = nil
        if isDragTrayOpen {
            withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
                isDragTrayOpen = false
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.26) { [weak self] in
                guard let self = self, !self.isDragTrayOpen else { return }
                self.dragTrayScreenKey = nil
                self.syncSize(isMusicPlaying: isMusicPlaying, isTransferring: isTransferring, animated: true)
            }
        } else {
            syncSize(isMusicPlaying: isMusicPlaying, isTransferring: isTransferring, animated: true)
        }
    }

    func setDragHovering(_ active: Bool, onScreenKey key: String) {
        guard presentationMode == .notch, !isExpanded,
              let p = panelsByScreen[key], let scr = screen(forKey: key) else { return }
        if active {
            dragExitWork?.cancel()
            dragExitWork = nil
            guard !isDragTrayOpen else { return }
            collapseShrinkWork?.cancel()
            let cSize = compactContentSize(forScreenKey: key)
            let anchor = anchorsByScreen[key] ?? computeSafeAnchor(on: scr, pillWidth: cSize.width, pillHeight: cSize.height)
            let dSize = dragTrayContentSize(forScreenKey: key)
            let dFrame = windowFrame(forContentSize: dSize, on: scr, anchorCenterX: anchor.centerX, anchorTopY: anchor.topY)
            p.contentViewController?.preferredContentSize = dFrame.size
            p.setFrame(dFrame, display: false)
            dragTrayScreenKey = key
            withAnimation(.spring(response: 0.30, dampingFraction: 0.82)) {
                isDragTrayOpen = true
            }
            // 安全看门狗：仅在拖拽托盘展开期间运行，若用户在任意位置松手取消拖拽则自动收回，绝不卡住
            dragWatchdogTimer?.invalidate()
            dragWatchdogTimer = Timer.scheduledTimer(withTimeInterval: 0.30, repeats: true) { [weak self] _ in
                guard let self = self else { return }
                if !self.isDragTrayOpen {
                    self.dragWatchdogTimer?.invalidate()
                    self.dragWatchdogTimer = nil
                    return
                }
                if NSEvent.pressedMouseButtons == 0 {
                    self.closeDragTrayImmediately(isMusicPlaying: self.lastMusicPlaying, isTransferring: self.lastTransferring)
                }
            }
        } else if isDragTrayOpen && dragTrayScreenKey == key {
            dragExitWork?.cancel()
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                let stillOverAny = self.isDropOverVault || self.isDropOverLAN || self.isDropOverTrayBackdrop || (self.dropOverPeerID != nil)
                if !stillOverAny && self.isDragTrayOpen && !self.isExpanded {
                    self.dragWatchdogTimer?.invalidate()
                    self.dragWatchdogTimer = nil
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                        self.isDragTrayOpen = false
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { [weak self] in
                        guard let self = self, !self.isDragTrayOpen else { return }
                        self.dragTrayScreenKey = nil
                        self.updateAllCompactFrames(animated: false)
                    }
                }
            }
            dragExitWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.24, execute: work)
        }
    }

    func showTransientHUD(icon: String, title: String, detail: String = "", progress: Double? = nil, tintHex: String = "#40E685", duration: TimeInterval = 2.0) {
        guard presentationMode == .notch else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.hudDismissWork?.cancel()
            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                self.transientHUD = NotchTransientHUD(icon: icon, title: title, detail: detail, progress: progress, tintHex: tintHex)
            }
            self.updateAllCompactFrames(animated: true)
            let work = DispatchWorkItem { [weak self] in
                guard let self = self else { return }
                withAnimation(.spring(response: 0.28, dampingFraction: 0.86)) {
                    self.transientHUD = nil
                }
                self.updateAllCompactFrames(animated: true)
            }
            self.hudDismissWork = work
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
        }
    }

    // MARK: - Live Settings & Size Adjuster Floating Panel
    func openSizeAdjustPanel(nearScreenKey key: String? = nil) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if self.presentationMode != .notch {
                self.setPresentationMode(.notch)
            }
            self.collapse(animated: true)
            self.sizeAdjustAnchorScreenKey = key ?? self.preferredActiveScreenKey()

            if let existing = self.sizeAdjustPanel {
                self.repositionSizeAdjustPanel()
                NSApp.activate(ignoringOtherApps: true)
                existing.makeKeyAndOrderFront(nil)
                return
            }
            guard let factory = self.sizeAdjustViewFactory else { return }

            let w: CGFloat = 344
            let h: CGFloat = 456
            let frame = self.sizeAdjustFrame(width: w, height: h)
            let p = NSPanel(
                contentRect: frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            p.isFloatingPanel = true
            p.hidesOnDeactivate = false
            p.isOpaque = false
            p.backgroundColor = .clear
            p.hasShadow = true
            p.isMovableByWindowBackground = true
            p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 4)
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

            let hc = NSHostingController(rootView: factory())
            hc.preferredContentSize = NSSize(width: w, height: h)
            p.contentViewController = hc
            p.setFrame(frame, display: true)
            self.sizeAdjustPanel = p
            NSApp.activate(ignoringOtherApps: true)
            p.makeKeyAndOrderFront(nil)
        }
    }

    func dismissSizeAdjustPanel() {
        sizeAdjustPanel?.orderOut(nil)
        sizeAdjustPanel?.contentViewController = nil
        sizeAdjustPanel = nil
    }

    private func sizeAdjustFrame(width: CGFloat, height: CGFloat) -> NSRect {
        let key = sizeAdjustAnchorScreenKey ?? preferredActiveScreenKey() ?? ""
        let scr = screen(forKey: key) ?? NSScreen.main ?? NSScreen.screens.first
        let sf = scr?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let anchor = anchorsByScreen[key] ?? (centerX: sf.midX, topY: sf.maxY - 6, droppedBelow: false)
        var x = round(anchor.centerX - width / 2.0)
        x = max(sf.minX + 12, min(sf.maxX - width - 12, x))
        let y = max(sf.minY + 24, round(anchor.topY - islandHeight - 16 - height))
        return NSRect(x: x, y: y, width: width, height: height)
    }

    private func repositionSizeAdjustPanel() {
        guard let p = sizeAdjustPanel else { return }
        p.setFrame(sizeAdjustFrame(width: p.frame.width, height: p.frame.height), display: true)
    }

    // MARK: - Outside Click & Escape Auto-Collapse
    private func isPointInsideNotchOrDrawer(_ pt: NSPoint) -> Bool {
        for (_, pillPanel) in panelsByScreen {
            if pillPanel.frame.contains(pt) { return true }
        }
        if let sp = sizeAdjustPanel, sp.isVisible, sp.frame.contains(pt) {
            return true
        }
        if let dp = drawerPanel {
            let visibleTopY = dp.frame.maxY - Self.shadowPadTop
            let visibleBottomY = visibleTopY - currentExtrudedPanelHeight
            let visibleRect = NSRect(
                x: dp.frame.minX + Self.shadowPadX,
                y: visibleBottomY,
                width: dp.frame.width - Self.shadowPadX * 2,
                height: currentExtrudedPanelHeight
            )
            if visibleRect.contains(pt) { return true }
        }
        return false
    }

    private func installOutsideMonitors() {
        removeMonitors()
        outsideClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            guard let self = self, self.isExpanded else { return }
            if self.isPinnedProvider?() == true { return }
            if !self.isPointInsideNotchOrDrawer(NSEvent.mouseLocation) {
                self.collapse(animated: true)
            }
        }
        // 本地事件监听：点击透明画布下方空白区或桌面小组件等自身窗口外区域也能 100% 立即丝滑收回（已钉住时不自动收起）
        outsideLocalClickMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] evt in
            guard let self = self, self.isExpanded else { return evt }
            if self.isPinnedProvider?() == true { return evt }
            if !self.isPointInsideNotchOrDrawer(NSEvent.mouseLocation) {
                self.collapse(animated: true)
            }
            return evt
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] evt in
            if evt.keyCode == 53, let self = self, self.isExpanded {
                self.collapse(animated: true)
                return nil
            }
            return evt
        }
    }

    private func removeMonitors() {
        if let m = outsideClickMonitor { NSEvent.removeMonitor(m); outsideClickMonitor = nil }
        if let lm = outsideLocalClickMonitor { NSEvent.removeMonitor(lm); outsideLocalClickMonitor = nil }
        if let k = keyMonitor { NSEvent.removeMonitor(k); keyMonitor = nil }
    }

    // MARK: - Per-Screen Auto-Dodge Menu Bar & Full-Screen Auto-Hide（0 子进程超轻量监测）
    private func startMenuDodgeAndFullscreenMonitor() {
        stopMenuDodgeAndFullscreenMonitor()
        menuDodgeTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            self?.tickFullscreenAndMenuDodge()
        }
        menuDodgeTimer?.tolerance = 0.5
    }

    private func stopMenuDodgeAndFullscreenMonitor() {
        menuDodgeTimer?.invalidate()
        menuDodgeTimer = nil
    }

    private func tickFullscreenAndMenuDodge() {
        guard presentationMode == .notch else { return }
        let autoHideFS = AppPreferencesManager.shared.autoHideNotchInFullScreen
        for scr in NSScreen.screens {
            let key = screenKey(for: scr)
            guard let p = panelsByScreen[key] else { continue }
            if (isExpanded || isExpandedMounted) && expandedScreenKey == key { continue }
            if isDragTrayOpen && dragTrayScreenKey == key { continue }

            let menuBarVisibleSpace = scr.frame.maxY - scr.visibleFrame.maxY
            // 未开启「显示器具有单独的空间」时，副屏本来就没有系统菜单栏（menuBarVisibleSpace 恒为 0），不可误判为全屏
            let screenShouldHaveMenuBar = (scr == NSScreen.screens.first) || NSScreen.screensHaveSeparateSpaces
            // 全屏自动隐藏同时覆盖刘海屏与非刘海屏（看全屏视频/PPT/游戏时绝不遮挡画面）
            let inFullscreen = autoHideFS && screenShouldHaveMenuBar && (menuBarVisibleSpace < 2.0)
            let wasHidden = hiddenFullscreenScreens.contains(key)
            if inFullscreen != wasHidden {
                if inFullscreen {
                    hiddenFullscreenScreens.insert(key)
                    p.orderOut(nil)
                } else {
                    hiddenFullscreenScreens.remove(key)
                    p.orderFrontRegardless()
                }
            }
        }
        if positionMode != .freeDrag && sizeAdjustPanel == nil {
            updateAllCompactFrames(animated: true)
        }
    }

    deinit {
        if let obs = screenObserver { NotificationCenter.default.removeObserver(obs) }
        if let obs = appActivateObserver { NotificationCenter.default.removeObserver(obs) }
        dismissSizeAdjustPanel()
        teardownAllPanels()
        stopMenuDodgeAndFullscreenMonitor()
    }
}
