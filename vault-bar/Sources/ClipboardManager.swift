import Foundation
import AppKit
import SwiftUI
import ImageIO
import CryptoKit
import Darwin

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
    @Published var thumbRevision: Int = 0

    private let maxItems = 80
    private var lastChangeCount: Int = NSPasteboard.general.changeCount
    private var timer: Timer?
    private var scratchSaveWorkItem: DispatchWorkItem?
    private var thumbDict: [String: NSImage] = [:]
    private var thumbOrder: [String] = []
    private let maxCachedThumbs = 40
    private let thumbLock = NSLock()
    private var loadingThumbKeys = Set<String>()
    private let ioQueue = DispatchQueue(label: "com.vault.bar.clipboard.io", qos: .utility)

    private let dataDir: URL
    private let imagesDir: URL
    private let historyFile: URL
    private let snippetsFile: URL
    private let scratchFile: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dDir = base.appendingPathComponent("VaultBar", isDirectory: true)
        let iDir = dDir.appendingPathComponent("clip-images", isDirectory: true)
        try? FileManager.default.createDirectory(at: iDir, withIntermediateDirectories: true)
        self.dataDir = dDir
        self.imagesDir = iDir
        self.historyFile = dDir.appendingPathComponent("clipboard.json")
        self.snippetsFile = dDir.appendingPathComponent("snippets.json")
        self.scratchFile = dDir.appendingPathComponent("scratchpad.txt")

        load()
    }

    func start() {
        lastChangeCount = NSPasteboard.general.changeCount
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { [weak self] _ in
            self?.checkPasteboard()
        }
        timer?.tolerance = 0.4
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func reclaimMemory() {
        thumbLock.lock()
        let had = !thumbDict.isEmpty
        thumbDict.removeAll(keepingCapacity: false)
        thumbOrder.removeAll(keepingCapacity: false)
        loadingThumbKeys.removeAll(keepingCapacity: false)
        thumbLock.unlock()
        if had {
            DispatchQueue.main.async { [weak self] in
                self?.thumbRevision &+= 1
            }
        }
    }

    private func storeThumb(_ img: NSImage, forKey key: String) {
        thumbLock.lock()
        thumbDict[key] = img
        if let idx = thumbOrder.firstIndex(of: key) {
            thumbOrder.remove(at: idx)
        }
        thumbOrder.append(key)
        while thumbOrder.count > maxCachedThumbs {
            let oldest = thumbOrder.removeFirst()
            thumbDict.removeValue(forKey: oldest)
        }
        thumbLock.unlock()
    }

    private func cachedThumb(forKey key: String) -> NSImage? {
        thumbLock.lock()
        let img = thumbDict[key]
        thumbLock.unlock()
        return img
    }

    func imageURL(for item: ClipboardItem) -> URL? {
        guard let rel = item.imageFile, !rel.isEmpty else { return nil }
        return imagesDir.appendingPathComponent(rel)
    }

    func loadFullImage(for item: ClipboardItem) -> NSImage? {
        guard item.kind == "image", let url = imageURL(for: item),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return NSImage(contentsOf: url)
    }

    /// 零阻塞缩略图读取：稳定有界 LRU 内存缓存命中（不再被 NSCache 静默清空），未命中时后台解码并立即驱动视图刷新
    func thumbnail(for item: ClipboardItem) -> NSImage? {
        guard item.kind == "image", let url = imageURL(for: item) else { return nil }
        let keyStr = url.lastPathComponent
        if let cached = cachedThumb(forKey: keyStr) {
            return cached
        }
        thumbLock.lock()
        let alreadyLoading = loadingThumbKeys.contains(keyStr)
        if !alreadyLoading {
            loadingThumbKeys.insert(keyStr)
        }
        thumbLock.unlock()

        if !alreadyLoading {
            ioQueue.async { [weak self] in
                guard let self = self else { return }
                let decoded = Self.decodeThumbnailSync(at: url)
                self.thumbLock.lock()
                self.loadingThumbKeys.remove(keyStr)
                self.thumbLock.unlock()
                if let img = decoded {
                    self.storeThumb(img, forKey: keyStr)
                    DispatchQueue.main.async {
                        self.thumbRevision &+= 1
                    }
                }
            }
        }
        return nil
    }

    private static func decodeThumbnailSync(at url: URL) -> NSImage? {
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        if let src = CGImageSourceCreateWithURL(url as CFURL, nil) {
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: 160
            ]
            if let cgThumb = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) {
                return NSImage(cgImage: cgThumb, size: NSSize(width: CGFloat(cgThumb.width) * 0.5, height: CGFloat(cgThumb.height) * 0.5))
            }
            if let cgFull = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                return NSImage(cgImage: cgFull, size: NSSize(width: cgFull.width, height: cgFull.height)).downsampledBitmap(maxPixel: 160)
            }
        }
        // 兜底解码：兼容任何特殊 PNG/TIFF/色彩配置，统一降采样至 160px 以内控制内存
        guard let full = NSImage(contentsOf: url) else { return nil }
        return full.downsampledBitmap(maxPixel: 160)
    }

    /// 后台按需预热前 8 条图片缩略图（每张 <60KB），兼顾秒开与极低常驻内存
    private func prewarmThumbnails(for items: [ClipboardItem]) {
        let targets: [(String, URL)] = items.prefix(8).compactMap { item in
            guard item.kind == "image", let url = imageURL(for: item) else { return nil }
            return (url.lastPathComponent, url)
        }
        guard !targets.isEmpty else { return }
        ioQueue.async { [weak self] in
            guard let self = self else { return }
            var added = 0
            for (keyStr, url) in targets {
                if self.cachedThumb(forKey: keyStr) != nil { continue }
                if let img = Self.decodeThumbnailSync(at: url) {
                    self.storeThumb(img, forKey: keyStr)
                    added += 1
                }
            }
            if added > 0 {
                DispatchQueue.main.async {
                    self.thumbRevision &+= 1
                }
            }
        }
    }

    /// 快速截断预览文本（绝不把 40KB 超长文本直接交给 CoreText 排版，消除切页卡顿）
    static func previewText(for content: String) -> String {
        let prefixSlice = content.prefix(160)
        var out = ""
        out.reserveCapacity(prefixSlice.count)
        var lastWasSpace = false
        for ch in prefixSlice {
            if ch == "\n" || ch == "\r" || ch == "\t" || ch == " " {
                if !lastWasSpace && !out.isEmpty {
                    out.append(" ")
                    lastWasSpace = true
                }
            } else {
                out.append(ch)
                lastWasSpace = false
            }
        }
        return out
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

                // 写入磁盘并同步后台生成缩略图后再加入历史列表
                self.ioQueue.async {
                    do {
                        try pngData.write(to: destURL, options: .atomic)
                        if let thumb = Self.decodeThumbnailSync(at: destURL) {
                            self.storeThumb(thumb, forKey: fileName)
                        }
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
                let k = url.lastPathComponent
                thumbLock.lock()
                thumbDict.removeValue(forKey: k)
                thumbOrder.removeAll { $0 == k }
                thumbLock.unlock()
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
            prewarmThumbnails(for: history)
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
        let snapshot = history
        let file = historyFile
        ioQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: file, options: .atomic)
            }
        }
    }

    private func saveSnippets() {
        let snapshot = snippets
        let file = snippetsFile
        ioQueue.async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: file, options: .atomic)
            }
        }
    }
}

