import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension PopoverView {
    // MARK: - Tab 2: 全部应用程序（单击打开 · 右键编辑 / 同步进 Vault）
    var appsTab: some View {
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
    func appContextMenu(for app: InstalledAppItem, meta: AppCustomMeta) -> some View {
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
    var cleanerTab: some View {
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
    var clipboardTab: some View {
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
    var vaultTab: some View {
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

            if VaultSecurityManager.shared.isLockEnabled {
                HStack(spacing: 8) {
                    Image(systemName: VaultSecurityManager.shared.isUnlocked ? "lock.open.fill" : "lock.shield.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(VaultSecurityManager.shared.isUnlocked ? Color(red: 0.22, green: 0.86, blue: 0.56) : Color(red: 0.44, green: 0.56, blue: 1.0))
                    Text(VaultSecurityManager.shared.isUnlocked ? "保险库已解锁（关闭窗口自动上锁）" : "保险库已锁定 · 打开需\(VaultSecurityManager.shared.biometryDisplayName)验证")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary)
                    Spacer()
                    if VaultSecurityManager.shared.isUnlocked {
                        Button("立即锁定") {
                            VaultSecurityManager.shared.lockNow()
                            actions.showToast("已锁定 Vault 保险库")
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .buttonStyle(.plain)
                        .foregroundColor(.orange)
                    }
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .liquidGlassCard(cornerRadius: 12, isDark: isDark)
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

    func vaultFileRow(_ item: VaultQuickItem) -> some View {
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

}
