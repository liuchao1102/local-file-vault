import SwiftUI
import AppKit

/// 清理页 ->「系统数据」子页：黑箱拆解、三档安全徽章、命令原文预览、APFS 原位无损压缩 (Shrink) 与历史增长趋势
struct SystemDataUnpackedSubView: View {
    @ObservedObject var analyzer: SystemDataAnalyzer
    @ObservedObject var actions: SystemActions
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject var ui: PopoverUIState
    let isDark: Bool

    private var primaryCtaFg: Color { isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white }
    private var primaryCtaFill: LinearGradient {
        isDark
            ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.21), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)
    }

    private var filteredCategories: [SystemDataCategorySummary] {
        if analyzer.selectedTierFilter == "all" {
            return analyzer.categories
        }
        return analyzer.categories.compactMap { cat in
            let matching = cat.items.filter { $0.tier.rawValue == analyzer.selectedTierFilter }
            guard !matching.isEmpty else { return nil }
            return SystemDataCategorySummary(
                id: cat.id,
                name: cat.name,
                icon: cat.icon,
                totalBytes: matching.reduce(0) { $0 + $1.sizeBytes },
                deltaBytes: cat.deltaBytes,
                items: matching
            )
        }
    }

    var body: some View {
        VStack(spacing: 9) {
            // 1. 三档安全透明摘要卡（绝不假装全部可无脑删：明确区分 安全 / 需审阅 / 仅命令）
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text("系统数据透视")
                                .font(.system(size: 12.5, weight: .bold))
                                .foregroundColor(.primary)
                            if analyzer.totalScannedBytes > 0 {
                                Text(SystemMonitor.formatBytes(analyzer.totalScannedBytes))
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.24, green: 0.68, blue: 1.0))
                            }
                            if let d = analyzer.totalDeltaBytes, abs(d) >= 5 * 1024 * 1024 {
                                deltaBadge(delta: d)
                            }
                        }
                        Text(analyzer.totalScannedBytes > 0
                             ? String(format: "安全直删仅占 %.1f%% · 需审阅进废纸篓 · 仅命令只复制不代删", analyzer.safePercent)
                             : "拆解 Xcode / Docker / 包管理 / 本地 AI / 孤儿残留 / 本地快照")
                            .font(.system(size: 9.8))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button {
                        analyzer.scanNow()
                    } label: {
                        HStack(spacing: 3.5) {
                            if analyzer.isScanning {
                                ProgressView().scaleEffect(0.45).frame(width: 10, height: 10)
                            } else {
                                Image(systemName: "arrow.clockwise").font(.system(size: 9.5, weight: .semibold))
                            }
                            Text(analyzer.isScanning ? "扫描中" : "扫描")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundColor(.primary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(analyzer.isScanning)
                }

                // 三段色占比条（安全 / 需审阅 / 仅命令）
                if analyzer.totalScannedBytes > 0 {
                    let tot = max(1.0, Double(analyzer.totalScannedBytes))
                    GeometryReader { geo in
                        let w = max(20, geo.size.width)
                        HStack(spacing: 2) {
                            if analyzer.safeBytes > 0 {
                                Capsule().fill(SystemDataSafetyTier.safe.tintColor)
                                    .frame(width: max(6, w * CGFloat(Double(analyzer.safeBytes) / tot)))
                            }
                            if analyzer.reviewBytes > 0 {
                                Capsule().fill(SystemDataSafetyTier.review.tintColor)
                                    .frame(width: max(6, w * CGFloat(Double(analyzer.reviewBytes) / tot)))
                            }
                            if analyzer.manualBytes > 0 {
                                Capsule().fill(SystemDataSafetyTier.manual.tintColor)
                                    .frame(width: max(6, w * CGFloat(Double(analyzer.manualBytes) / tot)))
                            }
                        }
                    }
                    .frame(height: 5)

                    HStack(spacing: 10) {
                        tierStatDot(tier: .safe, bytes: analyzer.safeBytes)
                        tierStatDot(tier: .review, bytes: analyzer.reviewBytes)
                        tierStatDot(tier: .manual, bytes: analyzer.manualBytes)
                        Spacer()
                        if analyzer.snapshotCount > 1 {
                            Text("已追踪 \(analyzer.snapshotCount) 次趋势")
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                // 操作栏：APFS 无损透明压缩 (Shrink) + 复制整份命令计划
                HStack(spacing: 6) {
                    Button {
                        analyzer.pickDirectoryAndShrink()
                    } label: {
                        HStack(spacing: 4.5) {
                            if analyzer.isShrinking {
                                ProgressView().scaleEffect(0.45).frame(width: 10, height: 10)
                            } else {
                                Image(systemName: "arrow.down.right.and.arrow.up.left")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundColor(Color(red: 0.24, green: 0.72, blue: 1.0))
                            }
                            Text(analyzer.isShrinking ? "压缩校验中…" : "APFS 无损压缩 Shrink")
                                .font(.system(size: 10.2, weight: .semibold))
                        }
                        .foregroundColor(.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(analyzer.isShrinking)
                    .help("不删文件，用 macOS 透明压缩原位替换（如 node_modules / .venv），路径不变、打开照旧、逐字节校验一致")

                    Button {
                        _ = analyzer.copyFullCleanupPlan()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "terminal.fill").font(.system(size: 9.5))
                            Text("复制命令计划").font(.system(size: 10.2, weight: .semibold))
                        }
                        .foregroundColor(.primary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(analyzer.categories.isEmpty)
                }

                if analyzer.isShrinking && !analyzer.shrinkProgressText.isEmpty {
                    Text(analyzer.shrinkProgressText)
                        .font(.system(size: 10))
                        .foregroundColor(Color(red: 0.24, green: 0.72, blue: 1.0))
                } else if let res = analyzer.lastShrinkResult {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 10)).foregroundColor(Color(red: 0.22, green: 0.86, blue: 0.56))
                        Text(String(
                            format: "Shrink 完成：%@ → %@（省 %@ / %.1f%%，字节一致）",
                            SystemMonitor.formatBytes(res.beforeBytes),
                            SystemMonitor.formatBytes(res.afterBytes),
                            SystemMonitor.formatBytes(res.savedBytes),
                            res.savedPercent
                        ))
                        .font(.system(size: 9.8, weight: .medium))
                        .foregroundColor(.primary.opacity(0.88))
                        .lineLimit(1)
                    }
                }
            }
            .padding(11)
            .liquidGlassCard(cornerRadius: 16, isDark: isDark)

            // 2. 三档筛选胶囊
            HStack(spacing: 5) {
                ForEach([
                    ("all", "全部"),
                    ("safe", "安全"),
                    ("review", "需审阅"),
                    ("manual", "仅命令")
                ], id: \.0) { key, title in
                    let on = analyzer.selectedTierFilter == key
                    Button {
                        analyzer.selectedTierFilter = key
                    } label: {
                        Text(title)
                            .font(.system(size: 10, weight: on ? .bold : .medium))
                            .foregroundColor(on ? primaryCtaFg : .secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(
                                Group {
                                    if on { Capsule().fill(primaryCtaFill) }
                                    else { Capsule().fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05)) }
                                }
                            )
                    }
                    .buttonStyle(TactilePressStyle())
                }
                Spacer()
            }

            // 3. 分类展开列表
            if analyzer.isScanning && analyzer.categories.isEmpty {
                VStack(spacing: 8) {
                    ProgressView().scaleEffect(0.72)
                    Text("正在归因扫描系统数据与孤儿残留…")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 30)
                .liquidGlassCard(cornerRadius: 16, isDark: isDark)
            } else if filteredCategories.isEmpty {
                VStack(spacing: 6) {
                    Text(analyzer.lastScanAt == nil ? "点击上方「扫描」透视系统数据构成" : "当前筛选下无占用超过 2MB 的项目")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 26)
                .liquidGlassCard(cornerRadius: 16, isDark: isDark)
            } else {
                ForEach(filteredCategories) { cat in
                    categoryCard(cat)
                }
            }
        }
        .onAppear {
            if analyzer.lastScanAt == nil && !analyzer.isScanning {
                analyzer.scanNow()
            }
        }
    }

    private func categoryCard(_ cat: SystemDataCategorySummary) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: cat.icon)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundColor(Color(red: 0.24, green: 0.68, blue: 1.0))
                Text(cat.name)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(.primary)
                if let d = cat.deltaBytes, abs(d) >= 5 * 1024 * 1024 {
                    deltaBadge(delta: d)
                }
                Spacer()
                if cat.totalBytes > 0 {
                    Text(SystemMonitor.formatBytes(cat.totalBytes))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)
                }
            }

            ForEach(cat.items) { item in
                itemRow(item)
            }
        }
        .padding(11)
        .liquidGlassCard(cornerRadius: 16, isDark: isDark)
    }

    private func itemRow(_ item: SystemDataItem) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(item.tier.badgeTitle)
                    .font(.system(size: 8.8, weight: .bold))
                    .foregroundColor(item.tier.tintColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(item.tier.tintColor.opacity(isDark ? 0.18 : 0.14)))

                Text(item.name)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if item.sizeBytes > 0 {
                    Text(SystemMonitor.formatBytes(item.sizeBytes))
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.primary)
                }
            }

            Text(item.note)
                .font(.system(size: 9.5))
                .foregroundColor(.secondary)
                .lineLimit(2)

            // 命令原文预览 + 操作按钮
            HStack(spacing: 5) {
                Button {
                    clipboard.copyPlain(item.shellCommand)
                    actions.showToast("已复制命令原文")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left.forwardslash.chevron.right").font(.system(size: 8.5))
                        Text(item.shellCommand.replacingOccurrences(of: "\n", with: " "))
                            .font(.system(size: 9.2, design: .monospaced))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(isDark ? Color.black.opacity(0.32) : Color.black.opacity(0.045)))
                }
                .buttonStyle(.plain)
                .help("点击复制命令原文")

                if item.path != "/" {
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: item.path)])
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))
                    }
                    .buttonStyle(.plain)
                    .help("在访达中定位")
                }

                if item.canShrink {
                    Button {
                        analyzer.shrinkDirectory(at: URL(fileURLWithPath: item.path))
                    } label: {
                        Text("Shrink")
                            .font(.system(size: 9.2, weight: .semibold))
                            .foregroundColor(Color(red: 0.24, green: 0.72, blue: 1.0))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(Color.blue.opacity(isDark ? 0.18 : 0.12)))
                    }
                    .buttonStyle(TactilePressStyle())
                    .disabled(analyzer.isShrinking)
                    .help("不删文件，执行 APFS 无损透明压缩")
                }

                Button {
                    triggerItemAction(item)
                } label: {
                    Text(item.tier == .manual ? "复制命令" : (item.tier == .review ? "移废纸篓" : "清理"))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(item.tier == .manual ? .primary : (item.tier == .safe ? primaryCtaFg : item.tier.tintColor))
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 3.5)
                        .background(
                            Group {
                                if item.tier == .safe {
                                    Capsule().fill(primaryCtaFill)
                                } else if item.tier == .review {
                                    Capsule().fill(item.tier.tintColor.opacity(isDark ? 0.20 : 0.14))
                                } else {
                                    Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
                                }
                            }
                        )
                }
                .buttonStyle(TactilePressStyle())
            }
        }
        .padding(8.5)
        .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.03)))
    }

    private func triggerItemAction(_ item: SystemDataItem) {
        if item.tier == .manual {
            analyzer.executeCleanup(for: item) { _ in }
            return
        }
        let actionWord = item.tier == .review ? "移入废纸篓（30 天可还原）" : "直接清理缓存"
        ui.pendingConfirm = PendingConfirmAction(
            title: "确认\(actionWord)？",
            message: "\(item.name)（\(SystemMonitor.formatBytes(item.sizeBytes))）\n等效命令：\(item.shellCommand)",
            confirmLabel: item.tier == .review ? "移入废纸篓" : "确认清理",
            isDestructive: item.tier == .safe,
            onConfirm: {
                analyzer.executeCleanup(for: item) { _ in }
            }
        )
    }

    private func tierStatDot(tier: SystemDataSafetyTier, bytes: Int64) -> some View {
        HStack(spacing: 3.5) {
            Circle().fill(tier.tintColor).frame(width: 6, height: 6)
            Text("\(tier.badgeTitle) \(SystemMonitor.formatBytes(bytes))")
                .font(.system(size: 9.2, weight: .medium, design: .monospaced))
                .foregroundColor(.secondary)
        }
    }

    private func deltaBadge(delta: Int64) -> some View {
        let up = delta > 0
        let col: Color = up ? Color(red: 1.0, green: 0.44, blue: 0.36) : Color(red: 0.22, green: 0.86, blue: 0.56)
        return Text("\(up ? "+" : "-")\(SystemMonitor.formatBytes(abs(delta))) \(up ? "↑" : "↓")")
            .font(.system(size: 8.8, weight: .bold, design: .monospaced))
            .foregroundColor(col)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(col.opacity(0.16)))
    }
}

