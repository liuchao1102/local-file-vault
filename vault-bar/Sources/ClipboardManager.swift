import Foundation
import AppKit

struct ClipboardItem: Identifiable, Codable, Hashable {
    let id: UUID
    let content: String
    let kind: String // "text" | "url" | "file"
    let createdAt: Date
    var pinned: Bool
}

struct QuickSnippet: Identifiable, Codable, Hashable {
    let id: UUID
    var title: String
    var body: String
}

final class ClipboardManager: ObservableObject {
    @Published var history: [ClipboardItem] = []
    @Published var snippets: [QuickSnippet] = []
    @Published var scratchpad: String = ""

    private let maxItems = 80
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var scratchSaveWorkItem: DispatchWorkItem?

    private var dataDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("VaultBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var historyFile: URL { dataDir.appendingPathComponent("clipboard.json") }
    private var snippetsFile: URL { dataDir.appendingPathComponent("snippets.json") }
    private var scratchFile: URL { dataDir.appendingPathComponent("scratchpad.txt") }

    init() {
        load()
    }

    func start() {
        lastChangeCount = NSPasteboard.general.changeCount
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.9, repeats: true) { [weak self] _ in
            self?.checkPasteboard()
        }
        timer?.tolerance = 0.25
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func checkPasteboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let first = urls.first, first.isFileURL {
            insert(content: first.path, kind: "file")
            return
        }

        if let str = pb.string(forType: .string) {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, str.count <= 40_000 else { return }
            let kind = (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")) ? "url" : "text"
            insert(content: str, kind: kind)
        }
    }

    func insert(content: String, kind: String) {
        if let idx = history.firstIndex(where: { $0.content == content }) {
            let existing = history.remove(at: idx)
            history.insert(ClipboardItem(id: existing.id, content: content, kind: kind, createdAt: Date(), pinned: existing.pinned), at: 0)
        } else {
            history.insert(ClipboardItem(id: UUID(), content: content, kind: kind, createdAt: Date(), pinned: false), at: 0)
        }
        trimHistory()
        saveHistory()
    }

    func copyPlain(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        lastChangeCount = pb.changeCount
    }

    func togglePin(_ id: UUID) {
        guard let idx = history.firstIndex(where: { $0.id == id }) else { return }
        history[idx].pinned.toggle()
        sortHistory()
        saveHistory()
    }

    func removeItem(_ id: UUID) {
        history.removeAll { $0.id == id }
        saveHistory()
    }

    func clearUnpinned() {
        history.removeAll { !$0.pinned }
        saveHistory()
    }

    func addSnippet(title: String, body: String) {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let b = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !b.isEmpty else { return }
        snippets.insert(QuickSnippet(id: UUID(), title: t, body: b), at: 0)
        saveSnippets()
    }

    func removeSnippet(_ id: UUID) {
        snippets.removeAll { $0.id == id }
        saveSnippets()
    }

    private func trimHistory() {
        let pinned = history.filter { $0.pinned }
        let normal = history.filter { !$0.pinned }.prefix(max(10, maxItems - pinned.count))
        history = pinned + normal
    }

    private func sortHistory() {
        let pinned = history.filter { $0.pinned }
        let normal = history.filter { !$0.pinned }
        history = pinned + normal
    }

    func saveScratchpadDebounced(_ text: String) {
        scratchSaveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self = self else { return }
            try? text.write(to: self.scratchFile, atomically: true, encoding: .utf8)
        }
        scratchSaveWorkItem = item
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.35, execute: item)
    }

    static func relativeTime(_ date: Date) -> String {
        let sec = max(0, Int(Date().timeIntervalSince(date)))
        if sec < 45 { return "刚刚" }
        if sec < 3600 { return "\(sec / 60)分钟前" }
        if sec < 86400 { return "\(sec / 3600)小时前" }
        return "\(sec / 86400)天前"
    }

    private func load() {
        if let savedNote = try? String(contentsOf: scratchFile, encoding: .utf8) {
            scratchpad = savedNote
        }
        if let data = try? Data(contentsOf: historyFile),
           let decoded = try? JSONDecoder().decode([ClipboardItem].self, from: data) {
            history = decoded
        }
        if let data = try? Data(contentsOf: snippetsFile),
           let decoded = try? JSONDecoder().decode([QuickSnippet].self, from: data) {
            snippets = decoded
        } else {
            snippets = [
                QuickSnippet(id: UUID(), title: "本地 Vault 地址", body: "http://127.0.0.1:7788"),
                QuickSnippet(id: UUID(), title: "查看端口占用命令", body: "lsof -nP -iTCP -sTCP:LISTEN"),
                QuickSnippet(id: UUID(), title: "清理 DNS 缓存", body: "sudo dscacheutil -flushcache; sudo killall -HUP mDNSResponder")
            ]
            saveSnippets()
        }
    }

    private func saveHistory() {
        if let data = try? JSONEncoder().encode(history) {
            try? data.write(to: historyFile, options: .atomic)
        }
    }

    private func saveSnippets() {
        if let data = try? JSONEncoder().encode(snippets) {
            try? data.write(to: snippetsFile, options: .atomic)
        }
    }
}
