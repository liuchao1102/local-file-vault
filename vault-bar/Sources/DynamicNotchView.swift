import SwiftUI
import AppKit

/// 独立顶部常驻灵动岛胶囊视图（与下方抽屉面板完全解耦，下方内容高度怎么变，灵动岛胶囊 0.00px 绝对不动！）
struct DynamicNotchRootView: View {
    let screenKey: String
    @ObservedObject var notch: DynamicNotchManager
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var music: MusicPlayerManager
    @ObservedObject var lanShare: LANShareManager
    @ObservedObject var audioBT: AudioBluetoothManager
    @ObservedObject var aiToken: AITokenUsageManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var vault: VaultBridge
    @ObservedObject var prefs: AppPreferencesManager = .shared
    var onOpenSettings: (SettingsSection?) -> Void = { _ in }

    private let cyan = Color(red: 0.24, green: 0.68, blue: 1.0)
    private let amber = Color(red: 1.0, green: 0.68, blue: 0.22)
    private let mint = Color(red: 0.25, green: 0.90, blue: 0.52)
    private let coral = Color(red: 1.0, green: 0.42, blue: 0.36)
    private let violet = Color(red: 0.68, green: 0.50, blue: 1.0)

    private var isMusicLive: Bool {
        music.hasActiveTrack && music.isPlaying
    }

    private var isTransferLive: Bool {
        lanShare.isSending
    }

    private var isThisExpanded: Bool {
        notch.isExpanded && notch.expandedScreenKey == screenKey
    }

    private var isThisExpandedMounted: Bool {
        notch.isExpandedMounted && notch.expandedScreenKey == screenKey
    }

    private var isThisDragTray: Bool {
        notch.isDragTrayOpen && notch.dragTrayScreenKey == screenKey
    }

    var body: some View {
        let pillSize = notch.compactContentSize(forScreenKey: screenKey)
        let pillCorner = pillSize.height / 2.0
        let traySize = notch.dragTrayContentSize(forScreenKey: screenKey)
        let nStyle = prefs.notchStyle
        let accent: Color = isMusicLive ? music.artworkAccent : (prefs.uiTheme.fixedAccent ?? cyan)
        let outerCorner: CGFloat = {
            if isThisDragTray { return nStyle == .notchEar ? 26 : 26 }
            switch nStyle {
            case .applePill:   return pillCorner
            case .notchEar:    return 0
            case .frostedBar:  return 12
            case .minimalSilk: return 14
            }
        }()

        ZStack {
            if isThisDragTray {
                dragTrayShellBackdrop(style: nStyle)
                    .allowsHitTesting(false)
                dragDropTrayView
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            } else {
                notchShellBackdrop(style: nStyle, pillSize: pillSize, accent: accent)
                    .allowsHitTesting(false)
                compactFloatingPillOverlay
            }
        }
        .frame(width: isThisDragTray ? traySize.width : pillSize.width,
               height: isThisDragTray ? traySize.height : pillSize.height)
        .clipShape(NotchDynamicClipShape(useTopAttachedNotch: (nStyle == .notchEar), cornerRadius: outerCorner))
        .opacity(prefs.notchOpacity)
        .scaleEffect(notch.pillTapPulse ? 0.965 : 1.0)
        .overlay(alignment: .bottom) {
            Capsule()
                .fill(Color.white.opacity((isThisExpanded && !isThisDragTray) ? 0.45 : 0.0))
                .frame(width: (isThisExpanded && !isThisDragTray) ? 34 : 10, height: 2.2)
                .offset(y: 4.5)
                .animation(.spring(response: 0.36, dampingFraction: 0.80), value: isThisExpanded)
                .allowsHitTesting(false)
        }
        .animation(.spring(response: 0.30, dampingFraction: 0.82), value: isThisDragTray)
        .padding(.top, DynamicNotchManager.shadowPadTop)
        .padding(.horizontal, DynamicNotchManager.shadowPadX)
        .padding(.bottom, DynamicNotchManager.shadowPadBottom)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onChange(of: isMusicLive) { _, playing in
            notch.syncSize(isMusicPlaying: playing, isTransferring: isTransferLive, animated: true)
        }
        .onChange(of: isTransferLive) { _, sending in
            notch.syncSize(isMusicPlaying: isMusicLive, isTransferring: sending, animated: true)
        }
        .onChange(of: notch.transientHUD) { _, _ in
            notch.syncSize(isMusicPlaying: isMusicLive, isTransferring: isTransferLive, animated: true)
        }
        .onChange(of: prefs.notchStyle) { _, _ in
            notch.repositionAllPanels(animated: true)
        }
    }

    // MARK: - 4 套高审美灵动岛形态底壳（经典药丸 / 贴顶真刘海 / 冰晶玻璃浮条 / 丝绒圆角浮岛）
    @ViewBuilder
    private func notchShellBackdrop(style: NotchIslandStyle, pillSize: NSSize, accent: Color) -> some View {
        switch style {
        case .applePill:
            let topBorderOpacity: Double = isThisExpanded ? 0.34 : 0.24
            let botBorderOpacity: Double = isThisExpanded ? 0.14 : 0.09
            Capsule(style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(red: 0.068, green: 0.074, blue: 0.092), Color(red: 0.022, green: 0.025, blue: 0.032)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .fill(LinearGradient(colors: [Color.white.opacity(0.08), Color.clear, Color.clear], startPoint: .top, endPoint: .bottom))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(topBorderOpacity), Color.white.opacity(0.05), Color.white.opacity(botBorderOpacity)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: isThisExpanded ? 0.85 : 0.72
                        )
                )
                .shadow(color: .black.opacity(isThisExpanded ? 0.48 : 0.40), radius: isThisExpanded ? 14 : 11, y: 4)

        case .notchEar:
            TopAttachedNotchShape(bottomRadius: 15)
                .fill(Color.black)
                .overlay(
                    TopAttachedNotchShape(bottomRadius: 15)
                        .stroke(Color.white.opacity(0.14), lineWidth: 0.6)
                )
                .shadow(color: .black.opacity(0.36), radius: 9, y: 3)

        case .frostedBar:
            let r: CGFloat = isThisDragTray ? 24 : 16
            ZStack {
                NativeLiquidGlassBackdrop(
                    isDark: true,
                    cornerRadius: r,
                    clearStyle: false,
                    tintColor: NSColor(calibratedRed: 0.08, green: 0.11, blue: 0.16, alpha: 0.16),
                    interactive: true
                )
            }
            .clipShape(RoundedRectangle(cornerRadius: r, style: .continuous))
            .shadow(color: .black.opacity(0.26), radius: 12, y: 4)

        case .minimalSilk:
            let r: CGFloat = isThisDragTray ? 20 : 14
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color(red: 0.105, green: 0.110, blue: 0.130), Color(red: 0.055, green: 0.058, blue: 0.072)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                // 底部精致呼吸微光细线
                Capsule()
                    .fill(accent.opacity(0.75))
                    .frame(width: min(44, pillSize.width * 0.22), height: 2.0)
                    .padding(.bottom, 2.5)
                    .shadow(color: accent.opacity(0.55), radius: 3)
            }
            .overlay(
                RoundedRectangle(cornerRadius: r, style: .continuous)
                    .stroke(
                        LinearGradient(colors: [Color.white.opacity(0.26), Color.white.opacity(0.06)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 0.75
                    )
            )
            .shadow(color: .black.opacity(0.40), radius: 11, y: 4)
        }
    }

