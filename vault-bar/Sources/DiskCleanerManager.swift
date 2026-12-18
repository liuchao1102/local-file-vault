import Foundation
import AppKit

struct CleanableCacheCategory: Identifiable {
    let id: String
    let name: String
    let subtitle: String
    let symbol: String
    let tintHex: String
    let paths: [String]
    var sizeBytes: Int64
    var itemCount: Int
    var selected: Bool
    var cleanContentsOnly: Bool
}

struct LargeFileItem: Identifiable, Hashable {
    let path: String
    let name: String
    let relativeDir: String
    let sizeBytes: Int64
    let modifiedAt: Date
    let ext: String

    var id: String { path }
}

final class DiskCleanerManager: ObservableObject {
    @Published var categories: [CleanableCacheCategory] = []
    @Published var largeFiles: [LargeFileItem] = []
    @Published var selectedLargePaths: Set<String> = []
    @Published var installerFiles: [LargeFileItem] = []
    @Published var dsStoreCount: Int = 0
    @Published var dsStoreBytes: Int64 = 0

    @Published var minLargeMB: Int = 50
    @Published var isScanningCaches: Bool = false
    @Published var isScanningLarge: Bool = false
    @Published var isCleaning: Bool = false
    @Published var lastScanAt: Date? = nil

    private let iconCache = NSCache<NSString, NSImage>()
    private var scanToken: Int = 0

    init() {
        iconCache.countLimit = 20
    }

    func reclaimMemory() {
        iconCache.removeAllObjects()
        DispatchQueue.main.async {
            if !self.isScanningLarge && !self.largeFiles.isEmpty {
                self.largeFiles.removeAll(keepingCapacity: false)
                self.selectedLargePaths.removeAll(keepingCapacity: false)
            }
            if !self.isScanningLarge && !self.installerFiles.isEmpty {
                self.installerFiles.removeAll(keepingCapacity: false)
            }
        }
    }

