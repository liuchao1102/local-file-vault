import SwiftUI
import AppKit

// MARK: - 4 套高审美现代苹果 / 光纹琉璃 / Vision / Linear 风格主界面样式
enum AppUITheme: String, CaseIterable, Identifiable {
    case liquidGlass   = "liquidGlass"
    case opticPebble   = "opticPebble"
    case softClay      = "softClay"
    case editorialCard = "editorialCard"

    var id: String { rawValue }

    static func decode(raw: String?) -> AppUITheme {
        guard let raw else { return .liquidGlass }
        if raw == "appleFrost" || raw == "carbonBento" { return .opticPebble }
        return AppUITheme(rawValue: raw) ?? .liquidGlass
    }

    var title: String {
        switch self {
        case .liquidGlass:   return "纯液态玻璃"
        case .opticPebble:   return "光纹琉璃"
        case .softClay:      return "柔光雕塑"
        case .editorialCard: return "极简卡片流"
        }
    }

    var subtitle: String {
        switch self {
        case .liquidGlass:   return "macOS 原生光学折射液态玻璃 · 液滴形变导航 · 澄澈通透"
        case .opticPebble:   return "28pt 冰蓝棱纹主焦 · 清透雾面玻璃与瓷白胶囊"
        case .softClay:      return "22pt 温润立体微浮雕 · 柔和双层光影雕塑质感"
        case .editorialCard: return "12pt Linear/Arc 锐利秩序 · 细高光线与精致排版"
        }
    }

    var cardCornerRadius: CGFloat {
        switch self {
        case .liquidGlass:   return 24
        case .opticPebble:   return 26
        case .softClay:      return 22
        case .editorialCard: return 12
        }
    }

    var buttonCornerRadius: CGFloat {
        switch self {
        case .liquidGlass:   return 999
        case .opticPebble:   return 999
        case .softClay:      return 14
        case .editorialCard: return 8
        }
    }

    var prefersMonospacedFont: Bool { false }

    /// 主题特征强调色（liquidGlass 返回 nil 表示自动随音乐封面动态取色）
    var fixedAccent: Color? {
        switch self {
        case .liquidGlass:   return nil
        case .opticPebble:   return Color(red: 0.42, green: 0.68, blue: 0.99)   // 冰蓝光学微光
        case .softClay:      return Color(red: 0.44, green: 0.46, blue: 0.98)   // Vision 柔光靛紫
        case .editorialCard: return Color(red: 0.36, green: 0.54, blue: 0.96)   // Linear 沉稳钴蓝
        }
    }

    func backdropTint(isDark: Bool, opacityFactor: Double = 1.0) -> Color {
        let f = max(0.35, min(1.0, opacityFactor))
        switch self {
        case .liquidGlass:
            // 原生 NSGlassEffectView(.clear) 负责边缘光学折射，深色烟熏压暗、浅色冰雾银珠底，纯白壁纸下层次依然清晰
            return isDark
                ? Color(red: 0.045, green: 0.055, blue: 0.082).opacity(0.22 * f)
                : Color(red: 0.895, green: 0.922, blue: 0.960).opacity(0.42 * f)
        case .opticPebble:
            return isDark
                ? Color(red: 0.068, green: 0.092, blue: 0.132).opacity(0.68 * f)
                : Color(red: 0.925, green: 0.945, blue: 0.978).opacity(0.76 * f)
        case .softClay:
            return isDark
                ? Color(red: 0.135, green: 0.132, blue: 0.152).opacity(0.84 * f)
                : Color(red: 0.928, green: 0.932, blue: 0.952).opacity(0.88 * f)
        case .editorialCard:
            return isDark
                ? Color(red: 0.088, green: 0.092, blue: 0.106).opacity(0.88 * f)
                : Color(red: 0.956, green: 0.960, blue: 0.970).opacity(0.92 * f)
        }
    }

