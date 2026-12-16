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
    var id: String { path }
}

final class AppLauncherManager: ObservableObject {
    @Published var apps: [InstalledAppItem] = []
    @Published var metaMap: [String: AppCustomMeta] = [:]
    @Published var isScanning: Bool = false

    static let categories = ["常用", "开发", "效率", "设计", "影音", "系统"]

    private let iconCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 140
        return c
    }()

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

    func icon(for path: String) -> NSImage {
        let key = path as NSString
        if let cached = iconCache.object(forKey: key) {
            return cached
        }
        let img = NSWorkspace.shared.icon(forFile: path)
        img.size = NSSize(width: 36, height: 36)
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
                            found.append(InstalledAppItem(path: std, rawName: raw, localizedName: disp.isEmpty ? raw : disp))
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

            DispatchQueue.main.async {
                self.apps = found
                self.isScanning = false
            }
        }
    }

    func sortedFilteredApps(query: String, filter: String) -> [InstalledAppItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let visible = apps.filter { app in
            let m = meta(for: app)
            if m.hidden { return false }
            if filter == "置顶" && !m.pinned { return false }
            if filter != "全部" && filter != "置顶" && m.category != filter { return false }
            if q.isEmpty { return true }
            return displayName(for: app).lowercased().contains(q)
                || app.rawName.lowercased().contains(q)
                || app.localizedName.lowercased().contains(q)
                || m.note.lowercased().contains(q)
                || m.category.lowercased().contains(q)
        }

        return visible.sorted { a, b in
            let ma = meta(for: a)
            let mb = meta(for: b)
            if ma.pinned != mb.pinned { return ma.pinned && !mb.pinned }
            if ma.launchCount != mb.launchCount { return ma.launchCount > mb.launchCount }
            return displayName(for: a).localizedCaseInsensitiveCompare(displayName(for: b)) == .orderedAscending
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
        if let data = try? JSONEncoder().encode(metaMap) {
            try? data.write(to: metaFile, options: .atomic)
        }
    }
}
