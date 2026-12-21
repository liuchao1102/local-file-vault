import Foundation
import AppKit
import SwiftUI

struct StickyNoteItem: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var content: String
    var colorKey: String // "amber" | "blue" | "mint" | "rose" | "violet" | "slate"
    var pinned: Bool
    var updatedAt: Date
}

enum StickyNotePalette: String, CaseIterable {
    case amber  = "amber"
    case blue   = "blue"
    case mint   = "mint"
    case rose   = "rose"
    case violet = "violet"
    case slate  = "slate"

    var label: String {
        switch self {
        case .amber:  return "琥珀"
        case .blue:   return "天蓝"
        case .mint:   return "薄荷"
        case .rose:   return "樱粉"
        case .violet: return "星紫"
        case .slate:  return "钛灰"
        }
    }

    var accent: Color {
        switch self {
        case .amber:  return Color(red: 1.0, green: 0.72, blue: 0.24)
        case .blue:   return Color(red: 0.30, green: 0.66, blue: 1.0)
        case .mint:   return Color(red: 0.20, green: 0.84, blue: 0.66)
        case .rose:   return Color(red: 0.98, green: 0.42, blue: 0.56)
        case .violet: return Color(red: 0.64, green: 0.48, blue: 1.0)
        case .slate:  return Color(red: 0.62, green: 0.68, blue: 0.78)
        }
    }

    static func from(_ key: String) -> StickyNotePalette {
        StickyNotePalette(rawValue: key) ?? .amber
    }
}

// MARK: - 原生 NSTextView 便签正文编辑器（彻底杜绝 SwiftUI 重绘导致打字撤回 / 中文输入法组词中断）
struct NativeNoteTextView: NSViewRepresentable {
    let noteId: String
    var text: String
    var isDark: Bool
    var fontSize: CGFloat = 12.5
    var onTextChange: (String) -> Void

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: NativeNoteTextView
        var lastNoteId: String = ""
        var isApplyingProgrammaticChange = false

        init(_ parent: NativeNoteTextView) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard !isApplyingProgrammaticChange,
                  let tv = notification.object as? NSTextView else { return }
            // 中文/日文输入法正在拼写组词（markedText）时，绝不触发回写，等待上屏或继续输入
            if tv.hasMarkedText() { return }
            let current = tv.string
            if current != parent.text {
                parent.onTextChange(current)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.scrollerStyle = .overlay

        let textView = NSTextView()
        textView.delegate = context.coordinator
        textView.drawsBackground = false
        textView.isRichText = false
        textView.importsGraphics = false
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.allowsUndo = true
        textView.font = NSFont.systemFont(ofSize: fontSize, weight: .regular)
        textView.textColor = isDark ? NSColor.white.withAlphaComponent(0.92) : NSColor.labelColor
        textView.insertionPointColor = isDark ? NSColor.white : NSColor.controlAccentColor
        textView.textContainerInset = NSSize(width: 6, height: 6)
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        textView.string = text
        context.coordinator.lastNoteId = noteId

        scrollView.documentView = textView
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? NSTextView else { return }

        let targetColor = isDark ? NSColor.white.withAlphaComponent(0.92) : NSColor.labelColor
        if textView.textColor != targetColor {
            textView.textColor = targetColor
            textView.insertionPointColor = isDark ? NSColor.white : NSColor.controlAccentColor
        }

        // 切换便签时立即替换文本
        if context.coordinator.lastNoteId != noteId {
            context.coordinator.lastNoteId = noteId
            context.coordinator.isApplyingProgrammaticChange = true
            textView.string = text
            textView.undoManager?.removeAllActions()
            context.coordinator.isApplyingProgrammaticChange = false
            return
        }

        // 正在输入（本输入框为焦点或处于输入法组词态）时，绝不用外部旧值覆盖，彻底杜绝打字撤回
        if textView.hasMarkedText() { return }
        let isFocused = (textView.window?.firstResponder === textView)
        if !isFocused && textView.string != text {
            context.coordinator.isApplyingProgrammaticChange = true
            textView.string = text
            context.coordinator.isApplyingProgrammaticChange = false
        }
    }
}

// MARK: - 原生 NSTextField 便签标题输入框（同步杜绝输入法打字撤回）
struct NativeNoteTitleField: NSViewRepresentable {
    let noteId: String
    var text: String
    var placeholder: String
    var isDark: Bool
    var fontSize: CGFloat = 13
    var onTextChange: (String) -> Void

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: NativeNoteTitleField
        var lastNoteId: String = ""
        var isApplying = false

