import Foundation
import AppKit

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
        return [
            "\(home)/.gemini/antigravity/scratch/local-file-vault/vault-store",
            "\(home)/Library/Application Support/Vault 文件库/vault-store"
        ]
    }

    private var candidateImportScripts: [String] {
        var list: [String] = []
        if let res = Bundle.main.resourcePath {
            list.append("\(res)/server/vault-import.js")
        }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        list.append("\(home)/.gemini/antigravity/scratch/local-file-vault/vault-import.js")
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
            self.starredFiles = Array(sFiles.prefix(8))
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

    func openItem(_ item: VaultQuickItem) {
        if item.isApp, let ap = item.appPath, FileManager.default.fileExists(atPath: ap) {
            NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: ap), configuration: NSWorkspace.OpenConfiguration())
            return
        }
        if isVaultOnline, let url = URL(string: "\(baseURL)/api/open?id=\(item.id)") {
            var req = URLRequest(url: url)
            req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req).resume()
            return
        }
        if let lp = item.localPath, FileManager.default.fileExists(atPath: lp) {
            NSWorkspace.shared.open(URL(fileURLWithPath: lp))
        } else {
            openVaultApp()
        }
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
            let bootSem = DispatchSemaphore(value: 0)
            VaultWindowController.shared.ensureServerRunning { _ in bootSem.signal() }
            _ = bootSem.wait(timeout: .now() + 8)

            guard let url = URL(string: "\(self.baseURL)/api/import-apps"),
                  let payload = try? JSONSerialization.data(withJSONObject: ["paths": [appPath]]) else {
                DispatchQueue.main.async { completion("添加到 Vault 失败") }
                return
            }
            var req = URLRequest(url: url, timeoutInterval: 10)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = payload
            URLSession.shared.dataTask(with: req) { _, resp, err in
                let ok = (err == nil && (resp as? HTTPURLResponse)?.statusCode == 200)
                DispatchQueue.main.async {
                    if ok { self.refresh() }
                    completion(ok ? "已添加到 Vault「应用程序」" : "添加失败，请先打开 Vault")
                }
            }.resume()
        }
    }

    // MARK: - 拖放文件到顶部菜单栏图标一键导入 Vault 文件库
    func importFiles(_ urls: [URL], completion: @escaping (String) -> Void) {
        let validFiles = urls.filter { $0.isFileURL }
        guard !validFiles.isEmpty else { return }

        DispatchQueue.global(qos: .userInitiated).async {
            let bootSem = DispatchSemaphore(value: 0)
            VaultWindowController.shared.ensureServerRunning { _ in bootSem.signal() }
            _ = bootSem.wait(timeout: .now() + 8)

            var imported = 0
            var failed = 0
            for fileURL in validFiles {
                if self.uploadFileHTTP(fileURL) {
                    imported += 1
                } else if self.importFileOffline(fileURL) {
                    imported += 1
                } else {
                    failed += 1
                }
            }
            DispatchQueue.main.async {
                self.refresh()
                if imported > 0 && failed == 0 {
                    completion("已存入 Vault 文件库（\(imported) 项）")
                } else if imported > 0 {
                    completion("已存入 \(imported) 项，\(failed) 项跳过")
                } else {
                    completion("导入失败，请先打开 Vault 文件库")
                }
            }
        }
    }

    private func uploadFileHTTP(_ fileURL: URL) -> Bool {
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: fileURL.path, isDirectory: &isDir), !isDir.boolValue else {
            return false
        }
        guard let url = URL(string: "\(baseURL)/api/import"),
              let data = try? Data(contentsOf: fileURL) else { return false }

        var req = URLRequest(url: url, timeoutInterval: 15)
        req.httpMethod = "POST"
        let encodedName = fileURL.lastPathComponent.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? fileURL.lastPathComponent
        req.setValue(encodedName, forHTTPHeaderField: "X-File-Name")
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")
        req.httpBody = data

        let sem = DispatchSemaphore(value: 0)
        var ok = false
        URLSession.shared.dataTask(with: req) { _, resp, err in
            if err == nil, let http = resp as? HTTPURLResponse, http.statusCode == 200 {
                ok = true
            }
            sem.signal()
        }.resume()
        _ = sem.wait(timeout: .now() + 15)
        return ok
    }

    private func importFileOffline(_ fileURL: URL) -> Bool {
        for script in candidateImportScripts where FileManager.default.fileExists(atPath: script) {
            var nodeCandidates: [String] = []
            if let res = Bundle.main.resourcePath {
                nodeCandidates.append("\(res)/runtime/node")
            }
            nodeCandidates.append(contentsOf: [
                "/opt/homebrew/bin/node",
                "/usr/local/bin/node"
            ])
            if let node = nodeCandidates.first(where: { FileManager.default.isExecutableFile(atPath: $0) }) {
                let out = ShellRunner.run(node, args: [script, fileURL.path], timeout: 15)
                if !out.isEmpty { return true }
            }
        }
        return false
    }
}
