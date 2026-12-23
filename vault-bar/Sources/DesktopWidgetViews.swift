import SwiftUI
import AppKit

/// 单一桌面小组件交互容器（按模块隔离 @ObservedObject，避免系统监控/音乐每秒心跳触发其余无关小组件重绘，极致省电零卡顿）
struct DesktopWidgetCardView: View {
    let kind: DesktopWidgetKind
    @ObservedObject var widgetManager: DesktopWidgetManager
    let monitor: SystemMonitor
    let music: MusicPlayerManager
    let actions: SystemActions
    let cleaner: DiskCleanerManager
    let audioBT: AudioBluetoothManager
    let clipboard: ClipboardManager
    let vault: VaultBridge
    let lanShare: LANShareManager
    let appLauncher: AppLauncherManager
    let aiToken: AITokenUsageManager
    let lifestyle: WidgetLifestyleManager = .shared
    @ObservedObject var prefs: AppPreferencesManager = .shared
    var onOpenMainPanel: () -> Void
    var onOpenTranslator: () -> Void
    var onOpenWidgetCenter: () -> Void
    var onOpenNotchConfig: () -> Void
    var onOpenSettings: (SettingsSection?) -> Void = { _ in }
    var onOpenWiFiSwitcher: () -> Void = {}
    var onOpenBluetoothSwitcher: () -> Void = {}
    var isPreviewMode: Bool = false
    var previewSizeOverride: DesktopWidgetSize? = nil