        init(_ parent: NativeNoteTitleField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard !isApplying, let tf = obj.object as? NSTextField else { return }
            if let editor = tf.currentEditor() as? NSTextView, editor.hasMarkedText() {
                return
            }
            let current = tf.stringValue
            if current != parent.text {
                parent.onTextChange(current)
            }
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let tf = NSTextField()
        tf.delegate = context.coordinator
        tf.isBordered = false
        tf.isBezeled = false
        tf.drawsBackground = false
        tf.focusRingType = .none
        tf.font = NSFont.systemFont(ofSize: fontSize, weight: .semibold)
        tf.textColor = isDark ? NSColor.white.withAlphaComponent(0.95) : NSColor.labelColor
        tf.placeholderString = placeholder
        tf.lineBreakMode = .byTruncatingTail
        tf.stringValue = text
        context.coordinator.lastNoteId = noteId
        return tf
    }

    func updateNSView(_ tf: NSTextField, context: Context) {
        context.coordinator.parent = self
        tf.textColor = isDark ? NSColor.white.withAlphaComponent(0.95) : NSColor.labelColor

        if context.coordinator.lastNoteId != noteId {
            context.coordinator.lastNoteId = noteId
            context.coordinator.isApplying = true
            tf.stringValue = text
            context.coordinator.isApplying = false
            return
        }

        if let editor = tf.currentEditor() as? NSTextView {
            if editor.hasMarkedText() { return }
            // 当前正在编辑标题，不覆写
            return
        }
        if tf.stringValue != text {
            context.coordinator.isApplying = true
            tf.stringValue = text
            context.coordinator.isApplying = false
        }
    }
}

// MARK: - 原生窗口拖动热区（直接调用 NSWindow.performDrag，解决悬浮窗无法拖动问题）
final class DraggableWindowNSView: NSView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        window?.performDrag(with: event)
    }

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }
}

struct WindowDragHandleArea: NSViewRepresentable {
    func makeNSView(context: Context) -> DraggableWindowNSView {
        let v = DraggableWindowNSView()
        v.wantsLayer = true
        v.layer?.backgroundColor = NSColor.clear.cgColor
        return v
    }

    func updateNSView(_ nsView: DraggableWindowNSView, context: Context) {}
}

// MARK: - 可流畅获焦与拖动的桌面悬浮便签面板
final class StickyNotePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

final class StickyNotesManager: ObservableObject {
    @Published var notes: [StickyNoteItem] = []
    @Published var selectedNoteId: String? = nil
    @Published var floatingNoteIds: Set<String> = []

    private var floatingWindows: [String: NSPanel] = [:]
    private var currentIsDark: Bool = true
    private var saveWorkItem: DispatchWorkItem?

    private var storageURL: URL {
        let dir = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/VaultBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("sticky-notes.json")
    }