    func primaryCtaGradient(isDark: Bool) -> LinearGradient {
        switch self {
        case .liquidGlass:
            return isDark
                ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.21), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)
        case .opticPebble:
            return isDark
                ? LinearGradient(colors: [Color.white, Color(red: 0.95, green: 0.97, blue: 1.0)], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(red: 0.08, green: 0.14, blue: 0.24), Color(red: 0.05, green: 0.09, blue: 0.16)], startPoint: .top, endPoint: .bottom)
        case .softClay:
            return isDark
                ? LinearGradient(colors: [Color(red: 0.96, green: 0.96, blue: 0.99), Color(red: 0.85, green: 0.86, blue: 0.93)], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(red: 0.36, green: 0.39, blue: 0.92), Color(red: 0.28, green: 0.31, blue: 0.84)], startPoint: .top, endPoint: .bottom)
        case .editorialCard:
            return isDark
                ? LinearGradient(colors: [Color(red: 0.94, green: 0.95, blue: 0.98), Color(red: 0.86, green: 0.88, blue: 0.93)], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(red: 0.12, green: 0.13, blue: 0.16), Color(red: 0.06, green: 0.07, blue: 0.09)], startPoint: .top, endPoint: .bottom)
        }
    }

    func primaryCtaForeground(isDark: Bool) -> Color {
        switch self {
        case .liquidGlass:   return isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white
        case .opticPebble:   return isDark ? Color(red: 0.075, green: 0.135, blue: 0.22) : .white
        case .softClay:      return isDark ? Color(red: 0.09, green: 0.10, blue: 0.16) : .white
        case .editorialCard: return isDark ? Color(red: 0.06, green: 0.07, blue: 0.09) : .white
        }
    }
}

// MARK: - 4 套高审美桌面小组件结构样式
enum DesktopWidgetStyle: String, CaseIterable, Identifiable {
    case liquidGlass   = "liquidGlass"
    case opticPebble   = "opticPebble"
    case softClay      = "softClay"
    case editorialCard = "editorialCard"

    var id: String { rawValue }

    static func decode(raw: String?) -> DesktopWidgetStyle {
        guard let raw else { return .liquidGlass }
        if raw == "appleFrost" || raw == "carbonBento" { return .opticPebble }
        return DesktopWidgetStyle(rawValue: raw) ?? .liquidGlass
    }

    var title: String {
        switch self {
        case .liquidGlass:   return "纯液态玻璃"
        case .opticPebble:   return "光纹琉璃"
        case .softClay:      return "柔光雕塑卡"
        case .editorialCard: return "精致卡片流"
        }
    }

    var subtitle: String {
        switch self {
        case .liquidGlass:   return "macOS 27 原生控制中心同源液态玻璃 · 26pt 连续圆角与真实边缘折射"
        case .opticPebble:   return "26pt 冰蓝棱纹焦点 · 清透雾面玻璃与瓷白按钮"
        case .softClay:      return "22pt 双层微浮雕光影 · 温润立体质感"
        case .editorialCard: return "12pt 干练现代卡片 · 细高光线与清晰秩序"
        }
    }

    var cornerRadius: CGFloat {
        switch self {
        case .liquidGlass:   return 26
        case .opticPebble:   return 26
        case .softClay:      return 22
        case .editorialCard: return 12
        }
    }
}

// MARK: - 4 套高审美灵动岛形态样式
enum NotchIslandStyle: String, CaseIterable, Identifiable {
    case applePill   = "applePill"
    case notchEar    = "notchEar"
    case frostedBar  = "frostedBar"
    case minimalSilk = "minimalSilk"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .applePill:   return "经典苹果药丸"
        case .notchEar:    return "贴顶真刘海"
        case .frostedBar:  return "冰晶玻璃浮条"
        case .minimalSilk: return "丝绒圆角浮岛"
        }
    }

    var subtitle: String {
        switch self {
        case .applePill:   return "全圆弧曜石胶囊 · 顶部微光经典形态"
        case .notchEar:    return "顶部 0pt 平直融合 · 物理刘海耳翼"
        case .frostedBar:  return "12pt 半透明冰晶玻璃 · 浅色壁纸绝配"
        case .minimalSilk: return "14pt 哑光丝绒圆角卡片 · 底部微光细线"
        }
    }
}

// MARK: - 4 套灵动岛内部小模块（电量 / CPU / 内存 / 网速 / AI / 蓝牙）复刻表盘图形样式
enum NotchMetricStyle: String, CaseIterable, Identifiable {
    case dotKnobArc    = "dotKnobArc"
    case sparkleArc    = "sparkleArc"
    case neonSweepRing = "neonSweepRing"
    case radialTicks   = "radialTicks"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .dotKnobArc:    return "圆点弧环"
        case .sparkleArc:    return "星芒弧环"
        case .neonSweepRing: return "流光进度环"
        case .radialTicks:   return "放射刻度盘"
        }
    }
}

/// 贴顶物理刘海轮廓（顶部平直，底部平滑大圆角下垂）
struct TopAttachedNotchShape: Shape {
    var bottomRadius: CGFloat = 15

