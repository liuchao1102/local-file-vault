import SwiftUI
import AppKit

enum BarTab: String, CaseIterable, Identifiable {
    case overview = "总览"
    case clipboard = "剪贴板"
    case vault = "Vault"
    case processes = "进程"
    case tools = "网络工具"

    var id: String { rawValue }
    var symbol: String {
        switch self {
        case .overview:  return "gauge.with.dots.needle.33percent"
        case .clipboard: return "doc.on.clipboard"
        case .vault:     return "folder.fill"
        case .processes: return "cpu"
        case .tools:     return "network"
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

struct VisualEffectBackdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .popover
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}

final class PopoverUIState: ObservableObject {
    @Published var selectedTab: BarTab = .overview
    @Published var clipQuery: String = ""
    @Published var showSnippetEditor: Bool = false
    @Published var newSnippetTitle: String = ""
    @Published var newSnippetBody: String = ""
    @Published var timestampInput: String = "\(Int(Date().timeIntervalSince1970))"
    @Published var timestampOutput: String = ""
    @Published var generatedPassword: String = ""
    @Published var isDropTargeted: Bool = false
    @Published var statusMode: StatusDisplayMode = StatusDisplayMode(rawValue: UserDefaults.standard.string(forKey: "VaultBarStatusMode") ?? "cpumem") ?? .cpuMem

    func updateTimestampConversion() {
        let trimmed = timestampInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw = Double(trimmed) else {
            timestampOutput = ""
            return
        }
        let sec = raw > 1_000_000_000_000 ? raw / 1000.0 : raw
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyy-MM-dd HH:mm:ss"
        timestampOutput = fmt.string(from: Date(timeIntervalSince1970: sec))
    }
}

struct PopoverView: View {
    @ObservedObject var monitor: SystemMonitor
    @ObservedObject var clipboard: ClipboardManager
    @ObservedObject var actions: SystemActions
    @ObservedObject var vault: VaultBridge
    @ObservedObject var ui: PopoverUIState

    var onClosePopover: () -> Void
    var onStatusModeChanged: (StatusDisplayMode) -> Void
    var onQuit: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            VisualEffectBackdrop()

            VStack(spacing: 0) {
                headerBar
                tabBar
                Divider().opacity(0.18)

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 11) {
                        switch ui.selectedTab {
                        case .overview:  overviewTab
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

                Divider().opacity(0.18)
                footerBar
            }

            if let toast = actions.toastMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.green)
                    Text(toast)
                        .font(.system(size: 11.5, weight: .medium))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(.ultraThickMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.primary.opacity(0.14), lineWidth: 0.7))
                .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                .padding(.bottom, 44)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .frame(width: 404, height: 584)
        .clipped()
        .animation(.easeOut(duration: 0.18), value: actions.toastMessage)
        .onChange(of: ui.selectedTab) { _, tab in
            if tab == .processes { monitor.refreshTopProcesses() }
            if tab == .tools { actions.refreshListeningPorts() }
            if tab == .vault { vault.refresh() }
        }
        .onAppear {
            ui.updateTimestampConversion()
            if ui.generatedPassword.isEmpty {
                ui.generatedPassword = actions.generateStrongPassword()
            }
        }
    }

