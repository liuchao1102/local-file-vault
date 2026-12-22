import Foundation
import AppKit
import CryptoKit

struct AppUpdateInfo: Equatable {
    let version: String        // e.g. "2.1.0"
    let tagName: String        // e.g. "v2.1.0"
    let assetId: Int
    let assetName: String
    let downloadURL: String
    let sizeBytes: Int64
    let expectedSHA256: String?
    let releaseNotes: String
    let publishedAt: String
}

/// 一键热更新管理器：
/// - 启动后静默检测 GitHub Releases 最新版本（也支持手动「检查更新」）
/// - 支持实时进度条下载 DMG、静默挂载校验、原子替换当前 .app 并自动重启到新版本
final class AppUpdaterManager: NSObject, ObservableObject, URLSessionDownloadDelegate {
    @Published var currentVersion: String
    @Published var isChecking: Bool = false
    @Published var isDownloading: Bool = false
    @Published var isInstalling: Bool = false
    @Published var downloadProgress: Double = 0
    @Published var statusText: String = ""
    @Published var availableUpdate: AppUpdateInfo? = nil

    var onToast: ((String) -> Void)?

    private let repoAPIURL = "https://api.github.com/repos/liuchao1102/local-file-vault/releases/latest"
    private var downloadTask: URLSessionDownloadTask?
    private lazy var dlSession: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 600
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    override init() {
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "2.1.0"
        self.currentVersion = ver
        super.init()
    }

    func checkForUpdates(silent: Bool = false) {
        if isChecking || isDownloading || isInstalling { return }
        DispatchQueue.main.async {
            self.isChecking = true
            if !silent { self.statusText = "正在检查 GitHub 最新版本…" }
        }

        guard let url = URL(string: repoAPIURL) else {
            DispatchQueue.main.async { self.isChecking = false }
            return
        }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
        req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        req.setValue("VaultBar/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            DispatchQueue.main.async { self.isChecking = false }

            guard err == nil,
                  let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tagName = obj["tag_name"] as? String,
                  let assets = obj["assets"] as? [[String: Any]] else {
                if !silent {
                    DispatchQueue.main.async {
                        self.statusText = ""
                        self.onToast?("检查更新失败，请检查网络连接")
                    }
                }
                return
            }

            // 查找 macOS DMG 安装包（兼容 VaultBar-x.y.z-macOS.dmg 与 vault-bar-*.dmg）
            guard let dmgAsset = assets.first(where: {
                let name = ($0["name"] as? String ?? "").lowercased()
                return name.hasSuffix(".dmg") && (name.contains("vaultbar") || name.contains("vault-bar"))
            }),
                  let dlURL = dmgAsset["browser_download_url"] as? String,
                  let assetName = dmgAsset["name"] as? String else {
                if !silent {
                    DispatchQueue.main.async { self.onToast?("当前已是最新版本 v\(self.currentVersion)") }
                }
                return
            }

            let remoteVer = tagName.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            let assetId = (dmgAsset["id"] as? Int) ?? 0
            let sizeBytes = (dmgAsset["size"] as? NSNumber)?.int64Value ?? 0
            let notes = (obj["body"] as? String) ?? ""
            let publishedAt = (obj["published_at"] as? String) ?? ""
            let expectedSHA256 = Self.extractSHA256(from: notes)

            // 严格按语义化版本号判断：只有远程版本高于本机当前版本时才提示更新，避免同版本号误报
            let isNewerVersion = Self.compareVersions(remoteVer, isGreaterThan: self.currentVersion)

            if isNewerVersion {
                let info = AppUpdateInfo(
                    version: remoteVer,
                    tagName: tagName,
                    assetId: assetId,
                    assetName: assetName,
                    downloadURL: dlURL,
                    sizeBytes: sizeBytes,
                    expectedSHA256: expectedSHA256,
                    releaseNotes: notes,
                    publishedAt: publishedAt
                )
                DispatchQueue.main.async {
                    self.availableUpdate = info
                    self.statusText = "发现新版本 v\(remoteVer)"
                    if !silent {
                        self.onToast?("发现新版本 v\(remoteVer)，点击「立即更新」即可升级")
                    }
                }
            } else {
                DispatchQueue.main.async {
                    self.availableUpdate = nil
                    self.statusText = ""
                    if !silent {
                        self.onToast?("当前已是最新版本 (v\(self.currentVersion))")
                    }
                }
            }
        }.resume()
    }

    func downloadAndInstallUpdate() {
        guard let info = availableUpdate, !isDownloading, !isInstalling,
              let url = URL(string: info.downloadURL) else {
            return
        }
        DispatchQueue.main.async {
            self.isDownloading = true
            self.downloadProgress = 0
            self.statusText = "正在下载 v\(info.version) 安装包…"
        }
        let task = dlSession.downloadTask(with: url)
        self.downloadTask = task
        task.resume()
    }

