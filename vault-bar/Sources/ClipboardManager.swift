import Foundation
import AppKit
import CryptoKit

struct ClipboardItem: Identifiable, Codable, Hashable {
    let id: UUID
    let content: String
    let kind: String // "text" | "url" | "file" | "image"
    let createdAt: Date
    var pinned: Bool
    var imageFile: String? = nil
    var imageWidth: Int? = nil
    var imageHeight: Int? = nil
    var imageBytes: Int64? = nil
    var imageHash: String? = nil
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
    private let thumbCache = NSCache<NSString, NSImage>()
    private let ioQueue = DispatchQueue(label: "com.vault.bar.clipboard.io", qos: .utility)

    private var dataDir: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("VaultBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var imagesDir: URL {
        let dir = dataDir.appendingPathComponent("clip-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private var historyFile: URL { dataDir.appendingPathComponent("clipboard.json") }
    private var snippetsFile: URL { dataDir.appendingPathComponent("snippets.json") }
    private var scratchFile: URL { dataDir.appendingPathComponent("scratchpad.txt") }

    init() {
        thumbCache.countLimit = 48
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

    func imageURL(for item: ClipboardItem) -> URL? {
        guard let rel = item.imageFile, !rel.isEmpty else { return nil }
        return imagesDir.appendingPathComponent(rel)
    }

    func thumbnail(for item: ClipboardItem) -> NSImage? {
        guard item.kind == "image", let url = imageURL(for: item) else { return nil }
        let key = url.lastPathComponent as NSString
        if let cached = thumbCache.object(forKey: key) {
            return cached
        }
        guard FileManager.default.fileExists(atPath: url.path),
              let src = CGImageSourceCreateWithURL(url as CFURL, nil) else {
            return nil
        }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 180
        ]
        if let cgThumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
            let img = NSImage(cgImage: cgThumb, size: NSSize(width: cgThumb.width, height: cgThumb.height))
            thumbCache.setObject(img, forKey: key)
            return img
        }
        return nil
    }

    private func checkPasteboard() {
        let pb = NSPasteboard.general
        guard pb.changeCount != lastChangeCount else { return }
        lastChangeCount = pb.changeCount

        // 1. 优先检测文件复制（若为常见图片文件也直接生成图片历史记录）
        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           let first = urls.first, first.isFileURL {
            let ext = first.pathExtension.lowercased()
            let imageExts: Set<String> = ["png", "jpg", "jpeg", "webp", "gif", "heic", "bmp", "tiff", "tif"]
            if imageExts.contains(ext),
               let attrs = try? FileManager.default.attributesOfItem(atPath: first.path),
               let sz = attrs[.size] as? Int64, sz > 0, sz <= 25 * 1024 * 1024,
               let rawData = try? Data(contentsOf: first) {
                captureImageDataAsync(rawData, labelPrefix: first.lastPathComponent)
                return
            }
            insert(content: first.path, kind: "file")
            return
        }

        // 2. 检测原生剪贴板图片（截图 / 微信 / 浏览器复制图片 / 二维码 / 长截图）
        if let pngData = pb.data(forType: .png), !pngData.isEmpty {
            captureImageDataAsync(pngData, labelPrefix: nil)
            return
        }
        if let tiffData = pb.data(forType: .tiff), !tiffData.isEmpty {
            captureImageDataAsync(tiffData, labelPrefix: nil)
            return
        }
        if let imgs = pb.readObjects(forClasses: [NSImage.self], options: nil) as? [NSImage],
           let img = imgs.first, let tiff = img.tiffRepresentation, !tiff.isEmpty {
            captureImageDataAsync(tiff, labelPrefix: nil)
            return
        }

        // 3. 检测文本 / 链接
        if let str = pb.string(forType: .string) {
            let trimmed = str.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, str.count <= 40_000 else { return }
            let kind = (trimmed.hasPrefix("http://") || trimmed.hasPrefix("https://")) ? "url" : "text"
            insert(content: str, kind: kind)
        }
    }

    private func captureImageDataAsync(_ rawData: Data, labelPrefix: String?) {
        let dir = imagesDir
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            guard let rep = NSBitmapImageRep(data: rawData),
                  let pngData = rep.representation(using: .png, properties: [:]) else {
                return
            }
            // 单张剪贴板图片上限 25MB，防止超大位图撑爆磁盘
            guard pngData.count > 0 && pngData.count <= 25 * 1024 * 1024 else { return }

            let hash = SHA256.hash(data: pngData).map { String(format: "%02x", $0) }.joined()
            let width = rep.pixelsWide
            let height = rep.pixelsHigh
            let bytes = Int64(pngData.count)
            let sizeText = ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
            let title = labelPrefix ?? "图片 \(width)×\(height) · \(sizeText)"

            let itemId = UUID()
            let fileName = "\(itemId.uuidString.lowercased()).png"
            let destURL = dir.appendingPathComponent(fileName)

            DispatchQueue.main.async {
                if let idx = self.history.firstIndex(where: { $0.kind == "image" && $0.imageHash == hash }) {
                    var existing = self.history.remove(at: idx)
                    existing = ClipboardItem(
                        id: existing.id,
                        content: existing.content,
                        kind: "image",
                        createdAt: Date(),
                        pinned: existing.pinned,
                        imageFile: existing.imageFile,
                        imageWidth: existing.imageWidth ?? width,
                        imageHeight: existing.imageHeight ?? height,
                        imageBytes: existing.imageBytes ?? bytes,
                        imageHash: hash
                    )
                    self.history.insert(existing, at: 0)
                    self.sortHistory()
                    self.saveHistory()
                    return
                }

                // 写入磁盘后再加入历史列表
                self.ioQueue.async {
                    do {
                        try pngData.write(to: destURL, options: .atomic)
                        DispatchQueue.main.async {
                            let newItem = ClipboardItem(
                                id: itemId,
                                content: title,
                                kind: "image",
                                createdAt: Date(),
                                pinned: false,
                                imageFile: fileName,
                                imageWidth: width,
                                imageHeight: height,
                                imageBytes: bytes,
                                imageHash: hash
                            )
                            self.history.insert(newItem, at: 0)
                            self.trimHistory()
                            self.saveHistory()
                        }
                    } catch {}
                }
            }
        }
    }