// MARK: - 独立响应式剪贴板缩略图子视图（直接订阅 thumbRevision，彻底解决 LazyVStack 行缓存不刷新导致的占位图加载不出来问题！）
struct ClipboardThumbImageView: View {
    @ObservedObject var clipboard: ClipboardManager
    let item: ClipboardItem
    let width: CGFloat
    let height: CGFloat
    let cornerRadius: CGFloat
    let isDark: Bool

    var body: some View {
        let rev = clipboard.thumbRevision
        let thumb = clipboard.thumbnail(for: item)
        return Group {
            if let img = thumb {
                Image(nsImage: img)
                    .resizable()
                    .interpolation(.high)
                    .aspectRatio(contentMode: .fill)
            } else {
                ZStack {
                    Color.purple.opacity(isDark ? 0.18 : 0.12)
                    Image(systemName: "photo.fill")
                        .font(.system(size: min(13, height * 0.36)))
                        .foregroundColor(Color(red: 0.68, green: 0.56, blue: 1.0))
                }
            }
        }
        .id("\(item.id.uuidString)-\(thumb != nil ? 1 : 0)-\(rev)")
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .stroke(Color.white.opacity(isDark ? 0.18 : 0.60), lineWidth: 0.6)
        )
    }
}

// MARK: - 剪贴板图片独立悬浮大图预览控制器（桌面小组件与主剪贴页共用，无需展开菜单栏，关闭立即销毁归还内存）
final class ClipboardImagePreviewController {
    static let shared = ClipboardImagePreviewController()