    func path(in rect: CGRect) -> Path {
        let r = min(bottomRadius, rect.height * 0.65, rect.width * 0.25)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - r))
        p.addQuadCurve(to: CGPoint(x: rect.maxX - r, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        p.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - r), control: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

struct NotchDynamicClipShape: Shape {
    let useTopAttachedNotch: Bool
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        if useTopAttachedNotch {
            return TopAttachedNotchShape(bottomRadius: 15).path(in: rect)
        }
        return RoundedRectangle(cornerRadius: cornerRadius, style: .continuous).path(in: rect)
    }
}

// MARK: - 全局偏好设置中心（自动持久化，零额外后台进程，所有界面实时响应式生效）
final class AppPreferencesManager: ObservableObject {
    static let shared = AppPreferencesManager()

    // 1. 三套独立可自由组合的高审美风格
    @Published var isDarkAppearance: Bool = true
    @Published var uiTheme: AppUITheme {
        didSet { UserDefaults.standard.set(uiTheme.rawValue, forKey: "VBPrefUIThemeV3") }
    }
    @Published var widgetStyle: DesktopWidgetStyle {
        didSet { UserDefaults.standard.set(widgetStyle.rawValue, forKey: "VBPrefWidgetStyleV3") }
    }
    @Published var notchStyle: NotchIslandStyle {
        didSet { UserDefaults.standard.set(notchStyle.rawValue, forKey: "VBPrefNotchStyleV3") }
    }

    // 2. 全局透明度控制（支持实时滑动预览，范围 55%~100%）
    @Published var panelOpacity: Double {
        didSet {
            let v = max(0.55, min(1.0, panelOpacity))
            if abs(v - panelOpacity) > 0.001 { panelOpacity = v; return }
            UserDefaults.standard.set(v, forKey: "VBPrefPanelOpacity")
        }
    }
    @Published var widgetOpacity: Double {
        didSet {
            let v = max(0.55, min(1.0, widgetOpacity))
            if abs(v - widgetOpacity) > 0.001 { widgetOpacity = v; return }
            UserDefaults.standard.set(v, forKey: "VBPrefWidgetOpacity")
            onWidgetOpacityChanged?(v)
        }
    }
    @Published var notchOpacity: Double {
        didSet {
            let v = max(0.65, min(1.0, notchOpacity))
            if abs(v - notchOpacity) > 0.001 { notchOpacity = v; return }
            UserDefaults.standard.set(v, forKey: "VBPrefNotchOpacity")
        }
    }
    var onWidgetOpacityChanged: ((Double) -> Void)?

    // 3. 总览页各功能模块显示开关
    @Published var showOverviewMusic: Bool {
        didSet { UserDefaults.standard.set(showOverviewMusic, forKey: "VBPrefShowOvMusic") }
    }
    @Published var showOverviewTelemetry: Bool {
        didSet { UserDefaults.standard.set(showOverviewTelemetry, forKey: "VBPrefShowOvTelemetry") }
    }
    @Published var showOverviewScreenTools: Bool {
        didSet { UserDefaults.standard.set(showOverviewScreenTools, forKey: "VBPrefShowOvScreenTools") }
    }
    @Published var showOverviewControlCenter: Bool {
        didSet { UserDefaults.standard.set(showOverviewControlCenter, forKey: "VBPrefShowOvControlCenter") }
    }
    @Published var showOverviewWellness: Bool {
        didSet { UserDefaults.standard.set(showOverviewWellness, forKey: "VBPrefShowOvWellness") }
    }

    // 4. 顶部导航标签页显示开关（总览恒定保留）
    @Published var showTabApps: Bool {
        didSet { UserDefaults.standard.set(showTabApps, forKey: "VBPrefShowTabApps") }
    }
    @Published var showTabCleaner: Bool {
        didSet { UserDefaults.standard.set(showTabCleaner, forKey: "VBPrefShowTabCleaner") }
    }
    @Published var showTabClipboard: Bool {
        didSet { UserDefaults.standard.set(showTabClipboard, forKey: "VBPrefShowTabClipboard") }
    }
    @Published var showTabVault: Bool {
        didSet { UserDefaults.standard.set(showTabVault, forKey: "VBPrefShowTabVault") }
    }
    @Published var showTabProcesses: Bool {
        didSet { UserDefaults.standard.set(showTabProcesses, forKey: "VBPrefShowTabProcesses") }
    }
    @Published var showTabTools: Bool {
        didSet { UserDefaults.standard.set(showTabTools, forKey: "VBPrefShowTabTools") }
    }