    // MARK: - Header
    private var headerBar: some View {
        HStack(spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.08)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(Color.white.opacity(0.22), lineWidth: 0.8))
                Image(systemName: "chevron.down")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text("Vault Bar")
                    .font(.system(size: 13.5, weight: .semibold))
                Text("Mac 效率与系统管家")
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if actions.keepAwakeMode != "off" {
                Button {
                    actions.setKeepAwake(mode: "off")
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "cup.and.saucer.fill")
                            .font(.system(size: 10))
                        Text(actions.keepAwakeMode == "forever" ? "常亮中" : actions.keepAwakeMode)
                            .font(.system(size: 10.5, weight: .medium))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.orange.opacity(0.18), in: Capsule())
                    .foregroundColor(.orange)
                }
                .buttonStyle(.plain)
            }

            Button {
                vault.openVaultApp()
                onClosePopover()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.forward.app")
                        .font(.system(size: 10.5))
                    Text("打开 Vault")
                        .font(.system(size: 11, weight: .medium))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(Color.primary.opacity(0.1), lineWidth: 0.6))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 9)
    }

    // MARK: - Segmented Tabs
    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(BarTab.allCases) { tab in
                let active = ui.selectedTab == tab
                Button {
                    ui.selectedTab = tab
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: tab.symbol)
                            .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                        Text(tab.rawValue)
                            .font(.system(size: 11, weight: active ? .semibold : .regular))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(active ? Color.primary.opacity(0.12) : Color.clear)
                    )
                    .foregroundColor(active ? .primary : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(.horizontal, 14)
        .padding(.bottom, 10)
    }

    // MARK: - Tab 1: Overview
    private var overviewTab: some View {
        VStack(spacing: 11) {
            // 实时硬件指标 2x2 卡片
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 9), GridItem(.flexible(), spacing: 9)], spacing: 9) {
                metricCard(
                    icon: "cpu",
                    title: "CPU 负载",
                    value: String(format: "%.0f%%", monitor.cpuUsage),
                    sub: monitor.cpuUsage > 70 ? "负载偏高" : "运行流畅",
                    progress: monitor.cpuUsage / 100.0,
                    tint: monitor.cpuUsage > 75 ? .orange : .blue
                )
                metricCard(
                    icon: "memorychip",
                    title: "内存占用",
                    value: String(format: "%.1f GB", monitor.memUsedGB),
                    sub: String(format: "共 %.0f GB · %.0f%%", monitor.memTotalGB, monitor.memPercent),
                    progress: monitor.memPercent / 100.0,
                    tint: monitor.memPercent > 82 ? .orange : .indigo
                )
                metricCard(
                    icon: "internaldrive",
                    title: "磁盘可用",
                    value: String(format: "%.0f GB", monitor.diskFreeGB),
                    sub: String(format: "总容量 %.0f GB", monitor.diskTotalGB),
                    progress: monitor.diskPercent / 100.0,
                    tint: .teal
                )
                metricCard(
                    icon: "arrow.up.arrow.down",
                    title: "实时网速",
                    value: "↓ \(SystemMonitor.formatSpeed(monitor.netDownBps))",
                    sub: "↑ \(SystemMonitor.formatSpeed(monitor.netUpBps))" + (monitor.batteryLevel != nil ? " · 电量 \(monitor.batteryLevel!)%\(monitor.batteryCharging ? "⚡" : "")" : ""),
                    progress: min(1.0, monitor.netDownBps / 5_000_000.0),
                    tint: .green
                )
            }

            // 效率快手工具条（离线 OCR / 取色 / 截图入库 / 清废纸篓）
            sectionCard(title: "屏幕与效率工具", icon: "sparkles") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                    actionTile(icon: "text.viewfinder", title: "截图识字 OCR", sub: "原生离线中英识别", tint: .blue) {
                        actions.captureAndOCR(onClosePopover: onClosePopover, clipboard: clipboard)
                    }
                    actionTile(icon: "eyedropper.halffull", title: "屏幕取色器", sub: "复制 HEX 颜色码", tint: .purple) {
                        actions.pickScreenColor(onClosePopover: onClosePopover, clipboard: clipboard)
                    }
                    actionTile(icon: "camera.viewfinder", title: "截图直存 Vault", sub: "框选自动归档入库", tint: .teal) {
                        actions.captureToVault(onClosePopover: onClosePopover, vault: vault)
                    }
                    actionTile(icon: "trash.slash", title: "清空废纸篓", sub: "当前 \(monitor.trashSizeText)", tint: .orange) {
                        monitor.emptyTrash { msg in actions.showToast(msg) }
                    }
                }
            }

            // 防休眠快捷档位
            sectionCard(title: "防休眠（咖啡因常亮）", icon: "cup.and.saucer") {
                HStack(spacing: 6) {
                    ForEach([("off", "关闭"), ("30m", "30 分钟"), ("2h", "2 小时"), ("forever", "持续常亮")], id: \.0) { code, title in
                        let on = actions.keepAwakeMode == code
                        Button {
                            actions.setKeepAwake(mode: code)
                        } label: {
                            Text(title)
                                .font(.system(size: 11, weight: on ? .semibold : .regular))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(on ? (code == "off" ? Color.primary.opacity(0.14) : Color.orange.opacity(0.22)) : Color.primary.opacity(0.05))
                                )
                                .foregroundColor(on ? (code == "off" ? .primary : .orange) : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            // 系统开关 3x2 网格
            sectionCard(title: "系统常用开关", icon: "switch.2") {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                    toggleTile(icon: actions.desktopHidden ? "eye.slash.fill" : "macwindow", title: actions.desktopHidden ? "已藏桌面" : "隐藏桌面", active: actions.desktopHidden) {
                        actions.toggleDesktopIcons()
                    }
                    toggleTile(icon: "doc.badge.gearshape", title: actions.showHiddenFiles ? "隐藏文件开" : "隐藏文件", active: actions.showHiddenFiles) {
                        actions.toggleHiddenFiles()
                    }
                    toggleTile(icon: actions.isDarkAppearance ? "moon.fill" : "sun.max.fill", title: actions.isDarkAppearance ? "深色外观" : "浅色外观", active: actions.isDarkAppearance) {
                        actions.toggleAppearance()
                    }
                    toggleTile(icon: actions.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", title: actions.isMuted ? "已静音" : "系统静音", active: actions.isMuted) {
                        actions.toggleMute()
                    }
                    toggleTile(icon: "lock.display", title: "立即息屏", active: false) {
                        onClosePopover()
                        actions.sleepDisplay()
                    }
                    toggleTile(icon: "sparkles.rectangle.stack", title: "清Vault缓存", active: false) {
                        vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                    }
                }
            }

            if !actions.pickedColors.isEmpty {
                sectionCard(title: "最近取色记录", icon: "paintpalette") {
                    HStack(spacing: 6) {
                        ForEach(actions.pickedColors, id: \.self) { hex in
                            Button {
                                clipboard.copyPlain(hex)
                                actions.showToast("已复制色值 \(hex)")
                            } label: {
                                HStack(spacing: 4) {
                                    Circle()
                                        .fill(Color(hexString: hex))
                                        .frame(width: 10, height: 10)
                                        .overlay(Circle().stroke(Color.primary.opacity(0.25), lineWidth: 0.6))
                                    Text(hex)
                                        .font(.system(size: 10, design: .monospaced))
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 4)
                                .background(Color.primary.opacity(0.06), in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: Clipboard & Snippets
    private var clipboardTab: some View {
        VStack(spacing: 10) {
            HStack(spacing: 7) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11))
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
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

                Button {
                    clipboard.clearUnpinned()
                    actions.showToast("已清空未置顶记录")
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11.5))
                        .padding(7)
                        .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
                .help("清空未置顶剪贴板记录")
            }

            // 常用片段
            sectionCard(title: "常用片段（点一下即复制）", icon: "bolt.fill", trailing: {
                Button {
                    ui.showSnippetEditor.toggle()
                } label: {
                    Image(systemName: ui.showSnippetEditor ? "minus.circle" : "plus.circle")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }) {
                if ui.showSnippetEditor {
                    VStack(spacing: 6) {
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
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(sn.title)
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundColor(.primary)
                                    Text(sn.body)
                                        .font(.system(size: 10.5, design: .monospaced))
                                        .foregroundColor(.secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .buttonStyle(.plain)

                            Button {
                                clipboard.removeSnippet(sn.id)
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary.opacity(0.7))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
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
                        .padding(.vertical, 16)
                } else {
                    VStack(spacing: 5) {
                        ForEach(filtered.prefix(30)) { item in
                            HStack(spacing: 7) {
                                Image(systemName: item.kind == "url" ? "link" : (item.kind == "file" ? "doc" : "text.alignleft"))
                                    .font(.system(size: 10.5))
                                    .foregroundColor(item.pinned ? .orange : .secondary)
                                    .frame(width: 14)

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
                                .buttonStyle(.plain)

                                Button {
                                    clipboard.togglePin(item.id)
                                } label: {
                                    Image(systemName: item.pinned ? "pin.fill" : "pin")
                                        .font(.system(size: 10))
                                        .foregroundColor(item.pinned ? .orange : .secondary.opacity(0.6))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    clipboard.removeItem(item.id)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 9.5))
                                        .foregroundColor(.secondary.opacity(0.55))
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(Color.primary.opacity(item.pinned ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Tab 3: Vault Integration & Dropzone
    private var vaultTab: some View {
        VStack(spacing: 11) {
            // 拖放中转区
            VStack(spacing: 6) {
                Image(systemName: ui.isDropTargeted ? "tray.and.arrow.down.fill" : "square.and.arrow.down.on.square")
                    .font(.system(size: 22))
                    .foregroundColor(ui.isDropTargeted ? .blue : .secondary)
                Text(ui.isDropTargeted ? "松开手立即存入 Vault 文件库" : "拖放文件到此处，或直接拖到顶部菜单栏图标")
                    .font(.system(size: 11.5, weight: .medium))
                HStack(spacing: 8) {
                    Circle()
                        .fill(vault.isVaultOnline ? Color.green : Color.secondary)
                        .frame(width: 6, height: 6)
                    Text(vault.isVaultOnline ? "Vault 在线 · \(vault.activeCount) 个资产 (\(vault.totalSizeText))" : "离线索引 · \(vault.activeCount) 个资产 (\(vault.totalSizeText))")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ui.isDropTargeted ? Color.blue.opacity(0.14) : Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(ui.isDropTargeted ? Color.blue : Color.primary.opacity(0.12), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            )
            .onDrop(of: [.fileURL], isTargeted: $ui.isDropTargeted) { providers in
                handleDroppedProviders(providers)
                return true
            }

            if !vault.starredApps.isEmpty {
                sectionCard(title: "常用应用程序（点一下直接启动）", icon: "square.grid.2x2.fill") {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 7), GridItem(.flexible(), spacing: 7)], spacing: 7) {
                        ForEach(vault.starredApps) { app in
                            Button {
                                vault.openItem(app)
                                onClosePopover()
                            } label: {
                                HStack(spacing: 7) {
                                    Image(systemName: "app.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(.indigo)
                                    Text(app.name.replacingOccurrences(of: ".app", with: ""))
                                        .font(.system(size: 11.5, weight: .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if app.starred {
                                        Image(systemName: "star.fill")
                                            .font(.system(size: 9))
                                            .foregroundColor(.orange)
                                    }
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 7)
                                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                            .buttonStyle(.plain)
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

            sectionCard(title: "最近更新资产", icon: "clock") {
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
                Image(systemName: item.starred ? "star.fill" : "doc.text")
                    .font(.system(size: 11))
                    .foregroundColor(item.starred ? .orange : .secondary)
                    .frame(width: 14)
                Text(item.name)
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                Spacer()
                Text(SystemMonitor.formatBytes(item.size))
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Tab 4: Processes & Cleanup
    private var processesTab: some View {
        VStack(spacing: 11) {
            HStack(spacing: 8) {
                actionTile(icon: "trash", title: "清空废纸篓", sub: monitor.trashSizeText, tint: .orange) {
                    monitor.emptyTrash { msg in actions.showToast(msg) }
                }
                actionTile(icon: "sparkles", title: "清 Vault 缓存", sub: "清理缩略图预览", tint: .blue) {
                    vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                }
            }

            sectionCard(title: "高占用进程（Top 10）", icon: "list.bullet.rectangle", trailing: {
                Button {
                    monitor.refreshTopProcesses()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }) {
                VStack(spacing: 5) {
                    ForEach(monitor.topProcesses) { proc in
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(proc.name)
                                    .font(.system(size: 11.5, weight: .medium))
                                    .lineLimit(1)
                                Text("PID \(proc.pid) · CPU \(String(format: "%.1f%%", proc.cpu))")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Text(String(format: "%.0f MB", proc.memMB))
                                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                .foregroundColor(proc.memMB > 500 ? .orange : .primary)

                            Button {
                                monitor.killProcess(pid: proc.pid)
                                actions.showToast("已发送退出信号：\(proc.name)")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(.red.opacity(0.75))
                            }
                            .buttonStyle(.plain)
                            .help("结束进程 \(proc.name)")
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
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
                        VStack(alignment: .leading, spacing: 2) {
                            Text("局域网 IP（点击复制）")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                            Text(actions.localIP)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("系统代理")
                            .font(.system(size: 10))
                            .foregroundColor(.secondary)
                        Text(actions.proxyStatus)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
            }

            sectionCard(title: "本机监听端口（\(actions.listeningPorts.count)）", icon: "antenna.radiowaves.left.and.right", trailing: {
                Button {
                    actions.refreshListeningPorts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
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
                                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(.blue)
                                    .frame(width: 54, alignment: .leading)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(p.process)
                                        .font(.system(size: 11.5, weight: .medium))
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
                                }
                                .buttonStyle(.plain)
                                .help("复制地址")

                                Button {
                                    actions.killPort(pid: p.pid)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12.5))
                                        .foregroundColor(.red.opacity(0.78))
                                }
                                .buttonStyle(.plain)
                                .help("释放端口 :\(p.port)")
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            }

            // 迷你开发效率箱
            sectionCard(title: "开发 / 测试迷你工具箱", icon: "wrench.and.screwdriver") {
                VStack(spacing: 8) {
                    // 时间戳互转
                    HStack(spacing: 6) {
                        TextField("时间戳（秒/毫秒）", text: $ui.timestampInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11, design: .monospaced))
                            .onChange(of: ui.timestampInput) { _, _ in ui.updateTimestampConversion() }
                        Button("当前") {
                            ui.timestampInput = "\(Int(Date().timeIntervalSince1970))"
                            ui.updateTimestampConversion()
                            clipboard.copyPlain(ui.timestampInput)
                            actions.showToast("已复制当前时间戳")
                        }
                        .controlSize(.small)
                    }
                    if !ui.timestampOutput.isEmpty {
                        HStack {
                            Text(ui.timestampOutput)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button("复制时间") {
                                clipboard.copyPlain(ui.timestampOutput)
                                actions.showToast("已复制格式化时间")
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 10.5))
                            .foregroundColor(.blue)
                        }
                    }

                    Divider().opacity(0.15)

                    // 强密码 + JSON 美化 + UUID
                    HStack(spacing: 6) {
                        Text(ui.generatedPassword)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        Button {
                            ui.generatedPassword = actions.generateStrongPassword()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11))
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        Button("复制密码") {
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
                            Label("格式化剪贴板 JSON", systemImage: "curlybraces")
                                .font(.system(size: 11))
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
                                .font(.system(size: 11))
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
        HStack(spacing: 8) {
            Button {
                actions.toggleLaunchAtLogin()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: actions.launchAtLogin ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 11))
                        .foregroundColor(actions.launchAtLogin ? .green : .secondary)
                    Text("开机自启")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
            }
            .buttonStyle(.plain)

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
                HStack(spacing: 3) {
                    Image(systemName: "menubar.rectangle")
                        .font(.system(size: 10.5))
                    Text("顶栏: \(ui.statusMode.label)")
                        .font(.system(size: 10.5))
                }
                .foregroundColor(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                onQuit()
            } label: {
                Text("退出")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    // MARK: - Reusable Components
    private func metricCard(icon: String, title: String, value: String, sub: String, progress: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundColor(tint)
                Text(title)
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                Spacer()
            }
            Text(value)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .lineLimit(1)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.08))
                    Capsule()
                        .fill(tint.opacity(0.85))
                        .frame(width: max(4, geo.size.width * min(1, max(0, progress))))
                }
            }
            .frame(height: 3.5)
            Text(sub)
                .font(.system(size: 10))
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .padding(10)
        .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.primary.opacity(0.08), lineWidth: 0.6))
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                Text(title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
                Spacer()
                trailing()
            }
            content()
        }
        .padding(10)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous).stroke(Color.primary.opacity(0.075), lineWidth: 0.6))
    }

    private func actionTile(icon: String, title: String, sub: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(tint.opacity(0.16))
                    Image(systemName: icon)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundColor(tint)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Text(sub)
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(7)
            .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(Color.primary.opacity(0.07), lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private func toggleTile(icon: String, title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundColor(active ? .blue : .secondary)
                Text(title)
                    .font(.system(size: 10.5, weight: active ? .semibold : .regular))
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(active ? Color.blue.opacity(0.15) : Color.primary.opacity(0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .stroke(active ? Color.blue.opacity(0.35) : Color.primary.opacity(0.07), lineWidth: 0.6)
            )
        }
        .buttonStyle(.plain)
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
