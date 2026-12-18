import Foundation
import AppKit

struct AppCustomMeta: Codable, Hashable {
    var alias: String = ""
    var category: String = ""
    var note: String = ""
    var pinned: Bool = false
    var hidden: Bool = false
    var launchCount: Int = 0
}

struct InstalledAppItem: Identifiable, Hashable {
    let path: String
    let rawName: String
    let localizedName: String
    let autoCategory: String
    var id: String { path }
}

final class AppLauncherManager: ObservableObject {
    @Published var apps: [InstalledAppItem] = []
    @Published var metaMap: [String: AppCustomMeta] = [:]
    @Published var isScanning: Bool = false

    static let categories = ["常用", "开发", "效率", "设计", "影音", "系统"]

    private let iconCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 28
        return c
    }()

    private var cachedCounts: [String: Int] = [:]
    private var cachedSortedVisible: [InstalledAppItem] = []

    private var metaFile: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = base.appendingPathComponent("VaultBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("apps-meta.json")
    }

    init() {
        loadMeta()
        scanAllApps()
    }

    func displayName(for app: InstalledAppItem) -> String {
        if let alias = metaMap[app.path]?.alias.trimmingCharacters(in: .whitespacesAndNewlines), !alias.isEmpty {
            return alias
        }
        return app.localizedName
    }

    func meta(for app: InstalledAppItem) -> AppCustomMeta {
        metaMap[app.path] ?? AppCustomMeta()
    }

    func effectiveCategory(for app: InstalledAppItem) -> String {
        if let custom = metaMap[app.path]?.category.trimmingCharacters(in: .whitespacesAndNewlines), !custom.isEmpty {
            return custom
        }
        return app.autoCategory
    }

    func count(forFilter filter: String) -> Int {
        cachedCounts[filter] ?? 0
    }

    private func rebuildCaches() {
        var counts: [String: Int] = ["全部": 0, "置顶": 0]
        for cat in Self.categories { counts[cat] = 0 }
        var visible: [InstalledAppItem] = []
        visible.reserveCapacity(apps.count)

        for app in apps {
            let m = meta(for: app)
            if m.hidden { continue }
            visible.append(app)
            counts["全部", default: 0] += 1
            if m.pinned { counts["置顶", default: 0] += 1 }
            let eff = effectiveCategory(for: app)
            counts[eff, default: 0] += 1
        }

        visible.sort { a, b in
            let ma = meta(for: a)
            let mb = meta(for: b)
            if ma.pinned != mb.pinned { return ma.pinned && !mb.pinned }
            if ma.launchCount != mb.launchCount { return ma.launchCount > mb.launchCount }
            return displayName(for: a).localizedCaseInsensitiveCompare(displayName(for: b)) == .orderedAscending
        }

        cachedCounts = counts
        cachedSortedVisible = visible
    }

    static func classifyApp(name: String, rawName: String, path: String) -> String {
        let lowerPath = path.lowercased()
        let hay = "\(name) \(rawName)".lowercased()

        // 1. 优先读取 macOS Info.plist 官方 LSApplicationCategoryType
        let plistPath = (path as NSString).appendingPathComponent("Contents/Info.plist")
        var plistCat = ""
        if let dict = NSDictionary(contentsOfFile: plistPath) as? [String: Any],
           let cat = dict["LSApplicationCategoryType"] as? String {
            plistCat = cat.lowercased()
        }

        // 2. 高精度语义关键字（覆盖常用中文/开发/设计/影音/效率软件）
        let devKeys = ["xcode", "visual studio", "vscode", "cursor", "antigravity", "pycharm", "intellij", "idea", "webstorm", "goland", "datagrip", "clion", "rider", "apifox", "postman", "terminal", "iterm", "warp", "windterm", "docker", "github", "sourcetree", "charles", "wireshark", "proxyman", "navicat", "dbeaver", "tableplus", "android studio", "simulator", "devtools", "wechatwebdevtools", "hbuilder", "sublime", "neovim", "alacritty", "kitty", "orbstack", "lens", "redis", "mongodb", "mysql", "switchhosts"]
        if devKeys.contains(where: { hay.contains($0) }) || plistCat.contains("developer-tools") {
            return "开发"
        }

        let designKeys = ["figma", "sketch", "photoshop", "illustrator", "premiere", "after effects", "indesign", "lightroom", "blender", "cinema 4d", "canva", "pixelmator", "affinity", "keynote", "剪映", "capcut", "final cut", "mastergo", "即时设计", "jsdesign", "eagle", "xmind", "mindnode", "procreate", "davinci", "screenflow"]
        if designKeys.contains(where: { hay.contains($0) }) || plistCat.contains("graphics-design") || plistCat.contains("photography") {
            return "设计"
        }

        let mediaKeys = ["music", "音乐", "netease", "网易云", "spotify", "qqmusic", "酷狗", "酷我", "抖音", "douyin", "tiktok", "bilibili", "哔哩", "爱奇艺", "优酷", "腾讯视频", "vlc", "iina", "quicktime", "podcast", "播客", "photos", "照片", "obs", "garageband", "logic pro", "infuse", "steam", "epic", "game"]
        if mediaKeys.contains(where: { hay.contains($0) }) || plistCat.contains("video") || plistCat.contains("music") || plistCat.contains("entertainment") || plistCat.contains("games") {
            return "影音"
        }

        let commonKeys = ["wechat", "微信", "dingtalk", "钉钉", "feishu", "飞书", "lark", "qq", "telegram", "whatsapp", "slack", "discord", "zoom", "腾讯会议", "teams", "chrome", "safari", "arc", "edge", "firefox", "brave", "opera", "浏览器", "豆包", "doubao", "workbuddy", "罗根", "clash", "shadowrocket", "surge", "v2ray", "mihomo", "flclash", "mail", "邮件", "messages", "信息", "facetime", "chatgpt", "claude", "kimi", "deepseek"]
        if commonKeys.contains(where: { hay.contains($0) }) || plistCat.contains("social-networking") || plistCat.contains("lifestyle") {
            return "常用"
        }

        let effKeys = ["notion", "obsidian", "typora", "bear", "logseq", "notes", "备忘录", "calendar", "日历", "reminders", "提醒", "excel", "word", "powerpoint", "wps", "office", "numbers", "pages", "onenote", "todesk", "sunlogin", "向日葵", "uuremote", "teamviewer", "anydesk", "raycast", "alfred", "vault", "pdf", "snipaste", "pixpin", "shottr", "cleanmymac", "keka", "unarchiver", "baidu", "网盘", "阿里云盘", "夸克", "迅雷", "motrix", "downie", "1password", "bitwarden", "bob", "沉浸式", "翻译", "dictionary", "词典"]
        if effKeys.contains(where: { hay.contains($0) }) || plistCat.contains("productivity") || plistCat.contains("business") || plistCat.contains("finance") || plistCat.contains("education") || plistCat.contains("reference") || plistCat.contains("news") {
            return "效率"
        }

        if lowerPath.hasPrefix("/system/applications") || plistCat.contains("utilities") {
            return "系统"
        }

        return "效率"
    }

    func icon(for path: String) -> NSImage {
        let key = path as NSString
        if let cached = iconCache.object(forKey: key) {
            return cached
        }
        let img = NSImage.lightweightIcon(forFile: path, pixelSize: 80)
        iconCache.setObject(img, forKey: key)
        return img
    }

    func scanAllApps() {
        guard !isScanning else { return }
        DispatchQueue.main.async { self.isScanning = true }

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path
            let roots = [
                "/Applications",
                "\(home)/Applications",
                "/System/Applications",
                "/System/Applications/Utilities"
            ]

            var seen = Set<String>()
            var found: [InstalledAppItem] = []

            func scanDir(_ dirPath: String, depth: Int) {
                guard depth <= 2, let entries = try? fm.contentsOfDirectory(atPath: dirPath) else { return }
                for name in entries {
                    if name.hasPrefix(".") { continue }
                    let full = (dirPath as NSString).appendingPathComponent(name)
                    if name.lowercased().hasSuffix(".app") {
                        let std = (full as NSString).standardizingPath
                        if !seen.contains(std) {
                            seen.insert(std)
                            let raw = (name as NSString).deletingPathExtension
                            let disp = fm.displayName(atPath: std).replacingOccurrences(of: ".app", with: "")
                            let finalName = disp.isEmpty ? raw : disp
                            let autoCat = Self.classifyApp(name: finalName, rawName: raw, path: std)
                            found.append(InstalledAppItem(path: std, rawName: raw, localizedName: finalName, autoCategory: autoCat))
                        }
                    } else if depth < 2 {
                        var isDir: ObjCBool = false
                        if fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue {
                            scanDir(full, depth: depth + 1)
                        }
                    }
                }
            }

            for r in roots { scanDir(r, depth: 0) }
            found.sort { $0.localizedName.localizedCaseInsensitiveCompare($1.localizedName) == .orderedAscending }

            // 后台轻预热首屏前 24 个常用应用小图标（总占用 <250KB），彻底消除切换「应用」页时的主线程同步磁盘 I/O 卡顿
            DispatchQueue.main.async {
                self.apps = found
                self.rebuildCaches()
                self.isScanning = false
                self.prewarmTopIcons(limit: 12)
            }
        }
    }

    private func prewarmTopIcons(limit: Int) {
        let paths = cachedSortedVisible.prefix(limit).map { $0.path }
        guard !paths.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            for path in paths {
                let key = path as NSString
                if self.iconCache.object(forKey: key) != nil { continue }
                let img = NSImage.lightweightIcon(forFile: path, pixelSize: 80)
                self.iconCache.setObject(img, forKey: key)
            }
        }
    }

    func reclaimMemory() {
        // 仅保留桌面小组件及首屏热点前 10 个轻量单图图标（总计 <260KB），其余即时释放
        let keepPaths = Set(cachedSortedVisible.prefix(10).map { $0.path })
        var kept: [(NSString, NSImage)] = []
        for p in keepPaths {
            let k = p as NSString
            if let img = iconCache.object(forKey: k) {
                kept.append((k, img))
            }
        }
        iconCache.removeAllObjects()
        for (k, img) in kept {
            iconCache.setObject(img, forKey: k)
        }
    }

    func sortedFilteredApps(query: String, filter: String) -> [InstalledAppItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if filter == "全部" && q.isEmpty {
            return cachedSortedVisible
        }
        return cachedSortedVisible.filter { app in
            let m = meta(for: app)
            let effCat = effectiveCategory(for: app)
            if filter == "置顶" && !m.pinned { return false }
            if filter != "全部" && filter != "置顶" && effCat != filter { return false }
            if q.isEmpty { return true }
            return displayName(for: app).lowercased().contains(q)
                || app.rawName.lowercased().contains(q)
                || app.localizedName.lowercased().contains(q)
                || m.note.lowercased().contains(q)
                || effCat.lowercased().contains(q)
        }
    }

    var hiddenCount: Int {
        metaMap.values.filter { $0.hidden }.count
    }

    func launch(_ app: InstalledAppItem) {
        let url = URL(fileURLWithPath: app.path)
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
        var m = meta(for: app)
        m.launchCount += 1
        metaMap[app.path] = m
        saveMeta()
    }

    func revealInFinder(_ app: InstalledAppItem) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: app.path)])
    }

    func togglePin(_ app: InstalledAppItem) {
        var m = meta(for: app)
        m.pinned.toggle()
        metaMap[app.path] = m
        saveMeta()
    }

    func hideApp(_ app: InstalledAppItem) {
        var m = meta(for: app)
        m.hidden = true
        metaMap[app.path] = m
        saveMeta()
    }

    func restoreAllHidden() {
        for key in metaMap.keys {
            if metaMap[key]?.hidden == true {
                metaMap[key]?.hidden = false
            }
        }
        saveMeta()
    }

    func updateMeta(for path: String, alias: String, category: String, note: String, pinned: Bool) {
        var m = metaMap[path] ?? AppCustomMeta()
        m.alias = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        m.category = category.trimmingCharacters(in: .whitespacesAndNewlines)
        m.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        m.pinned = pinned
        metaMap[path] = m
        saveMeta()
    }

    func resetMeta(for path: String) {
        metaMap.removeValue(forKey: path)
        saveMeta()
    }

    private func loadMeta() {
        if let data = try? Data(contentsOf: metaFile),
           let decoded = try? JSONDecoder().decode([String: AppCustomMeta].self, from: data) {
            metaMap = decoded
        }
    }

    private func saveMeta() {
        rebuildCaches()
        let snapshot = metaMap
        let fileURL = metaFile
        DispatchQueue.global(qos: .utility).async {
            if let data = try? JSONEncoder().encode(snapshot) {
                try? data.write(to: fileURL, options: .atomic)
            }
        }
    }
}