    var totalReclaimableBytes: Int64 {
        categories.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedCacheBytes: Int64 {
        categories.filter { $0.selected }.reduce(0) { $0 + $1.sizeBytes }
    }

    var selectedLargeBytes: Int64 {
        largeFiles.filter { selectedLargePaths.contains($0.path) }.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalInstallerBytes: Int64 {
        installerFiles.reduce(0) { $0 + $1.sizeBytes }
    }

    func icon(for path: String) -> NSImage {
        let key = path as NSString
        if let cached = iconCache.object(forKey: key) { return cached }
        let img = NSImage.lightweightIcon(forFile: path, pixelSize: 56)
        iconCache.setObject(img, forKey: key)
        return img
    }

    func toggleCategory(_ id: String) {
        if let idx = categories.firstIndex(where: { $0.id == id }) {
            categories[idx].selected.toggle()
        }
    }

    func toggleLargeSelection(_ path: String) {
        if selectedLargePaths.contains(path) {
            selectedLargePaths.remove(path)
        } else {
            selectedLargePaths.insert(path)
        }
    }

    func toggleSelectAllLarge() {
        if selectedLargePaths.count == largeFiles.count && !largeFiles.isEmpty {
            selectedLargePaths.removeAll()
        } else {
            selectedLargePaths = Set(largeFiles.map { $0.path })
        }
    }

    func revealInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    func scanAll() {
        scanCaches()
        scanLargeFiles(minMB: minLargeMB)
    }

    // MARK: - 1. 扫描可一键清理的安全缓存
    func scanCaches(completion: (() -> Void)? = nil) {
        if isScanningCaches {
            if let cb = completion {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { cb() }
            }
            return
        }
        DispatchQueue.main.async { self.isScanningCaches = true }

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path

            let defs: [(String, String, String, String, String, [String], Bool)] = [
                (
                    "user_caches",
                    "应用缓存文件",
                    "~/Library/Caches（应用运行时临时缓存）",
                    "internaldrive.fill",
                    "#4DA3FF",
                    ["\(home)/Library/Caches"],
                    true
                ),
                (
                    "dev_caches",
                    "开发与包管理缓存",
                    "Xcode DerivedData / Homebrew / npm / pip / pnpm",
                    "hammer.fill",
                    "#8B6CFF",
                    [
                        "\(home)/Library/Developer/Xcode/DerivedData",
                        "\(home)/Library/Caches/Homebrew",
                        "\(home)/Library/Caches/pip",
                        "\(home)/Library/Caches/CocoaPods",
                        "\(home)/.npm/_cacache",
                        "\(home)/Library/pnpm/store",
                        "\(home)/.cache/yarn"
                    ],
                    true
                ),
                (
                    "browser_caches",
                    "浏览器缓存",
                    "Chrome / Edge / Arc / Firefox 网页缓存",
                    "globe",
                    "#2CCCE0",
                    [
                        "\(home)/Library/Caches/Google/Chrome",
                        "\(home)/Library/Caches/Microsoft Edge",
                        "\(home)/Library/Caches/company.thebrowser.Browser",
                        "\(home)/Library/Caches/Firefox/Profiles"
                    ],
                    true
                ),
                (
                    "user_logs",
                    "应用与诊断日志",
                    "~/Library/Logs（历史运行日志）",
                    "doc.text.magnifyingglass",
                    "#34D399",
                    ["\(home)/Library/Logs"],
                    true
                ),
                (
                    "trash",
                    "系统废纸篓",
                    "~/.Trash（待清空已删文件）",
                    "trash.fill",
                    "#FF9F40",
                    ["\(home)/.Trash"],
                    true
                ),
                (
                    "vault_thumbs",
                    "Vault 预览缩略图缓存",
                    "vault-store/thumbs（可随时自动重建）",
                    "sparkles.rectangle.stack.fill",
                    "#60A5FA",
                    [
                        "\(home)/.gemini/antigravity/scratch/local-file-vault/vault-store/thumbs",
                        "\(home)/Library/Application Support/Vault 文件库/vault-store/thumbs"
                    ],
                    true
                )
            ]

            // 为了防止用户缓存与浏览器/Homebrew缓存重复计算，记录专项子目录
            let browserDevSubpaths = Set(defs[1].5 + defs[2].5)

            var scanned: [CleanableCacheCategory] = []
            for (id, name, sub, sym, hex, paths, contentsOnly) in defs {
                var totalBytes: Int64 = 0
                var count = 0
                if id == "trash" {
                    let stats = SystemMonitor.computeTrashStats()
                    totalBytes = stats.bytes
                    count = stats.count
                } else {
                    for p in paths {
                        guard fm.fileExists(atPath: p) else { continue }
                        let exclude = (id == "user_caches") ? browserDevSubpaths : []
                        let (bytes, items) = Self.directorySize(atPath: p, excluding: exclude)
                        totalBytes += bytes
                        count += items
                    }
                }
                scanned.append(CleanableCacheCategory(
                    id: id,
                    name: name,
                    subtitle: sub,
                    symbol: sym,
                    tintHex: hex,
                    paths: paths,
                    sizeBytes: totalBytes,
                    itemCount: count,
                    selected: totalBytes > 0 || count > 0,
                    cleanContentsOnly: contentsOnly
                ))
            }

            // 按占用从高到低排序
            scanned.sort { $0.sizeBytes > $1.sizeBytes }

            // 同时扫描 Downloads 中的安装包 (.dmg/.pkg/.iso) 与 .DS_Store
            let (installers, dsCount, dsBytes) = Self.scanDownloadsClutter(home: home)

            DispatchQueue.main.async {
                self.categories = scanned
                self.installerFiles = installers
                self.dsStoreCount = dsCount
                self.dsStoreBytes = dsBytes
                self.isScanningCaches = false
                self.lastScanAt = Date()
                completion?()
            }
        }
    }

    // MARK: - 2. 扫描大文件（按占用空间从高到低排名）
    func scanLargeFiles(minMB: Int) {
        self.minLargeMB = minMB
        scanToken += 1
        let myToken = scanToken
        DispatchQueue.main.async { self.isScanningLarge = true }

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path
            let minBytes = Int64(minMB) * 1024 * 1024

            // 仅扫描用户常见个人大文件目录（安全跳过系统目录、vault-store、node_modules、.git）
            let roots = [
                "\(home)/Downloads",
                "\(home)/Desktop",
                "\(home)/Documents",
                "\(home)/Movies",
                "\(home)/Music",
                "\(home)/Pictures"
            ]

            let skipNames: Set<String> = [
                ".git", "node_modules", ".Trash", "vault-store",
                "Photos Library.photoslibrary", "Music Library.musiclibrary",
                ".venv", "venv", "__pycache__", ".build", "DerivedData"
            ]

            var found: [LargeFileItem] = []
            let keys: [URLResourceKey] = [
                .isRegularFileKey,
                .isDirectoryKey,
                .isPackageKey,
                .fileSizeKey,
                .totalFileAllocatedSizeKey,
                .contentModificationDateKey
            ]

            for root in roots {
                guard fm.fileExists(atPath: root) else { continue }
                let rootURL = URL(fileURLWithPath: root)
                guard let enumerator = fm.enumerator(
                    at: rootURL,
                    includingPropertiesForKeys: keys,
                    options: [.skipsHiddenFiles, .skipsPackageDescendants]
                ) else { continue }

                for case let fileURL as URL in enumerator {
                    let name = fileURL.lastPathComponent
                    if skipNames.contains(name) {
                        enumerator.skipDescendants()
                        continue
                    }
                    guard let vals = try? fileURL.resourceValues(forKeys: Set(keys)) else { continue }
                    if vals.isRegularFile == true {
                        let sz = Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
                        if sz >= minBytes {
                            let parent = fileURL.deletingLastPathComponent().path
                                .replacingOccurrences(of: home, with: "~")
                            found.append(LargeFileItem(
                                path: fileURL.path,
                                name: name,
                                relativeDir: parent,
                                sizeBytes: sz,
                                modifiedAt: vals.contentModificationDate ?? Date.distantPast,
                                ext: fileURL.pathExtension.lowercased()
                            ))
                        }
                    }
                }
            }

            // 严格按占用空间从高到低排名，取前 60 项
            found.sort { $0.sizeBytes > $1.sizeBytes }
            let top = Array(found.prefix(60))

            DispatchQueue.main.async {
                guard self.scanToken == myToken else { return }
                self.largeFiles = top
                let validSet = Set(top.map { $0.path })
                self.selectedLargePaths = self.selectedLargePaths.intersection(validSet)
                self.isScanningLarge = false
                self.lastScanAt = Date()
            }
        }
    }