    private var systemIsDark: Bool { prefs.isDarkAppearance }
    private var isObsidianCrystal: Bool { prefs.widgetStyle == .liquidGlass }
    /// 纯液态玻璃采用 macOS 27 原生控制中心同款通透烟熏光学玻璃，前景文字与图标恒为高对比纯白（无论白底或暗底壁纸均清晰锐利）
    private var isDark: Bool { isObsidianCrystal ? true : prefs.isDarkAppearance }
    private var cfg: DesktopWidgetConfig { widgetManager.config(for: kind) }
    private var stackMembers: [DesktopWidgetKind] { isPreviewMode ? [kind] : widgetManager.stackMembers(for: kind) }
    private var activeStackIndex: Int { isPreviewMode ? 0 : widgetManager.activeStackIndex(for: kind) }
    private var displayKind: DesktopWidgetKind { isPreviewMode ? kind : widgetManager.visibleKind(for: kind) }
    private var isStacked: Bool { stackMembers.count >= 2 }
    private var stackDir: Int { isPreviewMode ? 1 : (widgetManager.stackTransitionDirection[kind] ?? 1) }
    private var effectiveWidgetSize: DesktopWidgetSize {
        let raw = previewSizeOverride ?? widgetManager.widgetSize(for: displayKind)
        return displayKind.normalizedSize(raw)
    }
    private var isSmall: Bool { effectiveWidgetSize == .small }
    private var isMusicLarge: Bool { displayKind == .music && effectiveWidgetSize == .large }
    private var isOptic: Bool { prefs.widgetStyle == .opticPebble }
    private var primaryCtaFg: Color {
        switch prefs.widgetStyle {
        case .opticPebble:
            return isDark ? Color(red: 0.075, green: 0.135, blue: 0.22) : .white
        case .softClay:
            return isDark ? Color(red: 0.09, green: 0.10, blue: 0.16) : .white
        case .editorialCard:
            return isDark ? Color(red: 0.06, green: 0.07, blue: 0.09) : .white
        case .liquidGlass:
            return isDark ? Color(red: 0.05, green: 0.06, blue: 0.09) : .white
        }
    }
    private var primaryCtaFill: LinearGradient {
        switch prefs.widgetStyle {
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
        case .liquidGlass:
            return isDark
                ? LinearGradient(colors: [Color.white, Color(red: 0.91, green: 0.93, blue: 0.97)], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(red: 0.10, green: 0.16, blue: 0.28), Color(red: 0.06, green: 0.10, blue: 0.18)], startPoint: .top, endPoint: .bottom)
        }
    }

    /// 随小组件风格变化的内部次级卡片同心圆角（遵循 Apple HIG 同心原则：innerR = outerR - inset）
    private var innerTileCorner: CGFloat {
        switch prefs.widgetStyle {
        case .liquidGlass:   return 14
        case .opticPebble:   return 16
        case .softClay:      return 12
        case .editorialCard: return 8
        }
    }

    private var innerTileFill: Color {
        switch prefs.widgetStyle {
        case .opticPebble:
            return isDark ? Color.black.opacity(0.32) : Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.068)
        case .softClay:
            return isDark ? Color(red: 0.17, green: 0.17, blue: 0.21).opacity(0.92) : Color.white.opacity(0.88)
        case .editorialCard:
            return isDark ? Color.black.opacity(0.30) : Color.black.opacity(0.045)
        case .liquidGlass:
            return Color.black.opacity(systemIsDark ? 0.24 : 0.18)
        }
    }

    private var innerTileBorder: Color {
        switch prefs.widgetStyle {
        case .opticPebble:
            return isDark ? Color(red: 0.84, green: 0.92, blue: 1.0).opacity(0.16) : Color(red: 0.12, green: 0.20, blue: 0.36).opacity(0.14)
        case .softClay:
            return isDark ? Color.white.opacity(0.18) : Color(red: 0.10, green: 0.15, blue: 0.24).opacity(0.12)
        case .editorialCard:
            return isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
        case .liquidGlass:
            return Color.white.opacity(systemIsDark ? 0.24 : 0.32)
        }
    }

    /// 光纹琉璃下仅单指标焦点卡使用整卡冰蓝棱纹玻璃；大尺寸 AI 额度内嵌左侧棱纹块+右侧双鹅卵石，其余大尺寸采用清透雾面+瓷白胶囊+点阵数字
    private var usesOpticFlutedBackdrop: Bool {
        guard isOptic else { return false }
        if displayKind == .aiToken && isSmall { return true }
        if displayKind == .music && !isMusicLarge && (!isSmall || !music.hasActiveTrack) { return true }
        return false
    }

    var body: some View {
        let sz = isPreviewMode
            ? displayKind.size(for: effectiveWidgetSize)
            : widgetManager.effectiveSize(for: displayKind, widgetSize: effectiveWidgetSize)
        let wStyle = prefs.widgetStyle
        let radius: CGFloat = wStyle.cornerRadius
        let op = prefs.widgetOpacity
        let isHovered = !isPreviewMode && (widgetManager.hoveredWidgetKind == kind)
        let isDropTarget = !isPreviewMode && (widgetManager.stackDropTargetKind == kind)
        let showControls = !prefs.widgetHoverControlsOnly || isHovered
        let rimAccent = prefs.uiTheme.fixedAccent ?? displayKind.accentColor

        let slideOffset: CGFloat = sz.height * 0.44
        let cardTransition: AnyTransition = stackDir >= 0
            ? .asymmetric(
                insertion: .offset(y: slideOffset).combined(with: .scale(scale: 0.94)).combined(with: .opacity),
                removal: .offset(y: -slideOffset * 0.72).combined(with: .scale(scale: 0.90)).combined(with: .opacity)
              )
            : .asymmetric(
                insertion: .offset(y: -slideOffset).combined(with: .scale(scale: 0.94)).combined(with: .opacity),
                removal: .offset(y: slideOffset * 0.72).combined(with: .scale(scale: 0.90)).combined(with: .opacity)
              )

        ZStack(alignment: .topTrailing) {
            if wStyle == .liquidGlass {
                // macOS 27 原生控制中心同源 NSGlassEffectView(.clear) 满幅液态玻璃底座（26pt 官方连续圆角，interactive:false 杜绝点击泛白）
                ObsidianCrystalWidgetBackdrop(
                    isDark: systemIsDark,
                    opacityFactor: op,
                    interactive: false,
                    bezelThickness: 0.0,
                    cornerRadius: radius,
                    accentGlow: nil
                )
            } else {
                // 其余 3 套风格：底层常驻深邃曜石玻璃底座（叠放切卡零闪白）
                VisualEffectBackdrop(isDark: isDark, cornerRadius: radius)
                    .allowsHitTesting(false)
                (isDark ? Color(red: 0.036, green: 0.044, blue: 0.062).opacity(0.82 * op) : Color.white.opacity(0.80 * op))
                    .allowsHitTesting(false)
            }

            // 仅在同尺寸智能叠放组内启用 compositingGroup（避免每张独立小组件常驻 2~3MB 离屏 GPU 纹理缓冲）
            Group {
                if isStacked {
                    ZStack {
                        cardBackdropLayer(wStyle: wStyle, radius: radius, op: op, sz: sz, rimAccent: rimAccent)
                        widgetContentContainer(wStyle: wStyle, sz: sz)
                    }
                    .compositingGroup()
                    .id(displayKind)
                    .transition(cardTransition)
                } else {
                    ZStack {
                        cardBackdropLayer(wStyle: wStyle, radius: radius, op: op, sz: sz, rimAccent: rimAccent)
                        widgetContentContainer(wStyle: wStyle, sz: sz)
                    }
                }
            }

            // 叠放组右侧智能指示点（滚轮/触控板上下滑动切卡，或直接点击圆点跳转）
            if isStacked && !isPreviewMode {
                VStack(spacing: 4) {
                    ForEach(Array(stackMembers.enumerated()), id: \.element.id) { idx, member in
                        let isCur = (idx == activeStackIndex)
                        Button {
                            widgetManager.selectStackIndex(idx, for: kind)
                        } label: {
                            Capsule()
                                .fill(isCur ? Color.white : Color.white.opacity(0.38))
                                .frame(width: 3.5, height: isCur ? 11 : 4)
                                .shadow(color: .black.opacity(0.45), radius: 2)
                                .animation(.spring(response: 0.28, dampingFraction: 0.82), value: activeStackIndex)
                        }
                        .buttonStyle(.plain)
                        .help("\(member.title)（上下滚动切换叠放组件）")
                    }
                }
                .padding(.vertical, 5)
                .padding(.horizontal, 3)
                .background(Capsule().fill(Color.black.opacity(isHovered ? 0.42 : 0.24)))
                .frame(maxHeight: .infinity, alignment: .center)
                .padding(.trailing, wStyle == .liquidGlass ? 6 : 4)
                .zIndex(25)
            }

            // 拖拽同尺寸组件靠近时的高亮「松手叠放」光环提示
            if isDropTarget {
                ZStack {
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(Color(red: 0.34, green: 0.66, blue: 1.0).opacity(0.16))
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(Color(red: 0.56, green: 0.82, blue: 1.0), lineWidth: 2.2)
                    HStack(spacing: 5) {
                        Image(systemName: "square.stack.3d.up.fill").font(.system(size: 10, weight: .bold))
                        Text("松手叠放 · 滚轮切换").font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundColor(Color(red: 0.08, green: 0.14, blue: 0.24))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(Capsule().fill(Color.white.opacity(0.95)))
                    .shadow(color: .black.opacity(0.30), radius: 8, y: 3)
                }
                .allowsHitTesting(false)
                .zIndex(40)
            }

            // 右上角极简微控制胶囊（支持一键切换小/中/大尺寸、置顶与移除）
            if !isPreviewMode {
                let supportedSizes = displayKind.supportedSizes
                let curSizeIdx = supportedSizes.firstIndex(of: effectiveWidgetSize) ?? 0
                let nextSize = supportedSizes[(curSizeIdx + 1) % supportedSizes.count]
                let isAtLargestSize = (effectiveWidgetSize == supportedSizes.last)
                HStack(spacing: 4) {
                    Button {
                        widgetManager.toggleWidgetSize(kind)
                    } label: {
                        Image(systemName: isAtLargestSize ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 7.4, weight: .bold))
                            .foregroundColor(.primary.opacity(0.80))
                            .frame(width: 17, height: 17)
                            .background(Circle().fill(isDark ? Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.92) : Color.white.opacity(0.94)))
                            .overlay(Circle().stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.10), lineWidth: 0.55))
                    }
                    .buttonStyle(.plain)
                    .help("切换为\(nextSize.title)")

                    Button {
                        widgetManager.togglePinned(kind)
                    } label: {
                        Image(systemName: cfg.pinnedOnTop ? "pin.fill" : "pin")
                            .font(.system(size: 7.8, weight: .bold))
                            .foregroundColor(cfg.pinnedOnTop ? displayKind.accentColor : .primary.opacity(0.78))
                            .frame(width: 17, height: 17)
                            .background(Circle().fill(isDark ? Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.92) : Color.white.opacity(0.94)))
                            .overlay(Circle().stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.10), lineWidth: 0.55))
                    }
                    .buttonStyle(.plain)
                    .help(cfg.pinnedOnTop ? "当前已置顶悬浮 · 点击贴回桌面层" : "当前贴附桌面层 · 点击置顶悬浮")

                    Button {
                        widgetManager.removeWidget(displayKind)
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 7.5, weight: .bold))
                            .foregroundColor(.primary.opacity(0.78))
                            .frame(width: 17, height: 17)
                            .background(Circle().fill(isDark ? Color(red: 0.12, green: 0.13, blue: 0.16).opacity(0.92) : Color.white.opacity(0.94)))
                            .overlay(Circle().stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.10), lineWidth: 0.55))
                    }
                    .buttonStyle(.plain)
                    .help(isStacked ? "从叠放组移除「\(displayKind.title)」" : "从桌面移除此小组件（立即释放内存）")
                }
                .padding(.top, wStyle == .liquidGlass ? 7 : 6)
                .padding(.trailing, wStyle == .liquidGlass ? 8 : 7)
                .shadow(color: .black.opacity(isDark ? 0.36 : 0.12), radius: 5, y: 2)
                .opacity(showControls ? 1 : 0)
                .scaleEffect(showControls ? 1 : 0.86)
                .allowsHitTesting(showControls)
                .animation(.easeOut(duration: 0.16), value: showControls)
                .zIndex(30)
            }
        }
        .frame(width: sz.width, height: sz.height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .onHover { hovering in
            guard !isPreviewMode else { return }
            if hovering {
                widgetManager.hoveredWidgetKind = kind
            } else if widgetManager.hoveredWidgetKind == kind {
                widgetManager.hoveredWidgetKind = nil
            }
        }
        .overlay {
            if wStyle != .liquidGlass {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: {
                                switch wStyle {
                                case .liquidGlass:
                                    return isDark
                                        ? [Color.white.opacity(0.44), Color.white.opacity(0.08), Color.white.opacity(0.30)]
                                        : [Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.20), Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.13)]
                                case .opticPebble:
                                    return isDark
                                        ? [Color(red: 0.80, green: 0.90, blue: 1.0).opacity(isHovered ? 0.36 : 0.24), Color.white.opacity(0.09)]
                                        : [Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.20), Color(red: 0.16, green: 0.26, blue: 0.44).opacity(0.14)]
                                case .softClay:
                                    return isDark
                                        ? [Color.white.opacity(0.28), Color.black.opacity(0.36)]
                                        : [Color(red: 0.10, green: 0.16, blue: 0.28).opacity(0.16), Color.black.opacity(0.10)]
                                case .editorialCard:
                                    return isDark
                                        ? [Color.white.opacity(isHovered ? 0.24 : 0.15), Color.white.opacity(0.08)]
                                        : [Color.black.opacity(0.14), Color.black.opacity(0.12)]
                                }
                            }(),
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: isDark ? (wStyle == .softClay ? 1.0 : 0.85) : 1.0
                    )
                    .allowsHitTesting(false)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: prefs.widgetStyle)
        .contextMenu {
            if displayKind == .weather {
                Menu("切换城市（当前：\(lifestyle.weather.city)）") {
                    ForEach(WidgetLifestyleManager.presetCities, id: \.label) { city in
                        Button {
                            lifestyle.setWeatherCity(label: city.label, query: city.query)
                        } label: {
                            HStack {
                                Text(city.label)
                                if lifestyle.weatherCityLabel == city.label { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
                Button("立即刷新实时天气") {
                    lifestyle.refreshWeather()
                    actions.showToast("正在刷新天气数据…")
                }
                Divider()
            }
            if displayKind == .clipboard {
                Menu("展示历史条数（当前 \(widgetManager.clipboardHistoryLimit) 条）") {
                    ForEach(DesktopWidgetManager.clipboardLimitOptions, id: \.self) { count in
                        Button {
                            widgetManager.setClipboardHistoryLimit(count)
                        } label: {
                            HStack {
                                Text(count == 3 ? "3 条（紧凑）" : (count >= 12 ? "\(count) 条（可滚动）" : "\(count) 条"))
                                if widgetManager.clipboardHistoryLimit == count {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
                Menu("展示内容") {
                    Button {
                        widgetManager.setClipboardShowFavoritesOnly(false)
                    } label: {
                        HStack {
                            Text("剪贴历史记录")
                            if !widgetManager.clipboardShowFavoritesOnly { Image(systemName: "checkmark") }
                        }
                    }
                    Button {
                        widgetManager.setClipboardShowFavoritesOnly(true)
                    } label: {
                        HStack {
                            Text("仅显示收藏内容")
                            if widgetManager.clipboardShowFavoritesOnly { Image(systemName: "checkmark") }
                        }
                    }
                }
                Divider()
            }
            if displayKind.supportedSizes.count > 2 {
                Menu("切换尺寸（当前：\(effectiveWidgetSize.title)）") {
                    ForEach(displayKind.supportedSizes) { ws in
                        Button {
                            widgetManager.setWidgetSize(ws, for: displayKind)
                        } label: {
                            HStack {
                                Text(ws.title)
                                if effectiveWidgetSize == ws { Image(systemName: "checkmark") }
                            }
                        }
                    }
                }
            } else {
                Button(isSmall ? "切换为大尺寸" : "切换为小尺寸 (1×1 方卡)") {
                    widgetManager.toggleWidgetSize(kind)
                }
            }
            if isStacked {
                Button("切换下一个叠放组件（共 \(stackMembers.count) 个）") {
                    widgetManager.stepStack(for: kind, delta: 1)
                }
                Button("移出当前「\(displayKind.title)」") {
                    widgetManager.unstackCurrent(from: kind)
                }
                Button("拆分全部叠放组件") {
                    widgetManager.dissolveStack(for: kind)
                }
            }
            let stackTargets = widgetManager.stackableTargets(for: kind)
            if !stackTargets.isEmpty {
                Menu("叠放到同尺寸小组件") {
                    ForEach(stackTargets) { target in
                        Button(widgetManager.visibleKind(for: target).title) {
                            widgetManager.mergeIntoStack(source: kind, target: target)
                        }
                    }
                }
            }
            Divider()
            Button(cfg.pinnedOnTop ? "贴附到桌面层（不遮挡窗口）" : "置顶悬浮在所有窗口之上") {
                widgetManager.togglePinned(kind)
            }
            Button(cfg.locked ? "解锁拖动位置" : "锁定当前桌面位置") {
                widgetManager.toggleLocked(kind)
            }
            Menu("切换小组件样式") {
                ForEach(DesktopWidgetStyle.allCases) { st in
                    Button {
                        prefs.widgetStyle = st
                    } label: {
                        HStack {
                            Text(st.title)
                            if prefs.widgetStyle == st { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            Menu("透明度") {
                Button("100% 实感") { widgetManager.setOpacity(1.0, for: kind) }
                Button("92% 通透") { widgetManager.setOpacity(0.92, for: kind) }
                Button("80% 轻盈") { widgetManager.setOpacity(0.80, for: kind) }
                Button("68% 隐融") { widgetManager.setOpacity(0.68, for: kind) }
            }
            Divider()
            Button("打开偏好设置（样式 / 主题）…") { onOpenSettings(.widgets) }
            Button("管理所有桌面小组件…") { onOpenSettings(.widgets) }
            Button("移除「\(displayKind.title)」小组件") { widgetManager.removeWidget(displayKind) }
        }
    }

    @ViewBuilder
    private func widgetContentContainer(wStyle: DesktopWidgetStyle, sz: NSSize) -> some View {
        if wStyle == .liquidGlass {
            // 无假外框阻挡：全尺寸 1:1 遵循 Apple 官方 26pt HIG 间距铺排，前景恒用高对比纯白 + 轻柔护眼阴影确保白底壁纸下清晰锐利
            moduleBody
                .shadow(color: Color.black.opacity(0.28), radius: 1.6, y: 0.8)
                .frame(width: sz.width, height: sz.height)
                .environment(\.colorScheme, .dark)
        } else {
            moduleBody
                .frame(width: sz.width, height: sz.height)
                .environment(\.colorScheme, systemIsDark ? .dark : .light)
        }
    }

    @ViewBuilder
    private func cardBackdropLayer(wStyle: DesktopWidgetStyle, radius: CGFloat, op: Double, sz: NSSize, rimAccent: Color) -> some View {
        switch wStyle {
        case .liquidGlass:
            // macOS 27 原生控制中心液态玻璃：底层已由满幅常亮 SwiftUI .glassEffect(.clear) 完整呈现；
            // 音乐小组件将真实歌曲专辑封面柔融加载至液态玻璃背景中，并叠加通透护眼暗角保证时间与播控按钮清晰易读！
            ZStack {
                if displayKind == .music {
                    ScopedWidgetObserver1(obj: music) {
                        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
                        if music.hasActiveTrack {
                            ZStack {
                                if isMusicLarge {
                                    // 大尺寸音乐播放器：深邃通透暗调液态玻璃 + 专辑主色暖晕渐变（还原沉浸式黑曜玻璃质感）
                                    Color(red: 0.045, green: 0.036, blue: 0.038).opacity(0.62 * op)
                                    if let art = music.artworkImage {
                                        Image(nsImage: art)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: sz.width * 1.15, height: sz.height * 1.15)
                                            .blur(radius: 44)
                                            .opacity(0.50 * op)
                                    }
                                    RadialGradient(
                                        colors: [music.artworkAccent.opacity(0.42 * op), music.artworkAccent.opacity(0.14 * op), Color.clear],
                                        center: UnitPoint(x: 0.44, y: 0.26),
                                        startRadius: 12,
                                        endRadius: sz.width * 0.68
                                    )
                                    LinearGradient(
                                        colors: [Color.black.opacity(0.18), Color.black.opacity(0.38), Color.black.opacity(0.70)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                } else {
                                    if let art = music.artworkImage {
                                        Image(nsImage: art)
                                            .resizable()
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: sz.width, height: sz.height)
                                            .blur(radius: isSmall ? 2.5 : 14)
                                            .opacity((isSmall ? 0.64 : 0.38) * op)
                                    } else {
                                        LinearGradient(
                                            colors: [music.artworkAccent.opacity(0.52 * op), Color.black.opacity(0.32 * op)],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    }
                                    // 柔和可读性渐变遮罩（兼顾封面层次、透明边缘折光与纯白文字清晰度）
                                    LinearGradient(
                                        colors: isSmall
                                            ? [Color.black.opacity(0.26), Color.black.opacity(0.12), Color.black.opacity(0.56)]
                                            : [Color.black.opacity(0.20), Color.black.opacity(0.34)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                }
                            }
                            .frame(width: sz.width, height: sz.height)
                            .clipShape(shape)
                        } else {
                            let aura = displayKind.accentColor
                            ZStack {
                                if isMusicLarge {
                                    Color(red: 0.045, green: 0.048, blue: 0.064).opacity(0.58 * op)
                                }
                                RadialGradient(
                                    colors: [aura.opacity((isMusicLarge ? 0.30 : 0.22) * op), .clear],
                                    center: UnitPoint(x: 0.32, y: 0.30),
                                    startRadius: 8,
                                    endRadius: sz.width * 0.72
                                )
                            }
                            .frame(width: sz.width, height: sz.height)
                            .clipShape(shape)
                        }
                    }
                }
            }
            .allowsHitTesting(false)

        case .opticPebble:
            if usesOpticFlutedBackdrop {
                Group {
                    if displayKind == .music {
                        ScopedWidgetObserver1(obj: music) {
                            OpticFlutedGlassSurface(
                                cornerRadius: radius,
                                tint: music.hasActiveTrack ? music.artworkAccent : Color(red: 0.56, green: 0.52, blue: 0.98)
                            )
                            .opacity(op)
                        }
                    } else if displayKind == .aiToken {
                        ScopedWidgetObserver1(obj: aiToken) {
                            let pct = aiToken.remainingPercent
                            let aiTint: Color = pct < 0.15
                                ? Color(red: 0.98, green: 0.42, blue: 0.40)
                                : (pct < 0.35 ? Color(red: 0.96, green: 0.68, blue: 0.32) : Color(red: 0.44, green: 0.70, blue: 1.0))
                            OpticFlutedGlassSurface(cornerRadius: radius, tint: aiTint)
                                .opacity(op)
                        }
                    } else {
                        OpticFlutedGlassSurface(cornerRadius: radius, tint: displayKind.accentColor)
                            .opacity(op)
                    }
                }
                .allowsHitTesting(false)
            } else {
                ZStack {
                    // 深邃烟熏蓝曜石玻璃基底：在浅色/纯白壁纸上依然保持高级深邃感，彻底告别发灰发糊
                    (isDark
                     ? LinearGradient(
                         colors: [
                             Color(red: 0.068, green: 0.088, blue: 0.128).opacity(0.91 * op),
                             Color(red: 0.036, green: 0.048, blue: 0.074).opacity(0.95 * op)
                         ],
                         startPoint: .topLeading,
                         endPoint: .bottomTrailing
                       )
                     : LinearGradient(
                         colors: [
                             Color(red: 0.968, green: 0.976, blue: 0.995).opacity(0.95 * op),
                             Color(red: 0.922, green: 0.942, blue: 0.980).opacity(0.93 * op)
                         ],
                         startPoint: .topLeading,
                         endPoint: .bottomTrailing
                       ))
                    // 顶部细腻镜面微光带，提升蓝宝石玻璃立体感
                    LinearGradient(
                        colors: [Color.white.opacity(isDark ? 0.11 : 0.78), Color.clear],
                        startPoint: .top,
                        endPoint: UnitPoint(x: 0.5, y: 0.28)
                    )
                    // 随模块主题色微调的柔和底部氛围微光
                    RadialGradient(
                        colors: [displayKind.accentColor.opacity((isDark ? 0.22 : 0.13) * op), .clear],
                        center: UnitPoint(x: 0.16, y: 0.90),
                        startRadius: 4,
                        endRadius: sz.width * 0.65
                    )
                    // 柔和内沿白雾光环（复刻光纹琉璃的光学折射边）
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .strokeBorder(
                            isDark ? Color(red: 0.86, green: 0.93, blue: 1.0).opacity(0.22) : Color.white.opacity(0.96),
                            lineWidth: 4.5
                        )
                        .blur(radius: 5)
                }
                .allowsHitTesting(false)
            }

        case .softClay:
            (isDark
             ? LinearGradient(colors: [Color(red: 0.175, green: 0.172, blue: 0.205).opacity(0.94 * op), Color(red: 0.122, green: 0.120, blue: 0.148).opacity(0.94 * op)], startPoint: .topLeading, endPoint: .bottomTrailing)
             : LinearGradient(colors: [Color.white.opacity(0.96 * op), Color(red: 0.928, green: 0.935, blue: 0.962).opacity(0.95 * op)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .allowsHitTesting(false)

        case .editorialCard:
            ZStack {
                (isDark ? Color(red: 0.105, green: 0.110, blue: 0.128).opacity(0.92 * op) : Color.white.opacity(0.94 * op))
                VStack {
                    LinearGradient(
                        colors: [Color.clear, Color.white.opacity(isDark ? 0.26 : 0.85), Color.clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(height: 1)
                    Spacer()
                }
            }
            .allowsHitTesting(false)
        }
    }

    @ViewBuilder
    private var moduleBody: some View {
        switch displayKind {
        case .music:
            ScopedWidgetObserver2(obj1: music, obj2: audioBT) {
                switch effectiveWidgetSize {
                case .small:  musicSmallWidget
                case .medium: musicWidget
                case .large:  musicLargeWidget
                }
            }
        case .telemetry:
            ScopedWidgetObserver1(obj: monitor) {
                if isSmall { telemetrySmallWidget } else { telemetryWidget }
            }
        case .screenTools:
            ScopedWidgetObserver1(obj: actions) {
                if isSmall { screenToolsSmallWidget } else { screenToolsWidget }
            }
        case .quickSwitches:
            ScopedWidgetObserver3(obj1: actions, obj2: audioBT, obj3: cleaner) {
                if isSmall { quickSwitchesSmallWidget } else { quickSwitchesWidget }
            }
        case .sliders:
            ScopedWidgetObserver2(obj1: actions, obj2: audioBT) {
                if isSmall { slidersSmallWidget } else { slidersWidget }
            }
        case .wellness:
            ScopedWidgetObserver1(obj: actions) {
                if isSmall { wellnessSmallWidget } else { wellnessWidget }
            }
        case .clipboard:
            ScopedWidgetObserver1(obj: clipboard) {
                if isSmall { clipboardSmallWidget } else { clipboardWidget }
            }
        case .vaultDrop:
            ScopedWidgetObserver1(obj: vault) {
                if isSmall { vaultDropSmallWidget } else { vaultDropWidget }
            }
        case .vaultStarred:
            ScopedWidgetObserver1(obj: vault) {
                if isSmall { vaultStarredSmallWidget } else { vaultStarredWidget }
            }
        case .lanShare:
            ScopedWidgetObserver1(obj: lanShare) {
                if isSmall { lanShareSmallWidget } else { lanShareWidget }
            }
        case .appLauncher:
            ScopedWidgetObserver1(obj: appLauncher) {
                if isSmall { appLauncherSmallWidget } else { appLauncherWidget }
            }
        case .aiToken:
            ScopedWidgetObserver1(obj: aiToken) {
                if isSmall { aiTokenSmallWidget } else { aiTokenWidget }
            }
        case .cleaner:
            ScopedWidgetObserver1(obj: cleaner) {
                if isSmall { cleanerSmallWidget } else { cleanerWidget }
            }
        case .weather:
            ScopedWidgetObserver1(obj: lifestyle) {
                if isSmall { weatherSmallWidget } else { weatherWidget }
            }
        case .clock:
            if isSmall { clockSmallWidget } else { clockWidget }
        case .calendar:
            ScopedWidgetObserver1(obj: lifestyle) {
                if isSmall { calendarSmallWidget } else { calendarWidget }
            }
        }
    }

    // MARK: - 1. 音乐播放器桌面小组件
    private var musicWidget: some View {
        let accent = music.hasActiveTrack ? music.artworkAccent : Color(red: 0.24, green: 0.68, blue: 1.0)
        let inkPrimary: Color = isOptic ? .white : (isDark ? .white : Color(red: 0.075, green: 0.085, blue: 0.115))
        let inkSecondary: Color = isOptic ? Color(red: 0.84, green: 0.91, blue: 1.0).opacity(0.78) : .secondary
        let wellFill: Color = isOptic ? Color.white.opacity(0.11) : (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
        let isPureGlass = (prefs.widgetStyle == .liquidGlass)
        let remainingSec = max(0, music.durationSec - music.elapsedSec)
        let showLyrics = !isPreviewMode && widgetManager.musicWidgetShowLyrics

        return VStack(spacing: 8) {
            if music.hasActiveTrack {
                // Row 1: 与主面板左侧 1:1 一致：圆形封面 + 来源角标 + 歌名/实时5柱音浪/歌手·专辑/歌词胶囊 + 右上音频输出与「词」按钮
                HStack(spacing: 10) {
                    Button {
                        guard !isPreviewMode else { return }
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
                                            .font(.system(size: 16, weight: .bold))
                                            .foregroundColor(.white)
                                    }
                                }
                            }
                            .frame(width: 46, height: 46)
                            .clipShape(Circle())
                            .overlay(
                                Circle()
                                    .fill(LinearGradient(colors: [Color.white.opacity(0.22), Color.clear], startPoint: .top, endPoint: .center))
                                    .allowsHitTesting(false)
                            )
                            .overlay(
                                Circle().stroke(isDark || isOptic ? Color.white.opacity(0.36) : Color.white, lineWidth: 1.1)
                            )
                            .shadow(color: accent.opacity(isDark ? 0.45 : 0.28), radius: 9, y: 3)

                            if let appIcon = music.sourceAppIcon() {
                                Image(nsImage: appIcon)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 15, height: 15)
                                    .padding(1.2)
                                    .background(Circle().fill(isDark || isOptic ? Color(red: 0.09, green: 0.098, blue: 0.125) : Color.white))
                                    .clipShape(Circle())
                                    .shadow(color: .black.opacity(0.28), radius: 3, y: 1)
                                    .offset(x: 2, y: 2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .help("点击打开 \(music.source.rawValue)")

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5.5) {
                            Text(music.title)
                                .font(.system(size: 13.5, weight: .bold))
                                .tracking(-0.25)
                                .foregroundColor(inkPrimary)
                                .lineLimit(1)

                            if music.isPlaying {
                                TimelineView(.animation(minimumInterval: 1.0 / 10.0, paused: !music.isPlaying)) { ctx in
                                    let t = ctx.date.timeIntervalSinceReferenceDate
                                    HStack(alignment: .bottom, spacing: 1.6) {
                                        ForEach(0..<5, id: \.self) { i in
                                            let wave = 0.5 + 0.5 * sin(t * (5.2 + Double(i) * 1.15) + Double(i) * 1.35)
                                            let h = 3.0 + wave * 7.2
                                            Capsule()
                                                .fill(
                                                    LinearGradient(
                                                        colors: [inkPrimary.opacity(0.95), accent],
                                                        startPoint: .top,
                                                        endPoint: .bottom
                                                    )
                                                )
                                                .frame(width: 1.9, height: h)
                                        }
                                    }
                                    .frame(height: 10.5, alignment: .bottom)
                                }
                            } else {
                                Text("待播放")
                                    .font(.system(size: 8.2, weight: .semibold))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.2)
                                    .background(Capsule().fill(wellFill))
                                    .foregroundColor(inkSecondary)
                            }
                        }

                        Text(music.album.isEmpty ? "\(music.artist) · \(music.source.rawValue)" : "\(music.artist) · \(music.album)")
                            .font(.system(size: 10.2, weight: .medium))
                            .foregroundColor(inkSecondary)
                            .lineLimit(1)

                        Button {
                            guard !isPreviewMode else { return }
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                widgetManager.musicWidgetShowLyrics.toggle()
                            }
                        } label: {
                            Text("♪ \(music.currentLyricText.isEmpty ? "\(music.source.rawValue) · 点击查看同步歌词" : music.currentLyricText)")
                                .font(.system(size: 9.2, weight: .medium))
                                .foregroundColor(music.currentLyricText.isEmpty ? inkSecondary : inkPrimary.opacity(0.86))
                                .lineLimit(1)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 1.8)
                                .background(Capsule().fill(wellFill))
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    VStack(alignment: .trailing, spacing: 4.5) {
                        Button {
                            guard !isPreviewMode else { return }
                            widgetManager.presentConnectivityFlyout(.bluetooth, anchorWidget: kind)
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: audioBT.bluetoothDevices.first?.icon ?? "airpodspro")
                                    .font(.system(size: 9.2, weight: .semibold))
                                if let bt = audioBT.bluetoothDevices.first {
                                    Text("\(bt.primaryPercent)%")
                                        .font(.system(size: 8.8, weight: .bold, design: .monospaced))
                                } else {
                                    Image(systemName: "chevron.down")
                                        .font(.system(size: 7.5, weight: .bold))
                                }
                            }
                            .foregroundColor(inkPrimary.opacity(0.88))
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3.2)
                            .background(Capsule().fill(wellFill))
                            .overlay(Capsule().stroke(Color.white.opacity(isDark || isOptic ? 0.22 : 0.14), lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                        .help("切换蓝牙音频设备与查看耳机电量")

                        Button {
                            guard !isPreviewMode else { return }
                            withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                widgetManager.musicWidgetShowLyrics.toggle()
                            }
                        } label: {
                            Text("词")
                                .font(.system(size: 9.2, weight: .bold))
                                .foregroundColor(showLyrics ? (isDark || isOptic ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white) : inkPrimary.opacity(0.86))
                                .frame(width: 21, height: 21)
                                .background(Circle().fill(showLyrics ? (isDark || isOptic ? Color.white : inkPrimary) : wellFill))
                                .overlay(Circle().stroke(Color.white.opacity(isDark || isOptic ? 0.26 : 0.15), lineWidth: 0.7))
                        }
                        .buttonStyle(.plain)
                        .help(showLyrics ? "返回波形进度条" : "查看实时同步歌词")
                    }
                    .padding(.top, 2)
                }

                // Row 2: 实时同步歌词 或 GPU Canvas 40 柱律动波形进度条（带白色进度标杆与两侧时间戳）
                if showLyrics {
                    ScrollView(.vertical, showsIndicators: false) {
                        if !music.lyrics.isEmpty {
                            VStack(spacing: 3) {
                                let startIdx = max(0, music.currentLyricIndex - 1)
                                let endIdx = min(music.lyrics.count, startIdx + 3)
                                ForEach(startIdx..<endIdx, id: \.self) { idx in
                                    let isCur = idx == music.currentLyricIndex
                                    Text(music.lyrics[idx].text)
                                        .font(.system(size: isCur ? 11 : 9.5, weight: isCur ? .bold : .regular))
                                        .foregroundColor(isCur ? inkPrimary : inkSecondary.opacity(0.70))
                                        .lineLimit(1)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                        } else if !music.plainLyrics.isEmpty {
                            Text(music.plainLyrics)
                                .font(.system(size: 9.8))
                                .foregroundColor(inkSecondary)
                                .multilineTextAlignment(.center)
                                .lineLimit(3)
                        } else {
                            Text("当前曲目暂无同步歌词")
                                .font(.system(size: 10))
                                .foregroundColor(inkSecondary)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                    .frame(height: 33)
                } else {
                    VStack(spacing: 2.5) {
                        TimelineView(.animation(minimumInterval: 1.0 / 10.0, paused: !music.isPlaying)) { ctx in
                            let t = ctx.date.timeIntervalSinceReferenceDate
                            let ratio = music.durationSec > 1 ? min(1.0, max(0.0, music.elapsedSec / music.durationSec)) : 0.0
                            let playing = music.isPlaying
                            let darkLook = isDark || isOptic
                            GeometryReader { geo in
                                let w = geo.size.width
                                Canvas { context, size in
                                    let barCount = 40
                                    let barW: CGFloat = 2.4
                                    let step = (size.width - barW) / CGFloat(barCount - 1)
                                    let midY = size.height * 0.5
                                    let playedGrad = Gradient(colors: darkLook ? [.white, accent.opacity(0.92)] : [accent, inkPrimary])
                                    let idleColor = darkLook ? Color.white.opacity(0.18) : Color.black.opacity(0.12)

                                    for i in 0..<barCount {
                                        let norm = Double(i) / Double(barCount - 1)
                                        let isPlayed = norm <= ratio
                                        let seed = abs(sin(Double(i) * 0.72 + 0.5) * cos(Double(i) * 0.29 + 1.1))
                                        let baseH = 0.24 + 0.44 * seed
                                        let distToHead = abs(norm - ratio)
                                        let headBoost = max(0.0, 1.0 - distToHead * 4.5) * 0.26
                                        let pulse: Double = playing
                                            ? (0.5 + 0.5 * sin(t * (4.6 + Double(i % 5) * 0.85) - Double(i) * 0.48)) * (isPlayed ? (0.32 + headBoost) : 0.10)
                                            : 0.0
                                        let barH = CGFloat(max(3.0, min(16.5, (baseH + pulse) * 15.5)))
                                        let x = CGFloat(i) * step
                                        let rect = CGRect(x: x, y: midY - barH * 0.5, width: barW, height: barH)
                                        let path = Path(roundedRect: rect, cornerRadius: barW * 0.5)
                                        if isPlayed {
                                            context.fill(path, with: .linearGradient(playedGrad, startPoint: CGPoint(x: x, y: rect.minY), endPoint: CGPoint(x: x, y: rect.maxY)))
                                        } else {
                                            context.fill(path, with: .color(idleColor))
                                        }
                                    }

                                    let headX = max(1.5, min(size.width - 1.5, size.width * CGFloat(ratio)))
                                    let headRect = CGRect(x: headX - 1.5, y: midY - 8.5, width: 3.0, height: 17)
                                    context.fill(Path(roundedRect: headRect, cornerRadius: 1.5), with: .color(darkLook ? .white : inkPrimary))
                                }
                                .frame(width: w, height: 18)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0)
                                        .onChanged { val in
                                            guard !isPreviewMode else { return }
                                            let frac = max(0, min(1, val.location.x / max(1, w)))
                                            music.seek(to: frac)
                                        }
                                )
                            }
                            .frame(height: 18)
                        }

                        HStack {
                            Text(MusicPlayerManager.formatTime(music.elapsedSec))
                                .font(.system(size: 8.8, weight: .semibold, design: .monospaced))
                                .foregroundColor(inkSecondary.opacity(0.86))
                            Spacer()
                            Text("-\(MusicPlayerManager.formatTime(remainingSec))")
                                .font(.system(size: 8.8, weight: .semibold, design: .monospaced))
                                .foregroundColor(inkSecondary.opacity(0.86))
                        }
                    }
                }

                // Row 3: 音源胶囊 + 居中切歌/播放大圆键 + 右下 8 格内联音量条胶囊（与主面板左侧 1:1 一致）
                HStack(spacing: 0) {
                    Button {
                        guard !isPreviewMode else { return }
                        music.openPlayerApp()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "waveform")
                                .font(.system(size: 8.8, weight: .semibold))
                                .foregroundColor(accent)
                            Text(music.source.rawValue.replacingOccurrences(of: "音乐", with: ""))
                                .font(.system(size: 9.2, weight: .semibold))
                                .foregroundColor(inkPrimary.opacity(0.80))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(wellFill))
                    }
                    .buttonStyle(.plain)
                    .frame(width: 82, alignment: .leading)

                    Spacer()

                    HStack(spacing: 16) {
                        Button { music.previousTrack() } label: {
                            Image(systemName: "backward.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(inkPrimary.opacity(0.88))
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)

                        Button { music.togglePlayPause() } label: {
                            Group {
                                if isPureGlass {
                                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 14, weight: .black))
                                        .foregroundColor(inkPrimary)
                                        .offset(x: music.isPlaying ? 0 : 1)
                                        .frame(width: 34, height: 34)
                                        .nativePureGlassCircle(clear: false, tint: Color.white.opacity(isDark ? 0.14 : 0.30), interactive: true, isDark: isDark)
                                } else {
                                    ZStack {
                                        Circle()
                                            .fill(isDark || isOptic
                                                  ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
                                                  : LinearGradient(colors: [Color(red: 0.14, green: 0.15, blue: 0.20), inkPrimary], startPoint: .top, endPoint: .bottom))
                                            .frame(width: 34, height: 34)
                                            .shadow(color: .black.opacity(0.30), radius: 8, y: 3)
                                        Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                            .font(.system(size: 13.5, weight: .black))
                                            .foregroundColor(isDark || isOptic ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white)
                                            .offset(x: music.isPlaying ? 0 : 1)
                                    }
                                }
                            }
                        }
                        .buttonStyle(.plain)

                        Button { music.nextTrack() } label: {
                            Image(systemName: "forward.fill")
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundColor(inkPrimary.opacity(0.88))
                                .frame(width: 24, height: 24)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()

                    widgetInlinePlayerVolume(inkPrimary: inkPrimary, wellFill: wellFill)
                        .frame(width: 82, alignment: .trailing)
                }
            } else {
                HStack(spacing: 11) {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.55)).frame(width: 44, height: 44)
                        Circle().stroke(Color.white.opacity(0.22), lineWidth: 1).frame(width: 44, height: 44)
                        Image(systemName: "music.note").font(.system(size: 15, weight: .bold)).foregroundColor(.white.opacity(0.90))
                    }
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text("此刻静谧 · 点选即播")
                            .font(.system(size: 12.5, weight: .bold))
                            .foregroundColor(inkPrimary)
                        Text("Apple Music · 网易云 · Spotify")
                            .font(.system(size: 10))
                            .foregroundColor(inkSecondary)
                    }
                    Spacer()
                }
                .padding(.top, 6)

                HStack(spacing: 7) {
                    ForEach([MusicPlayerSource.appleMusic, .netease, .spotify], id: \.rawValue) { src in
                        Button {
                            guard !isPreviewMode else { return }
                            music.openPlayerApp(src)
                        } label: {
                            Text(src == .appleMusic ? "Music" : (src == .netease ? "网易云" : "Spotify"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(inkPrimary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6.5)
                                .background(Capsule().fill(wellFill))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 10)
            }
        }
        .padding(.horizontal, isObsidianCrystal ? 12 : 13)
        .padding(.vertical, isObsidianCrystal ? 11 : 11)
    }

    // MARK: - 1B. 音乐播放器大尺寸沉浸卡（476×332：左大圆角封面 + 右信息/声波进度/五键播控/音量条 + 底部 Up next 玻璃队列胶囊）
    private struct MusicLargeSlot: Identifiable {
        let id: String
        let track: MusicQueueTrack?
        let isCurrent: Bool
        let tintIndex: Int
    }

    private func buildMusicLargeSlots() -> [MusicLargeSlot] {
        let paletteCount = 8
        let raw = Array(music.queueTracks.prefix(8))
        if raw.count >= 8 {
            return raw.enumerated().map { idx, item in
                MusicLargeSlot(id: item.id, track: item, isCurrent: item.isCurrent, tintIndex: idx % paletteCount)
            }
        }
        // 将当前播放曲目锚定在第 4 槽（索引 3，视觉黄金重心），左右排布真实队列/最近曲目，余位以柔和氛围玻璃槽平衡对称
        var slots: [MusicLargeSlot?] = Array(repeating: nil, count: 8)
        let currentItem = raw.first(where: { $0.isCurrent }) ?? (music.hasActiveTrack ? MusicQueueTrack(
            id: "\(music.source.rawValue)|\(music.title)|\(music.artist)",
            title: music.title,
            artist: music.artist,
            album: music.album,
            durationSec: music.durationSec,
            artworkURL: "",
            isCurrent: true,
            playlistIndex: 0,
            sourceRaw: music.source.rawValue
        ) : nil)

        if let cur = currentItem {
            slots[3] = MusicLargeSlot(id: cur.id, track: cur, isCurrent: true, tintIndex: 3)
            let curIdx = raw.firstIndex(where: { $0.isCurrent }) ?? 0
            let before = curIdx > 0 ? Array(raw[0..<curIdx].suffix(3)) : []
            let after = curIdx + 1 < raw.count ? Array(raw[(curIdx + 1)..<raw.count].prefix(4)) : []

            for (offset, item) in before.reversed().enumerated() {
                let pos = 2 - offset
                if pos >= 0 {
                    slots[pos] = MusicLargeSlot(id: item.id, track: item, isCurrent: false, tintIndex: pos)
                }
            }
            for (offset, item) in after.enumerated() {
                let pos = 4 + offset
                if pos < 8 {
                    slots[pos] = MusicLargeSlot(id: item.id, track: item, isCurrent: false, tintIndex: pos)
                }
            }
        }

        return (0..<8).map { i in
            slots[i] ?? MusicLargeSlot(id: "placeholder-\(i)", track: nil, isCurrent: false, tintIndex: i)
        }
    }

    private func placeholderSlotGradient(index: Int, accent: Color) -> LinearGradient {
        let presets: [(Color, Color)] = [
            (Color(red: 0.14, green: 0.17, blue: 0.22), Color(red: 0.08, green: 0.10, blue: 0.14)),
            (Color(red: 0.17, green: 0.23, blue: 0.34), Color(red: 0.09, green: 0.13, blue: 0.21)),
            (Color(red: 0.12, green: 0.20, blue: 0.28), Color(red: 0.18, green: 0.13, blue: 0.16)),
            (accent.opacity(0.85), Color(red: 0.14, green: 0.08, blue: 0.10)),
            (Color(red: 0.10, green: 0.18, blue: 0.25), Color(red: 0.24, green: 0.12, blue: 0.14)),
            (Color(red: 0.22, green: 0.16, blue: 0.14), Color(red: 0.09, green: 0.11, blue: 0.15)),
            (Color(red: 0.18, green: 0.16, blue: 0.24), Color(red: 0.09, green: 0.10, blue: 0.14)),
            (Color(red: 0.26, green: 0.15, blue: 0.10), Color(red: 0.10, green: 0.09, blue: 0.12))
        ]
        let p = presets[index % presets.count]
        return LinearGradient(colors: [p.0, p.1], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var musicLargeWidget: some View {
        let darkSurface = isDark || isObsidianCrystal
        let accent = music.hasActiveTrack ? music.artworkAccent : Color(red: 0.92, green: 0.36, blue: 0.22)
        let inkPrimary: Color = darkSurface ? .white : Color(red: 0.08, green: 0.09, blue: 0.12)
        let inkSecondary: Color = darkSurface ? Color.white.opacity(0.58) : Color(red: 0.24, green: 0.27, blue: 0.33).opacity(0.78)
        let remainingSec = max(0, music.durationSec - music.elapsedSec)
        let showLyrics = !isPreviewMode && widgetManager.musicWidgetShowLyrics
        let subtitleContext: String = {
            if !music.hasActiveTrack { return "Vault Bar" }
            if !music.album.isEmpty { return music.album }
            return music.source.rawValue
        }()
        let slots = buildMusicLargeSlots()
        let realTrackCount = max(music.queueTotalCount, music.queueTracks.count)
        let totalMins = max(1, Int(round((music.queueTotalDurationSec > 0 ? music.queueTotalDurationSec : Double(max(1, realTrackCount)) * max(180, music.durationSec)) / 60.0)))
        let trayFill: Color = darkSurface ? Color.white.opacity(0.055) : Color.black.opacity(0.045)
        let trayInnerDark: Color = darkSurface ? Color.black.opacity(0.26) : Color.white.opacity(0.32)
        let trayBorder: Color = darkSurface ? Color.white.opacity(0.18) : Color.black.opacity(0.11)

        return ZStack {
            // 非 liquidGlass 风格下也叠加柔和专辑暖晕，保持与主设计一致的沉浸层次
            if !isObsidianCrystal && music.hasActiveTrack {
                RadialGradient(
                    colors: [accent.opacity(darkSurface ? 0.30 : 0.16), Color.clear],
                    center: UnitPoint(x: 0.42, y: 0.26),
                    startRadius: 10,
                    endRadius: 310
                )
                .allowsHitTesting(false)
            }

            VStack(spacing: 16) {
                // 上半区：左 184×184 大圆角专辑封面 + 右侧完整信息/声波进度/五键播控/音量条
                HStack(alignment: .center, spacing: 18) {
                    // 左侧大圆角专辑封面
                    Button {
                        guard !isPreviewMode else { return }
                        music.openPlayerApp()
                    } label: {
                        ZStack {
                            if music.hasActiveTrack, let art = music.artworkImage {
                                Image(nsImage: art)
                                    .resizable()
                                    .interpolation(.high)
                                    .aspectRatio(contentMode: .fill)
                            } else {
                                ZStack {
                                    LinearGradient(
                                        colors: [accent.opacity(0.88), Color(red: 0.10, green: 0.08, blue: 0.11)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                    Image(systemName: "music.note")
                                        .font(.system(size: 46, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.86))
                                }
                            }
                        }
                        .frame(width: 184, height: 184)
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                .stroke(
                                    LinearGradient(
                                        colors: [Color.white.opacity(darkSurface ? 0.24 : 0.42), Color.white.opacity(0.06)],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    ),
                                    lineWidth: 0.85
                                )
                        )
                        .shadow(color: (music.hasActiveTrack ? accent : Color.black).opacity(darkSurface ? 0.34 : 0.18), radius: 14, y: 6)
                    }
                    .buttonStyle(.plain)
                    .help(music.hasActiveTrack ? "点击打开 \(music.source.rawValue)" : "打开音乐播放器")

                    // 右侧主控列
                    VStack(alignment: .leading, spacing: 0) {
                        // Row 1: Now playing · 专辑/来源 + 收藏心形 + 歌词/更多按钮
                        HStack(spacing: 6) {
                            Text(music.hasActiveTrack ? "Now playing · \(subtitleContext)" : "Ready to play · \(subtitleContext)")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                            Spacer(minLength: 4)
                            HStack(spacing: 11) {
                                Button {
                                    guard !isPreviewMode else { return }
                                    music.toggleFavoriteTrack()
                                } label: {
                                    Image(systemName: music.isCurrentTrackFavorited ? "heart.fill" : "heart")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(music.isCurrentTrackFavorited ? Color(red: 1.0, green: 0.36, blue: 0.46) : inkPrimary.opacity(0.76))
                                        .frame(width: 18, height: 18)
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .help(music.isCurrentTrackFavorited ? "取消收藏当前曲目" : "收藏当前曲目")

                                Button {
                                    guard !isPreviewMode else { return }
                                    withAnimation(.spring(response: 0.26, dampingFraction: 0.84)) {
                                        widgetManager.musicWidgetShowLyrics.toggle()
                                    }
                                } label: {
                                    Text("词")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(showLyrics ? (darkSurface ? Color(red: 0.08, green: 0.09, blue: 0.12) : .white) : inkPrimary.opacity(0.86))
                                        .frame(width: 20, height: 20)
                                        .background(Circle().fill(showLyrics ? inkPrimary : (darkSurface ? Color.white.opacity(0.11) : Color.black.opacity(0.06))))
                                        .overlay(Circle().stroke(Color.white.opacity(darkSurface ? 0.24 : 0.14), lineWidth: 0.65))
                                }
                                .buttonStyle(.plain)
                                .help(showLyrics ? "返回声波进度条" : "查看实时同步歌词")
                            }
                        }
                        .frame(height: 17)

                        Spacer(minLength: 4)

                        // Row 2: 歌名 & 歌手
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(music.hasActiveTrack ? music.title : "此刻静谧 · 点选即播")
                                .font(.system(size: 20, weight: .bold))
                                .tracking(-0.4)
                                .foregroundColor(inkPrimary)
                                .lineLimit(1)
                            Text(music.hasActiveTrack ? (music.artist.isEmpty ? music.source.rawValue : music.artist) : "Apple Music · 网易云 · Spotify")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(inkSecondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        // Row 3: 44 柱有机声波进度条 + 时间戳（或同步歌词）
                        if showLyrics && music.hasActiveTrack {
                            ScrollView(.vertical, showsIndicators: false) {
                                if !music.lyrics.isEmpty {
                                    VStack(alignment: .leading, spacing: 2.5) {
                                        let startIdx = max(0, music.currentLyricIndex - 1)
                                        let endIdx = min(music.lyrics.count, startIdx + 3)
                                        ForEach(startIdx..<endIdx, id: \.self) { idx in
                                            let isCur = idx == music.currentLyricIndex
                                            Text(music.lyrics[idx].text)
                                                .font(.system(size: isCur ? 11.2 : 9.6, weight: isCur ? .bold : .regular))
                                                .foregroundColor(isCur ? inkPrimary : inkSecondary.opacity(0.72))
                                                .lineLimit(1)
                                                .frame(maxWidth: .infinity, alignment: .leading)
                                        }
                                    }
                                } else if !music.plainLyrics.isEmpty {
                                    Text(music.plainLyrics)
                                        .font(.system(size: 9.8))
                                        .foregroundColor(inkSecondary)
                                        .lineLimit(3)
                                } else {
                                    Text("当前曲目暂无同步歌词")
                                        .font(.system(size: 10.2))
                                        .foregroundColor(inkSecondary)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                                }
                            }
                            .frame(height: 37)
                        } else {
                            VStack(spacing: 3) {
                                let titleSeed = Double(abs(music.title.unicodeScalars.reduce(17) { ($0 &* 31) &+ Int($1.value) }) % 997) * 0.037
                                let waveRatio = music.durationSec > 1 ? min(1.0, max(0.0, music.elapsedSec / music.durationSec)) : 0.0
                                let wavePlaying = music.isPlaying
                                let waveHasTrack = music.hasActiveTrack
                                TimelineView(.animation(minimumInterval: 1.0 / 10.0, paused: !wavePlaying)) { ctx in
                                    let t = ctx.date.timeIntervalSinceReferenceDate
                                    let ratio = waveRatio
                                    let playing = wavePlaying
                                    GeometryReader { geo in
                                        let w = geo.size.width
                                        Canvas { context, size in
                                            let barCount = 44
                                            let barW: CGFloat = 2.0
                                            let step = (size.width - barW) / CGFloat(barCount - 1)
                                            let midY = size.height * 0.5
                                            let playedColor = inkPrimary.opacity(0.92)
                                            let idleColor = inkPrimary.opacity(darkSurface ? 0.28 : 0.22)

                                            for i in 0..<barCount {
                                                let norm = Double(i) / Double(barCount - 1)
                                                let isPlayed = waveHasTrack && (norm <= ratio)
                                                let edgeFade = sin(min(1.0, max(0.08, norm)) * .pi)
                                                let harmonic = abs(sin(Double(i) * 0.58 + titleSeed) * 0.62 + cos(Double(i) * 1.37 + titleSeed * 1.9) * 0.38)
                                                let baseAmp = 0.20 + (0.68 * harmonic) * (0.48 + 0.52 * edgeFade)
                                                let distToHead = abs(norm - ratio)
                                                let headGlow = max(0.0, 1.0 - distToHead * 5.0)
                                                let livePulse = playing
                                                    ? (0.5 + 0.5 * sin(t * (4.4 + Double(i % 5) * 0.72) - Double(i) * 0.42)) * (0.14 + headGlow * 0.18)
                                                    : 0.0
                                                let barH = CGFloat(max(3.2, min(size.height, (baseAmp + livePulse) * Double(size.height))))
                                                let x = CGFloat(i) * step
                                                let isHeadBar = waveHasTrack && (abs(norm - ratio) < (0.65 / Double(barCount)))
                                                let drawW: CGFloat = isHeadBar ? 2.4 : barW
                                                let rect = CGRect(x: x - (drawW - barW) * 0.5, y: midY - barH * 0.5, width: drawW, height: barH)
                                                let path = Path(roundedRect: rect, cornerRadius: drawW * 0.5)
                                                context.fill(path, with: .color(isHeadBar ? inkPrimary : (isPlayed ? playedColor : idleColor)))
                                            }
                                        }
                                        .frame(width: w, height: 21)
                                        .contentShape(Rectangle())
                                        .gesture(
                                            DragGesture(minimumDistance: 0)
                                                .onChanged { val in
                                                    guard !isPreviewMode, music.hasActiveTrack else { return }
                                                    let frac = max(0, min(1, val.location.x / max(1, w)))
                                                    music.seek(to: frac)
                                                }
                                        )
                                    }
                                    .frame(height: 21)
                                }

                                HStack {
                                    Text(music.hasActiveTrack ? MusicPlayerManager.formatCompactTime(music.elapsedSec) : "0:00")
                                    Spacer()
                                    Text(music.hasActiveTrack ? "-\(MusicPlayerManager.formatCompactTime(remainingSec))" : "-0:00")
                                }
                                .font(.system(size: 9.8, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(inkSecondary.opacity(0.86))
                            }
                            .frame(height: 37)
                        }

                        Spacer(minLength: 7)

                        // Row 4: 五键播控（随机 / 上一首 / 居中纯白大圆播放键 / 下一首 / 循环）
                        HStack(spacing: 0) {
                            Button {
                                guard !isPreviewMode else { return }
                                music.toggleShuffle()
                            } label: {
                                VStack(spacing: 2.5) {
                                    Image(systemName: "shuffle")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(music.isShuffling ? inkPrimary : inkSecondary.opacity(0.84))
                                    Circle()
                                        .fill(music.isShuffling ? inkPrimary : Color.clear)
                                        .frame(width: 3, height: 3)
                                }
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(music.isShuffling ? "关闭随机播放" : "开启随机播放")

                            Spacer()

                            Button {
                                guard !isPreviewMode else { return }
                                music.previousTrack()
                            } label: {
                                Image(systemName: "backward.end.fill")
                                    .font(.system(size: 15.5, weight: .semibold))
                                    .foregroundColor(inkPrimary.opacity(0.92))
                                    .frame(width: 30, height: 30)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("上一首")

                            Spacer()

                            Button {
                                guard !isPreviewMode else { return }
                                music.togglePlayPause()
                            } label: {
                                ZStack {
                                    Circle()
                                        .fill(darkSurface ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12))
                                        .frame(width: 42, height: 42)
                                        .shadow(color: Color.black.opacity(darkSurface ? 0.34 : 0.18), radius: 10, y: 4)
                                    Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                        .font(.system(size: 16.5, weight: .black))
                                        .foregroundColor(darkSurface ? Color(red: 0.08, green: 0.08, blue: 0.10) : .white)
                                        .offset(x: music.isPlaying ? 0 : 1.5)
                                }
                            }
                            .buttonStyle(.plain)
                            .help(music.isPlaying ? "暂停" : "播放")

                            Spacer()

                            Button {
                                guard !isPreviewMode else { return }
                                music.nextTrack()
                            } label: {
                                Image(systemName: "forward.end.fill")
                                    .font(.system(size: 15.5, weight: .semibold))
                                    .foregroundColor(inkPrimary.opacity(0.92))
                                    .frame(width: 30, height: 30)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .help("下一首")

                            Spacer()

                            Button {
                                guard !isPreviewMode else { return }
                                music.toggleRepeat()
                            } label: {
                                VStack(spacing: 2.5) {
                                    Image(systemName: music.repeatMode == 2 ? "repeat.1" : "repeat")
                                        .font(.system(size: 12.5, weight: .medium))
                                        .foregroundColor(music.repeatMode > 0 ? inkPrimary : inkSecondary.opacity(0.84))
                                    Circle()
                                        .fill(music.repeatMode > 0 ? inkPrimary : Color.clear)
                                        .frame(width: 3, height: 3)
                                }
                                .frame(width: 28, height: 28)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(music.repeatMode == 0 ? "开启列表循环" : (music.repeatMode == 1 ? "切换单曲循环" : "关闭循环播放"))
                        }
                        .frame(height: 42)

                        Spacer(minLength: 7)

                        // Row 5: 丝滑水平音量滑杆（左侧静音键 + 圆点白滑块 + 右侧高音键）
                        let volRatio = min(1.0, max(0.0, music.playerVolume))
                        HStack(spacing: 8) {
                            Button {
                                guard !isPreviewMode else { return }
                                music.setPlayerVolume(volRatio > 0.02 ? 0.0 : 0.72)
                            } label: {
                                Image(systemName: volRatio <= 0.02 ? "speaker.slash.fill" : "speaker.fill")
                                    .font(.system(size: 9.8, weight: .semibold))
                                    .foregroundColor(volRatio <= 0.02 ? inkSecondary : inkPrimary.opacity(0.80))
                                    .frame(width: 14, height: 22)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help(volRatio <= 0.02 ? "恢复音量" : "静音")

                            GeometryReader { geo in
                                let w = max(1, geo.size.width)
                                let thumbSize: CGFloat = 10.5
                                let thumbX = max(thumbSize * 0.5, min(w - thumbSize * 0.5, w * CGFloat(volRatio)))
                                ZStack(alignment: .leading) {
                                    Color.clear
                                    Capsule()
                                        .fill(inkPrimary.opacity(darkSurface ? 0.20 : 0.14))
                                        .frame(height: 3.4)
                                    Capsule()
                                        .fill(inkPrimary.opacity(0.92))
                                        .frame(width: max(4, w * CGFloat(volRatio)), height: 3.4)
                                    Circle()
                                        .fill(inkPrimary)
                                        .frame(width: thumbSize, height: thumbSize)
                                        .shadow(color: Color.black.opacity(0.32), radius: 3, y: 1)
                                        .position(x: thumbX, y: geo.size.height * 0.5)
                                }
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 0, coordinateSpace: .local)
                                        .onChanged { val in
                                            guard !isPreviewMode else { return }
                                            let frac = max(0, min(1, Double(val.location.x / w)))
                                            music.setPlayerVolume(frac)
                                        }
                                        .onEnded { val in
                                            guard !isPreviewMode else { return }
                                            let frac = max(0, min(1, Double(val.location.x / w)))
                                            music.setPlayerVolume(frac)
                                        }
                                )
                            }
                            .frame(height: 22)

                            Button {
                                guard !isPreviewMode else { return }
                                music.setPlayerVolume(min(1.0, music.playerVolume + 0.15))
                            } label: {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.system(size: 9.8, weight: .semibold))
                                    .foregroundColor(inkSecondary.opacity(0.82))
                                    .frame(width: 15, height: 22)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("提高音量")
                        }
                        .frame(height: 22)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 184)
                }

                // 下半区：Up next 标题栏 + 玻璃胶囊专辑队列条
                VStack(spacing: 8) {
                    HStack {
                        Text(music.hasActiveTrack ? "Up next" : "Quick launch")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(inkSecondary.opacity(0.92))
                        Spacer()
                        if music.hasActiveTrack {
                            Text("\(max(1, realTrackCount)) tracks · \(totalMins) min")
                                .font(.system(size: 10.5, weight: .medium, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(inkSecondary.opacity(0.78))
                        } else {
                            Text("点选播放器立即开播")
                                .font(.system(size: 10.2, weight: .medium))
                                .foregroundColor(inkSecondary.opacity(0.75))
                        }
                    }
                    .frame(height: 15)

                    ZStack {
                        Capsule()
                            .fill(trayInnerDark)
                        Capsule()
                            .fill(trayFill)
                        Capsule()
                            .stroke(
                                LinearGradient(
                                    colors: [trayBorder, trayBorder.opacity(0.45), trayBorder.opacity(0.85)],
                                    startPoint: .top,
                                    endPoint: .bottom
                                ),
                                lineWidth: 0.85
                            )

                        if music.hasActiveTrack {
                            HStack(spacing: 7.5) {
                                ForEach(slots) { slot in
                                    musicLargeQueueSlotView(slot: slot, accent: accent, darkSurface: darkSurface)
                                }
                            }
                            .padding(.horizontal, 10)
                        } else {
                            HStack(spacing: 8) {
                                ForEach([MusicPlayerSource.appleMusic, .netease, .spotify, .qqMusic], id: \.rawValue) { src in
                                    Button {
                                        guard !isPreviewMode else { return }
                                        music.openPlayerApp(src)
                                    } label: {
                                        HStack(spacing: 5) {
                                            Circle()
                                                .fill(src.accentColor)
                                                .frame(width: 6.5, height: 6.5)
                                            Text(src == .appleMusic ? "Apple Music" : (src == .netease ? "网易云" : (src == .qqMusic ? "QQ 音乐" : "Spotify")))
                                                .font(.system(size: 10.8, weight: .semibold))
                                                .foregroundColor(inkPrimary.opacity(0.92))
                                                .lineLimit(1)
                                        }
                                        .frame(maxWidth: .infinity)
                                        .frame(height: 36)
                                        .background(Capsule().fill(darkSurface ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                                        .overlay(Capsule().stroke(Color.white.opacity(darkSurface ? 0.14 : 0.10), lineWidth: 0.6))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 12)
                        }
                    }
                    .frame(height: 64)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 16)
        }
    }

    @ViewBuilder
    private func musicLargeQueueSlotView(slot: MusicLargeSlot, accent: Color, darkSurface: Bool) -> some View {
        let thumbImg: NSImage? = {
            if slot.isCurrent {
                return music.artworkImage ?? slot.track.flatMap { music.queueThumbnails[$0.id] }
            }
            return slot.track.flatMap { music.queueThumbnails[$0.id] }
        }()

        if slot.isCurrent {
            Button {
                guard !isPreviewMode, let tr = slot.track else { return }
                music.playQueueTrack(tr)
            } label: {
                ZStack {
                    Group {
                        if let img = thumbImg {
                            Image(nsImage: img)
                                .resizable()
                                .interpolation(.high)
                                .aspectRatio(contentMode: .fill)
                        } else {
                            placeholderSlotGradient(index: slot.tintIndex, accent: accent)
                                .overlay(
                                    Image(systemName: "music.note")
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundColor(.white.opacity(0.86))
                                )
                        }
                    }
                    .frame(width: 50, height: 50)
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .stroke(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.75), Color.white.opacity(0.28), Color.white.opacity(0.55)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.35
                            )
                    )
                    .shadow(color: accent.opacity(0.45), radius: 8, y: 2)
                }
                .frame(width: 52, height: 52)
            }
            .buttonStyle(.plain)
            .help(slot.track.map { "正在播放：\($0.title) — \($0.artist)" } ?? "正在播放")
        } else if let tr = slot.track {
            Button {
                guard !isPreviewMode else { return }
                music.playQueueTrack(tr)
            } label: {
                Group {
                    if let img = thumbImg {
                        Image(nsImage: img)
                            .resizable()
                            .interpolation(.high)
                            .aspectRatio(contentMode: .fill)
                    } else {
                        placeholderSlotGradient(index: slot.tintIndex, accent: accent)
                            .overlay(
                                Image(systemName: "music.note")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.white.opacity(0.45))
                            )
                    }
                }
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(darkSurface ? 0.10 : 0.14), lineWidth: 0.5)
                )
                .opacity(0.74)
            }
            .buttonStyle(.plain)
            .help("\(tr.title)\(tr.artist.isEmpty ? "" : " — \(tr.artist)")")
        } else {
            placeholderSlotGradient(index: slot.tintIndex, accent: accent)
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color.white.opacity(darkSurface ? 0.07 : 0.10), lineWidth: 0.5)
                )
                .opacity(darkSurface ? 0.44 : 0.24)
        }
    }

    private func widgetInlinePlayerVolume(inkPrimary: Color, wellFill: Color) -> some View {
        let ratio = min(1.0, max(0.0, music.playerVolume))
        return HStack(spacing: 4) {
            Button {
                guard !isPreviewMode else { return }
                music.setPlayerVolume(music.playerVolume > 0.02 ? 0.0 : 0.72)
            } label: {
                Image(systemName: music.playerVolume <= 0.02 ? "speaker.slash.fill" : (music.playerVolume < 0.5 ? "speaker.wave.1.fill" : "speaker.wave.2.fill"))
                    .font(.system(size: 8.8, weight: .semibold))
                    .foregroundColor(music.playerVolume <= 0.02 ? .secondary : inkPrimary.opacity(0.82))
                    .frame(width: 12)
            }
            .buttonStyle(.plain)

            GeometryReader { geo in
                HStack(spacing: 1.8) {
                    ForEach(0..<8, id: \.self) { i in
                        let lit = Double(i) / 8.0 < ratio && ratio > 0.01
                        Capsule()
                            .fill(lit ? inkPrimary.opacity(0.92) : (isDark || isOptic ? Color.white.opacity(0.20) : Color.black.opacity(0.14)))
                            .frame(width: 2.1, height: lit ? 8.2 : 5.0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            guard !isPreviewMode else { return }
                            let frac = max(0, min(1, val.location.x / max(1, geo.size.width)))
                            music.setPlayerVolume(frac)
                        }
                )
            }
            .frame(width: 34, height: 11)
        }
        .padding(.horizontal, 7.5)
        .padding(.vertical, 4.5)
        .background(Capsule().fill(wellFill))
        .overlay(Capsule().stroke(Color.white.opacity(isDark || isOptic ? 0.16 : 0.10), lineWidth: 0.5).allowsHitTesting(false))
    }

    // MARK: - 2. 硬件系统监控桌面小组件（344×184 统一大尺寸：2×2 横向精致仪表便当格，零拉长零文字重叠）
    private var telemetryWidget: some View {
        let isBusy = monitor.cpuUsage > 78 || monitor.memPercent > 88
        let statusColor = isBusy ? Color.orange : Color(red: 0.22, green: 0.86, blue: 0.56)
        let cpuTint: Color = monitor.cpuUsage > 80 ? Color(red: 1.0, green: 0.44, blue: 0.38) : Color(red: 0.28, green: 0.72, blue: 1.0)
        let memTint: Color = monitor.memPercent > 85 ? Color(red: 1.0, green: 0.58, blue: 0.26) : Color(red: 0.98, green: 0.72, blue: 0.26)
        let diskTint = Color(red: 0.22, green: 0.86, blue: 0.56)
        let netTint = Color(red: 0.70, green: 0.54, blue: 1.0)
        let netDown = SystemMonitor.formatSpeed(monitor.netDownBps)
            .replacingOccurrences(of: "/s", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "MB", with: "M")
            .replacingOccurrences(of: "KB", with: "K")
        let netUp = SystemMonitor.formatSpeed(monitor.netUpBps)
            .replacingOccurrences(of: "/s", with: "")
            .replacingOccurrences(of: " ", with: "")
        let diskRatio = monitor.diskTotalGB > 0 ? min(1.0, max(0.04, (monitor.diskTotalGB - monitor.diskFreeGB) / monitor.diskTotalGB)) : 0.5
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        return VStack(spacing: 8.5) {
            HStack(spacing: 6) {
                smallIconWell("gauge.with.dots.needle.67percent", color: Color(red: 0.28, green: 0.72, blue: 1.0), size: 20, iconSize: 10)
                Text("系统实时监控")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                smallBadge(isBusy ? "高负载" : "运行流畅", tint: statusColor)
                Spacer(minLength: 48)
            }

            LazyVGrid(columns: cols, spacing: 8) {
                largeHorizontalGaugeTile(
                    icon: "cpu.fill",
                    title: "CPU 负载",
                    val: String(format: "%.0f%%", monitor.cpuUsage),
                    sub: monitor.cpuUsage > 80 ? "算力满载" : "平稳运行",
                    ratio: monitor.cpuUsage / 100.0,
                    tint: cpuTint
                )
                largeHorizontalGaugeTile(
                    icon: "memorychip.fill",
                    title: "内存占用",
                    val: String(format: "%.0f%%", monitor.memPercent),
                    sub: String(format: "%.1fG / %.0fG", monitor.memUsedGB, monitor.memTotalGB),
                    ratio: monitor.memPercent / 100.0,
                    tint: memTint
                )
                largeHorizontalMetricTile(
                    icon: "internaldrive.fill",
                    title: "磁盘余量",
                    val: String(format: "%.0fG", monitor.diskFreeGB),
                    sub: String(format: "共 %.0fG", monitor.diskTotalGB),
                    ratio: diskRatio,
                    tint: diskTint
                )
                largeHorizontalMetricTile(
                    icon: "arrow.up.arrow.down",
                    title: "实时网速",
                    val: netDown,
                    sub: "↑\(netUp)",
                    ratio: min(1.0, max(0.06, monitor.netDownBps / (10 * 1024 * 1024))),
                    tint: netTint
                )
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
    }

    private func largeHorizontalGaugeTile(icon: String, title: String, val: String, sub: String, ratio: Double, tint: Color) -> some View {
        HStack(spacing: 9) {
            precisionRadialDial(ratio: ratio, tint: tint, size: 42, tickCount: 16) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(tint)
            }
            VStack(alignment: .leading, spacing: 2.5) {
                Text(title)
                    .font(.system(size: 9.2, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                if isOptic {
                    OpticDotMatrixText(text: val, dotPitch: 1.9, color: isDark ? .white : .primary)
                } else {
                    Text(val)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                }
                Text(sub)
                    .font(.system(size: 8.6, design: .monospaced))
                    .foregroundColor(.secondary.opacity(0.85))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(isDark ? Color.black.opacity(0.28) : innerTileFill)
                RadialGradient(colors: [tint.opacity(isDark ? 0.14 : 0.08), .clear], center: .leading, startRadius: 2, endRadius: 56)
                    .clipShape(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous))
            }
        )
        .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(tint.opacity(isDark ? 0.24 : 0.16), lineWidth: 0.65))
    }

    private func largeHorizontalMetricTile(icon: String, title: String, val: String, sub: String, ratio: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                smallIconWell(icon, color: tint, size: 22, iconSize: 10.5)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 9, weight: .medium))
                        .foregroundColor(.secondary)
                    Text(sub)
                        .font(.system(size: 8.5, design: .monospaced))
                        .foregroundColor(.secondary.opacity(0.82))
                        .lineLimit(1)
                }
                Spacer(minLength: 2)
                if isOptic {
                    OpticDotMatrixText(text: val, dotPitch: 1.85, color: isDark ? .white : .primary)
                } else {
                    Text(val)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
                    Capsule().fill(tint).frame(width: max(8, geo.size.width * CGFloat(ratio)))
                }
            }
            .frame(height: 3.8)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity)
        .frame(height: 62)
        .background(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(isDark ? Color.black.opacity(0.28) : innerTileFill))
        .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(tint.opacity(isDark ? 0.24 : 0.16), lineWidth: 0.65))
    }

    private func metricCol(icon: String, label: String, val: String, ratio: Double, tint: Color) -> some View {
        let dotVal = val.replacingOccurrences(of: "GB", with: "G").replacingOccurrences(of: "MB", with: "M").replacingOccurrences(of: "KB", with: "K")
        return VStack(spacing: isOptic ? 5.5 : 5) {
            HStack(spacing: 3.5) {
                if isOptic {
                    smallIconWell(icon, color: tint, size: 15, iconSize: 8.2)
                } else {
                    Image(systemName: icon).font(.system(size: 9, weight: .bold)).foregroundColor(tint)
                }
                Text(label).font(.system(size: 9.5, weight: .medium)).foregroundColor(.secondary)
            }
            if isOptic {
                OpticDotMatrixText(text: dotVal, dotPitch: 1.95, color: isDark ? .white : .primary)
                    .frame(height: 16)
            } else {
                Text(val)
                    .font(.system(size: 13.5, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
            miniTickStrip(ratio: ratio, tint: tint)
        }
        .frame(maxWidth: .infinity)
    }

    private func miniTickStrip(ratio: Double, tint: Color) -> some View {
        let clamped = max(0.05, min(1.0, ratio))
        return HStack(spacing: 2) {
            ForEach(0..<10, id: \.self) { i in
                let lit = Double(i) / 10.0 < clamped
                Capsule()
                    .fill(lit ? tint : (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10)))
                    .frame(width: 2.2, height: i % 3 == 0 ? 8.5 : 5.5)
            }
        }
    }

    // MARK: - 3. 屏幕效率工具（344×184 统一大尺寸：2×2 横向功能卡片 + 图标 + 实时快捷键提示）
    private var screenToolsWidget: some View {
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]
        return VStack(alignment: .leading, spacing: 8.5) {
            HStack(spacing: 6) {
                smallIconWell("viewfinder", color: displayKind.accentColor, size: 20, iconSize: 10)
                Text("屏幕效率工具")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                Button {
                    guard !isPreviewMode else { return }
                    onOpenSettings(.shortcuts)
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: "command").font(.system(size: 8.5, weight: .bold))
                        Text("快捷键").font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                }
                .buttonStyle(.plain)
                .help("配置屏幕效率工具全局快捷键")
                Spacer(minLength: 48)
            }
            .padding(.leading, isObsidianCrystal ? 6 : 0)

            LazyVGrid(columns: cols, spacing: isObsidianCrystal ? 6 : 8) {
                toolBtn(
                    icon: "text.viewfinder",
                    title: "截图 OCR",
                    subtitle: "识字复制 · \(GlobalShortcutManager.shared.shortcut(for: .ocr).displayString)",
                    tint: Color(red: 0.28, green: 0.70, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    actions.captureAndOCR(onClosePopover: {}, clipboard: clipboard)
                }
                .help("截图识字 OCR（\(GlobalShortcutManager.shared.shortcut(for: .ocr).displayString)）")

                toolBtn(
                    icon: "character.bubble.fill",
                    title: "快捷翻译",
                    subtitle: "弹窗/截屏 · \(GlobalShortcutManager.shared.shortcut(for: .quickTranslate).displayString)",
                    tint: Color(red: 0.76, green: 0.56, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    onOpenTranslator()
                }
                .help("快捷翻译（\(GlobalShortcutManager.shared.shortcut(for: .quickTranslate).displayString)）· 右键可截屏翻译")
                .contextMenu {
                    Button("打开独立快捷翻译窗") {
                        guard !isPreviewMode else { return }
                        onOpenTranslator()
                    }
                    Button("截屏翻译（框选屏幕文字）") {
                        guard !isPreviewMode else { return }
                        actions.captureAndTranslateFloating(clipboard: clipboard)
                    }
                    Divider()
                    Button("配置快捷键…") {
                        guard !isPreviewMode else { return }
                        onOpenSettings(.shortcuts)
                    }
                }

                toolBtn(
                    icon: "rectangle.expand.vertical",
                    title: "长截图 / 录屏",
                    subtitle: "滚动拼接 · \(GlobalShortcutManager.shared.shortcut(for: .scrollingCapture).displayString)",
                    tint: Color(red: 0.24, green: 0.86, blue: 0.56)
                ) {
                    guard !isPreviewMode else { return }
                    ScrollingCaptureManager.shared.start(onClosePopover: {}, vault: vault, actions: actions)
                }
                .help("长截图（\(GlobalShortcutManager.shared.shortcut(for: .scrollingCapture).displayString)）· 录屏（\(GlobalShortcutManager.shared.shortcut(for: .videoRecord).displayString)）")
                .contextMenu {
                    Button("滚动长截图（可标注/保存）") {
                        guard !isPreviewMode else { return }
                        ScrollingCaptureManager.shared.start(onClosePopover: {}, vault: vault, actions: actions, initialMode: .scroll)
                    }
                    Button("区域 / 全屏录制视频 (MP4)") {
                        guard !isPreviewMode else { return }
                        ScrollingCaptureManager.shared.startVideoRecording(onClosePopover: {}, vault: vault, actions: actions)
                    }
                    Button("框选截图并立即标注") {
                        guard !isPreviewMode else { return }
                        ScrollingCaptureManager.shared.start(onClosePopover: {}, vault: vault, actions: actions, initialMode: .annotate)
                    }
                    Divider()
                    Button("配置快捷键…") {
                        guard !isPreviewMode else { return }
                        onOpenSettings(.shortcuts)
                    }
                }

                toolBtn(
                    icon: "pin.fill",
                    title: "贴图标注",
                    subtitle: "置顶贴图 · \(GlobalShortcutManager.shared.shortcut(for: .pinCapture).displayString)",
                    tint: Color(red: 1.0, green: 0.70, blue: 0.26)
                ) {
                    guard !isPreviewMode else { return }
                    PinCaptureManager.shared.startCaptureAndPin(onClosePopover: {}, vault: vault, actions: actions)
                }
                .help("贴图与标注（\(GlobalShortcutManager.shared.shortcut(for: .pinCapture).displayString)）")
            }
        }
        .padding(.horizontal, isObsidianCrystal ? 12 : 13)
        .padding(.vertical, isObsidianCrystal ? 11 : 12)
    }

    private func toolBtn(icon: String, title: String, subtitle: String = "", tint: Color = .accentColor, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 9) {
                ZStack {
                    Circle()
                        .fill(tint.opacity(isDark ? 0.22 : 0.14))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().stroke(tint.opacity(0.42), lineWidth: 0.7))
                    Image(systemName: icon)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(tint)
                }
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(title)
                        .font(.system(size: 11.2, weight: .bold))
                        .foregroundColor(.primary.opacity(0.95))
                        .lineLimit(1)
                    if !subtitle.isEmpty {
                        Text(subtitle)
                            .font(.system(size: 8.8, weight: .medium, design: .monospaced))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, isObsidianCrystal ? 8.5 : 10)
            .frame(maxWidth: .infinity)
            .frame(height: isObsidianCrystal ? 53 : 62)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous)
                        .fill(isDark ? Color.black.opacity(0.28) : innerTileFill)
                    RadialGradient(colors: [tint.opacity(isDark ? 0.18 : 0.10), .clear], center: .leading, startRadius: 2, endRadius: 58)
                        .clipShape(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous))
                }
            )
            .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(tint.opacity(isDark ? 0.28 : 0.16), lineWidth: 0.65))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 4. 系统完整控制中心小组件（344×184 紧凑精准排布：4×3 开关 + 亮度音量双轨，垂直均衡零溢边）
    private var quickSwitchesWidget: some View {
        let cols = [GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5), GridItem(.flexible(), spacing: 5)]
        return VStack(spacing: 5.5) {
            HStack(spacing: 5) {
                Image(systemName: "switch.2")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(displayKind.accentColor)
                Text("快捷控制中心")
                    .font(.system(size: 10.8, weight: .bold))
                    .foregroundColor(.primary)
                Spacer(minLength: 48)
            }
            .padding(.leading, isObsidianCrystal ? 4 : 0)
            LazyVGrid(columns: cols, spacing: 5) {
                switchTile(
                    icon: actions.wifiEnabled ? "wifi" : "wifi.slash",
                    title: actions.wifiEnabled ? "Wi-Fi" : "Wi-Fi 关",
                    active: actions.wifiEnabled
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.wifi, anchorWidget: kind)
                }
                .contextMenu {
                    Button(actions.wifiEnabled ? "关闭 Wi-Fi" : "开启 Wi-Fi") { actions.toggleWiFi() }
                    Button("打开系统 Wi-Fi 设置…") { actions.openWiFiSettings() }
                }

                switchTile(
                    icon: actions.bluetoothEnabled ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash",
                    title: actions.bluetoothEnabled ? "蓝牙" : "蓝牙关",
                    active: actions.bluetoothEnabled
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.bluetooth, anchorWidget: kind)
                }
                .contextMenu {
                    Button(actions.bluetoothEnabled ? "关闭蓝牙" : "开启蓝牙") { actions.toggleBluetooth() }
                    Button("打开系统蓝牙设置…") { actions.openBluetoothSettings() }
                }

                switchTile(
                    icon: "airplayaudio",
                    title: "隔空投送",
                    active: actions.airDropEnabled
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.airDrop, anchorWidget: kind)
                }
                .help("隔空投送：\(actions.airDropMode.title)")
                .contextMenu {
                    Button("仅限联系人") { actions.setAirDropMode(.contactsOnly) }
                    Button("所有人") { actions.setAirDropMode(.everyone) }
                    Divider()
                    Button("接收关闭") { actions.setAirDropMode(.off) }
                    Button("在访达中打开隔空投送…") { actions.openAirDropFinder() }
                }

                switchTile(icon: "lock.fill", title: "立即锁屏", active: false) {
                    actions.lockScreen()
                }

                switchTile(icon: "cup.and.saucer.fill", title: actions.keepAwakeMode == "off" ? "防休眠" : actions.keepAwakeMode, active: actions.keepAwakeMode != "off") {
                    actions.setKeepAwake(mode: actions.keepAwakeMode == "off" ? "2h" : "off")
                }
                switchTile(icon: actions.desktopHidden ? "eye.slash.fill" : "macwindow", title: actions.desktopHidden ? "已藏桌面" : "隐藏桌面", active: actions.desktopHidden) {
                    actions.toggleDesktopIcons()
                }
                switchTile(icon: "doc.badge.gearshape.fill", title: actions.showHiddenFiles ? "隐藏文件开" : "隐藏文件", active: actions.showHiddenFiles) {
                    actions.toggleHiddenFiles()
                }
                switchTile(icon: actions.isDarkAppearance ? "moon.fill" : "sun.max.fill", title: actions.isDarkAppearance ? "深色外观" : "浅色外观", active: true) {
                    actions.toggleAppearance()
                }

                switchTile(icon: actions.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: actions.isMuted ? "已静音" : "系统静音", active: actions.isMuted) {
                    actions.toggleMute()
                    audioBT.toggleSystemMute()
                }
                switchTile(icon: "lock.display", title: "立即息屏", active: false) {
                    actions.sleepDisplay()
                }
                switchTile(icon: "arrow.triangle.2.circlepath", title: "重启访达", active: false) {
                    actions.restartFinder()
                }
                switchTile(icon: "sparkles.rectangle.stack.fill", title: "清缓存", active: false) {
                    cleaner.scanCaches {
                        cleaner.cleanSelectedCaches { msg in
                            actions.showToast(msg)
                        }
                    }
                }
            }

            HStack(spacing: 8) {
                precisionTickSliderPill(
                    icon: "sun.max.fill",
                    label: "屏幕亮度",
                    value: Binding(get: { audioBT.screenBrightness }, set: { audioBT.setScreenBrightness($0) }),
                    tint: Color(red: 1.0, green: 0.72, blue: 0.22)
                )
                precisionTickSliderPill(
                    icon: audioBT.systemMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    label: "系统音量",
                    value: Binding(get: { audioBT.systemVolume }, set: { audioBT.setSystemVolume($0) }),
                    tint: Color(red: 0.24, green: 0.68, blue: 1.0)
                )
            }
        }
        .padding(.horizontal, isObsidianCrystal ? 11 : 11)
        .padding(.vertical, isObsidianCrystal ? 10 : 9)
    }

    private func switchTile(icon: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        if prefs.widgetStyle == .liquidGlass {
            let activeBlue = Color(red: 0.14, green: 0.58, blue: 1.0)
            return AnyView(
                Button(action: action) {
                    HStack(spacing: 4) {
                        ZStack {
                            Circle()
                                .fill(active ? activeBlue : (isDark ? Color.white.opacity(0.14) : Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.10)))
                                .frame(width: 16.5, height: 16.5)
                                .shadow(color: active ? activeBlue.opacity(0.35) : .clear, radius: 3, y: 1)
                            Image(systemName: icon)
                                .font(.system(size: 8.3, weight: .bold))
                                .foregroundColor(active ? .white : (isDark ? .white.opacity(0.80) : Color(red: 0.12, green: 0.17, blue: 0.28).opacity(0.76)))
                        }
                        Text(title)
                            .font(.system(size: 9.0, weight: active ? .bold : .semibold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 3.5)
                    .padding(.trailing, 5)
                    .frame(maxWidth: .infinity)
                    .frame(height: 24.5)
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
                                        ? [Color.white.opacity(active ? 0.56 : 0.34), Color.white.opacity(0.08), Color.white.opacity(0.24)]
                                        : [Color(red: 0.10, green: 0.16, blue: 0.26).opacity(active ? 0.16 : 0.12), Color(red: 0.10, green: 0.16, blue: 0.26).opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.7
                            )
                            .allowsHitTesting(false)
                    )
                }
                .buttonStyle(.plain)
            )
        }
        let btnCorner: CGFloat = {
            switch prefs.widgetStyle {
            case .liquidGlass:   return 999
            case .opticPebble:   return 999
            case .softClay:      return 12
            case .editorialCard: return 8
            }
        }()
        let btnShape = RoundedRectangle(cornerRadius: btnCorner, style: .continuous)
        return AnyView(Button(action: action) {
            HStack(spacing: 3.5) {
                Image(systemName: icon).font(.system(size: 9.2, weight: .semibold))
                Text(title).font(.system(size: 9.2, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(active ? primaryCtaFg : .primary.opacity(0.90))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5.2)
            .padding(.horizontal, 4)
            .background(
                Group {
                    if active {
                        btnShape.fill(primaryCtaFill)
                    } else {
                        btnShape.fill(innerTileFill)
                    }
                }
            )
            .overlay(
                btnShape
                    .stroke(
                        active ? Color.clear : innerTileBorder,
                        lineWidth: 0.6
                    )
            )
            .shadow(color: active ? Color.black.opacity(isDark ? 0.22 : 0.10) : .clear, radius: 4, y: 1.5)
        }
        .buttonStyle(.plain))
    }

    // MARK: - 5. 亮度与音量大尺寸小组件（344×184 满幅原生控制中心双宽轨滑块 + 4 枚精致连接胶囊，零上下留白）
    private var slidersWidget: some View {
        let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        return VStack(spacing: 8) {
            HStack(spacing: 6) {
                smallIconWell("sun.max.fill", color: Color(red: 1.0, green: 0.72, blue: 0.24), size: 20, iconSize: 10.5)
                Text("亮度与音量")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer(minLength: 48)
            }

            LazyVGrid(columns: cols, spacing: 6) {
                sliderConnectPill(
                    icon: actions.wifiEnabled ? "wifi" : "wifi.slash",
                    title: actions.wifiEnabled ? "Wi-Fi" : "Wi-Fi 关",
                    active: actions.wifiEnabled,
                    tint: Color(red: 0.12, green: 0.58, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.wifi, anchorWidget: kind)
                }
                .contextMenu {
                    Button(actions.wifiEnabled ? "关闭 Wi-Fi" : "开启 Wi-Fi") { actions.toggleWiFi() }
                    Button("打开系统 Wi-Fi 设置…") { actions.openWiFiSettings() }
                }

                sliderConnectPill(
                    icon: actions.bluetoothEnabled ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash",
                    title: actions.bluetoothEnabled ? "蓝牙" : "蓝牙关",
                    active: actions.bluetoothEnabled,
                    tint: Color(red: 0.42, green: 0.48, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.bluetooth, anchorWidget: kind)
                }
                .contextMenu {
                    Button(actions.bluetoothEnabled ? "关闭蓝牙" : "开启蓝牙") { actions.toggleBluetooth() }
                    Button("打开系统蓝牙设置…") { actions.openBluetoothSettings() }
                }

                sliderConnectPill(
                    icon: "airplayaudio",
                    title: "隔空投送",
                    active: actions.airDropEnabled,
                    tint: Color(red: 0.20, green: 0.84, blue: 0.54)
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.airDrop, anchorWidget: kind)
                }
                .help("隔空投送：\(actions.airDropMode.title)")
                .contextMenu {
                    Button("仅限联系人") { actions.setAirDropMode(.contactsOnly) }
                    Button("所有人") { actions.setAirDropMode(.everyone) }
                    Divider()
                    Button("接收关闭") { actions.setAirDropMode(.off) }
                    Button("在访达中打开隔空投送…") { actions.openAirDropFinder() }
                }

                sliderConnectPill(
                    icon: "lock.fill",
                    title: "锁屏",
                    active: false,
                    tint: Color(red: 0.72, green: 0.56, blue: 1.0)
                ) {
                    actions.lockScreen()
                }
            }

            // 两条全宽液态光柱滑块（318pt 宽，拖拽精准丝滑，彻底消除上下空洞）
            VStack(spacing: 7.5) {
                wideLiquidSliderRow(
                    icon: "sun.max.fill",
                    label: "屏幕亮度",
                    value: Binding(get: { audioBT.screenBrightness }, set: { audioBT.setScreenBrightness($0) }),
                    tint: Color(red: 1.0, green: 0.72, blue: 0.24)
                )
                wideLiquidSliderRow(
                    icon: audioBT.systemMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    label: "系统音量",
                    value: Binding(get: { audioBT.systemVolume }, set: { audioBT.setSystemVolume($0) }),
                    tint: Color(red: 0.26, green: 0.70, blue: 1.0)
                )
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
    }

    private func sliderConnectPill(icon: String, title: String, active: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                ZStack {
                    Circle()
                        .fill(active ? tint : (isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)))
                        .frame(width: 18, height: 18)
                    Image(systemName: icon)
                        .font(.system(size: 8.8, weight: .bold))
                        .foregroundColor(active ? .white : .primary.opacity(0.70))
                }
                Text(title)
                    .font(.system(size: 9.8, weight: active ? .bold : .medium))
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(active ? (isDark ? Color.black.opacity(0.32) : Color.white.opacity(0.86)) : innerTileFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(active ? tint.opacity(0.45) : innerTileBorder, lineWidth: 0.65)
            )
        }
        .buttonStyle(.plain)
    }

    private func wideLiquidSliderRow(icon: String, label: String, value: Binding<Double>, tint: Color) -> some View {
        let ratio = max(0.0, min(1.0, value.wrappedValue))
        let pctStr = "\(Int(round(ratio * 100)))%"
        return GeometryReader { geo in
            let w = max(60, geo.size.width)
            let fillW = max(36, w * CGFloat(ratio))
            ZStack(alignment: .leading) {
                // 深邃凹槽轨道
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(isDark ? Color.black.opacity(0.34) : Color.black.opacity(0.07))

                // 柔和液态渐变光柱（去刺眼白块，右端带微光刃）
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [tint.opacity(isDark ? 0.42 : 0.62), tint.opacity(isDark ? 0.84 : 0.90)],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: fillW)
                    .overlay(alignment: .trailing) {
                        Capsule()
                            .fill(Color.white.opacity(0.78))
                            .frame(width: 2.5, height: 18)
                            .padding(.trailing, 5)
                    }

                // 左侧图标+标题，右侧精准百分比
                HStack(spacing: 7) {
                    ZStack {
                        Circle().fill(Color.black.opacity(0.24)).frame(width: 22, height: 22)
                        Image(systemName: icon)
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundColor(.white)
                    }
                    Text(label)
                        .font(.system(size: 10.8, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .shadow(color: .black.opacity(0.28), radius: 2)
                    Spacer()
                    if isOptic {
                        OpticDotMatrixText(text: pctStr, dotPitch: 1.55, color: .white)
                    } else {
                        Text(pctStr)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundColor(ratio > 0.84 ? .white : .primary)
                    }
                }
                .padding(.horizontal, 9)
            }
            .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(tint.opacity(isDark ? 0.34 : 0.22), lineWidth: 0.7)
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        value.wrappedValue = max(0.0, min(1.0, Double(g.location.x / w)))
                    }
            )
        }
        .frame(height: 36)
    }

    /// 精密刻度发光滑块（光纹琉璃下自动切换为左亮右雾折射胶囊滑块 + 圆点阵百分比）
    private func precisionTickSliderPill(icon: String, label: String, value: Binding<Double>, tint: Color) -> some View {
        let ratio = max(0.0, min(1.0, value.wrappedValue))
        let pctStr = "\(Int(round(ratio * 100)))%"
        if isOptic {
            return AnyView(
                VStack(alignment: .leading, spacing: 5.5) {
                    HStack(spacing: 4) {
                        Image(systemName: icon)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(isDark ? Color(red: 0.08, green: 0.14, blue: 0.24) : tint)
                        Text(label)
                            .font(.system(size: 9.8, weight: .semibold))
                            .foregroundColor(isDark ? Color(red: 0.10, green: 0.16, blue: 0.26) : .primary)
                        Spacer()
                        OpticDotMatrixText(text: pctStr, dotPitch: 1.45, color: isDark ? .white : .primary)
                    }
                    GeometryReader { geo in
                        let w = max(24, geo.size.width)
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color.black.opacity(isDark ? 0.30 : 0.12)).frame(height: 5.5)
                            Capsule().fill(isDark ? Color.white : Color(red: 0.08, green: 0.14, blue: 0.24))
                                .frame(width: max(8, w * CGFloat(ratio)), height: 5.5)
                        }
                        .frame(height: 12)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { g in
                                    value.wrappedValue = max(0.0, min(1.0, Double(g.location.x / w)))
                                }
                        )
                    }
                    .frame(height: 12)
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7.5)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: isDark
                                    ? [Color(red: 0.84, green: 0.92, blue: 1.0).opacity(0.36), Color(red: 0.50, green: 0.62, blue: 0.78).opacity(0.24), Color(red: 0.18, green: 0.23, blue: 0.30).opacity(0.46)]
                                    : [Color.white.opacity(0.92), Color(red: 0.88, green: 0.92, blue: 0.97).opacity(0.84)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(isDark ? Color.white.opacity(0.26) : Color.white, lineWidth: 0.8)
                        .allowsHitTesting(false)
                )
            )
        }
        return AnyView(VStack(alignment: .leading, spacing: isObsidianCrystal ? 4 : 6) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: isObsidianCrystal ? 9.5 : 10, weight: .bold)).foregroundColor(tint)
                Text(label).font(.system(size: isObsidianCrystal ? 9.5 : 10, weight: .semibold)).foregroundColor(.primary)
                Spacer()
                Text(pctStr)
                    .font(.system(size: isObsidianCrystal ? 9.5 : 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.primary)
            }
            GeometryReader { geo in
                let w = max(24, geo.size.width)
                let thumbX = max(6, min(w - 6, w * CGFloat(ratio)))
                ZStack(alignment: .leading) {
                    HStack(spacing: 0) {
                        ForEach(0..<15, id: \.self) { i in
                            let lit = Double(i) / 14.0 <= ratio
                            Capsule()
                                .fill(lit ? tint.opacity(0.95) : (isDark ? Color.white.opacity(0.18) : Color.black.opacity(0.14)))
                                .frame(width: 1.6, height: i % 3 == 0 ? 7.0 : 4.2)
                            if i < 14 { Spacer(minLength: 0) }
                        }
                    }
                    Capsule()
                        .fill(tint)
                        .frame(width: thumbX, height: 2.5)
                        .shadow(color: tint.opacity(0.55), radius: 3)
                    Circle()
                        .fill(Color.white)
                        .frame(width: isObsidianCrystal ? 10 : 11, height: isObsidianCrystal ? 10 : 11)
                        .shadow(color: tint.opacity(0.65), radius: 4)
                        .offset(x: thumbX - (isObsidianCrystal ? 5.0 : 5.5))
                }
                .frame(height: isObsidianCrystal ? 12 : 14)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            let next = max(0.0, min(1.0, Double(g.location.x / w)))
                            value.wrappedValue = next
                        }
                )
            }
            .frame(height: isObsidianCrystal ? 13 : 14)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, isObsidianCrystal ? 7.0 : 7.5)
        .background(
            RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous)
                .fill(isDark ? Color(red: 0.056, green: 0.062, blue: 0.082).opacity(0.82) : Color(red: 0.945, green: 0.952, blue: 0.968))
        )
        .overlay(
            RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous)
                .stroke(tint.opacity(isDark ? 0.24 : 0.16), lineWidth: 0.6)
                .allowsHitTesting(false)
        ))
    }

    // MARK: - 6. 番茄钟与喝水提醒小组件（344×184 统一大尺寸）
    private var wellnessWidget: some View {
        let warm = Color(red: 1.0, green: 0.56, blue: 0.24)
        let total = max(1, actions.pomoPhase == "shortBreak" ? 300 : (actions.pomoPhase == "longBreak" ? 900 : 1500))
        let prog = actions.pomoRemainingSec > 0 ? max(0.06, min(1.0, 1.0 - Double(actions.pomoRemainingSec) / Double(total))) : 0.08
        let clockStr = actions.pomoRemainingSec > 0 ? actions.pomoFormatted : "25:00"
        return VStack(spacing: 10) {
            HStack {
                HStack(spacing: 6) {
                    smallIconWell("flame.fill", color: warm, size: 22, iconSize: 11)
                    Text(actions.pomoRemainingSec > 0 ? "深度专注中" : "番茄专注 & 喝水")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.primary)
                }
                Spacer()
                Button {
                    actions.drinkOneCup()
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: "drop.fill").font(.system(size: 9.5)).foregroundColor(.cyan)
                        Text("\(actions.waterCupsToday)/\(actions.waterDailyGoal) 杯 +1")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(Color.cyan.opacity(0.16)))
                    .foregroundColor(.primary)
                }
                .buttonStyle(.plain)
                .padding(.trailing, 48)
            }

            // 中央倒计时仪表条
            VStack(spacing: 8) {
                HStack(alignment: .center) {
                    if isOptic {
                        OpticDotMatrixText(text: clockStr, dotPitch: 3.1, color: isDark ? .white : .primary)
                    } else {
                        Text(clockStr)
                            .font(.system(size: 28, weight: .light, design: .rounded))
                            .monospacedDigit()
                            .foregroundColor(.primary)
                    }
                    Spacer()
                    smallBadge(actions.pomoRunning ? "进行中" : "待开始", tint: warm)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08))
                        Capsule().fill(warm).frame(width: max(12, geo.size.width * CGFloat(prog)))
                    }
                }
                .frame(height: 5)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(innerTileFill))
            .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(innerTileBorder, lineWidth: 0.6))

            HStack(spacing: 7) {
                Button {
                    if actions.pomoRemainingSec > 0 { actions.togglePomodoroPause() }
                    else { actions.startPomodoro(phase: "focus") }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: actions.pomoRunning ? "pause.fill" : "flame.fill").font(.system(size: 10))
                        Text(actions.pomoRemainingSec > 0 ? (actions.pomoRunning ? "暂停" : "继续") : "25m 专注")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundColor(primaryCtaFg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 7.5)
                    .background(Capsule().fill(primaryCtaFill))
                }
                .buttonStyle(.plain)

                Button { actions.startPomodoro(phase: "shortBreak") } label: {
                    Text("5m 短休")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
                        .background(Capsule().fill(innerTileFill))
                        .overlay(Capsule().stroke(innerTileBorder, lineWidth: 0.55))
                }
                .buttonStyle(.plain)

                Button { actions.startPomodoro(phase: "longBreak") } label: {
                    Text("15m 长休")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7.5)
                        .background(Capsule().fill(innerTileFill))
                        .overlay(Capsule().stroke(innerTileBorder, lineWidth: 0.55))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
    }

    // MARK: - 7. 剪贴板速查小组件（独立不叠放 · 右键自定义条数 · 历史/收藏双视图 · 图片缩略图+悬浮预览）
    private var clipboardWidget: some View {
        let showFav = !isPreviewMode && widgetManager.clipboardShowFavoritesOnly
        let limit = isPreviewMode ? 3 : widgetManager.clipboardHistoryLimit
        let pinnedItems = clipboard.history.filter { $0.pinned }
        let favCount = pinnedItems.count + clipboard.snippets.count
        let historyItems = Array(clipboard.history.prefix(limit))

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "doc.on.clipboard.fill")
                    .font(.system(size: 11))
                    .foregroundColor(displayKind.accentColor)
                Text("剪贴板")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)

                // 历史 / 收藏 一键切换胶囊
                HStack(spacing: 2) {
                    Button {
                        guard !isPreviewMode else { return }
                        widgetManager.setClipboardShowFavoritesOnly(false)
                    } label: {
                        Text("历史 \(limit)")
                            .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                            .foregroundColor(!showFav ? (isDark ? .white : .primary) : .secondary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(
                                Capsule().fill(!showFav ? displayKind.accentColor.opacity(isDark ? 0.30 : 0.20) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        guard !isPreviewMode else { return }
                        widgetManager.setClipboardShowFavoritesOnly(true)
                    } label: {
                        HStack(spacing: 2.5) {
                            Image(systemName: "star.fill")
                                .font(.system(size: 7.8, weight: .bold))
                                .foregroundColor(showFav ? Color(red: 1.0, green: 0.78, blue: 0.24) : Color(red: 1.0, green: 0.78, blue: 0.24).opacity(0.75))
                            Text(favCount > 0 ? "收藏 \(favCount)" : "收藏")
                                .font(.system(size: 9.2, weight: .semibold, design: .rounded))
                                .foregroundColor(showFav ? (isDark ? .white : .primary) : .secondary)
                        }
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(showFav ? Color(red: 1.0, green: 0.74, blue: 0.20).opacity(isDark ? 0.28 : 0.22) : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
                .padding(2)
                .background(Capsule().fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)))

                Spacer(minLength: 48)
            }
            .padding(.leading, isObsidianCrystal ? 6 : 0)

            if showFav {
                if pinnedItems.isEmpty && clipboard.snippets.isEmpty {
                    Spacer()
                    VStack(spacing: 5) {
                        Image(systemName: "star")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(Color(red: 1.0, green: 0.76, blue: 0.24).opacity(0.75))
                        Text("暂无收藏内容")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.primary.opacity(0.85))
                        Text("点击历史条目右侧 ★ 即可收藏到此处")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(pinnedItems) { item in
                                clipboardRowButton(item: item)
                            }
                            ForEach(clipboard.snippets) { sn in
                                clipboardSnippetRowButton(snippet: sn)
                            }
                        }
                    }
                }
            } else {
                if historyItems.isEmpty {
                    Spacer()
                    Text("暂无剪贴板记录")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                    Spacer()
                } else if limit <= 3 {
                    VStack(spacing: 5) {
                        ForEach(historyItems) { item in
                            clipboardRowButton(item: item)
                        }
                    }
                } else {
                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(spacing: 5) {
                            ForEach(historyItems) { item in
                                clipboardRowButton(item: item)
                            }
                        }
                        .padding(.bottom, isObsidianCrystal ? 4 : 0)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
        }
        .padding(.horizontal, isObsidianCrystal ? 11 : 13)
        .padding(.vertical, isObsidianCrystal ? 10 : 13)
    }

    private func clipboardSnippetRowButton(snippet: QuickSnippet) -> some View {
        let rowBg: Color = innerTileFill
        let rowR: CGFloat = min(14, innerTileCorner)
        return Button {
            guard !isPreviewMode else { return }
            clipboard.copyPlain(snippet.body)
            actions.showToast("已复制收藏片段：\(snippet.title)")
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "bookmark.fill")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.76, blue: 0.24))
                    .frame(width: 16)
                VStack(alignment: .leading, spacing: 1) {
                    Text(snippet.title)
                        .font(.system(size: 10.2, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(ClipboardManager.previewText(for: snippet.body))
                        .font(.system(size: 9.2, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("片段")
                    .font(.system(size: 8.2, weight: .semibold))
                    .foregroundColor(Color(red: 1.0, green: 0.78, blue: 0.28))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(Color(red: 1.0, green: 0.74, blue: 0.20).opacity(isDark ? 0.16 : 0.14)))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .background(RoundedRectangle(cornerRadius: rowR, style: .continuous).fill(rowBg))
            .overlay(RoundedRectangle(cornerRadius: rowR, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))
        }
        .buttonStyle(.plain)
    }

    private func clipboardRowButton(item: ClipboardItem) -> some View {
        let rowBg: Color = innerTileFill
        let rowR: CGFloat = min(14, innerTileCorner)
        if item.kind == "image" {
            let cleanLabel = item.content.hasPrefix("图片 ") ? String(item.content.dropFirst(3)) : item.content
            return AnyView(
                HStack(spacing: 7) {
                    Button {
                        guard !isPreviewMode else { return }
                        ClipboardImagePreviewController.shared.present(item: item, clipboard: clipboard, actions: actions, vault: vault)
                    } label: {
                        ClipboardThumbImageView(
                            clipboard: clipboard,
                            item: item,
                            width: 44,
                            height: 30,
                            cornerRadius: 6,
                            isDark: isDark
                        )
                    }
                    .buttonStyle(.plain)
                    .help("点击查看大图预览（支持贴图 / OCR / 翻译 / 存 Vault）")

                    Button {
                        guard !isPreviewMode else { return }
                        if clipboard.copyImageItem(item) {
                            actions.showToast("已复制图片到剪贴板")
                        } else {
                            actions.showToast("图片文件已失效")
                        }
                    } label: {
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(cleanLabel)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Text("图片 · 点击复制原图")
                                .font(.system(size: 8.8))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button {
                        guard !isPreviewMode else { return }
                        let willPin = !item.pinned
                        clipboard.togglePin(item.id)
                        actions.showToast(willPin ? "已收藏该图片" : "已取消收藏")
                    } label: {
                        Image(systemName: item.pinned ? "star.fill" : "star")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(item.pinned ? Color(red: 1.0, green: 0.78, blue: 0.24) : .secondary.opacity(0.65))
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                    .help(item.pinned ? "取消收藏" : "收藏此图片")

                    Button {
                        guard !isPreviewMode else { return }
                        ClipboardImagePreviewController.shared.present(item: item, clipboard: clipboard, actions: actions, vault: vault)
                    } label: {
                        Image(systemName: "eye.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(displayKind.accentColor)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(displayKind.accentColor.opacity(isDark ? 0.16 : 0.12)))
                    }
                    .buttonStyle(.plain)
                    .help("悬浮大图预览")
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4.5)
                .background(RoundedRectangle(cornerRadius: rowR, style: .continuous).fill(rowBg))
                .overlay(RoundedRectangle(cornerRadius: rowR, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))
                .contextMenu {
                    Button("查看大图预览") {
                        ClipboardImagePreviewController.shared.present(item: item, clipboard: clipboard, actions: actions, vault: vault)
                    }
                    Button("复制原图到剪贴板") {
                        if clipboard.copyImageItem(item) { actions.showToast("已复制图片到剪贴板") }
                    }
                    Button(item.pinned ? "取消收藏" : "加入收藏") {
                        let willPin = !item.pinned
                        clipboard.togglePin(item.id)
                        actions.showToast(willPin ? "已收藏该图片" : "已取消收藏")
                    }
                    Divider()
                    Button("贴图与标注 (Snipaste)") {
                        if let url = clipboard.imageURL(for: item) {
                            PinCaptureManager.shared.pinImageFile(at: url, vault: vault, actions: actions)
                        }
                    }
                    Button("OCR 识别图片文字") {
                        if let url = clipboard.imageURL(for: item) {
                            actions.ocrImageFile(url, clipboard: clipboard)
                        }
                    }
                    Button("识别并翻译") {
                        if let url = clipboard.imageURL(for: item) {
                            actions.translateImageFile(url) {
                                actions.presentQuickTranslatorPanel(clipboard: clipboard, autoTranslate: true)
                            }
                        }
                    }
                    Button("存入 3D Vault") {
                        if let url = clipboard.imageURL(for: item) {
                            vault.importFiles([url]) { msg in actions.showToast(msg) }
                        }
                    }
                }
            )
        }

        let iconName: String = item.kind == "url" ? "link" : (item.kind == "file" ? "doc.fill" : "text.alignleft")
        let rowText: String = ClipboardManager.previewText(for: item.content)
        return AnyView(
            HStack(spacing: 6) {
                Button {
                    guard !isPreviewMode else { return }
                    clipboard.copyPlain(item.content)
                    actions.showToast("已复制到剪贴板")
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: iconName)
                            .font(.system(size: 9.8, weight: .semibold))
                            .foregroundColor(displayKind.accentColor)
                            .frame(width: 16)
                        Text(rowText)
                            .font(.system(size: 10.5))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Button {
                    guard !isPreviewMode else { return }
                    let willPin = !item.pinned
                    clipboard.togglePin(item.id)
                    actions.showToast(willPin ? "已加入收藏" : "已取消收藏")
                } label: {
                    Image(systemName: item.pinned ? "star.fill" : "star")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(item.pinned ? Color(red: 1.0, green: 0.78, blue: 0.24) : .secondary.opacity(0.60))
                        .frame(width: 20, height: 20)
                }
                .buttonStyle(.plain)
                .help(item.pinned ? "取消收藏" : "收藏此内容")
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6.5)
            .background(RoundedRectangle(cornerRadius: rowR, style: .continuous).fill(rowBg))
            .overlay(RoundedRectangle(cornerRadius: rowR, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))
            .contextMenu {
                Button("复制到剪贴板") {
                    clipboard.copyPlain(item.content)
                    actions.showToast("已复制到剪贴板")
                }
                Button(item.pinned ? "取消收藏" : "加入收藏") {
                    let willPin = !item.pinned
                    clipboard.togglePin(item.id)
                    actions.showToast(willPin ? "已加入收藏" : "已取消收藏")
                }
                Divider()
                Button("删除此条记录") {
                    clipboard.removeItem(item.id)
                }
            }
        )
    }

    // MARK: - 8. 3D Vault 拖放速存小组件
    private var vaultDropWidget: some View {
        let dummyTarget = Binding<Bool>(get: { false }, set: { _ in })
        return ZStack {
            NativeFileDropOverlay(isTargeted: dummyTarget) { urls in
                vault.importFiles(urls) { msg in
                    actions.showToast(msg)
                }
            }
            VStack(spacing: 8) {
                HStack(spacing: 7) {
                    Image(systemName: "archivebox.fill").font(.system(size: 13)).foregroundColor(displayKind.accentColor)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("3D Vault 速存槽")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.primary)
                        Text("\(vault.activeCount) 项 · \(vault.totalSizeText)")
                            .font(.system(size: 9.8, design: .monospaced))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }

                HStack {
                    Text("直接拖入桌面文件/文件夹自动入库")
                        .font(.system(size: 10))
                        .foregroundColor(isOptic ? .primary.opacity(0.84) : .secondary)
                    Spacer()
                    Button {
                        vault.openVaultApp()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "cube.fill").font(.system(size: 9.5, weight: .bold))
                            Text("打开 Vault").font(.system(size: 10, weight: .bold))
                        }
                        .foregroundColor(primaryCtaFg)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(primaryCtaFill))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(
                    Group {
                        if isOptic {
                            OpticRefractivePillBackground(isDark: isDark)
                        } else {
                            RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous)
                                .strokeBorder(displayKind.accentColor.opacity(0.50), style: StrokeStyle(lineWidth: 1, dash: [5, 3]))
                        }
                    }
                )
            }
            .padding(13)
        }
    }

    // MARK: - 8B. Vault 收藏文件小组件（大尺寸 2×1 列表点击直开 & 小尺寸 1×1 精选速开，支持滚轮浏览全部收藏文件）
    private var vaultStarredWidget: some View {
        let amber = Color(red: 1.0, green: 0.60, blue: 0.12)
        let files = vault.starredFiles
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5.5) {
                Image(systemName: "star.fill")
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundColor(amber)
                Text("Vault 收藏文件")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                Button {
                    guard !isPreviewMode else { return }
                    vault.refresh()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 8.8, weight: .semibold))
                        .foregroundColor(.secondary)
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(innerTileFill))
                }
                .buttonStyle(.plain)
                .help("刷新收藏文件列表")
                Spacer(minLength: 8)
                smallBadge("\(files.count) 个", tint: amber)
            }
            .padding(.leading, isObsidianCrystal ? 4 : 0)

            if files.isEmpty {
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    ZStack {
                        Circle()
                            .fill(amber.opacity(isDark ? 0.18 : 0.14))
                            .frame(width: 34, height: 34)
                        Image(systemName: "star.slash")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(amber)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("暂无 Vault 收藏文件")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(.primary)
                        Text("在 3D Vault 中点亮文件星标后将自动同步到桌面")
                            .font(.system(size: 9.2))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    Button {
                        guard !isPreviewMode else { return }
                        vault.openVaultApp()
                    } label: {
                        Text("打开 Vault")
                            .font(.system(size: 9.6, weight: .bold))
                            .foregroundColor(primaryCtaFg)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(primaryCtaFill))
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 10)
                .background(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(innerTileFill))
                .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(innerTileBorder, lineWidth: 0.6))
                Spacer(minLength: 0)
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 5) {
                        ForEach(files) { item in
                            Button {
                                guard !isPreviewMode else { return }
                                vault.previewItemStandalone(item)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: "star.fill")
                                        .font(.system(size: 10.5, weight: .bold))
                                        .foregroundColor(amber)
                                        .shadow(color: amber.opacity(isDark ? 0.45 : 0.20), radius: 2)
                                    Text(item.name)
                                        .font(.system(size: 10.8, weight: .semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                    Spacer(minLength: 6)
                                    Text(SystemMonitor.formatBytes(item.size))
                                        .font(.system(size: 9.6, weight: .medium, design: .monospaced))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6.2)
                                .background(
                                    RoundedRectangle(cornerRadius: isObsidianCrystal ? 11 : min(12, innerTileCorner), style: .continuous)
                                        .fill(innerTileFill)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: isObsidianCrystal ? 11 : min(12, innerTileCorner), style: .continuous)
                                        .stroke(innerTileBorder, lineWidth: 0.55)
                                )
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .help("点击独立预览/编辑「\(item.name)」· 右键可用系统默认应用打开")
                            .contextMenu {
                                Button("独立预览 / 编辑（Vault 预览页）") {
                                    vault.previewItemStandalone(item)
                                }
                                Button("用系统默认应用打开") {
                                    vault.openItem(item)
                                    actions.showToast("正在打开 \(item.name)")
                                }
                                Button("在访达中显示") {
                                    vault.revealItemInFinder(item)
                                }
                                Button("复制文件名") {
                                    clipboard.copyPlain(item.name)
                                    actions.showToast("已复制文件名：\(item.name)")
                                }
                                Divider()
                                Button("刷新收藏列表") {
                                    vault.refresh()
                                }
                                Button("打开 3D Vault 主界面…") {
                                    vault.openVaultApp()
                                }
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12)
    }

    private var vaultStarredSmallWidget: some View {
        let amber = Color(red: 1.0, green: 0.60, blue: 0.12)
        let files = Array(vault.starredFiles.prefix(3))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("收藏文件")
                        .font(.system(size: 11.2, weight: .bold))
                        .foregroundColor(.primary)
                    HStack(alignment: .firstTextBaseline, spacing: 5) {
                        OpticDotMatrixText(
                            text: String(format: "%02d", vault.starredFiles.count),
                            dotPitch: 2.15,
                            color: isDark ? .white : .primary
                        )
                        Text("星标")
                            .font(.system(size: 8.8, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 2)
                smallBadge("Vault", tint: amber)
            }

            if files.isEmpty {
                Spacer(minLength: 0)
                Button {
                    guard !isPreviewMode else { return }
                    vault.openVaultApp()
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: "star")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(amber)
                        Text("去 Vault 收藏文件")
                            .font(.system(size: 9.6, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(innerTileFill))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
            } else {
                VStack(spacing: 4.5) {
                    ForEach(files) { item in
                        Button {
                            guard !isPreviewMode else { return }
                            vault.previewItemStandalone(item)
                        } label: {
                            HStack(spacing: 5.5) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 8.8, weight: .bold))
                                    .foregroundColor(amber)
                                Text(item.name)
                                    .font(.system(size: 9.6, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: 2)
                                Text(SystemMonitor.formatBytes(item.size).replacingOccurrences(of: " ", with: ""))
                                    .font(.system(size: 8.2, weight: .medium, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 5.5)
                            .background(RoundedRectangle(cornerRadius: 9.5, style: .continuous).fill(innerTileFill))
                            .overlay(RoundedRectangle(cornerRadius: 9.5, style: .continuous).stroke(innerTileBorder, lineWidth: 0.5))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help("点击独立预览/编辑「\(item.name)」")
                        .contextMenu {
                            Button("独立预览 / 编辑（Vault 预览页）") {
                                vault.previewItemStandalone(item)
                            }
                            Button("用系统默认应用打开") {
                                vault.openItem(item)
                                actions.showToast("正在打开 \(item.name)")
                            }
                            Button("在访达中显示") {
                                vault.revealItemInFinder(item)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(12)
    }

    // MARK: - 9. 局域网快传小组件
    private var lanShareWidget: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(lanShare.isRunning ? Color(red: 0.22, green: 0.88, blue: 0.60) : .orange).frame(width: 7, height: 7)
                Text("局域网快传")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.primary)
                Button {
                    if !lanShare.shareURLString.isEmpty {
                        clipboard.copyPlain(lanShare.shareURLString)
                        actions.showToast("已复制网页链接：\(lanShare.shareURLString)")
                    }
                } label: {
                    Text("复制链接")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                }
                .buttonStyle(.plain)
                Spacer(minLength: 44)
            }

            if lanShare.peers.isEmpty {
                VStack(spacing: 8) {
                    HStack(spacing: 10) {
                        ZStack {
                            Circle()
                                .fill(displayKind.accentColor.opacity(isDark ? 0.20 : 0.14))
                                .frame(width: 38, height: 38)
                                .overlay(Circle().stroke(displayKind.accentColor.opacity(0.42), lineWidth: 0.7))
                            Image(systemName: "antenna.radiowaves.left.and.right")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundColor(displayKind.accentColor)
                        }
                        VStack(alignment: .leading, spacing: 2.5) {
                            Text("本机局域网通道已就绪")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(.primary)
                            Text(lanShare.shareURLString.isEmpty ? "同 Wi-Fi 设备扫码或打开链接即可秒传" : lanShare.shareURLString)
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 11)
                    .padding(.vertical, 10)
                    .background(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(innerTileFill))
                    .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(innerTileBorder, lineWidth: 0.65))

                    HStack(spacing: 7) {
                        Button {
                            if !lanShare.shareURLString.isEmpty {
                                clipboard.copyPlain(lanShare.shareURLString)
                                actions.showToast("已复制互传网页链接：\(lanShare.shareURLString)")
                            } else {
                                actions.showToast("正在初始化局域网链接…")
                            }
                        } label: {
                            HStack(spacing: 4.5) {
                                Image(systemName: "link").font(.system(size: 10, weight: .bold))
                                Text("复制互传链接").font(.system(size: 10.5, weight: .bold))
                            }
                            .foregroundColor(primaryCtaFg)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(Capsule().fill(primaryCtaFill))
                        }
                        .buttonStyle(.plain)

                        Button {
                            if let url = URL(string: lanShare.shareURLString), !lanShare.shareURLString.isEmpty {
                                NSWorkspace.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "globe").font(.system(size: 10, weight: .semibold))
                                Text("网页端").font(.system(size: 10.2, weight: .semibold))
                            }
                            .foregroundColor(.primary)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Capsule().fill(innerTileFill))
                            .overlay(Capsule().stroke(innerTileBorder, lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 5.5) {
                    ForEach(Array(lanShare.peers.prefix(3))) { peer in
                        let dummy = Binding<Bool>(get: { false }, set: { _ in })
                        ZStack {
                            NativeFileDropOverlay(isTargeted: dummy) { urls in
                                lanShare.sendFiles(urls, to: peer)
                            }
                            HStack(spacing: 8) {
                                Image(systemName: peer.isWebPeer ? "globe" : "laptopcomputer")
                                    .font(.system(size: 11))
                                    .foregroundColor(displayKind.accentColor)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(peer.name).font(.system(size: 11, weight: .semibold)).foregroundColor(.primary).lineLimit(1)
                                    Text("\(peer.isWebPeer ? "网页端" : "客户端") · 拖文件发送").font(.system(size: 9)).foregroundColor(.secondary)
                                }
                                Spacer()
                                Button {
                                    lanShare.pickAndSendFiles(to: peer)
                                } label: {
                                    Text("发送")
                                        .font(.system(size: 9.8, weight: .bold))
                                        .foregroundColor(primaryCtaFg)
                                        .padding(.horizontal, 9)
                                        .padding(.vertical, 4)
                                        .background(Capsule().fill(primaryCtaFill))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(innerTileFill))
                            .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))
                        }
                    }
                }
            }
        }
        .padding(13)
    }

    // MARK: - 10. 常用应用速启小组件
    private var appLauncherWidget: some View {
        let apps = Array(appLauncher.sortedFilteredApps(query: "", filter: "全部").prefix(8))
        let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        return VStack(alignment: .leading, spacing: isObsidianCrystal ? 6 : 8) {
            HStack(spacing: 5) {
                Image(systemName: "square.grid.2x2.fill").font(.system(size: 10.5)).foregroundColor(displayKind.accentColor)
                Text("常用应用速启")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
            }
            .padding(.leading, isObsidianCrystal ? 6 : 0)

            if apps.isEmpty {
                Spacer()
                Text("正在加载应用列表…").font(.system(size: 10.5)).foregroundColor(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                LazyVGrid(columns: cols, spacing: isObsidianCrystal ? 6 : 8) {
                    ForEach(apps) { app in
                        Button {
                            appLauncher.launch(app)
                        } label: {
                            VStack(spacing: 3) {
                                Image(nsImage: appLauncher.icon(for: app.path))
                                    .resizable()
                                    .frame(width: isObsidianCrystal ? 25 : 28, height: isObsidianCrystal ? 25 : 28)
                                Text(appLauncher.displayName(for: app))
                                    .font(.system(size: 9.0, weight: .medium))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, isObsidianCrystal ? 3.5 : 4)
                            .background(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).fill(innerTileFill))
                            .overlay(RoundedRectangle(cornerRadius: innerTileCorner, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(.horizontal, isObsidianCrystal ? 12 : 13)
        .padding(.vertical, isObsidianCrystal ? 11 : 13)
    }

    // MARK: - 11. AI Token 剩余量 / 余额桌面小组件（光纹琉璃下呈现冰蓝棱纹主焦 + 右侧瓷白/雾面双鹅卵石）
    private var aiTokenWidget: some View {
        let pct = max(0.0, min(1.0, aiToken.remainingPercent))
        let pctInt = Int(round(pct * 100))
        let ringColor: Color = pct < 0.15 ? Color(red: 1.0, green: 0.42, blue: 0.36) : (pct < 0.35 ? .orange : Color(red: 0.25, green: 0.90, blue: 0.52))

        if isOptic {
            return AnyView(
                HStack(spacing: 9) {
                    ZStack {
                        let aiTint: Color = pct < 0.15
                            ? Color(red: 0.98, green: 0.42, blue: 0.40)
                            : (pct < 0.35 ? Color(red: 0.96, green: 0.68, blue: 0.32) : Color(red: 0.44, green: 0.70, blue: 1.0))
                        OpticFlutedGlassSurface(cornerRadius: 20, tint: aiTint, ridgePitch: 4.6)
                        VStack(spacing: 4) {
                            Text(aiToken.provider.title)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.84))
                                .lineLimit(1)
                            OpticDotMatrixText(text: "\(pctInt)%", dotPitch: 3.3, color: .white)
                            Text("周额度剩余")
                                .font(.system(size: 8.8))
                                .foregroundColor(.white.opacity(0.60))
                        }
                        .padding(.horizontal, 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                    VStack(spacing: 7) {
                        Button { aiToken.refreshNow() } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(Color.white)
                                OpticCornerDotsOverlay(color: Color(red: 0.08, green: 0.14, blue: 0.24).opacity(0.45), inset: 6.5, dotSize: 2.0)
                                HStack(spacing: 4) {
                                    Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
                                    Text(aiToken.isRefreshing ? "刷新中" : "刷新").font(.system(size: 10.5, weight: .bold))
                                }
                                .foregroundColor(Color(red: 0.08, green: 0.14, blue: 0.24))
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.plain)

                        Button { onOpenSettings(.aiAndAbout) } label: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(innerTileFill)
                                    .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).stroke(innerTileBorder, lineWidth: 0.7))
                                OpticCornerDotsOverlay(color: Color.white.opacity(0.55), inset: 6.5, dotSize: 2.0)
                                HStack(spacing: 4) {
                                    Image(systemName: "slider.horizontal.3").font(.system(size: 10, weight: .semibold))
                                    Text("配置").font(.system(size: 10.5, weight: .semibold))
                                }
                                .foregroundColor(.primary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(width: 96)
                }
                .padding(10)
            )
        }

        return AnyView(HStack(spacing: 12) {
            ZStack {
                Circle().stroke(ringColor.opacity(0.22), lineWidth: 5)
                Circle()
                    .trim(from: 0, to: CGFloat(max(0.04, min(1.0, pct))))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(pctInt)%")
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundColor(.primary)
            }
            .frame(width: 58, height: 58)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4.5) {
                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .bold)).foregroundColor(displayKind.accentColor)
                    Text(aiToken.provider.title)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
                .padding(.trailing, 46)
                Text(aiToken.lastError.isEmpty ? aiToken.detailText : aiToken.lastError)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(2)

                HStack(spacing: 6) {
                    Button {
                        aiToken.refreshNow()
                    } label: {
                        Text(aiToken.isRefreshing ? "刷新中" : "刷新")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.primary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(innerTileFill))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onOpenSettings(.aiAndAbout)
                    } label: {
                        Text("配置 AI 软件")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(displayKind.accentColor)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(displayKind.accentColor.opacity(0.16)))
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12))
    }

    // MARK: - 12. 系统清理助手桌面小组件（缓存扫描 · 废纸篓 · 一键释放空间）
    private var cleanerWidget: some View {
        let mint = Color(red: 0.18, green: 0.84, blue: 0.64)
        let topCats = Array(cleaner.categories.filter { $0.sizeBytes > 0 || $0.itemCount > 0 }.prefix(3))
        let maxBytes = max(Int64(1), topCats.first?.sizeBytes ?? 1)
        let trashCat = cleaner.categories.first(where: { $0.id == "trash" })

        if isOptic {
            let sizeStr = cleaner.totalReclaimableBytes > 0
                ? SystemMonitor.formatBytes(cleaner.totalReclaimableBytes)
                    .replacingOccurrences(of: " ", with: "")
                    .replacingOccurrences(of: "GB", with: "G")
                    .replacingOccurrences(of: "MB", with: "M")
                    .replacingOccurrences(of: "KB", with: "K")
                : "0M"
            return AnyView(
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        smallIconWell("sparkles.rectangle.stack.fill", color: mint, size: 22, iconSize: 11)
                        Text("系统清理")
                            .font(.system(size: 12, weight: .bold))
                            .foregroundColor(.primary)
                        if !topCats.isEmpty {
                            smallBadge("\(topCats.count) 项可清", tint: mint)
                        }
                        Button {
                            cleaner.scanCaches { actions.showToast("系统清理扫描完成") }
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9.8, weight: .semibold))
                                .foregroundColor(.primary.opacity(0.84))
                                .frame(width: 21, height: 21)
                                .background(Circle().fill(innerTileFill))
                        }
                        .buttonStyle(.plain)
                        Spacer(minLength: 48)
                    }

                    // 中间雾面数据卡 + 圆点阵释放空间大字 + 三段色条
                    VStack(spacing: 7) {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 2.5) {
                                Text(cleaner.lastScanAt == nil ? "点击下方扫描可清理缓存" : "预计可安全释放空间")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.primary)
                                Text(topCats.map(\.name).joined(separator: " · ").isEmpty ? "缓存 · 日志 · 废纸篓" : topCats.map(\.name).joined(separator: " · "))
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if cleaner.totalReclaimableBytes > 0 {
                                OpticDotMatrixText(text: sizeStr, dotPitch: 2.55, color: isDark ? .white : .primary)
                            } else {
                                Text(cleaner.lastScanAt == nil ? "待扫描" : "很干净")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(mint)
                            }
                        }
                        HStack(spacing: 3) {
                            Capsule().fill(mint).frame(height: 4)
                            Capsule().fill(Color.orange.opacity(0.85)).frame(width: 52, height: 4)
                            Capsule().fill(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)).frame(width: 34, height: 4)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(innerTileFill))
                    .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).stroke(innerTileBorder, lineWidth: 0.65))

                    HStack(spacing: 7) {
                        Button {
                            if cleaner.lastScanAt == nil || cleaner.categories.isEmpty {
                                cleaner.scanCaches {
                                    cleaner.cleanSelectedCaches { msg in actions.showToast(msg) }
                                }
                            } else {
                                cleaner.cleanSelectedCaches { msg in actions.showToast(msg) }
                            }
                        } label: {
                            HStack(spacing: 4.5) {
                                Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
                                Text(cleaner.isCleaning ? "清理中…" : "一键安全清理")
                                    .font(.system(size: 10.5, weight: .bold))
                            }
                            .foregroundColor(primaryCtaFg)
                            .frame(maxWidth: .infinity)
                            .frame(height: 31)
                            .background(Capsule().fill(primaryCtaFill))
                        }
                        .buttonStyle(.plain)

                        Button {
                            DispatchQueue.global(qos: .userInitiated).async {
                                let res = SystemMonitor.emptyTrashSync()
                                DispatchQueue.main.async {
                                    actions.showToast(res.removed > 0 || res.freedBytes > 0 ? "已清空废纸篓（释放 \(SystemMonitor.formatBytes(res.freedBytes))）" : "废纸篓已空")
                                    cleaner.scanCaches()
                                }
                            }
                        } label: {
                            let tLabel = (trashCat?.itemCount ?? 0) > 0 ? "废纸篓(\(trashCat!.itemCount))" : "清废纸篓"
                            Text(tLabel)
                                .font(.system(size: 10.2, weight: .semibold))
                                .foregroundColor(.primary)
                                .padding(.horizontal, 12)
                                .frame(height: 31)
                                .background(Capsule().fill(innerTileFill))
                                .overlay(Capsule().stroke(innerTileBorder, lineWidth: 0.6))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 13)
                .padding(.vertical, 12)
            )
        }

        return AnyView(VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundColor(mint)
                Text("系统清理")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.primary)
                if cleaner.totalReclaimableBytes > 0 {
                    Text(SystemMonitor.formatBytes(cleaner.totalReclaimableBytes))
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundColor(mint)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(mint.opacity(0.16)))
                }
                Button {
                    cleaner.scanCaches {
                        actions.showToast("系统清理扫描完成")
                    }
                } label: {
                    Group {
                        if cleaner.isScanningCaches {
                            ProgressView().scaleEffect(0.45).frame(width: 14, height: 14)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 9.8, weight: .semibold))
                                .foregroundColor(.primary.opacity(0.82))
                        }
                    }
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(innerTileFill))
                }
                .buttonStyle(.plain)
                .help("重新扫描可清理缓存与废纸篓")
                Spacer(minLength: 46)
            }

            if topCats.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: cleaner.lastScanAt == nil ? "magnifyingglass.circle.fill" : "checkmark.seal.fill")
                        .font(.system(size: 18))
                        .foregroundColor(mint)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(cleaner.lastScanAt == nil ? "尚未扫描本机缓存" : "磁盘状态很干净")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(.primary)
                        Text(cleaner.lastScanAt == nil ? "点击下方扫描缓存、日志与废纸篓" : "暂无大体积冗余缓存需要清理")
                            .font(.system(size: 9.8))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }
                .frame(maxHeight: .infinity)
            } else {
                VStack(spacing: 5.5) {
                    ForEach(topCats) { cat in
                        let frac = max(0.08, min(1.0, Double(cat.sizeBytes) / Double(maxBytes)))
                        HStack(spacing: 7) {
                            Image(systemName: cat.symbol)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(mint)
                                .frame(width: 13)
                            Text(cat.name)
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            ZStack(alignment: .leading) {
                                Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)).frame(width: 44, height: 4)
                                Capsule().fill(mint).frame(width: 44 * CGFloat(frac), height: 4)
                            }
                            Text(cat.sizeBytes > 0 ? SystemMonitor.formatBytes(cat.sizeBytes) : "\(cat.itemCount) 项")
                                .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(width: 52, alignment: .trailing)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Button {
                    if cleaner.lastScanAt == nil || cleaner.categories.isEmpty {
                        cleaner.scanCaches {
                            cleaner.cleanSelectedCaches { msg in actions.showToast(msg) }
                        }
                    } else {
                        cleaner.cleanSelectedCaches { msg in actions.showToast(msg) }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "sparkles").font(.system(size: 9.5, weight: .bold))
                        Text(cleaner.isCleaning ? "清理中…" : "一键清缓存")
                            .font(.system(size: 10.2, weight: .bold))
                    }
                    .foregroundColor(primaryCtaFg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6.5)
                    .background(Capsule().fill(primaryCtaFill))
                }
                .buttonStyle(.plain)

                Button {
                    DispatchQueue.global(qos: .userInitiated).async {
                        let res = SystemMonitor.emptyTrashSync()
                        DispatchQueue.main.async {
                            actions.showToast(res.removed > 0 || res.freedBytes > 0 ? "已清空废纸篓（释放 \(SystemMonitor.formatBytes(res.freedBytes))）" : "废纸篓已空")
                            cleaner.scanCaches()
                        }
                    }
                } label: {
                    let tLabel = (trashCat?.itemCount ?? 0) > 0 ? "清废纸篓(\(trashCat!.itemCount))" : "清废纸篓"
                    Text(tLabel)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6.5)
                        .background(Capsule().fill(innerTileFill))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 13)
        .padding(.vertical, 12))
    }

    private func formatTime(_ sec: Double) -> String {
        let s = max(0, Int(sec))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    // MARK: - ═══════════════════════════════════════════════════════
    // MARK: - 12 款精雕小尺寸（1×1，184×184pt）桌面小组件视图
    // MARK: - ═══════════════════════════════════════════════════════

    @ViewBuilder
    private func smallBadge(_ text: String, tint: Color? = nil) -> some View {
        if isObsidianCrystal {
            ObsidianStatusPill(text: text, barColor: tint ?? (isDark ? .white : Color(red: 0.12, green: 0.56, blue: 1.0)), isDark: isDark)
        } else {
        Text(text)
            .font(.system(size: 9.2, weight: .semibold))
            .foregroundColor(tint ?? (isDark ? .white.opacity(0.86) : .primary.opacity(0.76)))
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(
                    tint != nil
                        ? tint!.opacity(isDark ? 0.18 : 0.14)
                        : (isDark ? Color.black.opacity(0.36) : Color.black.opacity(0.06))
                )
            )
            .overlay(
                Capsule().stroke(
                    tint != nil ? tint!.opacity(0.28) : (isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.06)),
                    lineWidth: 0.5
                )
            )
        }
    }

    private func smallIconWell(_ symbol: String, color: Color, size: CGFloat = 28, iconSize: CGFloat = 12.5, filled: Bool = false) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.34, style: .continuous)
                .fill(filled ? color : color.opacity(isDark ? 0.20 : 0.14))
            Image(systemName: symbol)
                .font(.system(size: iconSize, weight: .semibold))
                .foregroundColor(filled ? .white : color)
        }
        .frame(width: size, height: size)
    }

    // 1. 音乐播放器 1×1（全幅专辑封面 + 顶部磨砂歌名胶囊 + 底部进度条与 3 枚半透圆控键）
    private var musicSmallWidget: some View {
        let accent = music.hasActiveTrack ? music.artworkAccent : Color(red: 0.36, green: 0.64, blue: 1.0)
        return ZStack {
            if music.hasActiveTrack {
                // 非晶框风格时保留 174×174 圆角全幅封面；晶框液态玻璃风格已由 cardBackdropLayer 羽化内枕精确承载，彻底消除方框切边！
                if !isObsidianCrystal {
                    Group {
                        if let art = music.artworkImage {
                            Image(nsImage: art)
                                .resizable()
                                .aspectRatio(contentMode: .fill)
                        } else {
                            LinearGradient(
                                colors: [accent.opacity(0.88), Color(red: 0.14, green: 0.16, blue: 0.22)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        }
                    }
                    .frame(width: 174, height: 174)
                    .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                    .overlay(
                        LinearGradient(
                            colors: [Color.black.opacity(0.26), Color.clear, Color.black.opacity(0.68)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 23, style: .continuous))
                    )
                }

                VStack(spacing: 0) {
                    // 顶部悬浮磨砂歌名胶囊 + 来源/耳机圆标
                    HStack(spacing: 5) {
                        HStack(spacing: 5) {
                            Group {
                                if let art = music.artworkImage {
                                    Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                                } else {
                                    Circle().fill(accent.opacity(0.6))
                                        .overlay(Image(systemName: "music.note").font(.system(size: 9, weight: .bold)).foregroundColor(.white))
                                }
                            }
                            .frame(width: 22, height: 22)
                            .clipShape(Circle())

                            VStack(alignment: .leading, spacing: 0.5) {
                                Text(music.title)
                                    .font(.system(size: 9.8, weight: .bold))
                                    .foregroundColor(.white)
                                    .lineLimit(1)
                                Text(music.artist.isEmpty ? music.source.rawValue : music.artist)
                                    .font(.system(size: 8.2))
                                    .foregroundColor(.white.opacity(0.78))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.leading, 3)
                        .padding(.trailing, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.black.opacity(0.46)))
                        .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 0.5))

                        Button {
                            music.openPlayerApp()
                        } label: {
                            Image(systemName: "music.note.list")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundColor(.white)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(Color.black.opacity(0.44)))
                                .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.5))
                        }
                        .buttonStyle(.plain)
                        .help("打开当前播放器")
                    }

                    Spacer()

                    // 底部时间 + 进度条 + 3 枚半透圆控键
                    VStack(spacing: 6) {
                        let rem = max(0, music.durationSec - music.elapsedSec)
                        let prog = music.durationSec > 1 ? min(1.0, max(0.0, music.elapsedSec / music.durationSec)) : 0.0
                        HStack {
                            Text(formatTime(music.elapsedSec))
                            Spacer()
                            Text("-\(formatTime(rem))")
                        }
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundColor(.white.opacity(0.92))

                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.28)).frame(height: 3.5)
                                Capsule().fill(Color.white).frame(width: max(6, geo.size.width * CGFloat(prog)), height: 3.5)
                            }
                            .frame(height: 10)
                            .contentShape(Rectangle())
                            .onTapGesture { loc in
                                music.seek(to: Double(max(0, min(1, loc.x / max(1, geo.size.width)))))
                            }
                        }
                        .frame(height: 10)

                        HStack(spacing: 12) {
                            Button { music.previousTrack() } label: {
                                Image(systemName: "backward.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(Color.black.opacity(0.46)))
                                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)

                            Button { music.togglePlayPause() } label: {
                                Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                                    .font(.system(size: 13, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Color.black.opacity(0.54)))
                                    .overlay(Circle().stroke(Color.white.opacity(0.28), lineWidth: 0.7))
                            }
                            .buttonStyle(.plain)

                            Button { music.nextTrack() } label: {
                                Image(systemName: "forward.fill")
                                    .font(.system(size: 11, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 30, height: 30)
                                    .background(Circle().fill(Color.black.opacity(0.46)))
                                    .overlay(Circle().stroke(Color.white.opacity(0.18), lineWidth: 0.5))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
            } else {
                // 无播放状态：简洁精致一键启动音乐
                VStack(spacing: 10) {
                    smallBadge("音乐播放器")
                    ZStack {
                        Circle().fill(accent.opacity(0.20)).frame(width: 46, height: 46)
                        Image(systemName: "music.note").font(.system(size: 19, weight: .bold)).foregroundColor(.white)
                    }
                    Text("点击启动播放器")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(isOptic ? .white.opacity(0.76) : .secondary)
                    HStack(spacing: 6) {
                        ForEach([MusicPlayerSource.appleMusic, .netease, .spotify], id: \.rawValue) { src in
                            Button { music.openPlayerApp(src) } label: {
                                Text(src == .appleMusic ? "Music" : (src == .netease ? "网易云" : "Spotify"))
                                    .font(.system(size: 9.2, weight: .semibold))
                                    .foregroundColor(isOptic ? Color(red: 0.08, green: 0.14, blue: 0.24) : .primary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(isOptic ? Color.white : (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    // 2. 系统状态 1×1（2×2 精致微仪表盘：CPU/内存双圆环表盘 + 磁盘/网速实时数字卡）
    private var telemetrySmallWidget: some View {
        let cpuRatio = min(1.0, max(0.03, monitor.cpuUsage / 100.0))
        let memRatio = min(1.0, max(0.03, monitor.memPercent / 100.0))
        let cpuTint: Color = monitor.cpuUsage > 80 ? Color(red: 1.0, green: 0.42, blue: 0.36) : Color(red: 0.30, green: 0.72, blue: 1.0)
        let memTint: Color = monitor.memPercent > 85 ? Color(red: 1.0, green: 0.56, blue: 0.24) : Color(red: 0.98, green: 0.72, blue: 0.24)
        let diskTint = Color(red: 0.22, green: 0.86, blue: 0.56)
        let netTint = Color(red: 0.72, green: 0.56, blue: 1.0)
        let isBusy = monitor.cpuUsage > 78 || monitor.memPercent > 88
        let statusColor = isBusy ? Color.orange : Color(red: 0.22, green: 0.86, blue: 0.54)
        let netText = SystemMonitor.formatSpeed(monitor.netDownBps)
            .replacingOccurrences(of: "/s", with: "")
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "MB", with: "M")
            .replacingOccurrences(of: "KB", with: "K")
        let cols = [GridItem(.flexible(), spacing: isObsidianCrystal ? 5.5 : 7), GridItem(.flexible(), spacing: isObsidianCrystal ? 5.5 : 7)]

        return VStack(spacing: isObsidianCrystal ? 5.5 : 7.5) {
            HStack {
                Text("系统状态")
                    .font(.system(size: 11.0, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                smallBadge(isBusy ? "高负载" : "流畅", tint: statusColor)
            }

            LazyVGrid(columns: cols, spacing: isObsidianCrystal ? 5.5 : 7) {
                // CPU 迷你环形仪表
                smallGaugeTile(
                    title: "CPU",
                    centerText: String(format: "%.0f%%", monitor.cpuUsage),
                    ratio: cpuRatio,
                    tint: cpuTint
                )
                // 内存 迷你环形仪表
                smallGaugeTile(
                    title: String(format: "%.1fG", monitor.memUsedGB),
                    centerText: String(format: "%.0f%%", monitor.memPercent),
                    ratio: memRatio,
                    tint: memTint
                )
                // 磁盘余量卡
                smallMetricMiniTile(
                    icon: "internaldrive.fill",
                    label: "磁盘余",
                    value: String(format: "%.0fG", monitor.diskFreeGB),
                    tint: diskTint
                )
                // 实时网速卡
                smallMetricMiniTile(
                    icon: "arrow.down.circle.fill",
                    label: "网速",
                    value: netText,
                    tint: netTint
                )
            }
        }
        .padding(12)
    }

    /// 精雕 240° 放射刻度表盘（20 根独立光学刻度 + 尾部柔和光晕 + 零 12 点接缝）
    private func precisionRadialDial<CenterContent: View>(
        ratio: Double,
        tint: Color,
        size: CGFloat = 46,
        tickCount: Int = 20,
        @ViewBuilder center: () -> CenterContent
    ) -> some View {
        let clamped = max(0.0, min(1.0, ratio))
        let litCount = Int(round(clamped * Double(tickCount)))
        return ZStack {
            Canvas { context, canvasSize in
                let cx = canvasSize.width * 0.5
                let cy = canvasSize.height * 0.52
                let radius = min(canvasSize.width, canvasSize.height) * 0.43
                let startDeg: Double = 150.0   // 左下开口
                let sweepDeg: Double = 240.0   // 240° 跑车/腕表仪表弧

                for i in 0..<tickCount {
                    let frac = Double(i) / Double(max(1, tickCount - 1))
                    let deg = startDeg + frac * sweepDeg
                    let rad = deg * .pi / 180.0
                    let isLit = i < litCount
                    let isMajor = (i % 5 == 0) || (i == tickCount - 1)
                    let tickLen: CGFloat = isMajor ? 5.6 : 4.2
                    let tickW: CGFloat = isLit ? 2.1 : 1.5

                    let outerR = radius
                    let innerR = radius - tickLen
                    var p = Path()
                    p.move(to: CGPoint(x: cx + cos(rad) * innerR, y: cy + sin(rad) * innerR))
                    p.addLine(to: CGPoint(x: cx + cos(rad) * outerR, y: cy + sin(rad) * outerR))

                    let col: Color = isLit
                        ? tint.opacity(0.68 + 0.32 * frac)
                        : (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                    context.stroke(p, with: .color(col), style: StrokeStyle(lineWidth: tickW, lineCap: .round))
                }

                // 当前进度前沿微光指示圆珠
                if litCount > 0 {
                    let headFrac = Double(min(tickCount - 1, litCount - 1)) / Double(max(1, tickCount - 1))
                    let headRad = (startDeg + headFrac * sweepDeg) * .pi / 180.0
                    let bx = cx + cos(headRad) * (radius - 2.2)
                    let by = cy + sin(headRad) * (radius - 2.2)
                    let beadRect = CGRect(x: bx - 2.1, y: by - 2.1, width: 4.2, height: 4.2)
                    context.fill(Path(ellipseIn: beadRect), with: .color(.white))
                }
            }
            .shadow(color: tint.opacity(0.32), radius: 3)

            center()
                .offset(y: 2)
        }
        .frame(width: size, height: size)
    }

    private func smallGaugeTile(title: String, centerText: String, ratio: Double, tint: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isDark ? Color.black.opacity(0.30) : Color.white.opacity(0.72))
            RadialGradient(
                colors: [tint.opacity(isDark ? 0.16 : 0.10), .clear],
                center: .center,
                startRadius: 2,
                endRadius: 42
            )
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

            VStack(spacing: 0) {
                precisionRadialDial(ratio: ratio, tint: tint, size: isObsidianCrystal ? 50 : 56, tickCount: 20) {
                    VStack(spacing: 1.5) {
                        if isOptic {
                            OpticDotMatrixText(text: centerText, dotPitch: 1.32, color: isDark ? .white : .primary)
                        } else {
                            Text(centerText)
                                .font(.system(size: isObsidianCrystal ? 9.8 : 10.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundColor(.primary)
                        }
                        Text(title)
                            .font(.system(size: 7.5, weight: .semibold))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: isObsidianCrystal ? 59 : 67)
        .overlay(
            RoundedRectangle(cornerRadius: isObsidianCrystal ? 14 : 16, style: .continuous)
                .stroke(tint.opacity(isDark ? 0.24 : 0.16), lineWidth: 0.65)
        )
    }

    private func smallMetricMiniTile(icon: String, label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: isObsidianCrystal ? 3.5 : 5) {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundColor(tint)
                Text(label)
                    .font(.system(size: 8.8, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            if isOptic {
                OpticDotMatrixText(text: value, dotPitch: 1.95, color: isDark ? .white : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(value)
                    .font(.system(size: isObsidianCrystal ? 13.5 : 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.primary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, isObsidianCrystal ? 8 : 9)
        .padding(.vertical, isObsidianCrystal ? 6 : 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: isObsidianCrystal ? 50 : 58)
        .background(
            RoundedRectangle(cornerRadius: isObsidianCrystal ? 14 : 16, style: .continuous)
                .fill(isDark ? Color.black.opacity(0.28) : Color.white.opacity(0.68))
        )
        .overlay(
            RoundedRectangle(cornerRadius: isObsidianCrystal ? 14 : 16, style: .continuous)
                .stroke(tint.opacity(isDark ? 0.24 : 0.16), lineWidth: 0.65)
        )
    }

    // 3. 屏幕效率工具 1×1（高级曜石玻璃质感磁贴：微光顶部漫射 + 精致纯净矢量图标 + 快捷键角标）
    private var screenToolsSmallWidget: some View {
        let cols = [GridItem(.flexible(), spacing: isObsidianCrystal ? 6 : 7.5), GridItem(.flexible(), spacing: isObsidianCrystal ? 6 : 7.5)]
        return VStack(spacing: isObsidianCrystal ? 6 : 8) {
            HStack {
                Text("屏幕工具")
                    .font(.system(size: 11.2, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                Button {
                    guard !isPreviewMode else { return }
                    onOpenSettings(.shortcuts)
                } label: {
                    smallBadge("快捷键")
                }
                .buttonStyle(.plain)
            }
            LazyVGrid(columns: cols, spacing: isObsidianCrystal ? 6 : 7.5) {
                smallToolCell(
                    icon: "text.viewfinder",
                    title: "截图 OCR",
                    keyHint: "OCR",
                    color: Color(red: 0.34, green: 0.72, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    actions.captureAndOCR(onClosePopover: {}, clipboard: clipboard)
                }
                smallToolCell(
                    icon: "character.bubble.fill",
                    title: "快捷翻译",
                    keyHint: "译",
                    color: Color(red: 0.76, green: 0.56, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    onOpenTranslator()
                }
                smallToolCell(
                    icon: "rectangle.expand.vertical",
                    title: "长截图",
                    keyHint: "长图",
                    color: Color(red: 0.26, green: 0.88, blue: 0.58)
                ) {
                    guard !isPreviewMode else { return }
                    ScrollingCaptureManager.shared.start(onClosePopover: {}, vault: vault, actions: actions)
                }
                smallToolCell(
                    icon: "pin.fill",
                    title: "贴图标注",
                    keyHint: "贴图",
                    color: Color(red: 1.0, green: 0.72, blue: 0.28)
                ) {
                    guard !isPreviewMode else { return }
                    PinCaptureManager.shared.startCaptureAndPin(onClosePopover: {}, vault: vault, actions: actions)
                }
            }
        }
        .padding(12.5)
    }

    private func smallToolCell(icon: String, title: String, keyHint: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                // 深邃微透底卡 + 极柔和顶部主题微光（去廉价实心色块，高级克制）
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(isDark ? Color.black.opacity(0.32) : Color.white.opacity(0.76))
                RadialGradient(
                    colors: [color.opacity(isDark ? 0.26 : 0.16), Color.clear],
                    center: .top,
                    startRadius: 2,
                    endRadius: 48
                )
                .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))

                VStack(spacing: isObsidianCrystal ? 4 : 5.5) {
                    ZStack {
                        Circle()
                            .fill(color.opacity(isDark ? 0.20 : 0.15))
                            .frame(width: isObsidianCrystal ? 26 : 30, height: isObsidianCrystal ? 26 : 30)
                            .overlay(Circle().stroke(color.opacity(0.42), lineWidth: 0.65))
                        Image(systemName: icon)
                            .font(.system(size: isObsidianCrystal ? 12 : 13.5, weight: .semibold))
                            .foregroundColor(color)
                    }
                    Text(title)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.primary.opacity(0.94))
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: isObsidianCrystal ? 55 : 63)
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [color.opacity(isDark ? 0.36 : 0.24), isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // 4. 控制中心 1×1（原生 macOS 控制中心圆形发光开关：去刺眼全白砖，开启态为彩色圆环光标，层次通透高级）
    private var quickSwitchesSmallWidget: some View {
        let cols = [GridItem(.flexible(), spacing: isObsidianCrystal ? 6 : 7.5), GridItem(.flexible(), spacing: isObsidianCrystal ? 6 : 7.5)]
        return VStack(spacing: isObsidianCrystal ? 6 : 8) {
            HStack {
                Text("控制中心")
                    .font(.system(size: 11.2, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                let onCount = [actions.wifiEnabled, actions.bluetoothEnabled, actions.airDropEnabled, actions.isDarkAppearance].filter { $0 }.count
                smallBadge("\(onCount)/4 开启")
            }
            LazyVGrid(columns: cols, spacing: isObsidianCrystal ? 6 : 7.5) {
                smallControlCell(
                    icon: actions.wifiEnabled ? "wifi" : "wifi.slash",
                    title: "Wi-Fi",
                    active: actions.wifiEnabled,
                    activeColor: Color(red: 0.10, green: 0.56, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.wifi, anchorWidget: kind)
                }
                smallControlCell(
                    icon: actions.bluetoothEnabled ? "dot.radiowaves.left.and.right" : "antenna.radiowaves.left.and.right.slash",
                    title: "蓝牙",
                    active: actions.bluetoothEnabled,
                    activeColor: Color(red: 0.40, green: 0.46, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.bluetooth, anchorWidget: kind)
                }
                smallControlCell(
                    icon: "airplayaudio",
                    title: "隔空投送",
                    active: actions.airDropEnabled,
                    activeColor: Color(red: 0.18, green: 0.84, blue: 0.52)
                ) {
                    guard !isPreviewMode else { return }
                    widgetManager.presentConnectivityFlyout(.airDrop, anchorWidget: kind)
                }
                smallControlCell(
                    icon: actions.isDarkAppearance ? "moon.stars.fill" : "sun.max.fill",
                    title: actions.isDarkAppearance ? "深色" : "浅色",
                    active: actions.isDarkAppearance,
                    activeColor: Color(red: 0.68, green: 0.50, blue: 1.0)
                ) {
                    guard !isPreviewMode else { return }
                    actions.toggleAppearance()
                }
            }
        }
        .padding(12.5)
    }

    private func smallControlCell(icon: String, title: String, active: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(
                        active
                            ? (isDark ? Color.black.opacity(0.30) : Color.white.opacity(0.86))
                            : (isDark ? Color.white.opacity(0.055) : Color.black.opacity(0.045))
                    )
                if active {
                    RadialGradient(
                        colors: [activeColor.opacity(isDark ? 0.24 : 0.14), Color.clear],
                        center: .center,
                        startRadius: 4,
                        endRadius: 46
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }

                VStack(spacing: isObsidianCrystal ? 4 : 5) {
                    ZStack {
                        Circle()
                            .fill(
                                active
                                    ? LinearGradient(colors: [activeColor, activeColor.opacity(0.82)], startPoint: .topLeading, endPoint: .bottomTrailing)
                                    : LinearGradient(colors: [isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.07)], startPoint: .top, endPoint: .bottom)
                            )
                            .frame(width: isObsidianCrystal ? 27 : 32, height: isObsidianCrystal ? 27 : 32)
                            .shadow(color: active ? activeColor.opacity(0.45) : .clear, radius: 5, y: 2)
                        Image(systemName: icon)
                            .font(.system(size: isObsidianCrystal ? 12 : 13.5, weight: .bold))
                            .foregroundColor(active ? .white : .primary.opacity(0.65))
                    }
                    Text(title)
                        .font(.system(size: 10, weight: active ? .semibold : .medium))
                        .foregroundColor(active ? .primary : .secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: isObsidianCrystal ? 55 : 63)
            .overlay(
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .stroke(
                        active ? activeColor.opacity(isDark ? 0.42 : 0.30) : (isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)),
                        lineWidth: 0.7
                    )
            )
        }
        .buttonStyle(.plain)
    }

    // 5. 亮度与音量 1×1（精雕光学双轨竖向滑块：柔和微光渐变填充 + 精密刻度线 + 清晰圆标，去刺眼白块）
    private var slidersSmallWidget: some View {
        VStack(spacing: 7.5) {
            HStack {
                Text("亮度与音量")
                    .font(.system(size: 11.2, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                Text("\(Int(round(audioBT.screenBrightness * 100)))% · \(Int(round(audioBT.systemVolume * 100)))%")
                    .font(.system(size: 9.2, weight: .semibold, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            HStack(spacing: 9) {
                verticalCapsuleSlider(
                    icon: "sun.max.fill",
                    label: "亮度",
                    value: Binding(get: { audioBT.screenBrightness }, set: { audioBT.setScreenBrightness($0) }),
                    tint: Color(red: 1.0, green: 0.72, blue: 0.24)
                )
                verticalCapsuleSlider(
                    icon: audioBT.systemMuted ? "speaker.slash.fill" : "speaker.wave.2.fill",
                    label: "音量",
                    value: Binding(get: { audioBT.systemVolume }, set: { audioBT.setSystemVolume($0) }),
                    tint: Color(red: 0.28, green: 0.72, blue: 1.0)
                )
            }
        }
        .padding(12.5)
    }

    private func verticalCapsuleSlider(icon: String, label: String, value: Binding<Double>, tint: Color) -> some View {
        let ratio = max(0.0, min(1.0, value.wrappedValue))
        return GeometryReader { geo in
            let h = max(44, geo.size.height)
            let fillH = max(36, h * CGFloat(ratio))
            ZStack(alignment: .bottom) {
                // 深邃凹槽底座
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(isDark ? Color.black.opacity(0.36) : Color.black.opacity(0.07))

                // 精密刻度微线（右侧 subtle 刻度）
                VStack(spacing: 0) {
                    ForEach(0..<8, id: \.self) { i in
                        Capsule()
                            .fill(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10))
                            .frame(width: i % 2 == 0 ? 10 : 6, height: 1.3)
                        if i < 7 { Spacer(minLength: 0) }
                    }
                }
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 9)

                // 柔和发光液态填充柱（底部渐变融合，顶部带细微光刃，绝不刺眼全白）
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: isDark
                                ? [tint.opacity(0.88), tint.opacity(0.46)]
                                : [tint.opacity(0.92), tint.opacity(0.62)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(height: fillH)
                    .overlay(alignment: .top) {
                        Capsule()
                            .fill(Color.white.opacity(0.72))
                            .frame(width: 24, height: 2.5)
                            .padding(.top, 5)
                    }

                // 顶部文字 + 底部清晰图标与数值
                VStack {
                    Text(label)
                        .font(.system(size: 9.2, weight: .semibold))
                        .foregroundColor(ratio > 0.80 ? .white.opacity(0.95) : .secondary)
                        .padding(.top, 8)
                    Spacer()
                    VStack(spacing: 2.5) {
                        ZStack {
                            Circle()
                                .fill(Color.black.opacity(0.24))
                                .frame(width: 26, height: 26)
                            Image(systemName: icon)
                                .font(.system(size: 12, weight: .bold))
                                .foregroundColor(.white)
                        }
                        Text("\(Int(round(ratio * 100)))%")
                            .font(.system(size: 9.8, weight: .bold, design: .monospaced))
                            .foregroundColor(.white)
                            .shadow(color: .black.opacity(0.35), radius: 2)
                    }
                    .padding(.bottom, 9)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: [tint.opacity(0.42), isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
            )
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let next = max(0.0, min(1.0, 1.0 - Double(g.location.y / h)))
                        value.wrappedValue = next
                    }
            )
        }
    }

    // 6. 番茄钟与喝水 1×1（饱满居中排版 + 进度条 + 专注/喝水双按钮）
    private var wellnessSmallWidget: some View {
        let total = max(1, actions.pomoPhase == "shortBreak" ? 300 : (actions.pomoPhase == "longBreak" ? 900 : 1500))
        let prog = actions.pomoRemainingSec > 0 ? max(0.05, min(1.0, 1.0 - Double(actions.pomoRemainingSec) / Double(total))) : 0.0
        let clockStr = actions.pomoRemainingSec > 0 ? actions.pomoFormatted : "25:00"
        let warm = Color(red: 1.0, green: 0.64, blue: 0.20)

        return VStack(spacing: 10) {
            HStack {
                HStack(spacing: 5) {
                    smallIconWell("flame.fill", color: warm, size: 20, iconSize: 10.5)
                    Text("番茄专注")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.primary)
                }
                Spacer()
                smallBadge(actions.pomoRunning ? "专注中" : "25m", tint: warm)
            }

            Spacer(minLength: 2)

            VStack(spacing: 9) {
                if isOptic {
                    OpticDotMatrixText(text: clockStr, dotPitch: 3.2, color: isDark ? .white : .primary)
                } else {
                    Text(clockStr)
                        .font(.system(size: 30, weight: .light, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                }

                // 饱满琥珀进度条，消除中部空洞
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08))
                        Capsule().fill(warm).frame(width: max(8, geo.size.width * CGFloat(max(0.08, prog))))
                    }
                }
                .frame(height: 5)
            }

            Spacer(minLength: 2)

            HStack(spacing: 7) {
                Button {
                    if actions.pomoRemainingSec > 0 { actions.togglePomodoroPause() }
                    else { actions.startPomodoro(phase: "focus") }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: actions.pomoRunning ? "pause.fill" : "play.fill").font(.system(size: 9.5, weight: .bold))
                        Text(actions.pomoRemainingSec > 0 ? (actions.pomoRunning ? "暂停" : "继续") : "开始")
                            .font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundColor(primaryCtaFg)
                    .frame(maxWidth: .infinity)
                    .frame(height: 31)
                    .background(Capsule().fill(primaryCtaFill))
                }
                .buttonStyle(.plain)

                Button {
                    actions.drinkOneCup()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "drop.fill").font(.system(size: 9.5)).foregroundColor(.cyan)
                        Text("\(actions.waterCupsToday)/\(actions.waterDailyGoal)")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundColor(.primary)
                    }
                    .frame(width: 60, height: 31)
                    .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
    }

    // 7. 剪贴板速查 1×1（2×2 图文缩略网格，支持切换历史 / 收藏，点图大图预览，点字即刻复制）
    private var clipboardSmallWidget: some View {
        let showFav = !isPreviewMode && widgetManager.clipboardShowFavoritesOnly
        let pinnedItems = clipboard.history.filter { $0.pinned }
        let items = Array((showFav ? pinnedItems : clipboard.history).prefix(4))
        let cols = [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)]
        return VStack(spacing: 8) {
            HStack {
                HStack(spacing: 5) {
                    smallIconWell("doc.on.clipboard.fill", color: displayKind.accentColor, size: 20, iconSize: 10)
                    Text(showFav ? "收藏" : "剪贴板")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.primary)
                }
                Spacer()
                Button {
                    guard !isPreviewMode else { return }
                    widgetManager.setClipboardShowFavoritesOnly(!showFav)
                } label: {
                    HStack(spacing: 2.5) {
                        Image(systemName: showFav ? "clock.arrow.circlepath" : "star.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundColor(showFav ? displayKind.accentColor : Color(red: 1.0, green: 0.78, blue: 0.24))
                        Text(showFav ? "历史" : "收藏")
                            .font(.system(size: 9.2, weight: .semibold))
                            .foregroundColor(.primary.opacity(0.85))
                    }
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                }
                .buttonStyle(.plain)
                .help(showFav ? "切换回最近剪贴历史" : "查看收藏内容")
            }

            if showFav && items.isEmpty && !clipboard.snippets.isEmpty {
                LazyVGrid(columns: cols, spacing: 7) {
                    ForEach(Array(clipboard.snippets.prefix(4))) { sn in
                        Button {
                            guard !isPreviewMode else { return }
                            clipboard.copyPlain(sn.body)
                            actions.showToast("已复制：\(sn.title)")
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Image(systemName: "bookmark.fill")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(Color(red: 1.0, green: 0.76, blue: 0.24))
                                Text(sn.title)
                                    .font(.system(size: 9.2, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(7)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .frame(height: 61)
                            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.05)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            } else if items.isEmpty {
                Spacer()
                Text(showFav ? "暂无收藏内容" : "暂无剪贴记录").font(.system(size: 10.5)).foregroundColor(.secondary)
                Spacer()
            } else {
                LazyVGrid(columns: cols, spacing: 7) {
                    ForEach(items) { item in
                        if item.kind == "image" {
                            Button {
                                guard !isPreviewMode else { return }
                                ClipboardImagePreviewController.shared.present(item: item, clipboard: clipboard, actions: actions, vault: vault)
                            } label: {
                                ZStack(alignment: .bottomLeading) {
                                    ClipboardThumbImageView(clipboard: clipboard, item: item, width: 74, height: 61, cornerRadius: 13, isDark: isDark)
                                    Text("图片")
                                        .font(.system(size: 8.2, weight: .bold))
                                        .foregroundColor(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(Capsule().fill(Color.black.opacity(0.55)))
                                        .padding(5)
                                }
                                .frame(maxWidth: .infinity)
                                .frame(height: 61)
                                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        } else {
                            Button {
                                guard !isPreviewMode else { return }
                                clipboard.copyPlain(item.content)
                                actions.showToast("已复制到剪贴板")
                            } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    Image(systemName: item.kind == "url" ? "link" : "text.alignleft")
                                        .font(.system(size: 9.5, weight: .bold))
                                        .foregroundColor(displayKind.accentColor)
                                    Text(ClipboardManager.previewText(for: item.content))
                                        .font(.system(size: 9.2, weight: .medium))
                                        .foregroundColor(.primary)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.leading)
                                }
                                .padding(7)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                                .frame(height: 61)
                                .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.05)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(13)
    }

    // 8. 本地 Vault 速存 1×1（支持直接拖拽入库 + 一键打开 3D 库）
    private var vaultDropSmallWidget: some View {
        let dummyTarget = Binding<Bool>(get: { false }, set: { _ in })
        return ZStack {
            NativeFileDropOverlay(isTargeted: dummyTarget) { urls in
                vault.importFiles(urls) { msg in actions.showToast(msg) }
            }
            VStack(spacing: 9) {
                HStack {
                    HStack(spacing: 5) {
                        smallIconWell("archivebox.fill", color: displayKind.accentColor, size: 20, iconSize: 10)
                        Text("Vault 库")
                            .font(.system(size: 11.5, weight: .bold))
                            .foregroundColor(.primary)
                    }
                    Spacer()
                    smallBadge("离线安全", tint: Color(red: 0.22, green: 0.86, blue: 0.54))
                }

                VStack(spacing: 4) {
                    if isOptic {
                        OpticDotMatrixText(text: "\(vault.activeCount)", dotPitch: 3.1, color: isDark ? .white : .primary)
                    } else {
                        Text("\(vault.activeCount) 份")
                            .font(.system(size: 26, weight: .light, design: .rounded))
                            .foregroundColor(.primary)
                    }
                    Text("\(vault.totalSizeText) · 拖入文件入库")
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(displayKind.accentColor.opacity(0.45), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                )

                Button {
                    vault.openVaultApp()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "cube.fill").font(.system(size: 10, weight: .bold))
                        Text("打开 3D Vault").font(.system(size: 10.5, weight: .bold))
                    }
                    .foregroundColor(primaryCtaFg)
                    .frame(maxWidth: .infinity)
                    .frame(height: 31)
                    .background(Capsule().fill(primaryCtaFill))
                }
                .buttonStyle(.plain)
            }
            .padding(14)
        }
    }

    // 9. 局域网快传 1×1（双精致图标大按钮 + 底部折射拖放发送条）
    private var lanShareSmallWidget: some View {
        let dummyDrop = Binding<Bool>(get: { false }, set: { _ in })
        let onlineCount = lanShare.peers.count
        return ZStack {
            NativeFileDropOverlay(isTargeted: dummyDrop) { urls in
                if let first = lanShare.peers.first {
                    lanShare.sendFiles(urls, to: first)
                } else {
                    actions.showToast("暂无在线接收端，请先复制链接打开网页端")
                }
            }
            VStack(spacing: 8) {
                HStack {
                    Text("局域网互传")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.primary)
                    Spacer()
                    smallBadge("\(onlineCount) 台在线", tint: onlineCount > 0 ? Color(red: 0.22, green: 0.88, blue: 0.60) : .orange)
                }

                HStack(spacing: 8) {
                    Button {
                        if let peer = lanShare.peers.first {
                            lanShare.pickAndSendFiles(to: peer)
                        } else if !lanShare.shareURLString.isEmpty {
                            clipboard.copyPlain(lanShare.shareURLString)
                            actions.showToast("已复制互传链接，另一台设备浏览器打开即可")
                        }
                    } label: {
                        VStack(spacing: 6) {
                            smallIconWell("paperplane.fill", color: Color(red: 0.14, green: 0.56, blue: 1.0), size: 30, iconSize: 13)
                            Text("发送文件")
                                .font(.system(size: 10.2, weight: .bold))
                                .foregroundColor(isOptic ? Color(red: 0.08, green: 0.14, blue: 0.24) : .primary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(isOptic ? Color.white : (isDark ? Color.white.opacity(0.11) : Color.black.opacity(0.06))))
                    }
                    .buttonStyle(.plain)

                    Button {
                        if !lanShare.shareURLString.isEmpty {
                            clipboard.copyPlain(lanShare.shareURLString)
                            actions.showToast("已复制网页链接：\(lanShare.shareURLString)")
                        }
                    } label: {
                        VStack(spacing: 6) {
                            smallIconWell("link", color: Color(red: 0.22, green: 0.84, blue: 0.58), size: 30, iconSize: 13)
                            Text("复制链接")
                                .font(.system(size: 10.2, weight: .semibold))
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(isDark ? Color.white.opacity(0.085) : Color.black.opacity(0.05)))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.06), lineWidth: 0.6))
                    }
                    .buttonStyle(.plain)
                }

                Text(lanShare.peers.first.map { "拖文件直传 · \($0.name)" } ?? "拖入文件或复制链接互传")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundColor(.primary.opacity(0.84))
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
                    .frame(height: 27)
                    .background(OpticRefractivePillBackground(isDark: isDark))
            }
            .padding(13)
        }
    }

    // 10. 常用应用速启 1×1（晶框曜石下 1:1 复刻参考图 Fast Contacts 错落 3D 晶体球泡集群；其余风格保持 2×2 大图标）
    private var appLauncherSmallWidget: some View {
        let allApps = appLauncher.sortedFilteredApps(query: "", filter: "全部")
        let apps4 = Array(allApps.prefix(4))
        let apps5 = Array(allApps.prefix(5))
        let cols = [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)]

        if isObsidianCrystal {
            let orbSizes: [CGFloat] = [32, 36, 46, 36, 32]
            let orbOffsets: [CGSize] = [
                CGSize(width: -58, height: -12),
                CGSize(width: -34, height: 15),
                CGSize(width: 0, height: -4),
                CGSize(width: 34, height: 15),
                CGSize(width: 58, height: -10)
            ]
            let orbZ: [Double] = [1, 3, 5, 3, 1]
            let orbBaseGrad: [Color] = isDark
                ? [Color(red: 0.24, green: 0.25, blue: 0.30), Color(red: 0.10, green: 0.11, blue: 0.14), Color(red: 0.05, green: 0.05, blue: 0.07)]
                : [Color.white, Color(red: 0.90, green: 0.93, blue: 0.98), Color(red: 0.80, green: 0.85, blue: 0.92)]
            return AnyView(
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("常用应用")
                                .font(.system(size: 11.5, weight: .bold))
                                .foregroundColor(.primary)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                OpticDotMatrixText(text: String(format: "%02d", apps5.count), dotPitch: 2.35, color: isDark ? .white : .primary)
                                Text("速启")
                                    .font(.system(size: 9.2, weight: .medium))
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        ObsidianStatusPill(text: "已置顶", barColor: Color(red: 0.26, green: 0.90, blue: 0.62), isDark: isDark)
                    }
                    .padding(.horizontal, 2)

                    Spacer(minLength: 2)

                    if apps5.isEmpty {
                        Text("加载应用中…")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity)
                    } else {
                        ZStack {
                            ForEach(Array(apps5.enumerated()), id: \.element.id) { idx, app in
                                let sz = orbSizes[min(idx, orbSizes.count - 1)]
                                let off = orbOffsets[min(idx, orbOffsets.count - 1)]
                                Button {
                                    guard !isPreviewMode else { return }
                                    appLauncher.launch(app)
                                } label: {
                                    // 满幅圆形裁切应用图标 + 3D 晶体玻璃球面反光叠加（无方框贴片感，1:1 复刻 Fast Contacts 晶体球泡）
                                    CrystalOrbContainer(size: sz, gradientColors: orbBaseGrad) {
                                        Image(nsImage: appLauncher.icon(for: app.path))
                                            .resizable()
                                            .interpolation(.high)
                                            .aspectRatio(contentMode: .fill)
                                            .frame(width: sz * 1.18, height: sz * 1.18)
                                            .clipShape(Circle())
                                    }
                                }
                                .buttonStyle(.plain)
                                .help("启动 \(appLauncher.displayName(for: app))")
                                .offset(off)
                                .zIndex(orbZ[min(idx, orbZ.count - 1)])
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 80)
                        .padding(.bottom, 2)
                    }
                }
                .padding(12)
            )
        }

        return AnyView(VStack(spacing: 8) {
            HStack {
                Text("常用应用")
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                smallBadge("置顶 \(apps4.count)")
            }
            if apps4.isEmpty {
                Spacer()
                Text("加载应用中…").font(.system(size: 10.5)).foregroundColor(.secondary)
                Spacer()
            } else {
                LazyVGrid(columns: cols, spacing: 8) {
                    ForEach(apps4) { app in
                        Button { appLauncher.launch(app) } label: {
                            VStack(spacing: 4) {
                                Image(nsImage: appLauncher.icon(for: app.path))
                                    .resizable()
                                    .frame(width: 32, height: 32)
                                Text(appLauncher.displayName(for: app))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 62)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.045)))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(13))
    }

    // 11. AI 额度 1×1（光纹琉璃下呈现冰蓝棱纹主焦+点阵大字；其余样式呈现精致 270° 圆弧表盘）
    private var aiTokenSmallWidget: some View {
        let pct = max(0.0, min(1.0, aiToken.remainingPercent))
        let pctInt = Int(round(pct * 100))
        let usedInt = max(0, 100 - pctInt)
        let ringColor: Color = pct < 0.15 ? Color(red: 1.0, green: 0.42, blue: 0.36) : (pct < 0.35 ? .orange : Color(red: 0.25, green: 0.90, blue: 0.54))

        return Group {
            if isOptic {
                VStack(spacing: 0) {
                    smallBadge("AI 剩余额度")
                    Spacer()
                    VStack(spacing: 6) {
                        OpticDotMatrixText(text: "\(pctInt)%", dotPitch: 4.1, color: .white)
                        Text("已用 \(usedInt)% · \(aiToken.provider.title)")
                            .font(.system(size: 10.2, weight: .medium))
                            .foregroundColor(Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.80))
                            .lineLimit(1)
                    }
                    Spacer()
                    Button { aiToken.refreshNow() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.clockwise").font(.system(size: 10, weight: .bold))
                            Text(aiToken.isRefreshing ? "刷新中…" : "刷新额度").font(.system(size: 10.8, weight: .bold))
                        }
                        .foregroundColor(Color(red: 0.08, green: 0.14, blue: 0.24))
                        .frame(maxWidth: .infinity)
                        .frame(height: 32)
                        .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(.plain)
                }
                .padding(14)
            } else {
                VStack(spacing: 6) {
                    ZStack {
                        Circle()
                            .trim(from: 0.125, to: 0.875)
                            .stroke(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.10), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .rotationEffect(.degrees(90))
                        Circle()
                            .trim(from: 0.125, to: 0.125 + 0.75 * CGFloat(max(0.03, pct)))
                            .stroke(ringColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                            .rotationEffect(.degrees(90))
                        VStack(spacing: 1) {
                            Text("AI 额度").font(.system(size: 8.8)).foregroundColor(.secondary)
                            Text("\(pctInt)%").font(.system(size: isObsidianCrystal ? 22 : 24, weight: .regular, design: .rounded)).monospacedDigit().foregroundColor(.primary)
                            Text("已用 \(usedInt)%").font(.system(size: 8.8)).foregroundColor(.secondary)
                        }
                    }
                    .frame(width: isObsidianCrystal ? 102 : 118, height: isObsidianCrystal ? 102 : 118)

                    HStack(spacing: 6) {
                        Button { aiToken.refreshNow() } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.clockwise").font(.system(size: 9.2, weight: .bold))
                                Text(aiToken.isRefreshing ? "刷新中" : "刷新").font(.system(size: 9.5, weight: .semibold))
                            }
                            .foregroundColor(.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, isObsidianCrystal ? 4.5 : 5.5)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                        }
                        .buttonStyle(.plain)

                        Button { onOpenSettings(.aiAndAbout) } label: {
                            Image(systemName: "slider.horizontal.3")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(displayKind.accentColor)
                                .frame(width: 26, height: isObsidianCrystal ? 22 : 24)
                                .background(Capsule().fill(displayKind.accentColor.opacity(0.16)))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(12)
            }
        }
    }

    // 12. 系统清理 1×1（饱满体积大字 + 三段空间比例条 + 一键清理按钮）
    private var cleanerSmallWidget: some View {
        let mint = Color(red: 0.20, green: 0.84, blue: 0.58)
        let sizeText = cleaner.totalReclaimableBytes > 0
            ? SystemMonitor.formatBytes(cleaner.totalReclaimableBytes).replacingOccurrences(of: " ", with: "")
            : (cleaner.lastScanAt == nil ? "待扫描" : "已干净")
        let activeCount = cleaner.categories.filter { $0.sizeBytes > 0 || $0.itemCount > 0 }.count

        return VStack(spacing: 9) {
            HStack {
                HStack(spacing: 5) {
                    smallIconWell("sparkles.rectangle.stack.fill", color: mint, size: 20, iconSize: 10)
                    Text("系统清理")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.primary)
                }
                Spacer()
                smallBadge(activeCount > 0 ? "\(activeCount) 类" : "就绪", tint: mint)
            }

            Spacer(minLength: 0)

            VStack(spacing: 6) {
                if isOptic && cleaner.totalReclaimableBytes > 0 {
                    OpticDotMatrixText(
                        text: sizeText.replacingOccurrences(of: "GB", with: "G").replacingOccurrences(of: "MB", with: "M").replacingOccurrences(of: "KB", with: "K"),
                        dotPitch: 3.1,
                        color: isDark ? .white : .primary
                    )
                } else {
                    Text(sizeText)
                        .font(.system(size: 26, weight: .regular, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(.primary)
                        .lineLimit(1)
                }
                Text(cleaner.lastScanAt == nil ? "点击下方扫描并释放缓存" : "预计可安全释放空间")
                    .font(.system(size: 9.8))
                    .foregroundColor(.secondary)

                // 三段色条增强视觉层次
                HStack(spacing: 3) {
                    Capsule().fill(mint).frame(height: 4.5)
                    Capsule().fill(Color.orange.opacity(0.85)).frame(width: 34, height: 4.5)
                    Capsule().fill(isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10)).frame(width: 22, height: 4.5)
                }
                .padding(.top, 2)
            }

            Spacer(minLength: 0)

            Button {
                if cleaner.lastScanAt == nil || cleaner.categories.isEmpty {
                    cleaner.scanCaches {
                        cleaner.cleanSelectedCaches { msg in actions.showToast(msg) }
                    }
                } else {
                    cleaner.cleanSelectedCaches { msg in actions.showToast(msg) }
                }
            } label: {
                HStack(spacing: 4.5) {
                    Image(systemName: "sparkles").font(.system(size: 10, weight: .bold))
                    Text(cleaner.isCleaning ? "清理中…" : "一键清理").font(.system(size: 10.8, weight: .bold))
                }
                .foregroundColor(primaryCtaFg)
                .frame(maxWidth: .infinity)
                .frame(height: isObsidianCrystal ? 29 : 32)
                .background(Capsule().fill(primaryCtaFill))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, isObsidianCrystal ? 6 : 0)
        }
        .padding(isObsidianCrystal ? 12 : 14)
    }

    // MARK: - 13. 实时天气桌面小组件（大尺寸 2×1 & 小尺寸 1×1，右键可切换城市或立即刷新）
    private var weatherWidget: some View {
        let w = lifestyle.weather
        let warmAmber = Color(red: 1.0, green: 0.72, blue: 0.24)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text("实时天气 · \(w.city)")
                            .font(.system(size: 11.8, weight: .bold))
                            .foregroundColor(.primary)
                        if lifestyle.isLoadingWeather {
                            ProgressView().controlSize(.mini).scaleEffect(0.65)
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        OpticDotMatrixText(text: "\(w.tempC)°", dotPitch: 2.8, color: isDark ? .white : .primary)
                        Text("体感 \(w.feelsLikeC)° · 湿度 \(w.humidity)% · \(w.lowC)°/\(w.highC)°")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                Button {
                    guard !isPreviewMode else { return }
                    lifestyle.refreshWeather()
                } label: {
                    smallBadge(w.conditionText, tint: warmAmber)
                }
                .buttonStyle(.plain)
                .help("点击刷新实时天气，右键切换城市")
            }

            Spacer(minLength: 0)

            HStack(spacing: 10) {
                CrystalOrbContainer(
                    size: isObsidianCrystal ? 46 : 52,
                    gradientColors: weatherOrbColors(for: w.sfSymbol)
                ) {
                    Image(systemName: w.sfSymbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: isObsidianCrystal ? 20 : 23, weight: .semibold))
                }

                HStack(spacing: 5.5) {
                    ForEach(w.hourly.prefix(4)) { slot in
                        VStack(spacing: 3.5) {
                            Text(slot.label)
                                .font(.system(size: 8.6, weight: .medium))
                                .foregroundColor(.secondary)
                            Image(systemName: slot.symbol)
                                .symbolRenderingMode(.multicolor)
                                .font(.system(size: 13, weight: .semibold))
                            Text("\(slot.tempC)°")
                                .font(.system(size: 10.2, weight: .bold, design: .rounded))
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, isObsidianCrystal ? 6 : 7)
                        .background(RoundedRectangle(cornerRadius: innerTileCorner - 3, style: .continuous).fill(innerTileFill))
                        .overlay(RoundedRectangle(cornerRadius: innerTileCorner - 3, style: .continuous).stroke(innerTileBorder, lineWidth: 0.6))
                    }
                }
            }
        }
        .padding(12)
    }

    private var weatherSmallWidget: some View {
        let w = lifestyle.weather
        let warmAmber = Color(red: 1.0, green: 0.72, blue: 0.24)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(w.city)
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    OpticDotMatrixText(text: "\(w.tempC)°", dotPitch: 2.55, color: isDark ? .white : .primary)
                }
                Spacer(minLength: 2)
                Button {
                    guard !isPreviewMode else { return }
                    lifestyle.refreshWeather()
                } label: {
                    smallBadge(w.conditionText, tint: warmAmber)
                }
                .buttonStyle(.plain)
            }

            Spacer(minLength: 0)

            ZStack {
                CrystalOrbContainer(size: 32, gradientColors: [Color(red: 0.42, green: 0.84, blue: 1.0), Color(red: 0.10, green: 0.38, blue: 0.78)]) {
                    Image(systemName: "drop.fill").font(.system(size: 12)).foregroundColor(.white)
                }
                .offset(x: -32, y: 6)

                CrystalOrbContainer(size: 34, gradientColors: [Color(red: 0.78, green: 0.86, blue: 0.96), Color(red: 0.34, green: 0.42, blue: 0.56)]) {
                    Image(systemName: "wind").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                }
                .offset(x: 32, y: 6)

                CrystalOrbContainer(size: 50, gradientColors: weatherOrbColors(for: w.sfSymbol)) {
                    Image(systemName: w.sfSymbol)
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: 22, weight: .semibold))
                }
                .zIndex(3)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 54)

            HStack {
                Text("高 \(w.highC)°")
                Spacer()
                Text("低 \(w.lowC)°")
                Spacer()
                Text("湿 \(w.humidity)%")
            }
            .font(.system(size: 8.6, weight: .medium))
            .foregroundColor(.secondary)
            .padding(.horizontal, isObsidianCrystal ? 9 : 0)
            .padding(.bottom, isObsidianCrystal ? 3 : 0)
        }
        .padding(12)
    }

    private func weatherOrbColors(for symbol: String) -> [Color] {
        if symbol.contains("sun") {
            return [Color(red: 1.0, green: 0.92, blue: 0.62), Color(red: 1.0, green: 0.58, blue: 0.20), Color(red: 0.72, green: 0.24, blue: 0.10)]
        }
        if symbol.contains("rain") || symbol.contains("drizzle") || symbol.contains("bolt") {
            return [Color(red: 0.54, green: 0.82, blue: 1.0), Color(red: 0.18, green: 0.44, blue: 0.86), Color(red: 0.10, green: 0.20, blue: 0.48)]
        }
        if symbol.contains("moon") {
            return [Color(red: 0.74, green: 0.78, blue: 1.0), Color(red: 0.28, green: 0.32, blue: 0.68), Color(red: 0.10, green: 0.12, blue: 0.28)]
        }
        return [Color(red: 0.84, green: 0.90, blue: 0.98), Color(red: 0.42, green: 0.52, blue: 0.68), Color(red: 0.18, green: 0.22, blue: 0.32)]
    }

    // MARK: - 14. 精密时钟桌面小组件（大尺寸模拟表盘+点阵数字+世界时区 & 小尺寸表盘+点阵数字，仅挂载时每秒刷新）
    private var clockWidget: some View {
        let cyan = Color(red: 0.34, green: 0.82, blue: 1.0)
        return TimelineView(.periodic(from: .now, by: isPreviewMode ? 60.0 : 1.0)) { ctx in
            let now = ctx.date
            let timeStr = Self.formatClockHM(now)
            let dateLine = Self.formatClockDateCN(now)
            let tokyoStr = Self.formatClockHM(now, tzIdentifier: "Asia/Tokyo")
            let nyStr = Self.formatClockHM(now, tzIdentifier: "America/New_York")

            VStack(spacing: 8) {
                HStack {
                    Text("精密时钟")
                        .font(.system(size: 11.8, weight: .bold))
                        .foregroundColor(.primary)
                    Spacer()
                    smallBadge("北京时间", tint: cyan)
                }

                HStack(spacing: 14) {
                    analogClockDial(date: now, diameter: 82, accent: cyan)

                    VStack(alignment: .leading, spacing: 7) {
                        VStack(alignment: .leading, spacing: 3) {
                            OpticDotMatrixText(text: timeStr, dotPitch: 3.0, color: isDark ? .white : .primary)
                            Text(dateLine)
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        }

                        HStack(spacing: 6) {
                            HStack {
                                Text("东京").font(.system(size: 9.0)).foregroundColor(.secondary)
                                Spacer()
                                Text(tokyoStr).font(.system(size: 10.2, weight: .bold, design: .monospaced)).foregroundColor(.primary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(innerTileFill))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))

                            HStack {
                                Text("纽约").font(.system(size: 9.0)).foregroundColor(.secondary)
                                Spacer()
                                Text(nyStr).font(.system(size: 10.2, weight: .bold, design: .monospaced)).foregroundColor(.primary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(innerTileFill))
                            .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(12)
        }
    }

    private var clockSmallWidget: some View {
        let cyan = Color(red: 0.34, green: 0.82, blue: 1.0)
        return TimelineView(.periodic(from: .now, by: isPreviewMode ? 60.0 : 1.0)) { ctx in
            let now = ctx.date
            let timeStr = Self.formatClockHM(now)
            VStack(spacing: 6) {
                HStack {
                    Text(WidgetLifestyleManager.weekdayShortCN(for: now))
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(.primary)
                    Spacer()
                    smallBadge("GMT+8", tint: cyan)
                }
                Spacer(minLength: 0)
                analogClockDial(date: now, diameter: isObsidianCrystal ? 70 : 74, accent: cyan)
                Spacer(minLength: 0)
                OpticDotMatrixText(text: timeStr, dotPitch: 2.30, color: isDark ? .white : .primary)
                    .padding(.bottom, isObsidianCrystal ? 3 : 0)
            }
            .padding(12)
        }
    }

    private func analogClockDial(date: Date, diameter: CGFloat, accent: Color) -> some View {
        let cal = Calendar.current
        let h = Double(cal.component(.hour, from: date) % 12)
        let m = Double(cal.component(.minute, from: date))
        let s = Double(cal.component(.second, from: date))
        let hAngle = (h * 30.0 + m * 0.5) * .pi / 180.0
        let mAngle = (m * 6.0 + s * 0.1) * .pi / 180.0
        let sAngle = (s * 6.0) * .pi / 180.0

        return ZStack {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.white.opacity(isDark ? 0.14 : 0.72), isDark ? Color(red: 0.05, green: 0.06, blue: 0.09).opacity(0.90) : Color(red: 0.90, green: 0.93, blue: 0.97)],
                        center: UnitPoint(x: 0.34, y: 0.24),
                        startRadius: 2,
                        endRadius: diameter * 0.64
                    )
                )
            Canvas { context, size in
                let c = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let r = min(size.width, size.height) * 0.5
                for i in 0..<12 {
                    let ang = Double(i) * 30.0 * .pi / 180.0 - .pi / 2.0
                    let isMajor = (i % 3 == 0)
                    let p0 = CGPoint(x: c.x + cos(ang) * (r - (isMajor ? 7.5 : 5.5)), y: c.y + sin(ang) * (r - (isMajor ? 7.5 : 5.5)))
                    let p1 = CGPoint(x: c.x + cos(ang) * (r - 2.5), y: c.y + sin(ang) * (r - 2.5))
                    var tick = Path()
                    tick.move(to: p0)
                    tick.addLine(to: p1)
                    context.stroke(tick, with: .color((isDark ? Color.white : Color.black).opacity(isMajor ? 0.70 : 0.28)), style: StrokeStyle(lineWidth: isMajor ? 1.5 : 1.0, lineCap: .round))
                }
                func drawHand(_ angle: Double, length: CGFloat, width: CGFloat, color: Color) {
                    let a = angle - .pi / 2.0
                    var p = Path()
                    p.move(to: c)
                    p.addLine(to: CGPoint(x: c.x + cos(a) * length, y: c.y + sin(a) * length))
                    context.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
                }
                drawHand(hAngle, length: r * 0.48, width: 2.4, color: isDark ? .white : .primary)
                drawHand(mAngle, length: r * 0.68, width: 1.8, color: (isDark ? Color.white : Color.primary).opacity(0.88))
                drawHand(sAngle, length: r * 0.76, width: 1.1, color: accent)
                let dotR: CGFloat = 2.6
                context.fill(Path(ellipseIn: CGRect(x: c.x - dotR, y: c.y - dotR, width: dotR * 2, height: dotR * 2)), with: .color(accent))
            }
            Circle()
                .strokeBorder(Color.white.opacity(isDark ? 0.24 : 0.60), lineWidth: 0.9)
        }
        .frame(width: diameter, height: diameter)
        .shadow(color: .black.opacity(isDark ? 0.45 : 0.12), radius: 7, y: 3)
    }

    private static func formatClockHM(_ date: Date, tzIdentifier: String? = nil) -> String {
        SharedFormatters.hm(date, tzIdentifier: tzIdentifier)
    }

    private static func formatClockDateCN(_ date: Date) -> String {
        let cal = Calendar.current
        let y = cal.component(.year, from: date)
        let m = cal.component(.month, from: date)
        let d = cal.component(.day, from: date)
        return "\(y)年\(m)月\(d)日 · \(WidgetLifestyleManager.weekdayShortCN(for: date))"
    }

    // MARK: - 15. 今日日历桌面小组件（大尺寸点阵大日期+农历+迷你月历+今日日程 & 小尺寸点阵日期+本周7日条）
    private var calendarWidget: some View {
        let now = Date()
        let cal = Calendar.current
        let month = cal.component(.month, from: now)
        let day = cal.component(.day, from: now)
        let lunar = WidgetLifestyleManager.lunarDateString(for: now)
        let weekDay = WidgetLifestyleManager.weekdayShortCN(for: now)
        let gridDays = Self.buildMonthGridDays(for: now)
        let coral = Color(red: 1.0, green: 0.42, blue: 0.46)

        return HStack(spacing: isObsidianCrystal ? 9 : 11) {
            VStack(alignment: .leading, spacing: isObsidianCrystal ? 4 : 5) {
                Text("今日日历")
                    .font(.system(size: 11.0, weight: .bold))
                    .foregroundColor(.primary)
                OpticDotMatrixText(text: String(format: "%02d", day), dotPitch: isObsidianCrystal ? 2.75 : 3.1, color: isDark ? .white : .primary)
                Text("\(month)月 · \(weekDay)")
                    .font(.system(size: 9.4, weight: .semibold))
                    .foregroundColor(.primary.opacity(0.84))
                Text("农历\(lunar)")
                    .font(.system(size: 8.6))
                    .foregroundColor(.secondary)

                Spacer(minLength: 2)

                if let firstEvent = lifestyle.todayEvents.first {
                    VStack(alignment: .leading, spacing: 1.5) {
                        Text(firstEvent.timeText)
                            .font(.system(size: 8.4, weight: .bold, design: .monospaced))
                            .foregroundColor(Color(red: 0.34, green: 0.82, blue: 1.0))
                        Text(firstEvent.title)
                            .font(.system(size: 9.0, weight: .medium))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(innerTileFill))
                } else {
                    Text("今日暂无排期")
                        .font(.system(size: 8.6))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(innerTileFill))
                }
            }
            .frame(width: isObsidianCrystal ? 98 : 106, alignment: .leading)

            VStack(spacing: 3.5) {
                let dows = ["一", "二", "三", "四", "五", "六", "日"]
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: isObsidianCrystal ? 2 : 3) {
                    ForEach(dows, id: \.self) { label in
                        Text(label)
                            .font(.system(size: 8.0, weight: .semibold))
                            .foregroundColor(.secondary.opacity(0.75))
                    }
                    ForEach(Array(gridDays.enumerated()), id: \.offset) { _, cell in
                        ZStack {
                            if cell.isToday {
                                Circle()
                                    .fill(isDark ? Color.white : coral)
                                    .frame(width: isObsidianCrystal ? 15.5 : 17, height: isObsidianCrystal ? 15.5 : 17)
                                    .shadow(color: (isDark ? Color.white : coral).opacity(0.45), radius: 4)
                            }
                            Text(cell.day > 0 ? "\(cell.day)" : "")
                                .font(.system(size: 8.4, weight: cell.isToday ? .bold : .medium, design: .rounded))
                                .foregroundColor(cell.isToday ? (isDark ? Color(red: 0.05, green: 0.06, blue: 0.09) : .white) : (cell.inCurrentMonth ? .primary.opacity(0.84) : .secondary.opacity(0.32)))
                        }
                        .frame(height: isObsidianCrystal ? 15.5 : 17)
                    }
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, isObsidianCrystal ? 6.5 : 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: innerTileCorner - 2, style: .continuous).fill(innerTileFill))
            .overlay(RoundedRectangle(cornerRadius: innerTileCorner - 2, style: .continuous).stroke(innerTileBorder, lineWidth: 0.6))
        }
        .padding(12)
    }

    private var calendarSmallWidget: some View {
        let now = Date()
        let cal = Calendar.current
        let month = cal.component(.month, from: now)
        let day = cal.component(.day, from: now)
        let lunar = WidgetLifestyleManager.lunarDateString(for: now)
        let weekDay = WidgetLifestyleManager.weekdayShortCN(for: now)
        let weekCells = Self.buildCurrentWeekDays(for: now)
        let coral = Color(red: 1.0, green: 0.42, blue: 0.46)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("今日日历")
                        .font(.system(size: 11.2, weight: .bold))
                        .foregroundColor(.primary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        OpticDotMatrixText(text: String(format: "%02d", day), dotPitch: 2.55, color: isDark ? .white : .primary)
                        Text(weekDay)
                            .font(.system(size: 9.2, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                }
                Spacer(minLength: 2)
                smallBadge("\(month)月", tint: coral)
            }

            Spacer(minLength: 0)

            HStack(spacing: 0) {
                ForEach(Array(weekCells.enumerated()), id: \.offset) { _, c in
                    VStack(spacing: 3) {
                        Text(c.dow)
                            .font(.system(size: 7.8, weight: .medium))
                            .foregroundColor(c.isToday ? .primary : .secondary.opacity(0.75))
                        ZStack {
                            if c.isToday {
                                Circle()
                                    .fill(isDark ? Color.white : coral)
                                    .frame(width: 19, height: 19)
                            }
                            Text("\(c.day)")
                                .font(.system(size: 9.0, weight: c.isToday ? .bold : .medium, design: .rounded))
                                .foregroundColor(c.isToday ? (isDark ? Color(red: 0.05, green: 0.06, blue: 0.09) : .white) : .primary.opacity(0.80))
                        }
                        .frame(height: 19)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(innerTileFill))
            .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).stroke(innerTileBorder, lineWidth: 0.55))

            HStack(spacing: 5) {
                Circle()
                    .fill(Color(red: 0.34, green: 0.82, blue: 1.0))
                    .frame(width: 5, height: 5)
                Text(lifestyle.todayEvents.first.map { "\($0.timeText) \($0.title)" } ?? "农历\(lunar)")
                    .font(.system(size: 8.8, weight: .medium))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, isObsidianCrystal ? 8 : 0)
            .padding(.bottom, isObsidianCrystal ? 3 : 0)
        }
        .padding(12)
    }

    private struct MonthDayCell {
        let day: Int
        let inCurrentMonth: Bool
        let isToday: Bool
    }

    private static func buildMonthGridDays(for date: Date) -> [MonthDayCell] {
        var cal = Calendar.current
        cal.firstWeekday = 2 // 周一为一周开始
        let todayDay = cal.component(.day, from: date)
        guard let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: date)),
              let range = cal.range(of: .day, in: .month, for: monthStart) else { return [] }
        let wd = cal.component(.weekday, from: monthStart)
        let leadingBlanks = (wd + 5) % 7 // 周一=0 .. 周日=6
        var cells: [MonthDayCell] = []
        for _ in 0..<leadingBlanks {
            cells.append(MonthDayCell(day: 0, inCurrentMonth: false, isToday: false))
        }
        for d in range {
            cells.append(MonthDayCell(day: d, inCurrentMonth: true, isToday: d == todayDay))
        }
        while cells.count < 35 {
            cells.append(MonthDayCell(day: 0, inCurrentMonth: false, isToday: false))
        }
        return Array(cells.prefix(35))
    }

    private struct WeekDayCell {
        let dow: String
        let day: Int
        let isToday: Bool
    }

    private static func buildCurrentWeekDays(for date: Date) -> [WeekDayCell] {
        let cal = Calendar.current
        let wd = cal.component(.weekday, from: date)
        let offsetFromMonday = (wd + 5) % 7
        guard let monday = cal.date(byAdding: .day, value: -offsetFromMonday, to: cal.startOfDay(for: date)) else { return [] }
        let labels = ["一", "二", "三", "四", "五", "六", "日"]
        return (0..<7).map { i in
            let d = cal.date(byAdding: .day, value: i, to: monday) ?? date
            return WeekDayCell(
                dow: labels[i],
                day: cal.component(.day, from: d),
                isToday: cal.isDate(d, inSameDayAs: date)
            )
        }
    }
}

/// 细粒度单数据源观察器：仅当该小组件自身依赖的 ObservableObject 变化时才重绘，彻底消除跨模块无效刷新
private struct ScopedWidgetObserver1<O1: ObservableObject, Content: View>: View {
    @ObservedObject var obj: O1
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}

private struct ScopedWidgetObserver2<O1: ObservableObject, O2: ObservableObject, Content: View>: View {
    @ObservedObject var obj1: O1
    @ObservedObject var obj2: O2
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}

private struct ScopedWidgetObserver3<O1: ObservableObject, O2: ObservableObject, O3: ObservableObject, Content: View>: View {
    @ObservedObject var obj1: O1
    @ObservedObject var obj2: O2
    @ObservedObject var obj3: O3
    @ViewBuilder let content: () -> Content
    var body: some View { content() }
}
