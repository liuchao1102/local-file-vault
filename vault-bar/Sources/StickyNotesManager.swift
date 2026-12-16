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

final class StickyNotesManager: ObservableObject {
    @Published var notes: [StickyNoteItem] = []
    @Published var selectedNoteId: String? = nil
    @Published var floatingNoteIds: Set<String> = []

    private var floatingWindows: [String: NSPanel] = [:]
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
        let item = StickyNoteItem(
            id: UUID().uuidString,
            title: "新建便签",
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
        if let t = title { notes[idx].title = t }
        if let c = content { notes[idx].content = c }
        if let k = colorKey { notes[idx].colorKey = k }
        if let p = pinned { notes[idx].pinned = p }
        notes[idx].updatedAt = Date()
        scheduleSave()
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

    // MARK: - 桌面置顶悬浮便签窗（双向实时同步编辑）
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
        let x = screenFrame.maxX - 310 - offset
        let y = screenFrame.maxY - 310 - offset

        let panel = NSPanel(
            contentRect: NSRect(x: x, y: y, width: 276, height: 268),
            styleMask: [.titled, .closable, .resizable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.standardWindowButton(.closeButton)?.isHidden = true
        panel.standardWindowButton(.miniaturizeButton)?.isHidden = true
        panel.standardWindowButton(.zoomButton)?.isHidden = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.minSize = NSSize(width: 220, height: 190)
        panel.contentViewController = hc

        floatingWindows[id] = panel
        floatingNoteIds.insert(id)
        panel.orderFrontRegardless()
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
                        content: "· 支持多条便签与 6 种色标分类\n· 点击下方「桌面悬浮」可固定在屏幕角落\n· 所有修改实时本地自动保存",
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

// MARK: - 桌面独立悬浮便签窗口视图（苹果磨砂玻璃便签纸）
struct FloatingStickyNoteWindowView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var manager: StickyNotesManager
    let noteId: String
    var onClose: () -> Void

    private var isDark: Bool { colorScheme == .dark }

    private var currentNote: StickyNoteItem? {
        manager.note(by: noteId)
    }

    var body: some View {
        let note = currentNote ?? StickyNoteItem(id: noteId, title: "便签", content: "", colorKey: "amber", pinned: false, updatedAt: Date())
        let palette = StickyNotePalette.from(note.colorKey)

        ZStack {
            VisualEffectBackdrop(isDark: isDark)
            (isDark
             ? Color(red: 0.08, green: 0.09, blue: 0.13).opacity(0.45)
             : Color.white.opacity(0.68))
            LinearGradient(
                colors: [palette.accent.opacity(isDark ? 0.22 : 0.18), palette.accent.opacity(0.03)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            VStack(spacing: 8) {
                // 顶部可拖拽标题条 + 色标点 + 关闭
                HStack(spacing: 6) {
                    Circle()
                        .fill(palette.accent)
                        .frame(width: 8, height: 8)
                    TextField("标题", text: Binding(
                        get: { currentNote?.title ?? "" },
                        set: { manager.updateNote(id: noteId, title: $0) }
                    ))
                    .textFieldStyle(.plain)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(.primary)

                    Spacer(minLength: 4)

                    // 快速换色点
                    HStack(spacing: 4) {
                        ForEach(StickyNotePalette.allCases, id: \.rawValue) { p in
                            Button {
                                manager.updateNote(id: noteId, colorKey: p.rawValue)
                            } label: {
                                Circle()
                                    .fill(p.accent)
                                    .frame(width: note.colorKey == p.rawValue ? 9 : 7, height: note.colorKey == p.rawValue ? 9 : 7)
                                    .overlay(Circle().stroke(Color.white.opacity(note.colorKey == p.rawValue ? 0.9 : 0), lineWidth: 1))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button(action: onClose) {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 13.5))
                            .foregroundColor(.secondary.opacity(0.8))
                    }
                    .buttonStyle(.plain)
                    .help("关闭桌面悬浮（内容保留在 Vault Bar 便签中）")
                }

                Rectangle()
                    .fill(palette.accent.opacity(0.24))
                    .frame(height: 0.6)

                TextEditor(text: Binding(
                    get: { currentNote?.content ?? "" },
                    set: { manager.updateNote(id: noteId, content: $0) }
                ))
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .foregroundColor(.primary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(12)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(
                    LinearGradient(colors: [palette.accent.opacity(0.45), Color.white.opacity(0.08)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.85
                )
                .allowsHitTesting(false)
        )
    }
}