    func insert(content: String, kind: String) {
        if let idx = history.firstIndex(where: { $0.kind != "image" && $0.content == content }) {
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

    func copyImageItem(_ item: ClipboardItem) -> Bool {
        guard let url = imageURL(for: item),
              let pngData = try? Data(contentsOf: url),
              let img = NSImage(data: pngData) else {
            return false
        }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setData(pngData, forType: .png)
        if let tiff = img.tiffRepresentation {
            pb.setData(tiff, forType: .tiff)
        }
        lastChangeCount = pb.changeCount
        return true
    }

    func togglePin(_ id: UUID) {
        guard let idx = history.firstIndex(where: { $0.id == id }) else { return }
        history[idx].pinned.toggle()
        sortHistory()
        saveHistory()
    }

    func removeItem(_ id: UUID) {
        let removed = history.filter { $0.id == id }
        history.removeAll { $0.id == id }
        cleanupImageFiles(for: removed)
        saveHistory()
    }

    func clearUnpinned() {
        let removed = history.filter { !$0.pinned }
        history.removeAll { !$0.pinned }
        cleanupImageFiles(for: removed)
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
        let normals = history.filter { !$0.pinned }
        let keepCount = max(10, maxItems - pinned.count)
        let keptNormals = Array(normals.prefix(keepCount))
        if normals.count > keepCount {
            let dropped = Array(normals.dropFirst(keepCount))
            cleanupImageFiles(for: dropped)
        }
        history = pinned + keptNormals
    }

    private func cleanupImageFiles(for items: [ClipboardItem]) {
        for item in items where item.kind == "image" {
            if let url = imageURL(for: item) {
                thumbCache.removeObject(forKey: url.lastPathComponent as NSString)
                try? FileManager.default.removeItem(at: url)
            }
        }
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
            // 自动过滤已丢失图片文件的无效图片条目
            history = decoded.filter { item in
                if item.kind == "image" {
                    guard let url = imageURL(for: item) else { return false }
                    return FileManager.default.fileExists(atPath: url.path)
                }
                return true
            }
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