    private var panel: NSPanel?
    private var activeItemID: UUID?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var keyMonitor: Any?

    func present(
        item: ClipboardItem,
        clipboard: ClipboardManager,
        actions: SystemActions,
        vault: VaultBridge
    ) {
        if activeItemID == item.id && panel != nil {
            dismiss()
            return
        }
        dismiss()

        guard let fullImg = clipboard.loadFullImage(for: item) else {
            actions.showToast("图片文件不存在或已清理")
            return
        }

        let imgW = max(1, fullImg.size.width)
        let imgH = max(1, fullImg.size.height)
        let aspect = imgW / imgH
        let maxBodyW: CGFloat = 520
        let maxBodyH: CGFloat = 380
        let bodyW: CGFloat
        let bodyH: CGFloat
        if aspect >= maxBodyW / maxBodyH {
            bodyW = max(320, min(maxBodyW, imgW))
            bodyH = max(160, min(maxBodyH, round(bodyW / aspect)))
        } else {
            bodyH = max(200, min(maxBodyH, imgH))
            bodyW = max(320, min(maxBodyW, round(bodyH * aspect)))
        }
        let winSize = NSSize(width: max(360, bodyW + 28), height: bodyH + 102)

        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main ?? NSScreen.screens.first
        let vf = screen?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        // 优先紧贴鼠标左侧展示（不遮挡右侧桌面小组件），空间不足时自动居中
        var ox = mouse.x - winSize.width - 28
        if ox < vf.minX + 12 {
            ox = mouse.x + 28
        }
        if ox + winSize.width > vf.maxX - 12 {
            ox = vf.midX - winSize.width * 0.5
        }
        let oy = min(max(mouse.y - winSize.height * 0.5, vf.minY + 14), vf.maxY - winSize.height - 14)
        let origin = NSPoint(x: round(ox), y: round(oy))

        let p = StickyNotePanel(
            contentRect: NSRect(origin: origin, size: winSize),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.isMovableByWindowBackground = true
        p.appearance = NSAppearance(named: actions.isDarkAppearance ? .darkAqua : .aqua)

        let view = ClipboardImagePreviewView(
            item: item,
            image: fullImg,
            actions: actions,
            size: winSize,
            onCopy: { [weak self] in
                if clipboard.copyImageItem(item) {
                    actions.showToast("已复制原图到剪贴板，可直接 ⌘V 粘贴")
                }
                self?.dismiss()
            },
            onPinAnnotate: { [weak self] in
                self?.dismiss()
                if let url = clipboard.imageURL(for: item) {
                    PinCaptureManager.shared.pinImageFile(at: url, vault: vault, actions: actions)
                }
            },
            onOCR: { [weak self] in
                self?.dismiss()
                if let url = clipboard.imageURL(for: item) {
                    actions.ocrImageFile(url, clipboard: clipboard)
                }
            },
            onTranslate: { [weak self] in
                self?.dismiss()
                if let url = clipboard.imageURL(for: item) {
                    actions.translateImageFile(url) {
                        actions.presentQuickTranslatorPanel(clipboard: clipboard, autoTranslate: true)
                    }
                }
            },
            onSaveVault: { [weak self] in
                self?.dismiss()
                if let url = clipboard.imageURL(for: item) {
                    vault.importFiles([url]) { msg in
                        actions.showToast(msg)
                    }
                }
            },
            onClose: { [weak self] in
                self?.dismiss()
            }
        )

        let hc = NSHostingController(rootView: view)
        if #available(macOS 13.0, *) {
            hc.sizingOptions = []
        }
        hc.preferredContentSize = winSize
        p.contentViewController = hc
        p.setContentSize(winSize)
        p.setFrameOrigin(origin)
        self.panel = p
        self.activeItemID = item.id

        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            DispatchQueue.main.async { self?.dismiss() }
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] ev in
            guard let self = self, let win = self.panel else { return ev }
            if !win.frame.contains(NSEvent.mouseLocation) {
                self.dismiss()
            }
            return ev
        }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] ev in
            if ev.keyCode == 53 { // Esc
                self?.dismiss()
                return nil
            }
            return ev
        }

        NSApp.activate(ignoringOtherApps: true)
        p.makeKeyAndOrderFront(nil)
    }

    func dismiss() {
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m); globalMouseMonitor = nil }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m); localMouseMonitor = nil }
        if let m = keyMonitor { NSEvent.removeMonitor(m); keyMonitor = nil }
        if let p = panel {
            p.orderOut(nil)
            p.contentViewController = nil
            panel = nil
            activeItemID = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }
}

