import Foundation
import AppKit
import CryptoKit

struct VaultQuickItem: Identifiable, Hashable {
    let id: String
    let name: String
    let category: String
    let size: Int64
    let starred: Bool
    let isApp: Bool
    let appPath: String?
    let localPath: String?
    let updatedAt: Double
}

struct VaultQuickFolder: Identifiable, Hashable {
    let id: String
    let name: String
    let color: String
    let starred: Bool
}

final class VaultBridge: ObservableObject {
    @Published var isVaultOnline: Bool = false
    @Published var activeCount: Int = 0
    @Published var totalSizeText: String = "0 B"
    @Published var starredApps: [VaultQuickItem] = []
    @Published var starredFiles: [VaultQuickItem] = []
    @Published var recentFiles: [VaultQuickItem] = []
    @Published var starredFolders: [VaultQuickFolder] = []

    private let baseURL = "http://127.0.0.1:7788"

    private var candidateStoreDirs: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let active = VaultStoreEngine.shared.storeDir
        var list = [active]
        for p in [
            "\(home)/Library/Application Support/Vault 文件库/vault-store",
            "\(home)/.gemini/antigravity/scratch/local-file-vault/vault-store"
        ] where !list.contains(p) {
            list.append(p)
        }
        return list
    }

    func refresh() {
        checkOnlineAndFetch()
    }

    private func checkOnlineAndFetch() {
        guard let statusURL = URL(string: "\(baseURL)/api/library") else { return }
        var req = URLRequest(url: statusURL, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 1.0)
        req.httpMethod = "GET"

        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            if err == nil, let http = resp as? HTTPURLResponse, http.statusCode == 200,
               let data = data,
               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                self.parseLibraryJSON(json, online: true)
            } else {
                self.loadOfflineStore()
            }
        }.resume()
    }

    private func parseLibraryJSON(_ json: [String: Any], online: Bool) {
        let rawFiles = (json["files"] as? [[String: Any]]) ?? []
        let rawFolders = (json["folders"] as? [[String: Any]]) ?? []

        var totalBytes: Int64 = 0
        var items: [VaultQuickItem] = []
        for f in rawFiles {
            guard let id = f["id"] as? String, let name = f["name"] as? String else { continue }
            let sz = (f["size"] as? NSNumber)?.int64Value ?? 0
            totalBytes += sz
            let cat = (f["category"] as? String) ?? "其他"
            let starred = (f["starred"] as? Bool) ?? false
            let appPath = f["appPath"] as? String
            let localPath = f["localPath"] as? String
            let extStr = (f["ext"] as? String)?.lowercased() ?? ""
            let kindStr = (f["kind"] as? String)?.lowercased() ?? ""
            let isApp = (f["isApp"] as? Bool) ?? (kindStr == "app" || cat == "应用程序" || extStr == "app")
            let updated = (f["updatedAt"] as? Double) ?? (f["createdAt"] as? Double) ?? 0
            items.append(VaultQuickItem(id: id, name: name, category: cat, size: sz, starred: starred, isApp: isApp, appPath: appPath, localPath: localPath, updatedAt: updated))
        }

        var folders: [VaultQuickFolder] = []
        for fld in rawFolders {
            guard let id = fld["id"] as? String, let name = fld["name"] as? String else { continue }
            let color = (fld["color"] as? String) ?? "#818cf8"
            let starred = (fld["starred"] as? Bool) ?? false
            if starred {
                folders.append(VaultQuickFolder(id: id, name: name, color: color, starred: true))
            }
        }

        let apps = items.filter { $0.isApp }.sorted { ($0.starred ? 1 : 0) > ($1.starred ? 1 : 0) }
        let sFiles = items.filter { !$0.isApp && $0.starred }
        let recents = items.filter { !$0.isApp }.sorted { $0.updatedAt > $1.updatedAt }

        DispatchQueue.main.async {
            self.isVaultOnline = online
            self.activeCount = items.count
            self.totalSizeText = SystemMonitor.formatBytes(totalBytes)
            self.starredApps = Array(apps.prefix(8))
            self.starredFiles = Array(sFiles.prefix(24))
            self.recentFiles = Array(recents.prefix(8))
            self.starredFolders = Array(folders.prefix(6))
        }
    }

    private func loadOfflineStore() {
        for dir in candidateStoreDirs {
            let idxPath = "\(dir)/index.json"
            if let data = try? Data(contentsOf: URL(fileURLWithPath: idxPath)),
               let rawArr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                let active = rawArr.filter { ($0["trashed"] as? Bool) != true }
                var folders: [[String: Any]] = []
                if let fData = try? Data(contentsOf: URL(fileURLWithPath: "\(dir)/folders.json")),
                   let fArr = try? JSONSerialization.jsonObject(with: fData) as? [[String: Any]] {
                    folders = fArr
                }
                parseLibraryJSON(["files": active, "folders": folders], online: false)
                return
            }
        }
        DispatchQueue.main.async {
            self.isVaultOnline = false
        }
    }

    func openVaultApp() {
        // 直接在同一个 Vault Bar.app 内部呼出完整 3D Vault 文件库主窗口（无需安装第二个软件）
        VaultWindowController.shared.openVaultWindow()
    }

    func resolvedLocalURL(for item: VaultQuickItem) -> URL? {
        let fm = FileManager.default
        if let lp = item.localPath, fm.fileExists(atPath: lp) {
            return URL(fileURLWithPath: lp)
        }
        for dir in candidateStoreDirs {
            let direct = "\(dir)/files/\(item.id)/\(item.name)"
            if fm.fileExists(atPath: direct) {
                return URL(fileURLWithPath: direct)
            }
            let itemDir = "\(dir)/files/\(item.id)"
            if let entries = try? fm.contentsOfDirectory(atPath: itemDir) {
                if let match = entries.first(where: { !$0.hasPrefix(".") }) {
                    return URL(fileURLWithPath: "\(itemDir)/\(match)")
                }
            }
        }
        return nil
    }

    /// 独立弹出 Vault 单文件预览/编辑页（不打开 3D Vault 主界面）
    func previewItemStandalone(_ item: VaultQuickItem) {
        if item.isApp {
            openItem(item)
            return
        }
        VaultWindowController.shared.openStandalonePreview(itemId: item.id, title: item.name)
    }

    func openItem(_ item: VaultQuickItem) {
        if item.isApp, let ap = item.appPath, FileManager.default.fileExists(atPath: ap) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: ap), configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if let localURL = resolvedLocalURL(for: item) {
            NSWorkspace.shared.open(localURL)
            return
        }
        if isVaultOnline, let url = URL(string: "\(baseURL)/api/open?id=\(item.id)") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req).resume()
            return
        }
        openVaultApp()
    }

    func revealItemInFinder(_ item: VaultQuickItem) {
        if let localURL = resolvedLocalURL(for: item) {
            NSWorkspace.shared.activateFileViewerSelecting([localURL])
            return
        }
        if isVaultOnline, let url = URL(string: "\(baseURL)/api/reveal?id=\(item.id)") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req).resume()
            return
        }
        openVaultApp()
    }

    func cleanVaultThumbs(completion: @escaping (String) -> Void) {
        if isVaultOnline, let url = URL(string: "\(baseURL)/api/clean-thumbs") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req) { _, resp, _ in
                let ok = (resp as? HTTPURLResponse)?.statusCode == 200
                DispatchQueue.main.async {
                    completion(ok ? "已清理 Vault 缩略图缓存" : "清理缓存失败")
                }
            }.resume()
            return
        }
        DispatchQueue.global(qos: .utility).async {
            var cleaned = 0
            for dir in self.candidateStoreDirs {
                let tDir = URL(fileURLWithPath: "\(dir)/.thumbs")
                if let items = try? FileManager.default.contentsOfDirectory(at: tDir, includingPropertiesForKeys: nil) {
                    for it in items {
                        if (try? FileManager.default.removeItem(at: it)) != nil { cleaned += 1 }
                    }
                }
            }
            DispatchQueue.main.async {
                completion(cleaned > 0 ? "已清理 \(cleaned) 项 Vault 缓存" : "Vault 缓存已清空")
            }
        }
    }

    func importAppToVault(appPath: String, completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let wasWindowOpen = VaultWindowController.shared.isWindowOpen
            let bootSem = DispatchSemaphore(value: 0)
            VaultWindowController.shared.ensureServerRunning { _ in bootSem.signal() }
            _ = bootSem.wait(timeout: .now() + 8)

            guard let url = URL(string: "\(self.baseURL)/api/import-apps"),
                  let payload = try? JSONSerialization.data(withJSONObject: ["appPaths": [appPath]]) else {
                if !wasWindowOpen { VaultWindowController.shared.shutdownOwnedServerIfWindowClosed() }
                DispatchQueue.main.async { completion("添加到 Vault 失败") }
                return
            }
            var req = URLRequest(url: url, timeoutInterval: 10)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = payload
            URLSession.shared.dataTask(with: req) { _, resp, err in
                let ok = (err == nil && (resp as? HTTPURLResponse)?.statusCode == 200)
                if !wasWindowOpen { VaultWindowController.shared.shutdownOwnedServerIfWindowClosed() }
                DispatchQueue.main.async {
                    if ok { self.refresh() }
                    completion(ok ? "已添加到 Vault「应用程序」" : "添加失败，请先打开 Vault")
                }
            }.resume()
        }
    }

    // MARK: - 拖放文件 / 文件夹 / 应用程序一键导入 Vault 文件库（未开主窗口时不残留后台 :7788 进程）
    func importFiles(_ urls: [URL], completion: @escaping (String) -> Void) {
        let validFiles = urls
            .filter { $0.isFileURL }
            .map { $0.standardizedFileURL }
        guard !validFiles.isEmpty else {
            DispatchQueue.main.async { completion("未识别到有效的本地文件路径") }
            return
        }

        DispatchQueue.global(qos: .userInitiated).async {
            let wasWindowOpen = VaultWindowController.shared.isWindowOpen
            var needsServer = wasWindowOpen
            if !needsServer {
                // 仅当包含 .app 或文件夹时才临时拉起 :7788 服务，并在导入完毕后立刻关闭；普通单文件直接走零常驻离线入库脚本
                for rawURL in validFiles {
                    var isDir: ObjCBool = false
                    if rawURL.pathExtension.lowercased() == "app" ||
                       (FileManager.default.fileExists(atPath: rawURL.path, isDirectory: &isDir) && isDir.boolValue) {
                        needsServer = true
                        break
                    }
                }
            }
            if needsServer {
                let bootSem = DispatchSemaphore(value: 0)
                VaultWindowController.shared.ensureServerRunning { _ in bootSem.signal() }
                _ = bootSem.wait(timeout: .now() + 8)
            }

            var imported = 0
            var duplicated = 0
            var failed = 0

            for rawURL in validFiles {
                let path = rawURL.path
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: path, isDirectory: &isDir) else {
                    failed += 1
                    continue
                }

                // 1. .app 应用程序包：直接走 /api/import-apps
                if rawURL.pathExtension.lowercased() == "app" {
                    if self.importAppSync(appPath: path) {
                        imported += 1
                    } else {
                        failed += 1
                    }
                    continue
                }

                // 2. 普通文件夹：递归保留完整子目录层级上传
                if isDir.boolValue {
                    let rootFolderName = rawURL.lastPathComponent
                    var dirCount = 0
                    if let enumerator = FileManager.default.enumerator(
                        at: rawURL,
                        includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
                        options: [.skipsHiddenFiles, .skipsPackageDescendants]
                    ) {
                        for case let childURL as URL in enumerator {
                            var childIsDir: ObjCBool = false
                            guard FileManager.default.fileExists(atPath: childURL.path, isDirectory: &childIsDir) else { continue }
                            if childURL.pathExtension.lowercased() == "app" {
                                if self.importAppSync(appPath: childURL.path) { imported += 1; dirCount += 1 }
                                enumerator.skipDescendants()
                                continue
                            }
                            if childIsDir.boolValue { continue }
                            let relParent = childURL.deletingLastPathComponent().path
                                .replacingOccurrences(of: rawURL.path, with: "")
                                .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                            let folderPath = relParent.isEmpty ? rootFolderName : "\(rootFolderName)/\(relParent)"
                            let status = self.uploadFileHTTP(childURL, folderPath: folderPath)
                            switch status {
                            case .imported: imported += 1; dirCount += 1
                            case .duplicate: duplicated += 1; dirCount += 1
                            case .failed:
                                switch self.importFileOffline(childURL) {
                                case .imported: imported += 1; dirCount += 1
                                case .duplicate: duplicated += 1; dirCount += 1
                                case .failed: failed += 1
                                }
                            }
                        }
                    }
                    if dirCount == 0 && failed == 0 {
                        failed += 1
                    }
                    continue
                }

                // 3. 普通单文件：未打开 Vault 主窗时直接纯 Swift 离线原子写入（零 Node 子进程，用完即退 0 内存），打开主窗时走在线 HTTP
                if !needsServer {
                    switch self.importFileOffline(rawURL) {
                    case .imported: imported += 1
                    case .duplicate: duplicated += 1
                    case .failed: failed += 1
                    }
                    continue
                }

                let status = self.uploadFileHTTP(rawURL, folderPath: nil)
                switch status {
                case .imported:
                    imported += 1
                case .duplicate:
                    duplicated += 1
                case .failed:
                    switch self.importFileOffline(rawURL) {
                    case .imported: imported += 1
                    case .duplicate: duplicated += 1
                    case .failed: failed += 1
                    }
                }
            }

            if needsServer && !wasWindowOpen {
                VaultWindowController.shared.shutdownOwnedServerIfWindowClosed()
            }

            DispatchQueue.main.async {
                self.refresh()
                if imported > 0 && duplicated == 0 && failed == 0 {
                    completion("已存入 Vault 文件库（\(imported) 项）")
                } else if imported > 0 && duplicated > 0 {
                    completion("已存入 \(imported) 项，\(duplicated) 项已存在跳过")
                } else if imported == 0 && duplicated > 0 {
                    completion("文件已在 Vault 中（跳过 \(duplicated) 项重复）")
                } else if imported > 0 {
                    completion("已存入 \(imported) 项，\(failed) 项失败")
                } else {
                    completion("导入失败，请确认文件可读并重试")
                }
            }
        }
    }

    private enum UploadOutcome {
        case imported
        case duplicate
        case failed
    }

    private func importAppSync(appPath: String) -> Bool {
        guard let url = URL(string: "\(baseURL)/api/import-apps"),
              let payload = try? JSONSerialization.data(withJSONObject: ["appPaths": [appPath]]) else { return false }
        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = payload

        let sem = DispatchSemaphore(value: 0)
        var ok = false
        URLSession.shared.dataTask(with: req) { _, resp, err in
            if err == nil, let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                ok = true
            }
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + 15)
        return ok
    }

    private func uploadFileHTTP(_ fileURL: URL, folderPath: String?) -> UploadOutcome {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else {
            return .failed
        }
        guard let url = URL(string: "\(baseURL)/api/import"),
              let data = try? Data(contentsOf: fileURL) else { return .failed }

        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = "POST"
        let encodedName = fileURL.lastPathComponent.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fileURL.lastPathComponent
        req.setValue(encodedName, forHTTPHeaderField: "X-File-Name")
        if let fp = folderPath, !fp.isEmpty {
            let encodedFolder = fp.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? fp
            req.setValue(encodedFolder, forHTTPHeaderField: "X-Folder-Path")
        }
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.httpBody = data

        let sem = DispatchSemaphore(value: 0)
        var outcome: UploadOutcome = .failed
        URLSession.shared.dataTask(with: req) { respData, resp, err in
            if err == nil, let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) {
                if let d = respData,
                   let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                   (obj["skipped"] as? Bool) == true || (obj["duplicate"] as? Bool) == true {
                    outcome = .duplicate
                } else {
                    outcome = .imported
                }
            }
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + 30)
        return outcome
    }

    private static let editableExts: Set<String> = [
        "txt", "md", "markdown", "csv", "tsv", "json", "jsonc",
        "js", "jsx", "mjs", "cjs", "ts", "tsx", "py", "sql",
        "html", "htm", "css", "scss", "sass", "less", "xml", "svg",
        "yaml", "yml", "toml", "ini", "conf", "cfg", "env",
        "sh", "bash", "zsh", "fish", "java", "c", "cpp", "h", "hpp",
        "go", "rs", "rb", "php", "swift", "kt", "vue", "svelte",
        "log", "rst", "properties", "graphql", "proto", "dockerfile", "makefile"
    ]

    private static let smartTagRules: [(tag: String, regex: NSRegularExpression)] = {
        let defs: [(String, String)] = [
            ("部署", #"部署|deploy|release|上线|发布"#),
            ("运维", #"运维|ops|devops|监控|告警|nginx|docker|k8s|server|服务器|日志"#),
            ("凭据", #"凭据|密码|secret|token|key|cert|证书|账号|credential|\.env"#),
            ("测试计划", #"测试计划|复测计划|验收计划|排期计划|测试方案|test[\s_-]*plan"#),
            ("测试点", #"测试点|测试大纲|测试清单|验收清单|检查点|复测清单|待测项|test[\s_-]*point|checklist"#),
            ("测试用例", #"测试用例|复测用例|用例集|用例表|待复测项|test[\s_-]*case"#),
            ("测试报告", #"测试报告|验收报告|复测报告|回归报告|巡检报告|验证报告|评估报告|测试总结|质量报告|压测报告|缺陷报告|test[\s_-]*report"#),
            ("测试", #"测试|test|qa|压测|用例|bug|回归|验收"#),
            ("备份", #"备份|backup|bak|归档|archive|快照|snapshot"#),
            ("合同", #"合同|协议|contract|agreement|签署|法务"#),
            ("发票", #"发票|invoice|报销|收据|receipt|账单|bill"#),
            ("会议", #"会议|纪要|meeting|minutes|周会|例会|复盘"#),
            ("预算", #"预算|budget|报价|quote|费用|成本|财务|finance"#),
            ("需求", #"需求|prd|spec|规格|功能清单|requirement"#),
            ("设计", #"设计|design|ui|ux|原型|figma|视觉|规范|logo"#),
            ("方案", #"方案|提案|proposal|架构|arch|规划|plan|路线图|roadmap"#),
            ("报告", #"报告|report|周报|月报|年报|总结|summary|分析|analysis"#),
            ("简历", #"简历|resume|cv|面试|interview|候选人|招聘"#),
            ("培训", #"培训|教程|guide|manual|手册|指南|onboarding|入职|教学"#),
            ("数据", #"数据|data|统计|报表|指标|dataset|export|导出"#),
            ("接口", #"接口|api|swagger|openapi|sdk|webhook"#),
            ("脚本", #"脚本|script|工具|tool|cli|自动化|auto"#),
            ("配置", #"配置|config|settings|setup|偏好"#),
            ("客户", #"客户|client|customer|crm|销售|sales|商务"#),
            ("项目", #"项目|project|里程碑|milestone|排期|schedule"#),
            ("素材", #"素材|asset|资源|banner|封面|图标|icon|海报"#),
            ("产品", #"产品|product|版本|changelog|迭代|sprint"#),
            ("安全", #"安全|security|审计|audit|漏洞|权限|风控"#),
            ("模板", #"模板|template|范本|样例|sample|demo"#),
            ("笔记", #"笔记|note|备忘|memo|想法|idea|草稿|draft"#),
            ("清单", #"清单|list|checklist|目录|索引|盘点|台账"#),
            ("科研", #"论文|paper|文献|研究|research|实验|专利"#)
        ]
        return defs.compactMap { tag, pat in
            guard let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { return nil }
            return (tag, re)
        }
    }()

    private static let compactDateTagRegex = try? NSRegularExpression(pattern: #"(?:^|[_\-\s])(20\d{2})(0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])?(?=[_\-\s.]|$)"#)
    private static let sepDateTagRegex = try? NSRegularExpression(pattern: #"(?:^|[_\-\s])(20\d{2})[-_.](0[1-9]|1[0-2])(?:[-_.](?:0[1-9]|[12]\d|3[01]))?(?=[_\-\s.]|$)"#)
    private static let offlineImportLock = NSLock()

    private static func inferSmartTags(filename: String) -> [String] {
        var tags: [String] = []
        var seen = Set<String>()
        let ns = filename as NSString
        let range = NSRange(location: 0, length: ns.length)
        for rule in smartTagRules {
            if rule.regex.firstMatch(in: filename, range: range) != nil, seen.insert(rule.tag).inserted {
                tags.append(rule.tag)
            }
        }
        if let re = compactDateTagRegex, let m = re.firstMatch(in: filename, range: range) {
            let y = ns.substring(with: m.range(at: 1))
            let mon = Int(ns.substring(with: m.range(at: 2))) ?? 1
            let t = "\(y)年\(mon)月"
            if seen.insert(t).inserted { tags.append(t) }
        } else if let re = sepDateTagRegex, let m = re.firstMatch(in: filename, range: range) {
            let y = ns.substring(with: m.range(at: 1))
            let mon = Int(ns.substring(with: m.range(at: 2))) ?? 1
            let t = "\(y)年\(mon)月"
            if seen.insert(t).inserted { tags.append(t) }
        }
        return tags
    }

    private static func sha256Hex(of fileURL: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: fileURL) else { return nil }
        defer { try? fh.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = (try? fh.read(upToCount: 64 * 1024)) ?? Data()
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private static func randomHexID() -> String {
        var bytes = [UInt8](repeating: 0, count: 8)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    private func resolveActiveStoreDir() -> URL {
        let fm = FileManager.default
        for dir in candidateStoreDirs {
            if fm.fileExists(atPath: "\(dir)/index.json") || fm.fileExists(atPath: dir) {
                return URL(fileURLWithPath: dir, isDirectory: true)
            }
        }
        return URL(fileURLWithPath: candidateStoreDirs[0], isDirectory: true)
    }

    /// 纯原生 Swift 离线原子入库（零 Node 子进程，100% 兼容 vault-store/index.json 格式、判重、智能标签与文本版本备份）
    private func importFileOffline(_ fileURL: URL) -> UploadOutcome {
        Self.offlineImportLock.lock()
        defer { Self.offlineImportLock.unlock() }

        let fm = FileManager.default
        guard let attrs = try? fm.attributesOfItem(atPath: fileURL.path),
              let sizeNum = attrs[.size] as? NSNumber else {
            return .failed
        }
        let fileSize = sizeNum.int64Value
        let maxUploadBytes: Int64 = 2 * 1024 * 1024 * 1024
        guard fileSize <= maxUploadBytes else { return .failed }

        let cleanName = fileURL.lastPathComponent
            .unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7F }
            .map(String.init).joined()
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanName.isEmpty else { return .failed }

        let storeDir = resolveActiveStoreDir()
        let filesDir = storeDir.appendingPathComponent("files", isDirectory: true)
        let indexURL = storeDir.appendingPathComponent("index.json")
        do {
            try fm.createDirectory(at: filesDir, withIntermediateDirectories: true)
        } catch {
            return .failed
        }

        var items: [[String: Any]] = []
        if let data = try? Data(contentsOf: indexURL),
           let parsed = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            items = parsed
        }

        // 按「文件名 + 大小」判重
        let isDup = items.contains { it in
            let trashed = (it["trashed"] as? Bool) ?? false
            let n = (it["name"] as? String) ?? ""
            let s = (it["size"] as? NSNumber)?.int64Value ?? -1
            return !trashed && n == cleanName && s == fileSize
        }
        if isDup { return .duplicate }

        let id = Self.randomHexID()
        let itemDir = filesDir.appendingPathComponent(id, isDirectory: true)
        let destURL = itemDir.appendingPathComponent(cleanName)
        do {
            try fm.createDirectory(at: itemDir, withIntermediateDirectories: true)
            try fm.copyItem(at: fileURL, to: destURL)
        } catch {
            try? fm.removeItem(at: itemDir)
            return .failed
        }

        let lowerBase = cleanName.lowercased()
        let ext: String
        if lowerBase == "dockerfile" || lowerBase == "makefile" {
            ext = lowerBase
        } else {
            ext = fileURL.pathExtension.lowercased()
        }
        let digest = Self.sha256Hex(of: destURL) ?? ""
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000.0)
        let tags = Self.inferSmartTags(filename: cleanName)

        // 可编辑文本 ≤4MB 自动留存 v0001 初始版本
        if Self.editableExts.contains(ext) && fileSize <= 4 * 1024 * 1024 {
            let vDir = itemDir.appendingPathComponent(".versions", isDirectory: true)
            try? fm.createDirectory(at: vDir, withIntermediateDirectories: true)
            try? fm.copyItem(at: destURL, to: vDir.appendingPathComponent("v0001"))
        }

        let entry: [String: Any] = [
            "id": id,
            "name": cleanName,
            "ext": ext,
            "size": fileSize,
            "hash": digest,
            "createdAt": nowMs,
            "updatedAt": nowMs,
            "starred": false,
            "trashed": false,
            "trashedAt": NSNull(),
            "from": "upload",
            "srcPath": "",
            "note": "",
            "tags": tags,
            "suiteKey": "",
            "links": [],
            "versions": 1,
            "history": [["v": 1, "size": fileSize, "hash": digest, "at": nowMs]],
            "syncedAt": NSNull(),
            "syncedTo": ""
        ]
        items.insert(entry, at: 0)

        guard let outData = try? JSONSerialization.data(withJSONObject: items, options: [.prettyPrinted, .sortedKeys]) else {
            return .failed
        }
        let tmpURL = storeDir.appendingPathComponent("index.json.tmp.\(ProcessInfo.processInfo.processIdentifier).\(nowMs)")
        do {
            try outData.write(to: tmpURL, options: .atomic)
            if fm.fileExists(atPath: indexURL.path) {
                _ = try fm.replaceItemAt(indexURL, withItemAt: tmpURL)
            } else {
                try fm.moveItem(at: tmpURL, to: indexURL)
            }
            return .imported
        } catch {
            try? fm.removeItem(at: tmpURL)
            return .failed
        }
    }
}