    private var legacyScratchpadURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/VaultBar/scratchpad.txt")
    }

    init() {
        load()
    }

    var sortedNotes: [StickyNoteItem] {
        notes.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned && !b.pinned }
            return a.updatedAt > b.updatedAt
        }
    }

    func note(by id: String) -> StickyNoteItem? {
        notes.first { $0.id == id }
    }

    func createNote(colorKey: String = "amber") -> StickyNoteItem {
        let nextNum = notes.count + 1
        let item = StickyNoteItem(
            id: UUID().uuidString,
            title: "便签 \(nextNum)",
            content: "",
            colorKey: colorKey,
            pinned: false,
            updatedAt: Date()
        )
        notes.insert(item, at: 0)
        selectedNoteId = item.id
        saveNow()
        return item
    }

    func updateNote(id: String, title: String? = nil, content: String? = nil, colorKey: String? = nil, pinned: Bool? = nil) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        var changed = false
        if let t = title, notes[idx].title != t {
            notes[idx].title = t
            changed = true
        }
        if let c = content, notes[idx].content != c {
            notes[idx].content = c
            changed = true
        }
        if let k = colorKey, notes[idx].colorKey != k {
            notes[idx].colorKey = k
            changed = true
        }
        if let p = pinned, notes[idx].pinned != p {
            notes[idx].pinned = p
            changed = true
        }
        if changed {
            notes[idx].updatedAt = Date()
            scheduleSave()
        }
    }

    func togglePin(id: String) {
        guard let idx = notes.firstIndex(where: { $0.id == id }) else { return }
        notes[idx].pinned.toggle()
        notes[idx].updatedAt = Date()
        saveNow()
    }

    func deleteNote(id: String) {
        closeFloatingWindow(id: id)
        notes.removeAll { $0.id == id }
        if selectedNoteId == id {
            selectedNoteId = sortedNotes.first?.id
        }
        saveNow()
    }

    // MARK: - 桌面置顶悬浮便签窗（双向实时同步编辑 + 顺滑拖拽位置）
    func toggleFloatingWindow(id: String) {
        if floatingWindows[id] != nil {
            closeFloatingWindow(id: id)
            return
        }
        openFloatingWindow(id: id)
    }

    func openFloatingWindow(id: String) {
        if let existing = floatingWindows[id] {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        guard note(by: id) != nil else { return }

        let view = FloatingStickyNoteWindowView(manager: self, noteId: id) { [weak self] in
            self?.closeFloatingWindow(id: id)
        }
        let hc = NSHostingController(rootView: view)
        let offset = CGFloat(floatingWindows.count * 26)
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let x = screenFrame.maxX - 314 - offset
        let y = screenFrame.maxY - 318 - offset

        let panel = StickyNotePanel(
            contentRect: NSRect(x: x, y: y, width: 282, height: 278),
            styleMask: [.borderless, .resizable],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isMovable = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.appearance = NSAppearance(named: currentIsDark ? .darkAqua : .aqua)
        panel.minSize = NSSize(width: 224, height: 196)
        panel.contentViewController = hc

        floatingWindows[id] = panel
        floatingNoteIds.insert(id)
        panel.makeKeyAndOrderFront(nil)
    }

    func applyAppearance(isDark: Bool) {
        currentIsDark = isDark
        let appearance = NSAppearance(named: isDark ? .darkAqua : .aqua)
        for (_, win) in floatingWindows {
            win.appearance = appearance
        }
    }

    func containsPointInFloatingWindow(_ screenPoint: NSPoint) -> Bool {
        for (_, win) in floatingWindows where win.isVisible {
            if win.frame.contains(screenPoint) {
                return true
            }
        }
        return false
    }

    func closeFloatingWindow(id: String) {
        if let win = floatingWindows.removeValue(forKey: id) {
            win.orderOut(nil)
        }
        floatingNoteIds.remove(id)
    }

    // MARK: - 持久化（自动迁移旧版随手便签）
    private func load() {
        if let data = try? Data(contentsOf: storageURL),
           let decoded = try? JSONDecoder().decode([StickyNoteItem].self, from: data) {
            notes = decoded
        }

        if notes.isEmpty {
            let legacyText = (try? String(contentsOf: legacyScratchpadURL, encoding: .utf8))?
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if !legacyText.isEmpty {
                notes = [
                    StickyNoteItem(
                        id: UUID().uuidString,
                        title: "随手便签",
                        content: legacyText,
                        colorKey: "amber",
                        pinned: true,
                        updatedAt: Date()
                    )
                ]
            } else {
                notes = [
                    StickyNoteItem(
                        id: UUID().uuidString,
                        title: "今日待办与灵感",
                        content: "· 支持多条便签与 6 种色标分类\n· 点击下方「桌面悬浮」可固定在屏幕角落\n· 悬浮窗按住顶部拖动条即可自由移动位置",
                        colorKey: "amber",
                        pinned: true,
                        updatedAt: Date()
                    )
                ]
            }
            saveNow()
        }
        selectedNoteId = sortedNotes.first?.id
    }

    private func scheduleSave() {
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.saveNow()
        }
        saveWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: work)
    }

    private func saveNow() {
        let snapshot = notes
        let url = storageURL
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: url, options: .atomic)
            }
        }
    }
}