    // MARK: - 3. 一键清理已勾选缓存
    func cleanSelectedCaches(completion: @escaping (String) -> Void) {
        let targets = categories.filter { $0.selected && ($0.sizeBytes > 0 || $0.itemCount > 0) }
        guard !targets.isEmpty else {
            completion("请先勾选需要清理的缓存项")
            return
        }
        guard !isCleaning else { return }
        isCleaning = true

        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            var freedBytes: Int64 = 0
            var removedCount = 0

            for cat in targets {
                if cat.id == "trash" {
                    let res = SystemMonitor.emptyTrashSync()
                    freedBytes += res.freedBytes
                    removedCount += res.removed
                    continue
                }

                for dir in cat.paths {
                    guard fm.fileExists(atPath: dir) else { continue }
                    let (beforeSz, _) = Self.directorySize(atPath: dir, excluding: [])
                    let removed = Self.emptyDirectorySafely(dir, fm: fm)
                    let (afterSz, _) = Self.directorySize(atPath: dir, excluding: [])
                    freedBytes += max(0, beforeSz - afterSz)
                    removedCount += removed
                }
            }

            DispatchQueue.main.async {
                self.isCleaning = false
                let freedText = SystemMonitor.formatBytes(freedBytes)
                completion("已释放 \(freedText)（清理 \(removedCount) 项缓存）")
                self.scanCaches()
            }
        }
    }

    // MARK: - 4. 大文件安全移至废纸篓（支持单删 & 批量删，可随时在废纸篓找回）
    func trashLargeFiles(_ paths: [String], completion: @escaping (String) -> Void) {
        guard !paths.isEmpty else { return }
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            var trashedCount = 0
            var freedBytes: Int64 = 0
            var failedCount = 0

            for p in paths {
                let url = URL(fileURLWithPath: p)
                let sz = (try? url.resourceValues(forKeys: [.totalFileAllocatedSizeKey, .fileSizeKey]))
                    .map { Int64($0.totalFileAllocatedSize ?? $0.fileSize ?? 0) } ?? 0
                do {
                    try fm.trashItem(at: url, resultingItemURL: nil)
                    trashedCount += 1
                    freedBytes += sz
                } catch {
                    failedCount += 1
                }
            }

            let trashedSet = Set(paths)
            DispatchQueue.main.async {
                self.largeFiles.removeAll { trashedSet.contains($0.path) }
                self.selectedLargePaths.subtract(trashedSet)
                self.installerFiles.removeAll { trashedSet.contains($0.path) }
                if trashedCount > 0 {
                    let msg = "已移至废纸篓 \(trashedCount) 项（\(SystemMonitor.formatBytes(freedBytes))）"
                    completion(failedCount > 0 ? "\(msg)，\(failedCount) 项无权限" : msg)
                } else {
                    completion("移动失败，请检查文件是否正被占用")
                }
                self.scanCaches()
            }
        }
    }

    // MARK: - 5. 常用清理工具
    func cleanInstallersInDownloads(completion: @escaping (String) -> Void) {
        let paths = installerFiles.map { $0.path }
        guard !paths.isEmpty else {
            completion("下载目录暂无残留 .dmg / .pkg 安装包")
            return
        }
        trashLargeFiles(paths, completion: completion)
    }

    func cleanDSStoreInDownloads(completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path
            let roots = ["\(home)/Downloads"]
            var removed = 0
            for root in roots {
                guard let en = fm.enumerator(atPath: root) else { continue }
                while let rel = en.nextObject() as? String {
                    if (rel as NSString).lastPathComponent == ".DS_Store" {
                        let full = (root as NSString).appendingPathComponent(rel)
                        if (try? fm.removeItem(atPath: full)) != nil {
                            removed += 1
                        }
                    }
                }
            }
            DispatchQueue.main.async {
                self.dsStoreCount = 0
                self.dsStoreBytes = 0
                completion(removed > 0 ? "已清理 \(removed) 个 .DS_Store 冗余文件" : "下载目录很干净，无 .DS_Store")
            }
        }
    }

    func flushDNSCache(completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/dscacheutil", args: ["-flushcache"], timeout: 4.0)
            DispatchQueue.main.async {
                completion("已刷新系统 DNS 解析缓存")
            }
        }
    }

    func openSystemStorageSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.Storage") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Helpers
    private static func directorySize(atPath path: String, excluding: Set<String>) -> (Int64, Int) {
        let fm = FileManager.default
        let url = URL(fileURLWithPath: path)
        guard let en = fm.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey],
            options: []
        ) else { return (0, 0) }

        var total: Int64 = 0
        var count = 0
        for case let itemURL as URL in en {
            if !excluding.isEmpty && excluding.contains(itemURL.path) {
                en.skipDescendants()
                continue
            }
            if let vals = try? itemURL.resourceValues(forKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey]),
               vals.isRegularFile == true {
                total += Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
                count += 1
            }
        }
        return (total, count)
    }

    @discardableResult
    private static func emptyDirectorySafely(_ dir: String, fm: FileManager) -> Int {
        guard let entries = try? fm.contentsOfDirectory(atPath: dir) else { return 0 }
        var removed = 0
        // 保护系统关键 TCC / 正在运行的核心目录
        let protectedPrefixes = ["com.apple.HomeKit", "com.apple.TCC", "CloudKit", "FamilyCircle", "com.apple.ap.adprivacyd"]
        for name in entries {
            if protectedPrefixes.contains(where: { name.hasPrefix($0) }) { continue }
            let full = (dir as NSString).appendingPathComponent(name)
            if (try? fm.removeItem(atPath: full)) != nil {
                removed += 1
            } else {
                // 若顶层文件夹被占用，尝试清理其内部可删文件
                if let sub = try? fm.contentsOfDirectory(atPath: full) {
                    for s in sub {
                        let subFull = (full as NSString).appendingPathComponent(s)
                        if (try? fm.removeItem(atPath: subFull)) != nil {
                            removed += 1
                        }
                    }
                }
            }
        }
        return removed
    }

    private static func scanDownloadsClutter(home: String) -> ([LargeFileItem], Int, Int64) {
        let fm = FileManager.default
        let dlPath = "\(home)/Downloads"
        var installers: [LargeFileItem] = []
        var dsCount = 0
        var dsBytes: Int64 = 0

        let installerExts: Set<String> = ["dmg", "pkg", "iso", "mpkg"]
        if let en = fm.enumerator(
            at: URL(fileURLWithPath: dlPath),
            includingPropertiesForKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey, .contentModificationDateKey],
            options: [.skipsPackageDescendants]
        ) {
            for case let u as URL in en {
                let name = u.lastPathComponent
                if name == ".DS_Store" {
                    dsCount += 1
                    let sz = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                    dsBytes += Int64(sz)
                    continue
                }
                let ext = u.pathExtension.lowercased()
                if installerExts.contains(ext) {
                    if let vals = try? u.resourceValues(forKeys: [.isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey, .contentModificationDateKey]),
                       vals.isRegularFile == true {
                        let sz = Int64(vals.totalFileAllocatedSize ?? vals.fileSize ?? 0)
                        installers.append(LargeFileItem(
                            path: u.path,
                            name: name,
                            relativeDir: u.deletingLastPathComponent().path.replacingOccurrences(of: home, with: "~"),
                            sizeBytes: sz,
                            modifiedAt: vals.contentModificationDate ?? Date.distantPast,
                            ext: ext
                        ))
                    }
                }
            }
        }
        installers.sort { $0.sizeBytes > $1.sizeBytes }
        return (installers, dsCount, dsBytes)
    }

    static func shortDate(_ date: Date) -> String {
        let diff = Int(Date().timeIntervalSince(date))
        if diff < 86400 { return "今天" }
        if diff < 86400 * 30 { return "\(diff / 86400)天前" }
        if diff < 86400 * 365 { return "\(diff / (86400 * 30))个月前" }
        return "\(diff / (86400 * 365))年前"
    }
}