    // 5. 灵动岛各小模块独立图形样式
    @Published var notchBatteryStyle: NotchMetricStyle {
        didSet { UserDefaults.standard.set(notchBatteryStyle.rawValue, forKey: "VBPrefNotchBatStyle") }
    }
    @Published var notchCpuStyle: NotchMetricStyle {
        didSet { UserDefaults.standard.set(notchCpuStyle.rawValue, forKey: "VBPrefNotchCpuStyle") }
    }
    @Published var notchMemStyle: NotchMetricStyle {
        didSet { UserDefaults.standard.set(notchMemStyle.rawValue, forKey: "VBPrefNotchMemStyle") }
    }
    @Published var notchNetStyle: NotchMetricStyle {
        didSet { UserDefaults.standard.set(notchNetStyle.rawValue, forKey: "VBPrefNotchNetStyle") }
    }
    @Published var notchAiStyle: NotchMetricStyle {
        didSet { UserDefaults.standard.set(notchAiStyle.rawValue, forKey: "VBPrefNotchAiStyle") }
    }
    @Published var notchBtStyle: NotchMetricStyle {
        didSet { UserDefaults.standard.set(notchBtStyle.rawValue, forKey: "VBPrefNotchBtStyle") }
    }

    // 6. 快捷视觉细节与公开发布模式选项
    @Published var showNotchMusicTitle: Bool {
        didSet { UserDefaults.standard.set(showNotchMusicTitle, forKey: "VBPrefShowNotchMusicTitle") }
    }
    @Published var widgetHoverControlsOnly: Bool {
        didSet { UserDefaults.standard.set(widgetHoverControlsOnly, forKey: "VBPrefWidgetHoverControlsOnly") }
    }
    @Published var autoHideNotchInFullScreen: Bool {
        didSet { UserDefaults.standard.set(autoHideNotchInFullScreen, forKey: "VBPrefAutoHideNotchFS") }
    }
    /// QA 专家模式（默认关闭：面向通用 Mac 用户显示简洁「音频/图片/视频」分类；开启后启用 4 阶段测试链路与测试样本自动归类）
    @Published var qaExpertMode: Bool {
        didSet { UserDefaults.standard.set(qaExpertMode, forKey: "VBPrefQAExpertMode") }
    }
    @Published var hasCompletedWelcomeOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedWelcomeOnboarding, forKey: "VBPrefWelcomeOnboardingV3") }
    }

    private static func loadBool(_ key: String, defaultValue: Bool) -> Bool {
        if UserDefaults.standard.object(forKey: key) == nil { return defaultValue }
        return UserDefaults.standard.bool(forKey: key)
    }

    private static func loadDouble(_ key: String, defaultValue: Double) -> Double {
        if UserDefaults.standard.object(forKey: key) == nil { return defaultValue }
        return UserDefaults.standard.double(forKey: key)
    }

    private init() {
        self.uiTheme = AppUITheme.decode(raw: UserDefaults.standard.string(forKey: "VBPrefUIThemeV3"))
        self.widgetStyle = DesktopWidgetStyle.decode(raw: UserDefaults.standard.string(forKey: "VBPrefWidgetStyleV3"))
        self.notchStyle = NotchIslandStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchStyleV3") ?? "") ?? .applePill

        self.panelOpacity = max(0.55, min(1.0, Self.loadDouble("VBPrefPanelOpacity", defaultValue: 0.94)))
        self.widgetOpacity = max(0.55, min(1.0, Self.loadDouble("VBPrefWidgetOpacity", defaultValue: 0.94)))
        self.notchOpacity = max(0.65, min(1.0, Self.loadDouble("VBPrefNotchOpacity", defaultValue: 0.98)))

        self.showOverviewMusic = Self.loadBool("VBPrefShowOvMusic", defaultValue: true)
        self.showOverviewTelemetry = Self.loadBool("VBPrefShowOvTelemetry", defaultValue: true)
        self.showOverviewScreenTools = Self.loadBool("VBPrefShowOvScreenTools", defaultValue: true)
        self.showOverviewControlCenter = Self.loadBool("VBPrefShowOvControlCenter", defaultValue: true)
        self.showOverviewWellness = Self.loadBool("VBPrefShowOvWellness", defaultValue: true)

        self.showTabApps = Self.loadBool("VBPrefShowTabApps", defaultValue: true)
        self.showTabCleaner = Self.loadBool("VBPrefShowTabCleaner", defaultValue: true)
        self.showTabClipboard = Self.loadBool("VBPrefShowTabClipboard", defaultValue: true)
        self.showTabVault = Self.loadBool("VBPrefShowTabVault", defaultValue: true)
        self.showTabProcesses = Self.loadBool("VBPrefShowTabProcesses", defaultValue: true)
        self.showTabTools = Self.loadBool("VBPrefShowTabTools", defaultValue: true)

        self.notchBatteryStyle = NotchMetricStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchBatStyle") ?? "") ?? .radialTicks
        self.notchCpuStyle = NotchMetricStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchCpuStyle") ?? "") ?? .dotKnobArc
        self.notchMemStyle = NotchMetricStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchMemStyle") ?? "") ?? .neonSweepRing
        self.notchNetStyle = NotchMetricStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchNetStyle") ?? "") ?? .neonSweepRing
        self.notchAiStyle = NotchMetricStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchAiStyle") ?? "") ?? .sparkleArc
        self.notchBtStyle = NotchMetricStyle(rawValue: UserDefaults.standard.string(forKey: "VBPrefNotchBtStyle") ?? "") ?? .dotKnobArc

        self.showNotchMusicTitle = Self.loadBool("VBPrefShowNotchMusicTitle", defaultValue: true)
        self.widgetHoverControlsOnly = Self.loadBool("VBPrefWidgetHoverControlsOnly", defaultValue: true)
        self.autoHideNotchInFullScreen = Self.loadBool("VBPrefAutoHideNotchFS", defaultValue: true)
        self.qaExpertMode = Self.loadBool("VBPrefQAExpertMode", defaultValue: false)
        // 老用户平滑升级不打扰；全新安装默认弹出 2 步场景化欢迎引导
        let hasExistingSetup = UserDefaults.standard.object(forKey: "VBPrefUIThemeV3") != nil
            || UserDefaults.standard.bool(forKey: "VaultBarOnboardingCompleted_v2")
        self.hasCompletedWelcomeOnboarding = Self.loadBool("VBPrefWelcomeOnboardingV3", defaultValue: hasExistingSetup)
    }

    /// 首次启动「极简开箱」默认预设（清爽不压迫，只露出最核心入口）
    func applyMinimalStarterPreset() {
        showOverviewMusic = true
        showOverviewTelemetry = true
        showOverviewScreenTools = true
        showOverviewControlCenter = true
        showOverviewWellness = false
        showTabApps = false
        showTabCleaner = false
        showTabClipboard = true
        showTabVault = true
        showTabProcesses = false
        showTabTools = false
    }

    func applyCompactPreset() {
        showOverviewMusic = true
        showOverviewTelemetry = true
        showOverviewScreenTools = false
        showOverviewControlCenter = true
        showOverviewWellness = false
        showTabApps = true
        showTabCleaner = true
        showTabClipboard = true
        showTabVault = true
        showTabProcesses = false
        showTabTools = false
    }

    func applyFullPreset() {
        showOverviewMusic = true
        showOverviewTelemetry = true
        showOverviewScreenTools = true
        showOverviewControlCenter = true
        showOverviewWellness = true
        showTabApps = true
        showTabCleaner = true
        showTabClipboard = true
        showTabVault = true
        showTabProcesses = true
        showTabTools = true
    }

    func applyAllNotchMetricStyle(_ style: NotchMetricStyle) {
        notchBatteryStyle = style
        notchCpuStyle = style
        notchMemStyle = style
        notchNetStyle = style
        notchAiStyle = style
        notchBtStyle = style
    }

    func resetAllToDefaults() {
        uiTheme = .liquidGlass
        widgetStyle = .liquidGlass
        notchStyle = .applePill
        panelOpacity = 0.94
        widgetOpacity = 0.94
        notchOpacity = 0.98
        notchBatteryStyle = .radialTicks
        notchCpuStyle = .dotKnobArc
        notchMemStyle = .neonSweepRing
        notchNetStyle = .neonSweepRing
        notchAiStyle = .sparkleArc
        notchBtStyle = .dotKnobArc
        showNotchMusicTitle = true
        widgetHoverControlsOnly = true
        autoHideNotchInFullScreen = true
        qaExpertMode = false
        applyFullPreset()
    }
}