private struct ClipboardImagePreviewView: View {
    let item: ClipboardItem
    let image: NSImage
    @ObservedObject var actions: SystemActions
    @ObservedObject var prefs: AppPreferencesManager = .shared
    let size: NSSize
    var onCopy: () -> Void
    var onPinAnnotate: () -> Void
    var onOCR: () -> Void
    var onTranslate: () -> Void
    var onSaveVault: () -> Void
    var onClose: () -> Void

    private var isDark: Bool { actions.isDarkAppearance }
    private var radius: CGFloat { prefs.uiTheme.cardCornerRadius }

    var body: some View {
        let op = prefs.panelOpacity
        ZStack {
            VisualEffectBackdrop(isDark: isDark, cornerRadius: radius)
            (isDark
             ? LinearGradient(colors: [Color(red: 0.11, green: 0.12, blue: 0.15).opacity(0.92 * op), Color(red: 0.065, green: 0.072, blue: 0.095).opacity(0.94 * op)], startPoint: .top, endPoint: .bottom)
             : LinearGradient(colors: [Color.white.opacity(0.96 * op), Color(red: 0.968, green: 0.974, blue: 0.990).opacity(0.96 * op)], startPoint: .top, endPoint: .bottom))

            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Image(systemName: "photo.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(Color(red: 0.30, green: 0.78, blue: 0.98))
                    Text(item.content)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text("Esc 关闭")
                        .font(.system(size: 9.5))
                        .foregroundColor(.secondary)
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(.secondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06)))
                    }
                    .buttonStyle(.plain)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(isDark ? Color.black.opacity(0.45) : Color.black.opacity(0.06))
                    Image(nsImage: image)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(contentMode: .fit)
                        .padding(6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.07), lineWidth: 0.6)
                )

                HStack(spacing: 7) {
                    previewActionBtn(icon: "doc.on.doc.fill", title: "复制图片", primary: true, action: onCopy)
                    previewActionBtn(icon: "pin.fill", title: "贴图标注", primary: false, action: onPinAnnotate)
                    previewActionBtn(icon: "text.viewfinder", title: "OCR", primary: false, action: onOCR)
                    previewActionBtn(icon: "character.bubble.fill", title: "翻译", primary: false, action: onTranslate)
                    previewActionBtn(icon: "archivebox.fill", title: "存 Vault", primary: false, action: onSaveVault)
                }
            }
            .padding(14)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .stroke(isDark ? Color.white.opacity(0.22) : Color.black.opacity(0.09), lineWidth: 0.8)
                .allowsHitTesting(false)
        )
        .preferredColorScheme(isDark ? .dark : .light)
    }

    private func previewActionBtn(icon: String, title: String, primary: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 10.5, weight: primary ? .bold : .semibold)).fixedSize(horizontal: true, vertical: false)
            }
            .frame(maxWidth: primary ? .infinity : nil)
            .padding(.horizontal, primary ? 10 : 9)
            .padding(.vertical, 6.5)
            .foregroundColor(primary ? prefs.uiTheme.primaryCtaForeground(isDark: isDark) : .primary)
            .background(
                Group {
                    if primary {
                        Capsule().fill(prefs.uiTheme.primaryCtaGradient(isDark: isDark))
                    } else {
                        Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
                    }
                }
            )
        }
        .buttonStyle(.plain)
    }
}