    // MARK: - 紧凑胶囊内容与点击/拖拽热区
    private var compactFloatingPillOverlay: some View {
        let dragBinding = Binding<Bool>(
            get: { isThisDragTray },
            set: { hit in
                if hit { notch.setDragHovering(true, onScreenKey: screenKey) }
            }
        )

        return ZStack {
            NativeFileDropOverlay(
                isTargeted: dragBinding,
                onNativeDragChanged: {
                    notch.handlePillDragChanged(onScreenKey: screenKey)
                },
                onNativeDragEnded: {
                    notch.handlePillDragEnded(onScreenKey: screenKey)
                }
            ) { urls in
                vault.importFiles(urls) { msg in
                    notch.showTransientHUD(icon: "checkmark.circle.fill", title: "已入库", detail: msg, progress: 1.0, tintHex: "#40E685")
                }
            }

            compactPillContent
                .allowsHitTesting(false)
                .animation(.easeInOut(duration: 0.20), value: isMusicLive)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .contentShape(Capsule(style: .continuous))
        .onHover { hovering in
            notch.handleHoverChange(hovering, onScreenKey: screenKey)
        }
        .contextMenu {
            Button(isThisExpanded ? "收回 Vault Bar 控制台" : "展开 Vault Bar 控制台") { notch.toggleExpand(onScreenKey: screenKey) }
            Button("打开偏好设置（样式 / 主题 / 功能）…") { onOpenSettings(.notch) }
            Button("快捷调节尺寸与 AI 额度…") { notch.openSizeAdjustPanel(nearScreenKey: screenKey) }
            Divider()
            Menu("切换灵动岛样式") {
                ForEach(NotchIslandStyle.allCases) { st in
                    Button {
                        prefs.notchStyle = st
                    } label: {
                        HStack {
                            Text(st.title)
                            if prefs.notchStyle == st { Image(systemName: "checkmark") }
                        }
                    }
                }
            }
            Menu("位置模式（支持直接按住拖动）") {
                ForEach(NotchPositionMode.allCases) { m in
                    Button {
                        notch.positionMode = m
                    } label: {
                        HStack {
                            Text(m.label)
                            if notch.positionMode == m { Image(systemName: "checkmark") }
                        }
                    }
                }
                Divider()
                Button("重置回顶部居中位置") { notch.resetIslandPositions() }
            }
            Toggle("悬停自动展开（防误触）", isOn: $notch.hoverToExpand)
            Button("重置默认尺寸 (196×34)") { notch.resetIslandDimensions() }
            Divider()
            Button("切回经典菜单栏模式") { notch.setPresentationMode(.menuBar) }
        }
    }

    @ViewBuilder
    private var compactPillContent: some View {
        let pillSz = notch.compactContentSize(forScreenKey: screenKey)
        let pillW = pillSz.width
        let pillH = pillSz.height
        // Apple 同心圆角留白比例：左右徽章与胶囊半圆端点同心对齐，呼吸感更精致
        let padH = max(7.5, min(14, (pillH - max(16, min(22, pillH - 12))) * 0.55 + 2.5))
        let iconSz = max(16, min(22, pillH - 12))
        let fontSz = max(8.8, min(10.5, pillH * 0.29))

        if isTransferLive {
            // P2 局域网传输实时进度（左图标+速度，右绿色动态进度环+百分比）
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: iconSz * 0.30, style: .continuous).fill(mint.opacity(0.20))
                    Image(systemName: "arrow.up.doc.fill").font(.system(size: iconSz * 0.50, weight: .semibold)).foregroundColor(mint)
                }
                .frame(width: iconSz, height: iconSz)

                if pillW >= 198 {
                    Text(lanShare.transferStatus.isEmpty ? "发送中" : lanShare.transferStatus)
                        .font(.system(size: fontSz, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    Text("\(Int(lanShare.sendProgress * 100))%")
                        .font(.system(size: fontSz * 0.94, weight: .bold, design: .monospaced))
                        .foregroundColor(mint)
                    progressRing(progress: lanShare.sendProgress, color: mint, size: iconSz * 0.84)
                }
            }
            .padding(.horizontal, padH)
        } else if let hud = notch.transientHUD {
            let tint = notchColor(hex: hud.tintHex)
            HStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: iconSz * 0.30, style: .continuous).fill(tint.opacity(0.20))
                    Image(systemName: hud.icon).font(.system(size: iconSz * 0.50, weight: .bold)).foregroundColor(tint)
                }
                .frame(width: iconSz, height: iconSz)

                if pillW >= 190 {
                    Text(hud.title)
                        .font(.system(size: fontSz, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                HStack(spacing: 4) {
                    if !hud.detail.isEmpty {
                        Text(hud.detail)
                            .font(.system(size: fontSz * 0.92, weight: .bold, design: .monospaced))
                            .foregroundColor(tint)
                            .lineLimit(1)
                    }
                    if let p = hud.progress {
                        progressRing(progress: p, color: tint, size: iconSz * 0.82)
                    }
                }
            }
            .padding(.horizontal, padH)
        } else if isMusicLive {
            // P4 音乐播放灵动态（严格保持用户设定的灵动岛固定长度不变，封面 + 歌名 + 右侧波形紧凑均衡排布）
            HStack(spacing: 5.5) {
                Group {
                    if let art = music.artworkImage {
                        Image(nsImage: art).resizable().aspectRatio(contentMode: .fill)
                    } else {
                        RoundedRectangle(cornerRadius: iconSz * 0.30, style: .continuous)
                            .fill(music.artworkAccent)
                            .overlay(Image(systemName: "music.note").font(.system(size: iconSz * 0.46, weight: .bold)).foregroundColor(.white))
                    }
                }
                .frame(width: iconSz, height: iconSz)
                .clipShape(RoundedRectangle(cornerRadius: iconSz * 0.32, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: iconSz * 0.32, style: .continuous).stroke(Color.white.opacity(0.26), lineWidth: 0.5))
                .layoutPriority(2)

                if prefs.showNotchMusicTitle {
                    Text(music.title.isEmpty ? music.source.rawValue : music.title)
                        .font(.system(size: fontSz, weight: .semibold))
                        .foregroundColor(.white.opacity(0.95))
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Spacer(minLength: 4)
                }

                notchLiveWaveCanvas(accent: music.artworkAccent)
                    .frame(width: max(15, min(20, iconSz * 0.90)), height: max(11, min(16, iconSz * 0.64)))
                    .layoutPriority(2)
            }
            .padding(.horizontal, padH)
        } else {
            // P5 用户可自由定制的左右双槽有用信息（绝不展示无意义空白圆圈！）
            HStack(spacing: 6) {
                leftSlotContent(pillW: pillW, iconSz: iconSz, fontSz: fontSz)
                Spacer(minLength: 6)
                rightSlotContent(pillW: pillW, iconSz: iconSz, fontSz: fontSz)
            }
            .padding(.horizontal, padH)
        }
    }