    func cancelDownload() {
        downloadTask?.cancel()
        downloadTask = nil
        DispatchQueue.main.async {
            self.isDownloading = false
            self.downloadProgress = 0
            self.statusText = ""
            self.onToast?("已取消更新下载")
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        let total = totalBytesExpectedToWrite > 0 ? totalBytesExpectedToWrite : (availableUpdate?.sizeBytes ?? 0)
        guard total > 0 else { return }
        let ratio = min(1.0, max(0.0, Double(totalBytesWritten) / Double(total)))
        DispatchQueue.main.async {
            self.downloadProgress = ratio
            self.statusText = String(format: "正在下载更新 %.0f%%", ratio * 100)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let err = error else { return }
        if (err as NSError).code == NSURLErrorCancelled { return }
        DispatchQueue.main.async {
            self.isDownloading = false
            self.downloadProgress = 0
            self.statusText = ""
            self.onToast?("下载更新失败：\(err.localizedDescription)")
        }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        let dmgDest = URL(fileURLWithPath: "/tmp/vaultbar_update_\(Int(Date().timeIntervalSince1970)).dmg")
        do {
            try? FileManager.default.removeItem(at: dmgDest)
            try FileManager.default.moveItem(at: location, to: dmgDest)
        } catch {
            DispatchQueue.main.async {
                self.isDownloading = false
                self.statusText = ""
                self.onToast?("保存安装包失败")
            }
            return
        }

        let targetAssetId = availableUpdate?.assetId ?? 0
        let expectedSHA = availableUpdate?.expectedSHA256
        DispatchQueue.main.async {
            self.isDownloading = false
            self.isInstalling = true
            self.statusText = "正在校验并安装更新，即将自动重启…"
        }

        DispatchQueue.global(qos: .userInitiated).async {
            if let exp = expectedSHA, !exp.isEmpty {
                let actual = Self.computeSHA256(of: dmgDest)
                if actual?.lowercased() != exp.lowercased() {
                    try? FileManager.default.removeItem(at: dmgDest)
                    DispatchQueue.main.async {
                        self.isInstalling = false
                        self.statusText = ""
                        self.onToast?("更新包 SHA-256 校验未通过，已中止安装")
                    }
                    return
                }
            }
            self.applyDMGUpdate(dmgURL: dmgDest, assetId: targetAssetId)
        }
    }

    private static let sha256Regex = try? NSRegularExpression(pattern: #"(?i)sha-?256[:\s`"]+([0-9a-f]{64})"#)

    private static func extractSHA256(from text: String) -> String? {
        guard let re = sha256Regex else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { return nil }
        return ns.substring(with: m.range(at: 1)).lowercased()
    }

    private static func computeSHA256(of url: URL) -> String? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        var hasher = SHA256()
        while autoreleasepool(invoking: {
            let chunk = fh.readData(ofLength: 65536)
            if chunk.isEmpty { return false }
            hasher.update(data: chunk)
            return true
        }) {}
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func applyDMGUpdate(dmgURL: URL, assetId: Int) {
        let mountDir = "/tmp/vaultbar_upd_mnt_\(Int(Date().timeIntervalSince1970))"
        try? FileManager.default.createDirectory(atPath: mountDir, withIntermediateDirectories: true)

        let attachOut = ShellRunner.run("/usr/bin/hdiutil", args: ["attach", "-nobrowse", "-readonly", "-mountpoint", mountDir, dmgURL.path], timeout: 30)
        let srcAppPath = "\(mountDir)/Vault Bar.app"
        guard FileManager.default.fileExists(atPath: srcAppPath) else {
            _ = ShellRunner.run("/usr/bin/hdiutil", args: ["detach", mountDir, "-force"], timeout: 10)
            try? FileManager.default.removeItem(at: dmgURL)
            DispatchQueue.main.async {
                self.isInstalling = false
                self.statusText = ""
                self.onToast?("挂载更新包失败：\(attachOut.prefix(40))")
            }
            return
        }

        // 记录本次更新的 assetId
        if assetId > 0 {
            UserDefaults.standard.set(assetId, forKey: "VaultBarLastAssetId")
        }

        // 确定安装目标（优先覆盖当前正在运行的 .app 路径，否则覆盖 /Applications/Vault Bar.app）
        let currentBundlePath = Bundle.main.bundlePath
        let destAppPath = currentBundlePath.hasSuffix(".app") ? currentBundlePath : "/Applications/Vault Bar.app"
        let pid = ProcessInfo.processInfo.processIdentifier

        let scriptPath = "/tmp/vaultbar_apply_update.sh"
        let script = """
        #!/bin/bash
        set -e
        PID=\(pid)
        SRC="\(srcAppPath)"
        DEST="\(destAppPath)"
        MNT="\(mountDir)"
        DMG="\(dmgURL.path)"

        # 等待旧进程优雅退出
        for i in $(seq 1 30); do
          if ! kill -0 "$PID" 2>/dev/null; then break; fi
          sleep 0.2
        done

        # 使用 ditto 保留签名与权限原子替换
        TMP_DEST="${DEST}.new"
        rm -rf "$TMP_DEST"
        ditto "$SRC" "$TMP_DEST"
        rm -rf "$DEST"
        mv "$TMP_DEST" "$DEST"
        xattr -dr com.apple.quarantine "$DEST" 2>/dev/null || true

        hdiutil detach "$MNT" -force >/dev/null 2>&1 || true
        rm -rf "$MNT" "$DMG"
        open "$DEST"
        rm -f "$0"
        """
        do {
            try script.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)

            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/bin/bash")
            proc.arguments = [scriptPath]
            try proc.run()

            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                NSApp.terminate(nil)
            }
        } catch {
            _ = ShellRunner.run("/usr/bin/hdiutil", args: ["detach", mountDir, "-force"], timeout: 10)
            try? FileManager.default.removeItem(at: dmgURL)
            DispatchQueue.main.async {
                self.isInstalling = false
                self.statusText = ""
                self.onToast?("启动更新替换脚本失败")
            }
        }
    }

    static func compareVersions(_ a: String, isGreaterThan b: String) -> Bool {
        let pa = a.split(separator: ".").map { Int($0) ?? 0 }
        let pb = b.split(separator: ".").map { Int($0) ?? 0 }
        let n = max(pa.count, pb.count)
        for i in 0..<n {
            let va = i < pa.count ? pa[i] : 0
            let vb = i < pb.count ? pb[i] : 0
            if va != vb { return va > vb }
        }
        return false
    }
}
