import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension PopoverView {
    // MARK: - 快捷多语种翻译弹窗（高对比曜石磨砂底，杜绝穿透遮挡异常）
    var translatorModalOverlay: some View {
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
    func appleConnectivityOverlay(kind: AppleConnectivityKind, onDismiss: @escaping () -> Void) -> some View {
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
    var desktopWidgetsModalOverlay: some View {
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

    func desktopWidgetGalleryItem(kind: DesktopWidgetKind) -> some View {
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
    var stickyNotesModalOverlay: some View {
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


    // MARK: - 防休眠时长设置弹窗（v5 烟熏曜石 / 陶瓷微光实感弹层）
    var keepAwakeModalOverlay: some View {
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
    func triggerQuickCacheCleanConfirm() {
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

    func requestConfirm(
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