// MARK: - 桌面独立悬浮便签窗口视图（苹果磨砂玻璃便签纸 · 支持顶部热区顺滑拖动）
struct FloatingStickyNoteWindowView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var manager: StickyNotesManager
    @ObservedObject private var prefs = AppPreferencesManager.shared
    let noteId: String
    var onClose: () -> Void

    private var isPureGlass: Bool { prefs.uiTheme == .liquidGlass }
    private var systemIsDark: Bool { colorScheme == .dark }
    private var isDark: Bool { isPureGlass ? true : systemIsDark }

    private var currentNote: StickyNoteItem? {
        manager.note(by: noteId)
    }

    var body: some View {
        let note = currentNote ?? StickyNoteItem(id: noteId, title: "便签", content: "", colorKey: "amber", pinned: false, updatedAt: Date())
        let palette = StickyNotePalette.from(note.colorKey)
        let cornerR: CGFloat = isPureGlass ? 22 : 20

        ZStack {
            if isPureGlass {
                ObsidianCrystalWidgetBackdrop(
                    isDark: systemIsDark,
                    opacityFactor: prefs.panelOpacity,
                    interactive: false,
                    bezelThickness: 0.0,
                    cornerRadius: cornerR,
                    isFlyout: true
                )
                RadialGradient(
                    colors: [palette.accent.opacity(0.18), Color.clear],
                    center: .top,
                    startRadius: 8,
                    endRadius: 190
                )
                .allowsHitTesting(false)
            } else {
                VisualEffectBackdrop(isDark: systemIsDark)
                    .allowsHitTesting(false)
                (systemIsDark
                 ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.92), Color(red: 0.076, green: 0.084, blue: 0.108).opacity(0.92)], startPoint: .top, endPoint: .bottom)
                 : LinearGradient(colors: [Color.white.opacity(0.96), Color(red: 0.976, green: 0.982, blue: 0.994).opacity(0.96)], startPoint: .top, endPoint: .bottom))
                    .allowsHitTesting(false)
                RadialGradient(
                    colors: [palette.accent.opacity(systemIsDark ? 0.22 : 0.14), Color.clear],
                    center: .top,
                    startRadius: 8,
                    endRadius: 190
                )
                .allowsHitTesting(false)
            }

            VStack(spacing: 0) {
                // 顶部专属拖拽手柄条（按住任意位置即可顺滑拖动悬浮窗）
                ZStack {
                    WindowDragHandleArea()
                    HStack(spacing: 6) {
                        Capsule()
                            .fill(palette.accent.opacity(isDark ? 0.78 : 0.82))
                            .frame(width: 36, height: 3.5)
                            .shadow(color: palette.accent.opacity(0.45), radius: 3)
                    }
                    .allowsHitTesting(false)
                }
                .frame(height: 19)
                .frame(maxWidth: .infinity)
                .help("按住此处拖动便签位置")

                VStack(spacing: 8) {
                    // 标题栏（空隙处同样支持拖动）+ 色标点 + 关闭按钮
                    ZStack {
                        WindowDragHandleArea()
                        HStack(spacing: 6.5) {
                            Circle()
                                .fill(palette.accent)
                                .frame(width: 8, height: 8)
                                .shadow(color: palette.accent.opacity(0.65), radius: 3)
                                .allowsHitTesting(false)

                            NativeNoteTitleField(
                                noteId: noteId,
                                text: note.title,
                                placeholder: "标题",
                                isDark: isDark,
                                fontSize: 12.8
                            ) { newTitle in
                                manager.updateNote(id: noteId, title: newTitle)
                            }
                            .frame(height: 20)

                            // 快速换色点
                            HStack(spacing: 4.5) {
                                ForEach(StickyNotePalette.allCases, id: \.rawValue) { p in
                                    Button {
                                        manager.updateNote(id: noteId, colorKey: p.rawValue)
                                    } label: {
                                        Circle()
                                            .fill(p.accent)
                                            .frame(width: note.colorKey == p.rawValue ? 9.5 : 7, height: note.colorKey == p.rawValue ? 9.5 : 7)
                                            .overlay(Circle().stroke(Color.white.opacity(note.colorKey == p.rawValue ? 0.92 : 0), lineWidth: 1.2))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }

                            Button(action: onClose) {
                                Image(systemName: "xmark")
                                    .font(.system(size: 8.8, weight: .bold))
                                    .foregroundColor(.secondary)
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                            }
                            .buttonStyle(.plain)
                            .help("关闭桌面悬浮（内容保留在 Vault Bar 便签中）")
                        }
                    }
                    .frame(height: 22)

                    Rectangle()
                        .fill(palette.accent.opacity(0.28))
                        .frame(height: 0.65)

                    NativeNoteTextView(
                        noteId: noteId,
                        text: note.content,
                        isDark: isDark,
                        fontSize: 12.2
                    ) { newContent in
                        manager.updateNote(id: noteId, content: newContent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(5)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(
                                isPureGlass
                                ? Color.white.opacity(0.09)
                                : (isDark ? Color(red: 0.056, green: 0.062, blue: 0.082).opacity(0.86) : Color(red: 0.952, green: 0.958, blue: 0.974))
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(isPureGlass ? Color.white.opacity(0.22) : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)), lineWidth: 0.65)
                            .allowsHitTesting(false)
                    )
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
        .environment(\.colorScheme, isPureGlass ? .dark : (systemIsDark ? .dark : .light))
        .clipShape(RoundedRectangle(cornerRadius: cornerR, style: .continuous))
        .overlay(
            Group {
                if !isPureGlass {
                    RoundedRectangle(cornerRadius: cornerR, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: isDark ? [palette.accent.opacity(0.45), Color.white.opacity(0.10)] : [Color.white, palette.accent.opacity(0.26)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.85
                        )
                        .allowsHitTesting(false)
                }
            }
        )
    }
}