    @ViewBuilder
    private func leftSlotContent(pillW: CGFloat, iconSz: CGFloat, fontSz: CGFloat) -> some View {
        switch notch.leftSlot {
        case .brandIcon:
            // 精雕银白陶瓷微光方徽 + 锐利居中 V（与胶囊半圆外框严格同心留白）
            ZStack {
                RoundedRectangle(cornerRadius: iconSz * 0.30, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.white, Color(red: 0.89, green: 0.91, blue: 0.95)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: iconSz * 0.30, style: .continuous)
                            .stroke(Color.white.opacity(0.65), lineWidth: 0.5)
                    )
                    .shadow(color: .white.opacity(0.18), radius: 2.5)
                Text("V")
                    .font(.system(size: iconSz * 0.58, weight: .black, design: .rounded))
                    .foregroundColor(Color(red: 0.05, green: 0.06, blue: 0.09))
            }
            .frame(width: iconSz, height: iconSz)
        case .cpuMem:
            HStack(spacing: 5) {
                notchMetricModuleView(
                    style: prefs.notchCpuStyle,
                    icon: "cpu",
                    shortValue: String(format: "%.0f%%", monitor.cpuUsage),
                    dialCenter: String(format: "%.0f", monitor.cpuUsage),
                    dialSub: "C",
                    progress: monitor.cpuUsage / 100.0,
                    color: Self.cpuSemanticColor(monitor.cpuUsage),
                    iconSz: iconSz,
                    fontSz: fontSz
                )
                if pillW >= 224 {
                    notchMetricModuleView(
                        style: prefs.notchMemStyle,
                        icon: "memorychip",
                        shortValue: String(format: "%.0f%%", monitor.memPercent),
                        dialCenter: String(format: "%.0f", monitor.memPercent),
                        dialSub: "M",
                        progress: monitor.memPercent / 100.0,
                        color: Self.memSemanticColor(monitor.memPercent),
                        iconSz: iconSz,
                        fontSz: fontSz
                    )
                }
            }
        case .cpuOnly:
            notchMetricModuleView(
                style: prefs.notchCpuStyle,
                icon: "cpu",
                shortValue: String(format: "CPU %.0f%%", monitor.cpuUsage),
                dialCenter: String(format: "%.0f", monitor.cpuUsage),
                dialSub: "C",
                progress: monitor.cpuUsage / 100.0,
                color: Self.cpuSemanticColor(monitor.cpuUsage),
                iconSz: iconSz,
                fontSz: fontSz
            )
        case .aiToken:
            aiTokenBadgeView(iconSz: iconSz, fontSz: fontSz, showRing: false)
        case .netSpeed:
            notchMetricModuleView(
                style: prefs.notchNetStyle,
                icon: "arrow.down",
                shortValue: compactSpeedText(monitor.netDownBps),
                dialCenter: compactSpeedText(monitor.netDownBps).replacingOccurrences(of: "KB", with: "K").replacingOccurrences(of: "MB", with: "M"),
                dialSub: "↓",
                progress: Self.netSpeedProgress(monitor.netDownBps),
                color: Self.netSpeedSemanticColor(monitor.netDownBps),
                iconSz: iconSz,
                fontSz: fontSz
            )
        case .clock:
            Text(currentShortClock())
                .font(.system(size: fontSz, weight: .bold, design: .monospaced))
                .foregroundColor(.white)
        }
    }

    @ViewBuilder
    private func rightSlotContent(pillW: CGFloat, iconSz: CGFloat, fontSz: CGFloat) -> some View {
        // 若正在进行番茄钟/计时倒计时，优先醒目提示倒计时
        if let badge = actions.activeMenuBarBadge, notch.rightSlot != .aiToken {
            Text(badge)
                .font(.system(size: fontSz * 0.95, weight: .bold, design: .monospaced))
                .foregroundColor(coral)
                .lineLimit(1)
        } else {
            switch notch.rightSlot {
            case .macBattery:
                macBatteryRingView(iconSz: iconSz, fontSz: fontSz, pillW: pillW)
            case .aiToken:
                aiTokenBadgeView(iconSz: iconSz, fontSz: fontSz, showRing: true)
            case .netSpeed:
                notchMetricModuleView(
                    style: prefs.notchNetStyle,
                    icon: "arrow.down",
                    shortValue: "↓\(compactSpeedText(monitor.netDownBps))",
                    dialCenter: compactSpeedText(monitor.netDownBps).replacingOccurrences(of: "KB", with: "K").replacingOccurrences(of: "MB", with: "M"),
                    dialSub: "↓",
                    progress: Self.netSpeedProgress(monitor.netDownBps),
                    color: Self.netSpeedSemanticColor(monitor.netDownBps),
                    iconSz: iconSz,
                    fontSz: fontSz
                )
            case .memRing:
                notchMetricModuleView(
                    style: prefs.notchMemStyle,
                    icon: "memorychip",
                    shortValue: String(format: "RAM %.0f%%", monitor.memPercent),
                    dialCenter: String(format: "%.0f", monitor.memPercent),
                    dialSub: "%",
                    progress: monitor.memPercent / 100.0,
                    color: Self.memSemanticColor(monitor.memPercent),
                    iconSz: iconSz,
                    fontSz: fontSz
                )
            case .btBattery:
                if let bt = audioBT.bluetoothDevices.first(where: { $0.primaryPercent >= 0 }) {
                    notchMetricModuleView(
                        style: prefs.notchBtStyle,
                        icon: bt.icon,
                        shortValue: "\(bt.primaryPercent)%",
                        dialCenter: "\(bt.primaryPercent)",
                        dialSub: "%",
                        progress: Double(bt.primaryPercent) / 100.0,
                        color: Self.batterySemanticColor(bt.primaryPercent),
                        iconSz: iconSz,
                        fontSz: fontSz
                    )
                } else {
                    macBatteryRingView(iconSz: iconSz, fontSz: fontSz, pillW: pillW)
                }
            case .clock:
                Text(currentShortClock())
                    .font(.system(size: fontSz, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.92))
            case .pomodoro:
                if let badge = actions.activeMenuBarBadge {
                    Text(badge)
                        .font(.system(size: fontSz * 0.94, weight: .bold, design: .monospaced))
                        .foregroundColor(coral)
                } else {
                    HStack(spacing: 3) {
                        Image(systemName: "flame.fill").font(.system(size: fontSz * 0.85)).foregroundColor(coral)
                        Text("25:00").font(.system(size: fontSz * 0.92, weight: .bold, design: .monospaced)).foregroundColor(.white.opacity(0.75))
                    }
                }
            }
        }
    }

    /// 统一语义健康色阶：一眼区分 CPU / 内存占用高低、电量高低、AI 额度余量与网速快慢
    private static let semanticGreen  = Color(red: 0.16, green: 0.88, blue: 0.50)
    private static let semanticAmber  = Color(red: 1.00, green: 0.69, blue: 0.16)
    private static let semanticRed    = Color(red: 1.00, green: 0.30, blue: 0.28)
    private static let semanticSky    = Color(red: 0.28, green: 0.72, blue: 1.00)
    private static let semanticTeal   = Color(red: 0.16, green: 0.88, blue: 0.70)
    private static let semanticHot    = Color(red: 1.00, green: 0.32, blue: 0.58)

    static func cpuSemanticColor(_ pct: Double) -> Color {
        if pct >= 75 { return semanticRed }
        if pct >= 45 { return semanticAmber }
        return semanticGreen
    }

    static func memSemanticColor(_ pct: Double) -> Color {
        if pct >= 80 { return semanticRed }
        if pct >= 60 { return semanticAmber }
        return semanticGreen
    }

    static func batterySemanticColor(_ pct: Int) -> Color {
        if pct <= 20 { return semanticRed }
        if pct <= 50 { return semanticAmber }
        return semanticGreen
    }

    static func aiQuotaSemanticColor(_ ratio: Double) -> Color {
        if ratio <= 0.20 { return semanticRed }
        if ratio <= 0.50 { return semanticAmber }
        return semanticGreen
    }

    static func netSpeedSemanticColor(_ bps: Double) -> Color {
        if bps >= 10 * 1024 * 1024 { return semanticHot }      // >= 10 MB/s 极速满载
        if bps >= 2 * 1024 * 1024  { return semanticAmber }    // 2~10 MB/s 高速下载
        if bps >= 200 * 1024       { return semanticTeal }     // 200KB~2MB/s 活跃流畅
        return semanticSky                                      // < 200 KB/s 静谧微速
    }

    static func netSpeedProgress(_ bps: Double) -> Double {
        guard bps > 1024 else { return 0.10 }
        // 对数刻度映射：50KB/s~50MB/s 每一档都有明显视觉弧长变化
        let norm = log10(1.0 + bps / 120_000.0) / log10(1.0 + 450.0)
        return max(0.12, min(1.0, norm))
    }

    /// 电脑电池电量模块（绿 / 黄 / 红实时语义色阶）
    private func macBatteryRingView(iconSz: CGFloat, fontSz: CGFloat, pillW: CGFloat) -> some View {
        let pct = max(0, min(100, monitor.batteryLevel ?? 100))
        return notchMetricModuleView(
            style: prefs.notchBatteryStyle,
            icon: monitor.batteryCharging ? "bolt.fill" : "battery.100",
            shortValue: "\(pct)%",
            dialCenter: "\(pct)",
            dialSub: monitor.batteryCharging ? "bolt" : "%",
            progress: Double(pct) / 100.0,
            color: Self.batterySemanticColor(pct),
            iconSz: iconSz,
            fontSz: fontSz
        )
    }

    /// 通用灵动岛小模块 4 套独立 UI 样式渲染器（精致复刻图3四种仪表盘结构 + 实时健康语义色阶）
    private func notchMetricModuleView(
        style: NotchMetricStyle,
        icon: String,
        shortValue: String,
        dialCenter: String,
        dialSub: String,
        progress: Double,
        color: Color,
        iconSz: CGFloat,
        fontSz: CGFloat
    ) -> some View {
        let dialSz = max(24, min(31, iconSz * 1.28))
        return NotchReplicaDialView(
            style: style,
            progress: progress,
            centerText: dialCenter,
            bottomSymbol: dialSub,
            color: color,
            size: dialSz
        )
    }

    /// AI Token / 周额度模块（绿 / 黄 / 红实时剩余量色阶）
    private func aiTokenBadgeView(iconSz: CGFloat, fontSz: CGFloat, showRing: Bool) -> some View {
        let pct = aiToken.remainingPercent
        let pctInt = Int(round(pct * 100))
        let ringColor = Self.aiQuotaSemanticColor(pct)
        if !showRing {
            return AnyView(
                notchMetricModuleView(
                    style: prefs.notchAiStyle,
                    icon: "sparkles",
                    shortValue: "\(aiToken.provider.shortTag) \(pctInt)%",
                    dialCenter: "\(pctInt)",
                    dialSub: "AI",
                    progress: pct,
                    color: ringColor,
                    iconSz: iconSz,
                    fontSz: fontSz
                )
            )
        }
        return AnyView(
            HStack(spacing: 4.5) {
                Text(aiToken.provider.shortTag)
                    .font(.system(size: fontSz * 0.88, weight: .bold, design: .monospaced))
                    .foregroundColor(.white.opacity(0.9))
                    .lineLimit(1)
                notchMetricModuleView(
                    style: prefs.notchAiStyle,
                    icon: "sparkles",
                    shortValue: "\(aiToken.provider.shortTag) \(pctInt)%",
                    dialCenter: "\(pctInt)",
                    dialSub: "%",
                    progress: pct,
                    color: ringColor,
                    iconSz: iconSz,
                    fontSz: fontSz
                )
            }
        )
    }

    // MARK: - 拖拽投放态专属深邃玻璃底座（杜绝 Capsule 56pt 大圆角露底与胶囊内容穿帮！）
    @ViewBuilder
    private func dragTrayShellBackdrop(style: NotchIslandStyle) -> some View {
        let shape = NotchDynamicClipShape(useTopAttachedNotch: (style == .notchEar), cornerRadius: 26)
        let activeGlow: Color = {
            if notch.isDropOverVault { return cyan }
            if notch.isDropOverLAN || notch.dropOverPeerID != nil { return mint }
            return Color(red: 0.40, green: 0.64, blue: 1.0)
        }()
        ZStack {
            if style == .frostedBar {
                VisualEffectBackdrop(isDark: true, cornerRadius: 26)
                shape.fill(Color(red: 0.11, green: 0.13, blue: 0.18).opacity(0.76))
            } else {
                shape.fill(
                    LinearGradient(
                        colors: [Color(red: 0.088, green: 0.095, blue: 0.122), Color(red: 0.036, green: 0.040, blue: 0.054)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
            }
            // 随悬停目标实时变色的顶部柔光极光
            RadialGradient(
                colors: [activeGlow.opacity(0.24), activeGlow.opacity(0.05), .clear],
                center: UnitPoint(x: notch.isDropOverVault ? 0.28 : ((notch.isDropOverLAN || notch.dropOverPeerID != nil) ? 0.72 : 0.50), y: 0.0),
                startRadius: 8,
                endRadius: 220
            )
            .animation(.easeOut(duration: 0.22), value: notch.isDropOverVault)
            .animation(.easeOut(duration: 0.22), value: notch.isDropOverLAN)
            .animation(.easeOut(duration: 0.22), value: notch.dropOverPeerID)

            // 顶部极细光学反光
            LinearGradient(
                colors: [Color.white.opacity(0.11), Color.clear],
                startPoint: .top,
                endPoint: UnitPoint(x: 0.5, y: 0.28)
            )

            // 精致外轮廓高光描边
            shape.stroke(
                LinearGradient(
                    colors: [
                        activeGlow.opacity(notch.isDropOverVault || notch.isDropOverLAN || notch.dropOverPeerID != nil ? 0.65 : 0.34),
                        Color.white.opacity(0.10),
                        Color.white.opacity(0.08)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.95
            )
        }
        .shadow(color: .black.opacity(0.50), radius: 18, y: 8)
    }

    // MARK: - 拖拽文件近顶磁吸双槽投放坞（3D Vault 速存 + 局域网单/多设备直传）
    private var dragDropTrayView: some View {
        let backdropTarget = Binding<Bool>(
            get: { notch.isDropOverTrayBackdrop },
            set: { hit in
                notch.isDropOverTrayBackdrop = hit
                notch.setDragHovering(hit, onScreenKey: screenKey)
            }
        )
        let vaultTarget = Binding<Bool>(
            get: { notch.isDropOverVault },
            set: { hit in
                notch.isDropOverVault = hit
                notch.setDragHovering(hit, onScreenKey: screenKey)
            }
        )
        let lanTarget = Binding<Bool>(
            get: { notch.isDropOverLAN },
            set: { hit in
                notch.isDropOverLAN = hit
                notch.setDragHovering(hit, onScreenKey: screenKey)
            }
        )
        let peers = lanShare.peers
        let hoveredPeer = peers.first(where: { $0.id == notch.dropOverPeerID }) ?? (notch.isDropOverLAN ? peers.first : nil)

        let headerDotColor: Color = {
            if notch.isDropOverVault { return cyan }
            if hoveredPeer != nil || notch.isDropOverLAN { return mint }
            return Color.white.opacity(0.75)
        }()
        let headerPrompt: String = {
            if notch.isDropOverVault { return "松手立即归档存入 3D Vault" }
            if let hp = hoveredPeer { return "松手立即高速发送给 \(hp.name)" }
            if notch.isDropOverLAN { return "松手复制局域网快传链接" }
            return "移至下方磁吸槽位松手即可完成"
        }()

        return ZStack {
            // 底层安全兜底热区：手指在两张卡片缝隙或顶栏滑过时绝不误触收起
            NativeFileDropOverlay(isTargeted: backdropTarget) { urls in
                notch.closeDragTrayImmediately(isMusicPlaying: isMusicLive, isTransferring: isTransferLive)
                vault.importFiles(urls) { msg in
                    notch.showTransientHUD(icon: "checkmark.circle.fill", title: "已入库 Vault", detail: msg, progress: 1.0, tintHex: "#40E685", duration: 2.6)
                }
            }

            VStack(spacing: 10) {
                // 顶部状态引导条
                HStack(spacing: 7) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.white.opacity(0.95))
                        Text("V")
                            .font(.system(size: 9.5, weight: .black, design: .rounded))
                            .foregroundColor(Color(red: 0.05, green: 0.06, blue: 0.09))
                    }
                    .frame(width: 16, height: 16)

                    Circle()
                        .fill(headerDotColor)
                        .frame(width: 5.5, height: 5.5)
                        .shadow(color: headerDotColor.opacity(0.8), radius: 3)

                    Text(headerPrompt)
                        .font(.system(size: 10.8, weight: .semibold))
                        .foregroundColor(.white.opacity(0.94))
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Text("应用 · 文件夹 · 文件")
                        .font(.system(size: 9.2, weight: .medium))
                        .foregroundColor(.white.opacity(0.55))
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                }
                .padding(.horizontal, 14)
                .padding(.top, 12)
                .allowsHitTesting(false)

                // 双磁吸投放槽
                HStack(spacing: 10) {
                    // 左槽：存入 3D Vault
                    vaultDropChamber(target: vaultTarget)

                    // 右槽：局域网直传（单设备大卡片 / 多设备直投分槽 / 无设备智能提示）
                    if peers.count >= 2 {
                        multiPeerLANDropChamber(peers: Array(peers.prefix(2)))
                    } else {
                        singleLANDropChamber(peer: peers.first, target: lanTarget)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 左槽：存入 3D Vault 磁吸舱
    private func vaultDropChamber(target: Binding<Bool>) -> some View {
        let hovered = notch.isDropOverVault
        return ZStack {
            NativeFileDropOverlay(isTargeted: target) { urls in
                notch.closeDragTrayImmediately(isMusicPlaying: isMusicLive, isTransferring: isTransferLive)
                vault.importFiles(urls) { msg in
                    notch.showTransientHUD(icon: "checkmark.circle.fill", title: "已入库 Vault", detail: msg, progress: 1.0, tintHex: "#40E685", duration: 2.6)
                }
            }

            HStack(spacing: 10) {
                dropChamberJewelIcon(icon: "archivebox.fill", tint: cyan, hovered: hovered)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Text("存入 3D Vault")
                            .font(.system(size: 12.2, weight: .bold))
                            .foregroundColor(.white)
                            .lineLimit(1)
                    }
                    Text(hovered ? "松开立即入库归档" : "\(vault.activeCount) 项 · 自动分类")
                        .font(.system(size: 9.8, weight: hovered ? .semibold : .regular))
                        .foregroundColor(hovered ? cyan : Color.white.opacity(0.62))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(hovered ? cyan.opacity(0.22) : Color.white.opacity(0.065))
                if hovered {
                    RadialGradient(colors: [cyan.opacity(0.28), .clear], center: .leading, startRadius: 4, endRadius: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
            }
            .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(
                    hovered ? cyan.opacity(0.95) : Color.white.opacity(0.14),
                    lineWidth: hovered ? 1.5 : 0.8
                )
                .allowsHitTesting(false)
        )
        .scaleEffect(hovered ? 1.022 : 1.0)
        .shadow(color: hovered ? cyan.opacity(0.32) : .clear, radius: 10, y: 2)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: hovered)
    }

    /// 右槽（0~1 台设备）：局域网高速直传磁吸舱
    private func singleLANDropChamber(peer: LANPeer?, target: Binding<Bool>) -> some View {
        let hovered = notch.isDropOverLAN
        let hasPeer = (peer != nil)
        let accent = hasPeer ? mint : Color.white.opacity(0.55)
        return ZStack {
            NativeFileDropOverlay(isTargeted: target) { urls in
                notch.closeDragTrayImmediately(isMusicPlaying: isMusicLive, isTransferring: hasPeer)
                if let p = peer {
                    lanShare.sendFiles(urls, to: p)
                    notch.syncSize(isMusicPlaying: isMusicLive, isTransferring: true, animated: true)
                } else {
                    if !lanShare.shareURLString.isEmpty {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(lanShare.shareURLString, forType: .string)
                        notch.showTransientHUD(icon: "link", title: "暂无在线设备", detail: "已复制快传链接", tintHex: "#F59E0B", duration: 2.6)
                    } else {
                        notch.showTransientHUD(icon: "wifi.exclamationmark", title: "暂无在线设备", detail: "请先打开快传网页", tintHex: "#F59E0B", duration: 2.4)
                    }
                }
            }

            HStack(spacing: 10) {
                dropChamberJewelIcon(
                    icon: hasPeer ? (peer!.isWebPeer ? "globe" : "paperplane.fill") : "paperplane",
                    tint: hasPeer ? mint : Color(red: 0.48, green: 0.52, blue: 0.62),
                    hovered: hovered
                )

                VStack(alignment: .leading, spacing: 3) {
                    Text(hasPeer ? "发给 \(peer!.name)" : "局域网直传")
                        .font(.system(size: 12.2, weight: .bold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(
                        hasPeer
                            ? (hovered ? "松开立即高速发送" : "\(peer!.isWebPeer ? "网页端" : "客户端") · 在线直传")
                            : (hovered ? "松开复制网页快传链接" : "暂无其他在线设备")
                    )
                    .font(.system(size: 9.8, weight: hovered ? .semibold : .regular))
                    .foregroundColor(hovered ? accent : Color.white.opacity(0.60))
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            ZStack {
                RoundedRectangle(cornerRadius: 17, style: .continuous)
                    .fill(hovered ? (hasPeer ? mint.opacity(0.22) : Color.white.opacity(0.14)) : Color.white.opacity(0.065))
                if hovered && hasPeer {
                    RadialGradient(colors: [mint.opacity(0.28), .clear], center: .leading, startRadius: 4, endRadius: 120)
                        .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
                }
            }
            .allowsHitTesting(false)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .stroke(
                    hovered ? accent.opacity(0.95) : Color.white.opacity(0.14),
                    lineWidth: hovered ? 1.5 : 0.8
                )
                .allowsHitTesting(false)
        )
        .scaleEffect(hovered ? 1.022 : 1.0)
        .shadow(color: (hovered && hasPeer) ? mint.opacity(0.32) : .clear, radius: 10, y: 2)
        .animation(.spring(response: 0.24, dampingFraction: 0.78), value: hovered)
    }

    /// 右槽（多台设备在线）：直接分别投放给不同在线设备
    private func multiPeerLANDropChamber(peers: [LANPeer]) -> some View {
        VStack(spacing: 6) {
            ForEach(peers) { peer in
                let isOver = (notch.dropOverPeerID == peer.id)
                let peerTarget = Binding<Bool>(
                    get: { notch.dropOverPeerID == peer.id },
                    set: { hit in
                        if hit {
                            notch.dropOverPeerID = peer.id
                            notch.setDragHovering(true, onScreenKey: screenKey)
                        } else if notch.dropOverPeerID == peer.id {
                            notch.dropOverPeerID = nil
                            notch.setDragHovering(false, onScreenKey: screenKey)
                        }
                    }
                )
                ZStack {
                    NativeFileDropOverlay(isTargeted: peerTarget) { urls in
                        notch.closeDragTrayImmediately(isMusicPlaying: isMusicLive, isTransferring: true)
                        lanShare.sendFiles(urls, to: peer)
                        notch.syncSize(isMusicPlaying: isMusicLive, isTransferring: true, animated: true)
                    }

                    HStack(spacing: 8) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(LinearGradient(colors: [mint, mint.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            Image(systemName: peer.isWebPeer ? "globe" : "laptopcomputer")
                                .font(.system(size: 10.5, weight: .bold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 24, height: 24)

                        VStack(alignment: .leading, spacing: 1) {
                            Text("发给 \(peer.name)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundColor(.white)
                                .lineLimit(1)
                            Text(isOver ? "松手立即发送" : (peer.isWebPeer ? "网页端在线" : "客户端在线"))
                                .font(.system(size: 8.8, weight: isOver ? .semibold : .regular))
                                .foregroundColor(isOver ? mint : Color.white.opacity(0.58))
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 9)
                    .allowsHitTesting(false)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isOver ? mint.opacity(0.24) : Color.white.opacity(0.065))
                        .allowsHitTesting(false)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isOver ? mint.opacity(0.95) : Color.white.opacity(0.14), lineWidth: isOver ? 1.4 : 0.75)
                        .allowsHitTesting(false)
                )
                .scaleEffect(isOver ? 1.02 : 1.0)
                .animation(.spring(response: 0.22, dampingFraction: 0.80), value: isOver)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// 磁吸槽宝石方徽图标（与新版设置图标同源的苹果立体玻璃质感）
    private func dropChamberJewelIcon(icon: String, tint: Color, hovered: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        return ZStack {
            shape.fill(LinearGradient(colors: [tint, tint.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.fill(LinearGradient(colors: [Color.white.opacity(0.38), Color.clear], startPoint: .top, endPoint: .center))
            shape.stroke(LinearGradient(colors: [Color.white.opacity(0.65), Color.white.opacity(0.10)], startPoint: .top, endPoint: .bottom), lineWidth: 0.75)
            Image(systemName: icon)
                .font(.system(size: 15.5, weight: .semibold))
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.24), radius: 1.5, y: 0.8)
        }
        .frame(width: 38, height: 38)
        .scaleEffect(hovered ? 1.08 : 1.0)
        .shadow(color: tint.opacity(hovered ? 0.65 : 0.32), radius: hovered ? 9 : 5, y: 2)
        .animation(.spring(response: 0.24, dampingFraction: 0.74), value: hovered)
    }

    private func progressRing(progress: Double, color: Color, size: CGFloat) -> some View {
        let clamped = max(0.04, min(1.0, progress))
        let lineW = max(2.0, size * 0.15)
        return ZStack {
            Circle().stroke(color.opacity(0.24), lineWidth: lineW)
            Circle()
                .trim(from: 0, to: CGFloat(clamped))
                .stroke(color, style: StrokeStyle(lineWidth: lineW, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: size, height: size)
    }

    private func compactSpeedText(_ bps: Double) -> String {
        SystemMonitor.formatSpeed(bps)
            .replacingOccurrences(of: "/s", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    private static let shortClockFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f
    }()

    private func currentShortClock() -> String {
        Self.shortClockFormatter.string(from: Date())
    }

    private func notchLiveWaveCanvas(accent: Color) -> some View {
        TimelineView(.animation(minimumInterval: 1.0 / 10.0, paused: !isMusicLive)) { ctx in
            let t = ctx.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                let count = 5
                let barW: CGFloat = 2.2
                let step = (size.width - barW) / CGFloat(count - 1)
                let grad = Gradient(colors: [.white, accent])
                for i in 0..<count {
                    let wave = 0.5 + 0.5 * sin(t * (5.0 + Double(i) * 1.15) + Double(i) * 1.35)
                    let h = CGFloat(3.4 + wave * Double(size.height - 3.8))
                    let x = CGFloat(i) * step
                    let rect = CGRect(x: x, y: size.height - h, width: barW, height: h)
                    context.fill(Path(roundedRect: rect, cornerRadius: barW * 0.5),
                                 with: .linearGradient(grad, startPoint: CGPoint(x: x, y: rect.minY), endPoint: CGPoint(x: x, y: rect.maxY)))
                }
            }
        }
    }

    private func notchColor(hex: String) -> Color {
        let h = hex.replacingOccurrences(of: "#", with: "")
        var val: UInt64 = 0
        Scanner(string: h).scanHexInt64(&val)
        return Color(
            red: Double((val >> 16) & 0xFF) / 255.0,
            green: Double((val >> 8) & 0xFF) / 255.0,
            blue: Double(val & 0xFF) / 255.0
        )
    }
}

/// 独立下方「灵动岛二维液态生长展开 / 流畅收回」抽屉面板视图
/// 展开时从灵动岛同宽同位置向外自然舒展并向下流淌，收回时先柔和淡出内容再二维收缩吸回灵动岛底部，零文字压扁、120fps 满帧丝滑
struct DynamicNotchDrawerView<ExpandedContent: View>: View {
    @ObservedObject var notch: DynamicNotchManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var prefs: AppPreferencesManager = .shared
    let expandedContent: () -> ExpandedContent

    var body: some View {
        let panelW: CGFloat = 448
        let panelH = notch.resolvedDrawerHeight()
        let pillW = max(148, min(panelW, notch.islandWidth))
        let currentW: CGFloat = notch.isExpanded ? panelW : pillW
        let currentH: CGFloat = notch.isExpanded ? panelH : 26
        let cornerR: CGFloat = notch.isExpanded ? (prefs.uiTheme.cardCornerRadius + 2) : 16
        let apertureAnim: Animation = notch.isExpanded
            ? .spring(response: 0.40, dampingFraction: 0.80, blendDuration: 0.05)
            : .spring(response: 0.30, dampingFraction: 0.88, blendDuration: 0.04)

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                // 过渡期液态玻璃过渡底壳（让从灵动岛生长与收回的实体感浑然一体）
                RoundedRectangle(cornerRadius: cornerR, style: .continuous)
                    .fill(
                        actions.isDarkAppearance
                            ? Color(red: 0.065, green: 0.072, blue: 0.095).opacity(notch.isExpanded ? 0.0 : 0.94)
                            : Color(red: 0.94, green: 0.95, blue: 0.97).opacity(notch.isExpanded ? 0.0 : 0.94)
                    )
                    .allowsHitTesting(false)

                // 主内容始终保持原始 448×panelH 比例绝不压扁变形，通过外层二维窗口平滑展开呈现
                expandedContent()
                    .frame(width: panelW, height: panelH, alignment: .top)
                    .scaleEffect(notch.isExpanded ? 1.0 : 0.95, anchor: .top)
                    .opacity(notch.isExpanded ? 1.0 : 0.0)
                    .animation(
                        notch.isExpanded
                            ? .easeOut(duration: 0.22).delay(0.05)
                            : .easeIn(duration: 0.11),
                        value: notch.isExpanded
                    )
            }
            .frame(width: currentW, height: currentH, alignment: .top)
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerR, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerR, style: .continuous)
                    .stroke(
                        LinearGradient(
                            colors: actions.isDarkAppearance
                                ? [Color.white.opacity(0.24), Color.white.opacity(0.05)]
                                : [Color(red: 0.10, green: 0.15, blue: 0.24).opacity(0.22), Color(red: 0.10, green: 0.15, blue: 0.24).opacity(0.12)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: actions.isDarkAppearance ? 0.85 : 1.0
                    )
                    .allowsHitTesting(false)
            )
            .offset(y: notch.isExpanded ? 0 : -18)
            .opacity(notch.isExpanded ? 1.0 : 0.0)
            .allowsHitTesting(notch.isExpanded)
            .animation(apertureAnim, value: notch.isExpanded)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.clear)
    }
}

// MARK: - 复刻图3的四套高精密灵动岛圆形表盘组件（灵动岛实景与设置页预览 100% 同源渲染，仅复刻结构样式，各模块保持自身语义配色）
struct NotchReplicaDialView: View {
    let style: NotchMetricStyle
    let progress: Double
    let centerText: String
    let bottomSymbol: String
    let color: Color
    let size: CGFloat

    private var clamped: Double { max(0.0, min(1.0, progress)) }

    var body: some View {
        ZStack {
            switch style {
            case .dotKnobArc:
                dotKnobArcBody
            case .sparkleArc:
                sparkleArcBody
            case .neonSweepRing:
                neonSweepRingBody
            case .radialTicks:
                radialTicksBody
            }
        }
        .frame(width: size, height: size)
    }

    // MARK: 样式 1（图3左上）：精雕蓝宝石圆盘 + 丝滑单路径 270° 渐变弧 + 发光白圆点指针 + 像素方块数字 + 底部 %
    private var dotKnobArcBody: some View {
        Canvas { ctx, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5
            let r = min(cx, cy)

            // 1. 深邃黑曜石表盘底 + 微弱环境柔光 + 精密内收高光边
            let inset = max(0.5, size * 0.018)
            let bgPath = Path(ellipseIn: CGRect(x: inset, y: inset, width: sz.width - inset * 2, height: sz.height - inset * 2))
            ctx.fill(
                bgPath,
                with: .radialGradient(
                    Gradient(colors: [Color(red: 0.085, green: 0.092, blue: 0.118), Color(red: 0.022, green: 0.025, blue: 0.036)]),
                    center: CGPoint(x: cx, y: cy * 0.85),
                    startRadius: 1,
                    endRadius: r
                )
            )
            ctx.stroke(bgPath, with: .color(color.opacity(0.26)), lineWidth: max(0.55, size * 0.020))

            let startDeg: Double = 134.0
            let sweepDeg: Double = 272.0
            let arcR = r - max(2.2, size * 0.145)
            let arcW = max(2.0, size * 0.118)

            // 2. 丝滑单路径 270° 锥形渐变主弧（消除分段接缝，珍珠亮白 → 饱和语义主色）
            var arcPath = Path()
            arcPath.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: arcR,
                startAngle: Angle(degrees: startDeg),
                endAngle: Angle(degrees: startDeg + sweepDeg),
                clockwise: false
            )
            let arcGradient = Gradient(stops: [
                .init(color: Self.blendWhiteToTint(fraction: 0.0, tint: color), location: 0.0),
                .init(color: Self.blendWhiteToTint(fraction: 0.25, tint: color), location: 0.25),
                .init(color: color, location: 0.72),
                .init(color: color, location: 1.0)
            ])
            // 柔和弧线辉光层
            ctx.drawLayer { layerCtx in
                layerCtx.addFilter(.blur(radius: max(0.9, size * 0.035)))
                layerCtx.stroke(
                    arcPath,
                    with: .conicGradient(arcGradient, center: CGPoint(x: cx, y: cy), angle: Angle(degrees: startDeg)),
                    style: StrokeStyle(lineWidth: arcW * 1.15, lineCap: .round)
                )
            }
            // 锐利主体弧线
            ctx.stroke(
                arcPath,
                with: .conicGradient(arcGradient, center: CGPoint(x: cx, y: cy), angle: Angle(degrees: startDeg)),
                style: StrokeStyle(lineWidth: arcW, lineCap: .round)
            )

            // 3. 精致发光白圆点指示器（柔和光晕 + 主色外环 + 纯白珠芯）
            let indDeg = startDeg + clamped * sweepDeg
            let indRad = indDeg * .pi / 180.0
            let kx = cx + CGFloat(cos(indRad)) * arcR
            let ky = cy + CGFloat(sin(indRad)) * arcR
            let knobR = max(1.8, size * 0.088)
            let halo = Path(ellipseIn: CGRect(x: kx - knobR * 1.65, y: ky - knobR * 1.65, width: knobR * 3.3, height: knobR * 3.3))
            ctx.fill(halo, with: .color(color.opacity(0.32)))
            let bezel = Path(ellipseIn: CGRect(x: kx - knobR * 1.24, y: ky - knobR * 1.24, width: knobR * 2.48, height: knobR * 2.48))
            ctx.fill(bezel, with: .color(color))
            let core = Path(ellipseIn: CGRect(x: kx - knobR * 0.84, y: ky - knobR * 0.84, width: knobR * 1.68, height: knobR * 1.68))
            ctx.fill(core, with: .color(.white))

            // 4. 居中精雕像素方块数字 + 底部开口微符
            Self.drawMatrixText(centerText, in: &ctx, center: CGPoint(x: cx, y: cy - size * 0.02), maxWidth: size * 0.46, digitHeight: size * 0.25, dotMode: false, color: .white)
            Self.drawBottomSymbol(bottomSymbol, in: &ctx, center: CGPoint(x: cx, y: cy + arcR * 0.89), size: size, tint: color, dotMode: false)
        }
    }

    // MARK: 样式 2（图3右上）：主色星光表圈 + 丝滑 270° 渐变弧 + 柔弧四芒星 ✦ + 圆点 LED 矩阵数字 + 底部 %
    private var sparkleArcBody: some View {
        Canvas { ctx, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5
            let r = min(cx, cy)

            let inset = max(0.4, size * 0.015)
            let outerPath = Path(ellipseIn: CGRect(x: inset, y: inset, width: sz.width - inset * 2, height: sz.height - inset * 2))
            ctx.fill(
                outerPath,
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: Color(red: 0.045, green: 0.050, blue: 0.072), location: 0.0),
                        .init(color: Color(red: 0.055, green: 0.060, blue: 0.088), location: 0.62),
                        .init(color: color.opacity(0.34), location: 0.92),
                        .init(color: color.opacity(0.48), location: 1.0)
                    ]),
                    center: CGPoint(x: cx, y: cy),
                    startRadius: 1,
                    endRadius: r
                )
            )
            ctx.stroke(outerPath, with: .color(color.opacity(0.50)), lineWidth: max(0.6, size * 0.022))

            let startDeg: Double = 134.0
            let sweepDeg: Double = 272.0
            let arcR = r - max(2.2, size * 0.145)
            let arcW = max(1.9, size * 0.112)

            var arcPath = Path()
            arcPath.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: arcR,
                startAngle: Angle(degrees: startDeg),
                endAngle: Angle(degrees: startDeg + sweepDeg),
                clockwise: false
            )
            let arcGradient = Gradient(stops: [
                .init(color: Self.blendWhiteToTint(fraction: 0.0, tint: color), location: 0.0),
                .init(color: Self.blendWhiteToTint(fraction: 0.28, tint: color), location: 0.28),
                .init(color: color, location: 0.72),
                .init(color: color, location: 1.0)
            ])
            ctx.drawLayer { layerCtx in
                layerCtx.addFilter(.blur(radius: max(0.9, size * 0.035)))
                layerCtx.stroke(
                    arcPath,
                    with: .conicGradient(arcGradient, center: CGPoint(x: cx, y: cy), angle: Angle(degrees: startDeg)),
                    style: StrokeStyle(lineWidth: arcW * 1.15, lineCap: .round)
                )
            }
            ctx.stroke(
                arcPath,
                with: .conicGradient(arcGradient, center: CGPoint(x: cx, y: cy), angle: Angle(degrees: startDeg)),
                style: StrokeStyle(lineWidth: arcW, lineCap: .round)
            )

            // 精致柔弧内凹四芒星 ✦ 指示器（贴合参考图3右上星芒造型）
            let indDeg = startDeg + clamped * sweepDeg
            let indRad = indDeg * .pi / 180.0
            let sx = cx + CGFloat(cos(indRad)) * arcR
            let sy = cy + CGFloat(sin(indRad)) * arcR
            let starR = max(2.4, size * 0.125)
            let starHalo = Path(ellipseIn: CGRect(x: sx - starR * 1.15, y: sy - starR * 1.15, width: starR * 2.3, height: starR * 2.3))
            ctx.fill(starHalo, with: .color(color.opacity(0.32)))
            let outerStar = Self.curvedFourPointStarPath(center: CGPoint(x: sx, y: sy), radius: starR * 1.16)
            ctx.fill(outerStar, with: .color(color))
            let innerStar = Self.curvedFourPointStarPath(center: CGPoint(x: sx, y: sy), radius: starR * 0.82)
            ctx.fill(innerStar, with: .color(.white))

            // 居中发光圆点 LED 矩阵数字 + 底部开口点阵微符
            Self.drawMatrixText(centerText, in: &ctx, center: CGPoint(x: cx, y: cy - size * 0.02), maxWidth: size * 0.46, digitHeight: size * 0.255, dotMode: true, color: .white)
            Self.drawBottomSymbol(bottomSymbol, in: &ctx, center: CGPoint(x: cx, y: cy + arcR * 0.89), size: size, tint: color, dotMode: true)
        }
    }

    // MARK: 样式 3（图3左下）：360° 玻璃细轨 + 12点起旋丝滑粗渐变弧 + 左上环境极光晕 + 像素数字与下标
    private var neonSweepRingBody: some View {
        Canvas { ctx, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5
            let r = min(cx, cy)

            let inset = max(0.5, size * 0.018)
            let bgPath = Path(ellipseIn: CGRect(x: inset, y: inset, width: sz.width - inset * 2, height: sz.height - inset * 2))
            ctx.fill(bgPath, with: .color(Color(red: 0.040, green: 0.044, blue: 0.062)))
            ctx.fill(
                bgPath,
                with: .radialGradient(
                    Gradient(colors: [color.opacity(0.46), color.opacity(0.12), .clear]),
                    center: CGPoint(x: cx * 0.44, y: cy * 0.34),
                    startRadius: 1,
                    endRadius: r * 0.96
                )
            )

            let trackR = r - max(2.2, size * 0.132)
            let trackW = max(1.0, size * 0.046)
            let trackPath = Path(ellipseIn: CGRect(x: cx - trackR, y: cy - trackR, width: trackR * 2, height: trackR * 2))
            ctx.stroke(trackPath, with: .color(Color.white.opacity(0.18)), lineWidth: trackW)

            // 12 点钟方向起旋单路径丝滑渐变进度弧
            let sweepFrac = max(0.10, clamped)
            let sweepDeg = sweepFrac * 360.0
            let arcW = max(2.2, size * 0.124)
            var sweepPath = Path()
            sweepPath.addArc(
                center: CGPoint(x: cx, y: cy),
                radius: trackR,
                startAngle: Angle(degrees: -90.0),
                endAngle: Angle(degrees: -90.0 + sweepDeg),
                clockwise: false
            )
            let sweepGrad = Gradient(stops: [
                .init(color: Self.blendWhiteToTint(fraction: 0.0, tint: color), location: 0.0),
                .init(color: Self.blendWhiteToTint(fraction: 0.25, tint: color), location: min(0.45, sweepFrac * 0.45)),
                .init(color: color, location: min(1.0, max(0.15, sweepFrac))),
                .init(color: color, location: 1.0)
            ])
            ctx.drawLayer { layerCtx in
                layerCtx.addFilter(.blur(radius: max(1.0, size * 0.038)))
                layerCtx.stroke(
                    sweepPath,
                    with: .conicGradient(sweepGrad, center: CGPoint(x: cx, y: cy), angle: Angle(degrees: -90.0)),
                    style: StrokeStyle(lineWidth: arcW * 1.15, lineCap: .round)
                )
            }
            ctx.stroke(
                sweepPath,
                with: .conicGradient(sweepGrad, center: CGPoint(x: cx, y: cy), angle: Angle(degrees: -90.0)),
                style: StrokeStyle(lineWidth: arcW, lineCap: .round)
            )

            // 居中精雕像素数字 + 下方优雅微标
            Self.drawMatrixText(centerText, in: &ctx, center: CGPoint(x: cx, y: cy - size * 0.055), maxWidth: size * 0.48, digitHeight: size * 0.255, dotMode: false, color: Color(white: 0.96))
            Self.drawBottomSymbol(bottomSymbol, in: &ctx, center: CGPoint(x: cx, y: cy + size * 0.20), size: size, tint: color, dotMode: false)
        }
    }

    // MARK: 样式 4（图3右下）：270° 24根精雕放射圆角刻度条 + 发光圆点 LED 矩阵数字 + 底部 %
    private var radialTicksBody: some View {
        Canvas { ctx, sz in
            let cx = sz.width * 0.5
            let cy = sz.height * 0.5
            let r = min(cx, cy)

            let inset = max(0.4, size * 0.015)
            let bgPath = Path(ellipseIn: CGRect(x: inset, y: inset, width: sz.width - inset * 2, height: sz.height - inset * 2))
            ctx.fill(
                bgPath,
                with: .radialGradient(
                    Gradient(colors: [color.opacity(0.16), Color(red: 0.038, green: 0.042, blue: 0.060), Color.black.opacity(0.94)]),
                    center: CGPoint(x: cx, y: cy),
                    startRadius: 1,
                    endRadius: r
                )
            )
            ctx.stroke(bgPath, with: .color(color.opacity(0.24)), lineWidth: max(0.55, size * 0.018))

            let totalTicks = 24
            let litCount = Int(round(clamped * Double(totalTicks)))
            let startDeg: Double = 132.0
            let sweepDeg: Double = 276.0
            let outerR = r - max(1.3, size * 0.055)
            let tickLen = max(2.4, size * 0.145)
            let tickW = max(1.05, size * 0.048)

            for i in 0..<totalTicks {
                let frac = Double(i) / Double(totalTicks - 1)
                let deg = startDeg + frac * sweepDeg
                let rad = deg * .pi / 180.0
                let isLit = i < max(1, litCount)

                let midR = outerR - tickLen * 0.5
                let px = cx + CGFloat(cos(rad)) * midR
                let py = cy + CGFloat(sin(rad)) * midR

                var sub = ctx
                sub.translateBy(x: px, y: py)
                sub.rotate(by: .radians(rad + .pi / 2.0))
                let rect = CGRect(x: -tickW * 0.5, y: -tickLen * 0.5, width: tickW, height: tickLen)
                let pill = Path(roundedRect: rect, cornerRadius: tickW * 0.5)
                if isLit {
                    let col = Self.blendWhiteToTint(fraction: min(1.0, 0.30 + frac * 0.70), tint: color)
                    sub.fill(pill, with: .color(col))
                } else {
                    sub.fill(pill, with: .color(Color.white.opacity(0.08)))
                    sub.stroke(pill, with: .color(Color.white.opacity(0.12)), lineWidth: 0.35)
                }
            }

            // 居中发光圆点 LED 矩阵数字 + 底部开口点阵微符
            Self.drawMatrixText(centerText, in: &ctx, center: CGPoint(x: cx, y: cy - size * 0.02), maxWidth: size * 0.44, digitHeight: size * 0.245, dotMode: true, color: .white)
            Self.drawBottomSymbol(bottomSymbol, in: &ctx, center: CGPoint(x: cx, y: cy + (outerR - tickLen * 0.5) * 0.90), size: size, tint: color, dotMode: true)
        }
    }

    // MARK: - 矢量辅件：珍珠亮白→语义主色平滑混合 / 内凹柔弧四芒星 / 5×7 像素与圆点矩阵引擎
    private static func blendWhiteToTint(fraction t: Double, tint: Color) -> Color {
        let clampedT = max(0.0, min(1.0, t))
        let nsTint = NSColor(tint).usingColorSpace(.sRGB) ?? NSColor.systemGreen
        let whiteMix = max(0.0, 0.80 * (1.0 - clampedT * 1.20))
        let r = Double(nsTint.redComponent) * (1.0 - whiteMix) + 1.0 * whiteMix
        let g = Double(nsTint.greenComponent) * (1.0 - whiteMix) + 1.0 * whiteMix
        let b = Double(nsTint.blueComponent) * (1.0 - whiteMix) + 1.0 * whiteMix
        return Color(red: r, green: g, blue: b)
    }

    /// 优雅内凹二次贝塞尔四芒星 ✦（精准复刻参考图3右上角星芒轮廓）
    private static func curvedFourPointStarPath(center: CGPoint, radius r: CGFloat) -> Path {
        var p = Path()
        let top = CGPoint(x: center.x, y: center.y - r)
        let right = CGPoint(x: center.x + r, y: center.y)
        let bottom = CGPoint(x: center.x, y: center.y + r)
        let left = CGPoint(x: center.x - r, y: center.y)
        let c = r * 0.22
        p.move(to: top)
        p.addQuadCurve(to: right, control: CGPoint(x: center.x + c, y: center.y - c))
        p.addQuadCurve(to: bottom, control: CGPoint(x: center.x + c, y: center.y + c))
        p.addQuadCurve(to: left, control: CGPoint(x: center.x - c, y: center.y + c))
        p.addQuadCurve(to: top, control: CGPoint(x: center.x - c, y: center.y - c))
        p.closeSubpath()
        return p
    }

    /// 5×7 像素/圆点矩阵字模表（完整支持 0-9、.、K、M、G、%）
    private static let glyphBitmaps: [Character: [UInt8]] = [
        "0": [0b01110, 0b10001, 0b10001, 0b10001, 0b10001, 0b10001, 0b01110],
        "1": [0b00100, 0b01100, 0b00100, 0b00100, 0b00100, 0b00100, 0b01110],
        "2": [0b01110, 0b10001, 0b00001, 0b00110, 0b01000, 0b10000, 0b11111],
        "3": [0b01110, 0b10001, 0b00001, 0b00110, 0b00001, 0b10001, 0b01110],
        "4": [0b00010, 0b00110, 0b01010, 0b10010, 0b11111, 0b00010, 0b00010],
        "5": [0b11111, 0b10000, 0b11110, 0b00001, 0b00001, 0b10001, 0b01110],
        "6": [0b01110, 0b10000, 0b11110, 0b10001, 0b10001, 0b10001, 0b01110],
        "7": [0b11111, 0b00001, 0b00010, 0b00100, 0b01000, 0b01000, 0b01000],
        "8": [0b01110, 0b10001, 0b10001, 0b01110, 0b10001, 0b10001, 0b01110],
        "9": [0b01110, 0b10001, 0b10001, 0b01111, 0b00001, 0b00010, 0b01100],
        ".": [0b00000, 0b00000, 0b00000, 0b00000, 0b00000, 0b01100, 0b01100],
        "K": [0b10001, 0b10010, 0b10100, 0b11000, 0b10100, 0b10010, 0b10001],
        "M": [0b10001, 0b11011, 0b10101, 0b10001, 0b10001, 0b10001, 0b10001],
        "G": [0b01110, 0b10001, 0b10000, 0b10111, 0b10001, 0b10001, 0b01110],
        "%": [0b11001, 0b11010, 0b00100, 0b01000, 0b10011, 0b00011, 0b00000]
    ]

    private static func drawMatrixText(
        _ raw: String,
        in ctx: inout GraphicsContext,
        center: CGPoint,
        maxWidth: CGFloat,
        digitHeight: CGFloat,
        dotMode: Bool,
        color: Color
    ) {
        let chars = Array(raw.uppercased().prefix(4))
        guard !chars.isEmpty else { return }

        // 计算每字符列宽（小数点仅占 2 列更紧凑）
        let colCounts: [Int] = chars.map { $0 == "." ? 2 : 5 }
        let totalCols = colCounts.reduce(0, +) + max(0, chars.count - 1)
        let cellFromH = digitHeight / 7.0
        let cellFromW = maxWidth / CGFloat(max(1, totalCols))
        let cell = min(cellFromH, cellFromW)

        let totalW = CGFloat(totalCols) * cell
        let totalH = 7.0 * cell
        var originX = center.x - totalW * 0.5
        let originY = center.y - totalH * 0.5

        for (idx, ch) in chars.enumerated() {
            let rows = glyphBitmaps[ch] ?? glyphBitmaps["0"]!
            let cols = colCounts[idx]
            let shiftOffset = (ch == ".") ? 1 : 0
            for r in 0..<7 {
                let bits = rows[r]
                for c in 0..<cols {
                    let bitPos = (4 - (c + shiftOffset))
                    if (bits & (1 << bitPos)) != 0 {
                        let px = originX + CGFloat(c) * cell
                        let py = originY + CGFloat(r) * cell
                        if dotMode {
                            let d = cell * 0.84
                            let inset = (cell - d) * 0.5
                            let p = Path(ellipseIn: CGRect(x: px + inset, y: py + inset, width: d, height: d))
                            ctx.fill(p, with: .color(color))
                        } else {
                            let d = cell * 0.96
                            let inset = (cell - d) * 0.5
                            let p = Path(CGRect(x: px + inset, y: py + inset, width: d, height: d))
                            ctx.fill(p, with: .color(color))
                        }
                    }
                }
            }
            originX += CGFloat(cols + 1) * cell
        }
    }

    private static func drawBottomSymbol(
        _ sym: String,
        in ctx: inout GraphicsContext,
        center: CGPoint,
        size: CGFloat,
        tint: Color,
        dotMode: Bool
    ) {
        if sym == "bolt" {
            let s = max(4.2, size * 0.16)
            var p = Path()
            p.move(to: CGPoint(x: center.x + s * 0.10, y: center.y - s * 0.52))
            p.addLine(to: CGPoint(x: center.x - s * 0.36, y: center.y + s * 0.06))
            p.addLine(to: CGPoint(x: center.x - s * 0.02, y: center.y + s * 0.06))
            p.addLine(to: CGPoint(x: center.x - s * 0.16, y: center.y + s * 0.52))
            p.addLine(to: CGPoint(x: center.x + s * 0.36, y: center.y - s * 0.08))
            p.addLine(to: CGPoint(x: center.x + s * 0.02, y: center.y - s * 0.08))
            p.closeSubpath()
            ctx.fill(p, with: .color(tint))
        } else if sym == "%" {
            drawMatrixText("%", in: &ctx, center: center, maxWidth: size * 0.16, digitHeight: size * 0.14, dotMode: dotMode, color: Color.white.opacity(0.50))
        } else {
            let resolved = ctx.resolve(
                Text(sym)
                    .font(.system(size: max(4.5, size * 0.15), weight: .bold, design: .monospaced))
                    .foregroundColor(Color.white.opacity(0.55))
            )
            ctx.draw(resolved, at: center, anchor: .center)
        }
    }
}

/// 灵动岛定制浮窗：长度/宽度调节 + 菜单栏自动避让模式 + 左右槽展示内容选择 + AI 软件 Token 额度配置
struct NotchSizeAdjustPopoverView: View {
    @ObservedObject var notch: DynamicNotchManager
    @ObservedObject var aiToken: AITokenUsageManager
    var onClose: () -> Void

    private let cyan = Color(red: 0.24, green: 0.68, blue: 1.0)
    private let mint = Color(red: 0.25, green: 0.90, blue: 0.52)
    private let violet = Color(red: 0.68, green: 0.50, blue: 1.0)

    var body: some View {
        ZStack {
            VisualEffectBackdrop(isDark: true)
            LinearGradient(
                colors: [Color(red: 0.11, green: 0.12, blue: 0.15).opacity(0.94), Color(red: 0.062, green: 0.068, blue: 0.092).opacity(0.96)],
                startPoint: .top,
                endPoint: .bottom
            )

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 12, weight: .semibold)).foregroundColor(mint)
                    Text("灵动岛定制与 AI Token 配置")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundColor(.white)
                    Spacer()
                    Button { onClose() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundColor(.white.opacity(0.72))
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)
                }

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 11) {
                        // 1. 长度与宽度调节
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("长度（水平宽）").font(.system(size: 10.5, weight: .medium)).foregroundColor(.white.opacity(0.82))
                                Spacer()
                                Text("\(Int(notch.islandWidth)) px").font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundColor(cyan)
                            }
                            Slider(value: $notch.islandWidth, in: DynamicNotchManager.minWidth...DynamicNotchManager.maxWidth, step: 2).tint(cyan)

                            HStack {
                                Text("宽度（垂直高）").font(.system(size: 10.5, weight: .medium)).foregroundColor(.white.opacity(0.82))
                                Spacer()
                                Text("\(Int(notch.islandHeight)) px").font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundColor(mint)
                            }
                            Slider(value: $notch.islandHeight, in: DynamicNotchManager.minHeight...DynamicNotchManager.maxHeight, step: 1).tint(mint)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))

                        // 2. 位置模式（支持直接按住灵动岛自由拖动位置）
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("位置模式（可直接按住灵动岛自由拖动）").font(.system(size: 10, weight: .semibold)).foregroundColor(.white.opacity(0.72))
                                Spacer()
                                if notch.positionMode == .freeDrag {
                                    Button("重置居中") {
                                        notch.resetIslandPositions()
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundColor(cyan)
                                }
                            }
                            HStack(spacing: 5) {
                                ForEach(NotchPositionMode.allCases) { m in
                                    let active = notch.positionMode == m
                                    Button {
                                        notch.positionMode = m
                                    } label: {
                                        Text(m.label)
                                            .font(.system(size: 9.8, weight: active ? .bold : .medium))
                                            .foregroundColor(active ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white.opacity(0.82))
                                            .frame(maxWidth: .infinity)
                                            .padding(.vertical, 5.5)
                                            .background(Capsule().fill(active ? Color.white : Color.white.opacity(0.08)))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        // 3. 左右槽自定义展示内容
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("左侧展示内容").font(.system(size: 10, weight: .semibold)).foregroundColor(.white.opacity(0.70))
                                Picker("", selection: $notch.leftSlot) {
                                    ForEach(NotchLeftSlot.allCases) { s in
                                        Text(s.label).tag(s)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)

                            VStack(alignment: .leading, spacing: 4) {
                                Text("右侧展示内容").font(.system(size: 10, weight: .semibold)).foregroundColor(.white.opacity(0.70))
                                Picker("", selection: $notch.rightSlot) {
                                    ForEach(NotchRightSlot.allCases) { s in
                                        Text(s.label).tag(s)
                                    }
                                }
                                .labelsHidden()
                                .pickerStyle(.menu)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.05)))

                        // 4. AI 软件 Token 剩余量与余额配置
                        VStack(alignment: .leading, spacing: 7) {
                            HStack {
                                Image(systemName: "sparkles").font(.system(size: 10.5, weight: .bold)).foregroundColor(violet)
                                Text("AI 软件 Token / 额度数据源").font(.system(size: 11, weight: .bold)).foregroundColor(.white)
                                Spacer()
                                Button {
                                    aiToken.refreshNow()
                                } label: {
                                    Text(aiToken.isRefreshing ? "刷新中…" : "立即刷新")
                                        .font(.system(size: 9.5, weight: .semibold))
                                        .foregroundColor(mint)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(mint.opacity(0.16)))
                                }
                                .buttonStyle(.plain)
                            }

                            Picker("", selection: $aiToken.provider) {
                                ForEach(AIProviderPreset.allCases) { p in
                                    Text(p.title).tag(p)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)

                            if aiToken.provider.needsAPIKey {
                                SecureField("粘贴 API Key（仅存本机）", text: $aiToken.apiKey)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 11))
                            }
                            if aiToken.provider == .customAPI {
                                TextField("查询接口 URL（GET）", text: $aiToken.customEndpoint)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 10.5))
                                TextField("JSON 数值路径（如 data.remaining）", text: $aiToken.customJsonPath)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 10.5))
                            }

                            if aiToken.provider == .antigravityLocal {
                                HStack {
                                    Text("校准当前周剩余额度（%）")
                                        .font(.system(size: 10))
                                        .foregroundColor(.white.opacity(0.80))
                                    Spacer()
                                    TextField("", value: Binding(
                                        get: { aiToken.agyCalibratedPercent },
                                        set: { aiToken.calibrateAntigravityWeeklyPercent($0) }
                                    ), format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .frame(width: 58)
                                    Text("%").font(.system(size: 10, weight: .bold)).foregroundColor(mint)
                                }
                            }

                            HStack {
                                Text(aiToken.provider.isCurrencyBalance ? "预算上限（元/美元）" : (aiToken.provider == .antigravityLocal ? "每周 Token 估算基准（百万 M）" : "月度 Token 额度（百万 M）"))
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.74))
                                Spacer()
                                TextField("", value: $aiToken.budgetTotal, format: .number)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .frame(width: 68)
                            }

                            HStack(spacing: 5) {
                                Circle().fill(aiToken.lastError.isEmpty ? mint : Color.orange).frame(width: 6, height: 6)
                                Text(aiToken.lastError.isEmpty ? aiToken.detailText : aiToken.lastError)
                                    .font(.system(size: 10))
                                    .foregroundColor(.white.opacity(0.84))
                                    .lineLimit(2)
                            }
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(violet.opacity(0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(violet.opacity(0.28), lineWidth: 0.6))
                    }
                }

                HStack(spacing: 8) {
                    Button {
                        notch.resetIslandDimensions()
                    } label: {
                        Text("重置尺寸")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white.opacity(0.85))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white.opacity(0.10)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        aiToken.refreshNow()
                        onClose()
                    } label: {
                        Text("保存并完成")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundColor(Color(red: 0.06, green: 0.07, blue: 0.10))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6.5)
                            .background(Capsule().fill(Color.white))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(14)
        }
        .frame(width: 344, height: 456)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.white.opacity(0.18), lineWidth: 0.75)
                .allowsHitTesting(false)
        )
    }
}