/// 清理页 ->「深度卸载」子页：拖入或选择 App -> 逐项核对 14 类残留清单 -> 移入废纸篓（支持运行保护、保护名单与 SmartDelete）
struct DeepAppUninstallerSubView: View {
    @ObservedObject var uninstaller: AppUninstallerManager
    @ObservedObject var appLauncher: AppLauncherManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var ui: PopoverUIState
    let isDark: Bool

    private var primaryCtaFg: Color { isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white }
    private var primaryCtaFill: LinearGradient {
        isDark
            ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.21), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        VStack(spacing: 9) {
            // 1. 保护机制与 SmartDelete 顶栏
            HStack(spacing: 6) {
                Button {
                    uninstaller.protectRunningApps.toggle()
                    actions.showToast(uninstaller.protectRunningApps ? "已开启：保护正在运行的 App" : "已关闭运行中 App 保护")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: uninstaller.protectRunningApps ? "shield.checkered" : "shield")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(uninstaller.protectRunningApps ? Color(red: 0.22, green: 0.86, blue: 0.56) : .secondary)
                        Text("保护运行中")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(uninstaller.protectRunningApps ? Color.green.opacity(isDark ? 0.18 : 0.12) : (isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))))
                }
                .buttonStyle(TactilePressStyle())

                Button {
                    uninstaller.smartDeleteEnabled.toggle()
                    actions.showToast(uninstaller.smartDeleteEnabled ? "SmartDelete 已开启：拖 App 进废纸篓自动提示清残留" : "已关闭 SmartDelete 监测")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: uninstaller.smartDeleteEnabled ? "trash.circle.fill" : "trash.circle")
                            .font(.system(size: 9.8, weight: .semibold))
                            .foregroundColor(uninstaller.smartDeleteEnabled ? Color(red: 0.24, green: 0.68, blue: 1.0) : .secondary)
                        Text("SmartDelete")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundColor(.primary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(Capsule().fill(uninstaller.smartDeleteEnabled ? Color.blue.opacity(isDark ? 0.20 : 0.12) : (isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))))
                }
                .buttonStyle(TactilePressStyle())
                .help("开启后，将任意 App 拖入系统废纸篓时会自动弹窗提示清理其残留文件（内核事件监听，0% CPU）")
            }

            if let target = uninstaller.target {
                inspectedTargetView(target)
            } else {
                dropZoneAndQuickPickerView
            }
        }
    }

    private var dropZoneAndQuickPickerView: some View {
        let quickApps = Array(appLauncher.sortedFilteredApps(query: "", filter: "全部")
            .filter { !$0.path.hasPrefix("/System/") && $0.rawName != "Vault Bar" }
            .prefix(12))

        return VStack(spacing: 9) {
            uninstallDropCard

            if !quickApps.isEmpty {
                quickInstalledAppsCard(quickApps)
            }
        }
    }

    private var uninstallDropCard: some View {
        let dropTarget = Binding<Bool>(
            get: { ui.isUninstallDropTargeted },
            set: { ui.isUninstallDropTargeted = $0 }
        )
        let cardBg: Color = ui.isUninstallDropTargeted
            ? Color.red.opacity(0.14)
            : (isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.03))
        let borderCol: Color = ui.isUninstallDropTargeted
            ? Color.red.opacity(0.85)
            : (isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.10))
        let coral = Color(red: 1.0, green: 0.44, blue: 0.36)

        return ZStack {
            NativeFileDropOverlay(isTargeted: dropTarget) { urls in
                if let first = urls.first(where: { $0.pathExtension.lowercased() == "app" }) ?? urls.first {
                    uninstaller.inspectApp(at: first)
                }
            }
            VStack(spacing: 8) {
                ZStack {
                    Circle().fill(coral.opacity(isDark ? 0.18 : 0.12)).frame(width: 40, height: 40)
                    Image(systemName: "trash.slash.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(coral)
                }
                Text(ui.isUninstallDropTargeted ? "松开立即扫描该应用残留清单" : "拖入任意 .app 到此处深度扫描残留")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.primary)
                Text("自动检索 plist / Application Support / 缓存 / 沙盒容器 / 启动项，全部移入废纸篓可还原")
                    .font(.system(size: 9.8))
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                Button {
                    uninstaller.pickAppToInspect()
                } label: {
                    Text("从应用程序选择 .app…")
                        .font(.system(size: 10.8, weight: .bold))
                        .foregroundColor(primaryCtaFg)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6.5)
                        .background(Capsule().fill(primaryCtaFill))
                }
                .buttonStyle(TactilePressStyle())
            }
            .padding(.vertical, 16)
            .padding(.horizontal, 14)
        }
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(cardBg))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(borderCol, style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                .allowsHitTesting(false)
        )
    }

    private func quickInstalledAppsCard(_ quickApps: [InstalledAppItem]) -> some View {
        let cols = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]
        let tileBg: Color = isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)
        return VStack(alignment: .leading, spacing: 7) {
            Text("或点选已安装应用进行残留扫描")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundColor(.secondary)
            LazyVGrid(columns: cols, spacing: 6) {
                ForEach(quickApps) { app in
                    Button {
                        uninstaller.inspectApp(at: URL(fileURLWithPath: app.path))
                    } label: {
                        HStack(spacing: 6) {
                            Image(nsImage: appLauncher.icon(for: app.path))
                                .resizable()
                                .frame(width: 20, height: 20)
                            Text(appLauncher.displayName(for: app))
                                .font(.system(size: 10.2, weight: .medium))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 6)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(tileBg))
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }
        }
        .padding(11)
        .liquidGlassCard(cornerRadius: 16, isDark: isDark)
    }

    private func inspectedTargetView(_ target: InspectedAppTarget) -> some View {
        VStack(spacing: 9) {
            // 应用头卡 + 保护名单开关
            HStack(spacing: 10) {
                if let icon = uninstaller.targetIcon {
                    Image(nsImage: icon).resizable().frame(width: 36, height: 36)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(target.name)
                            .font(.system(size: 13, weight: .bold))
                            .foregroundColor(.primary)
                            .lineLimit(1)
                        if !target.version.isEmpty {
                            Text("v\(target.version)")
                                .font(.system(size: 9.5, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        if target.isAppStoreApp {
                            Text("App Store")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundColor(Color(red: 0.24, green: 0.68, blue: 1.0))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(Color.blue.opacity(0.18)))
                        }
                    }
                    Text(target.bundleId.isEmpty ? target.appURL.path : target.bundleId)
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Button {
                    uninstaller.toggleProtection(for: target.bundleId)
                } label: {
                    Image(systemName: uninstaller.isTargetProtected ? "lock.shield.fill" : "lock.shield")
                        .font(.system(size: 12))
                        .foregroundColor(uninstaller.isTargetProtected ? Color(red: 1.0, green: 0.72, blue: 0.22) : .secondary)
                        .frame(width: 26, height: 26)
                        .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                }
                .buttonStyle(TactilePressStyle())
                .help(uninstaller.isTargetProtected ? "已加入保护名单（禁止卸载）" : "点击加入自定义保护名单")

                Button {
                    uninstaller.clearTarget()
                } label: {
                    Text("重选")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)))
                }
                .buttonStyle(TactilePressStyle())
            }
            .padding(11)
            .liquidGlassCard(cornerRadius: 16, isDark: isDark)

            // 运行中警告 / 保护提示 / App Store 沙盒提示
            if uninstaller.isTargetRunning {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                    Text("该应用正在运行，已启用防误删保护").font(.system(size: 10.5, weight: .semibold)).foregroundColor(.primary)
                    Spacer()
                    Button("退出应用") {
                        uninstaller.terminateTargetApp()
                    }
                    .buttonStyle(TactilePressStyle())
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.orange)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.orange.opacity(0.18)))
                }
                .padding(9)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.orange.opacity(isDark ? 0.14 : 0.10)))
            }

            if target.isAppStoreApp {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill").font(.system(size: 10.5)).foregroundColor(Color(red: 0.24, green: 0.68, blue: 1.0))
                    Text("App Store 沙盒应用受系统保护，若个别项无法移入废纸篓，请点击右侧放大镜在访达中手动删除。")
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.blue.opacity(isDark ? 0.12 : 0.08)))
            }

            // 残留清单逐项复核（支持勾选、大小、共用警告与访达定位）
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text("关联文件清单（\(uninstaller.selectedCount)/\(uninstaller.residuals.count) 项已选 · 请核对避免误删共用文件）")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(.secondary)
                    Spacer()
                    Button(uninstaller.selectedCount == uninstaller.residuals.count ? "全不选" : "全选") {
                        uninstaller.setAllSelected(uninstaller.selectedCount != uninstaller.residuals.count)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(Color(red: 0.24, green: 0.68, blue: 1.0))
                }

                if uninstaller.isScanning {
                    HStack(spacing: 8) {
                        ProgressView().scaleEffect(0.65)
                        Text("正在检索 14 类残留位置…").font(.system(size: 11)).foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
                } else {
                    ForEach(uninstaller.residuals) { item in
                        residualRow(item)
                    }
                }

                // 一键移入废纸篓主按钮
                let blocked = uninstaller.isTargetProtected || (uninstaller.protectRunningApps && uninstaller.isTargetRunning) || uninstaller.selectedCount == 0 || uninstaller.isRemoving
                Button {
                    ui.pendingConfirm = PendingConfirmAction(
                        title: "将「\(target.name)」及残留移入废纸篓？",
                        message: "共 \(uninstaller.selectedCount) 项（\(SystemMonitor.formatBytes(uninstaller.selectedBytes))）。全部文件将先进入系统废纸篓，正常使用一天确认无误后再清空即可，随时可还原。",
                        confirmLabel: "移入废纸篓",
                        isDestructive: true,
                        onConfirm: {
                            uninstaller.moveSelectedToTrash { _ in }
                        }
                    )
                } label: {
                    HStack(spacing: 6) {
                        if uninstaller.isRemoving {
                            ProgressView().scaleEffect(0.55).frame(width: 12, height: 12)
                        } else {
                            Image(systemName: "trash.fill").font(.system(size: 11))
                        }
                        Text(uninstaller.isTargetProtected
                             ? "应用受保护（无法卸载）"
                             : "移入废纸篓（\(uninstaller.selectedCount) 项 · \(SystemMonitor.formatBytes(uninstaller.selectedBytes))）")
                            .font(.system(size: 11.5, weight: .bold))
                    }
                    .foregroundColor(blocked ? .secondary : primaryCtaFg)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8.5)
                    .background(
                        Group {
                            if blocked {
                                Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                            } else {
                                Capsule().fill(primaryCtaFill)
                            }
                        }
                    )
                }
                .buttonStyle(TactilePressStyle())
                .disabled(blocked)
                .padding(.top, 4)
            }
            .padding(11)
            .liquidGlassCard(cornerRadius: 16, isDark: isDark)
        }
    }

    private func residualRow(_ item: AppResidualItem) -> some View {
        HStack(spacing: 7) {
            Button {
                uninstaller.toggleItem(item.id)
            } label: {
                Image(systemName: item.selected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 13))
                    .foregroundColor(item.selected ? Color(red: 0.24, green: 0.68, blue: 1.0) : .secondary.opacity(0.6))
            }
            .buttonStyle(.plain)
            .disabled(item.requiresManualFinder)

            Image(systemName: item.kind.icon)
                .font(.system(size: 10.5))
                .foregroundColor(item.kind == .appBundle ? Color(red: 1.0, green: 0.44, blue: 0.36) : .secondary)
                .frame(width: 15)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(item.name)
                        .font(.system(size: 10.8, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(item.kind.rawValue)
                        .font(.system(size: 8.5, weight: .medium))
                        .foregroundColor(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                    if item.maybeShared {
                        Text("疑似共用·请核对")
                            .font(.system(size: 8.2, weight: .bold))
                            .foregroundColor(.orange)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.orange.opacity(0.16)))
                    }
                    if item.requiresManualFinder {
                        Text("受保护·点定位")
                            .font(.system(size: 8.2, weight: .bold))
                            .foregroundColor(.red)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color.red.opacity(0.16)))
                    }
                }
                Text(item.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .font(.system(size: 9, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: 4)

            Text(SystemMonitor.formatBytes(item.sizeBytes))
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundColor(.primary)

            Button {
                uninstaller.revealItemInFinder(item)
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(.secondary)
                    .frame(width: 21, height: 21)
                    .background(Circle().fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.055)))
            }
            .buttonStyle(.plain)
            .help("在访达中定位该文件")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isDark ? Color.white.opacity(0.04) : Color.black.opacity(0.03)))
    }
}
