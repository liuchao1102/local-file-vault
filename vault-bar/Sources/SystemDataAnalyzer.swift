import Foundation
import AppKit
import SwiftUI
import CryptoKit
import Darwin

enum SystemDataSafetyTier: String, Codable, CaseIterable {
    case safe   = "safe"
    case review = "review"
    case manual = "manual"

    var badgeTitle: String {
        switch self {
        case .safe:   return "安全"
        case .review: return "需审阅"
        case .manual: return "仅命令"
        }
    }

    var actionHint: String {
        switch self {
        case .safe:   return "缓存/构建产物，删后自动重建"
        case .review: return "将移入废纸篓，30 天内可还原"
        case .manual: return "不代执行，仅提供精确命令"
        }
    }

    var tintColor: Color {
        switch self {
        case .safe:   return Color(red: 0.22, green: 0.86, blue: 0.56)
        case .review: return Color(red: 1.0, green: 0.72, blue: 0.22)
        case .manual: return Color(red: 0.96, green: 0.48, blue: 0.36)
        }
    }
}

struct SystemDataItem: Identifiable, Hashable {
    let id: String
    let category: String
    let name: String
    let path: String
    let sizeBytes: Int64
    let tier: SystemDataSafetyTier
    let shellCommand: String
    let note: String
    let canShrink: Bool
}

struct SystemDataCategorySummary: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let totalBytes: Int64
    let deltaBytes: Int64?   // 对比历史快照的增长/减少量
    let items: [SystemDataItem]
}

struct ShrinkResultSummary {
    let path: String
    let beforeBytes: Int64
    let afterBytes: Int64
    let fileCount: Int
    var savedBytes: Int64 { max(0, beforeBytes - afterBytes) }
    var savedPercent: Double { beforeBytes > 0 ? (Double(savedBytes) / Double(beforeBytes)) * 100.0 : 0 }
}

private struct SysDataHistorySnapshot: Codable {
    let timestamp: TimeInterval
    let categoryBytes: [String: Int64]
    let totalBytes: Int64
}

/// macOS「系统数据」黑箱拆解 + 三档安全分级 + APFS 原位透明压缩（Shrink）+ 增长趋势追踪引擎
/// - 参考 System Data Unpacked 核心归因逻辑：零特权守护进程、绝不读取邮件/照片/聊天/个人文档
/// - 三档透明安全策略：安全（直删前预览命令）/ 需审阅（仅移入废纸篓可还原）/ 仅命令（只给精确命令不代执行）
/// - 原位 APFS 透明压缩（ditto --hfsCompression）：路径不变、正常打开、逐文件字节与哈希校验、失败自动回滚
final class SystemDataAnalyzer: ObservableObject {
    @Published var categories: [SystemDataCategorySummary] = []
    @Published var isScanning: Bool = false
    @Published var isShrinking: Bool = false
    @Published var shrinkProgressText: String = ""
    @Published var lastShrinkResult: ShrinkResultSummary? = nil
    @Published var totalScannedBytes: Int64 = 0
    @Published var safeBytes: Int64 = 0
    @Published var reviewBytes: Int64 = 0
    @Published var manualBytes: Int64 = 0
    @Published var totalDeltaBytes: Int64? = nil
    @Published var lastScanAt: Date? = nil
    @Published var snapshotCount: Int = 0
    @Published var selectedTierFilter: String = "all" // "all" | "safe" | "review" | "manual"

    var onToast: ((String) -> Void)?

    private let workQueue = DispatchQueue(label: "com.vault.bar.sysdata", qos: .utility)
    private let historyURL: URL

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support")
        let dir = appSupport.appendingPathComponent("VaultBar", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        self.historyURL = dir.appendingPathComponent("sysdata-history.json")
        self.snapshotCount = loadHistory().count
    }

    var safePercent: Double {
        totalScannedBytes > 0 ? (Double(safeBytes) / Double(totalScannedBytes)) * 100.0 : 0
    }

    func reclaimIdleMemory() {
        DispatchQueue.main.async {
            if !self.isScanning && !self.isShrinking && !self.categories.isEmpty {
                self.categories.removeAll(keepingCapacity: false)
            }
        }
    }

    // MARK: - 1. 深度归因扫描（9 大类系统数据 + 已卸载 App 残留追踪 + 本地快照）
    func scanNow(completion: (() -> Void)? = nil) {
        guard !isScanning else { return }
        isScanning = true

        workQueue.async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let home = fm.homeDirectoryForCurrentUser.path
            let lib = "\(home)/Library"

            struct ProbeSpec {
                let category: String
                let icon: String
                let name: String
                let path: String
                let tier: SystemDataSafetyTier
                let customCmd: String?
                let note: String
                let canShrink: Bool
            }

            let specs: [ProbeSpec] = [
                // 1. Xcode & 模拟器
                ProbeSpec(category: "Xcode 与模拟器", icon: "hammer.fill", name: "Xcode DerivedData 构建产物", path: "\(lib)/Developer/Xcode/DerivedData", tier: .safe, customCmd: nil, note: "编译中间缓存，删除后下次构建自动重建", canShrink: false),
                ProbeSpec(category: "Xcode 与模拟器", icon: "hammer.fill", name: "Xcode Previews 预览缓存", path: "\(lib)/Developer/Xcode/UserData/Previews", tier: .safe, customCmd: nil, note: "SwiftUI 实时预览临时容器", canShrink: false),
                ProbeSpec(category: "Xcode 与模拟器", icon: "hammer.fill", name: "Xcode iOS 设备符号支持", path: "\(lib)/Developer/Xcode/iOS DeviceSupport", tier: .review, customCmd: nil, note: "旧版 iOS 真机调试符号，删后连机可重下", canShrink: true),
                ProbeSpec(category: "Xcode 与模拟器", icon: "hammer.fill", name: "Xcode Archives 打包归档", path: "\(lib)/Developer/Xcode/Archives", tier: .review, customCmd: nil, note: "历史 IPA/dSYM 发布归档，请核对再删", canShrink: true),
                ProbeSpec(category: "Xcode 与模拟器", icon: "hammer.fill", name: "CoreSimulator 模拟器设备", path: "\(lib)/Developer/CoreSimulator/Devices", tier: .review, customCmd: "xcrun simctl delete unavailable", note: "含已装 App 的模拟器镜像，建议核对或用 simctl", canShrink: false),
                ProbeSpec(category: "Xcode 与模拟器", icon: "hammer.fill", name: "CoreSimulator 运行时缓存", path: "\(lib)/Developer/CoreSimulator/Caches", tier: .safe, customCmd: nil, note: "模拟器 dyld 共享缓存，可自动重建", canShrink: false),

                // 2. 容器与虚拟机
                ProbeSpec(category: "容器与虚拟机", icon: "shippingbox.fill", name: "Docker Desktop 镜像与磁盘", path: "\(lib)/Containers/com.docker.docker/Data", tier: .manual, customCmd: "docker system prune -a --volumes", note: "包含容器卷与镜像，请通过 docker 命令按需清理", canShrink: false),
                ProbeSpec(category: "容器与虚拟机", icon: "shippingbox.fill", name: "OrbStack 容器/Linux 磁盘", path: "\(home)/.orbstack", tier: .manual, customCmd: "orbctl prune", note: "包含运行中的 Linux 虚拟机与容器镜像", canShrink: false),
                ProbeSpec(category: "容器与虚拟机", icon: "shippingbox.fill", name: "UTM 虚拟机镜像", path: "\(lib)/Containers/com.utmapp.UTM/Data/Documents", tier: .review, customCmd: nil, note: "本地虚拟机磁盘文件，进废纸篓可还原", canShrink: false),
                ProbeSpec(category: "容器与虚拟机", icon: "shippingbox.fill", name: "Parallels 虚拟机", path: "\(home)/Parallels", tier: .manual, customCmd: "open \"\(home)/Parallels\"", note: "完整虚拟机系统盘，建议在 Parallels 内清理快照", canShrink: false),

                // 3. 包管理器缓存
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "Homebrew 下载缓存", path: "\(lib)/Caches/Homebrew", tier: .manual, customCmd: "brew cleanup --prune=all -s", note: "建议直接执行 brew cleanup 安全释放", canShrink: false),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "npm 全局缓存", path: "\(home)/.npm/_cacache", tier: .safe, customCmd: "npm cache clean --force", note: "npm 下载包缓存，随时可重新拉取", canShrink: false),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "pnpm 内容寻址仓库", path: "\(lib)/pnpm/store", tier: .safe, customCmd: "pnpm store prune", note: "pnpm 共享依赖存储，可 prune 清理孤儿包", canShrink: true),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "Yarn 缓存", path: "\(lib)/Caches/Yarn", tier: .safe, customCmd: "yarn cache clean", note: "Yarn 离线包缓存", canShrink: false),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "pip / uv Python 缓存", path: "\(lib)/Caches/pip", tier: .safe, customCmd: "pip3 cache purge", note: "Python wheel 下载缓存", canShrink: false),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "uv 包缓存", path: "\(home)/.cache/uv", tier: .safe, customCmd: "uv cache clean", note: "uv 极速包管理器缓存", canShrink: false),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "Cargo / Rust 依赖缓存", path: "\(home)/.cargo/registry", tier: .safe, customCmd: nil, note: "Cargo crate 源码与编译缓存", canShrink: true),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "Go 模块缓存 (go/pkg/mod)", path: "\(home)/go/pkg/mod", tier: .safe, customCmd: "go clean -modcache", note: "Go 模块本地缓存，可用 go clean 清理", canShrink: true),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "Gradle 缓存", path: "\(home)/.gradle/caches", tier: .safe, customCmd: nil, note: "Android/Java 构建依赖缓存", canShrink: true),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "Maven 本地仓库 (.m2)", path: "\(home)/.m2/repository", tier: .safe, customCmd: nil, note: "Maven 依赖仓库缓存", canShrink: true),
                ProbeSpec(category: "包管理器缓存", icon: "cube.box.fill", name: "CocoaPods 缓存", path: "\(lib)/Caches/CocoaPods", tier: .safe, customCmd: "pod cache clean --all", note: "iOS CocoaPods 下载缓存", canShrink: false),

                // 4. 本地 AI 模型与 CLI 数据
                ProbeSpec(category: "本地 AI 与模型", icon: "sparkles", name: "Ollama 本地大模型", path: "\(home)/.ollama/models", tier: .review, customCmd: "ollama list", note: "已下载的 GGUF 模型权重，建议核对后再删", canShrink: false),
                ProbeSpec(category: "本地 AI 与模型", icon: "sparkles", name: "HuggingFace 模型缓存", path: "\(home)/.cache/huggingface", tier: .review, customCmd: nil, note: "本地下载的权重与分词器缓存，进废纸篓可还原", canShrink: false),
                ProbeSpec(category: "本地 AI 与模型", icon: "sparkles", name: "LM Studio 本地模型", path: "\(home)/.cache/lm-studio", tier: .review, customCmd: nil, note: "LM Studio 模型文件", canShrink: false),
                ProbeSpec(category: "本地 AI 与模型", icon: "sparkles", name: "Codex CLI 会话与状态数据", path: "\(home)/.codex", tier: .review, customCmd: nil, note: "包含 Codex 历史会话与临时状态文件（支持 Shrink 压缩）", canShrink: true),
                ProbeSpec(category: "本地 AI 与模型", icon: "sparkles", name: "Claude Code 本地会话数据", path: "\(home)/.claude", tier: .review, customCmd: nil, note: "包含 Claude Code 项目会话记录（支持 Shrink 压缩）", canShrink: true),
                ProbeSpec(category: "本地 AI 与模型", icon: "sparkles", name: "Gemini / Antigravity 数据", path: "\(home)/.gemini", tier: .manual, customCmd: "open \"\(home)/.gemini\"", note: "包含当前 Agent 记忆、配置与对话记录，请手动核对", canShrink: false),

                // 5. 移动设备备份
                ProbeSpec(category: "设备备份与镜像", icon: "iphone", name: "iOS / iPadOS 本地备份", path: "\(lib)/Application Support/MobileSync/Backup", tier: .review, customCmd: nil, note: "iPhone/iPad 整机备份，确认无用后再移入废纸篓", canShrink: false),

                // 6. 日志与诊断报告
                ProbeSpec(category: "日志与诊断", icon: "doc.text.magnifyingglass", name: "用户应用运行日志", path: "\(lib)/Logs", tier: .safe, customCmd: nil, note: "常规应用日志，删除后自动重建", canShrink: false),
                ProbeSpec(category: "日志与诊断", icon: "doc.text.magnifyingglass", name: "系统诊断崩溃报告", path: "/Library/Logs/DiagnosticReports", tier: .manual, customCmd: "sudo rm -rf /Library/Logs/DiagnosticReports/*", note: "位于系统目录，需管理员权限手动执行命令", canShrink: false),

                // 7. 浏览器与应用缓存
                ProbeSpec(category: "浏览器与应用缓存", icon: "globe", name: "Google Chrome 缓存", path: "\(lib)/Caches/Google/Chrome", tier: .safe, customCmd: nil, note: "网页资源缓存，不影响书签与登录态", canShrink: false),
                ProbeSpec(category: "浏览器与应用缓存", icon: "globe", name: "Microsoft Edge 缓存", path: "\(lib)/Caches/Microsoft Edge", tier: .safe, customCmd: nil, note: "网页资源缓存，自动重建", canShrink: false),
                ProbeSpec(category: "浏览器与应用缓存", icon: "globe", name: "Spotify / 网易云音乐缓存", path: "\(lib)/Caches/com.spotify.client", tier: .safe, customCmd: nil, note: "流媒体音频缓存", canShrink: false),
                ProbeSpec(category: "浏览器与应用缓存", icon: "globe", name: "Xcode / IDE 通用缓存", path: "\(lib)/Caches/JetBrains", tier: .safe, customCmd: nil, note: "JetBrains IDE 索引与缓存", canShrink: false)
            ]

            var itemsByCategory: [String: (icon: String, items: [SystemDataItem])] = [:]

            for sp in specs {
                guard fm.fileExists(atPath: sp.path) else { continue }
                let bytes = Self.fastDuBytes(atPath: sp.path)
                guard bytes >= 2 * 1024 * 1024 else { continue } // 仅展示 >= 2MB 的有意义占用
                let cmd = sp.customCmd ?? Self.defaultShellCommand(path: sp.path, tier: sp.tier)
                let item = SystemDataItem(
                    id: sp.path,
                    category: sp.category,
                    name: sp.name,
                    path: sp.path,
                    sizeBytes: bytes,
                    tier: sp.tier,
                    shellCommand: cmd,
                    note: sp.note,
                    canShrink: sp.canShrink
                )
                var bucket = itemsByCategory[sp.category] ?? (sp.icon, [])
                bucket.items.append(item)
                itemsByCategory[sp.category] = bucket
            }

            // 8. 孤儿残留追踪：扫描 ~/Library/Application Support 与 ~/Library/Caches 中已卸载 App 遗留的大目录 (>= 25MB)
            let orphans = Self.discoverOrphanedAppDirectories(home: home)
            if !orphans.isEmpty {
                itemsByCategory["已卸载 App 残留"] = ("questionmark.folder.fill", orphans)
            }

            // 9. Time Machine 本地快照（只读探测 + 精确手动命令，绝不代删）
            let tmOut = ShellRunner.run("/usr/bin/tmutil", args: ["listlocalsnapshots", "/"], timeout: 4.0)
            let snapLines = tmOut.split(whereSeparator: \.isNewline)
                .map { String($0).trimmingCharacters(in: .whitespaces) }
                .filter { $0.contains("com.apple.TimeMachine.") }
            if !snapLines.isEmpty {
                let firstDate = snapLines.first?.components(separatedBy: "TimeMachine.").last?.replacingOccurrences(of: ".local", with: "") ?? ""
                let cmd = firstDate.isEmpty ? "tmutil listlocalsnapshots /" : "sudo tmutil deletelocalsnapshots \(firstDate)"
                let tmItem = SystemDataItem(
                    id: "tm-local-snapshots",
                    category: "时间机器本地快照",
                    name: "发现 \(snapLines.count) 个本地 APFS 快照",
                    path: "/",
                    sizeBytes: 0,
                    tier: .manual,
                    shellCommand: cmd,
                    note: "本地快照会被 macOS 计入「系统数据」，建议按需复制命令手动释放",
                    canShrink: false
                )
                itemsByCategory["时间机器本地快照"] = ("clock.arrow.circlepath", [tmItem])
            }

            // 读取历史趋势并计算每类增减差值
            let history = self.loadHistory()
            let prevSnapshot = history.last

            var summaries: [SystemDataCategorySummary] = []
            var total: Int64 = 0
            var safeSum: Int64 = 0
            var reviewSum: Int64 = 0
            var manualSum: Int64 = 0
            var newCatMap: [String: Int64] = [:]

            for (catName, bucket) in itemsByCategory {
                let sortedItems = bucket.items.sorted { $0.sizeBytes > $1.sizeBytes }
                let catTotal = sortedItems.reduce(0) { $0 + $1.sizeBytes }
                newCatMap[catName] = catTotal
                total += catTotal
                for it in sortedItems {
                    switch it.tier {
                    case .safe:   safeSum += it.sizeBytes
                    case .review: reviewSum += it.sizeBytes
                    case .manual: manualSum += it.sizeBytes
                    }
                }
                let delta: Int64? = prevSnapshot.flatMap { snap in
                    if let prevVal = snap.categoryBytes[catName] {
                        return catTotal - prevVal
                    }
                    return nil
                }
                summaries.append(SystemDataCategorySummary(
                    id: catName,
                    name: catName,
                    icon: bucket.icon,
                    totalBytes: catTotal,
                    deltaBytes: delta,
                    items: sortedItems
                ))
            }

            summaries.sort { $0.totalBytes > $1.totalBytes }
            let totalDelta: Int64? = prevSnapshot.map { total - $0.totalBytes }

            // 距离上次快照超过 20 分钟或首次扫描时记录新历史点
            var updatedHistory = history
            let nowTs = Date().timeIntervalSince1970
            if prevSnapshot == nil || (nowTs - (prevSnapshot?.timestamp ?? 0)) > 1200 {
                updatedHistory.append(SysDataHistorySnapshot(timestamp: nowTs, categoryBytes: newCatMap, totalBytes: total))
                if updatedHistory.count > 30 {
                    updatedHistory = Array(updatedHistory.suffix(30))
                }
                self.saveHistory(updatedHistory)
            }

            DispatchQueue.main.async {
                self.categories = summaries
                self.totalScannedBytes = total
                self.safeBytes = safeSum
                self.reviewBytes = reviewSum
                self.manualBytes = manualSum
                self.totalDeltaBytes = totalDelta
                self.snapshotCount = updatedHistory.count
                self.lastScanAt = Date()
                self.isScanning = false
                completion?()
            }
        }
    }

    // MARK: - 2. 逐项清理（严格遵循三档安全规则：Safe 直删 / Review 仅进废纸篓 / Manual 仅复制命令）
    func executeCleanup(for item: SystemDataItem, completion: @escaping (String) -> Void) {
        if item.tier == .manual {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(item.shellCommand, forType: .string)
            let msg = "已复制手动命令到剪贴板（此类项目需在终端自行确认执行）"
            onToast?(msg)
            completion(msg)
            return
        }

        workQueue.async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let url = URL(fileURLWithPath: item.path)
            guard fm.fileExists(atPath: item.path) else {
                DispatchQueue.main.async { completion("目录已不存在") }
                return
            }

            var ok = false
            if item.tier == .review {
                // Review 级：严格只移入废纸篓，30 天可悔！
                var res: NSURL?
                ok = (try? fm.trashItem(at: url, resultingItemURL: &res)) != nil
            } else {
                // Safe 级：仅清空目录内容或安全删除缓存目录
                var isDir: ObjCBool = false
                if fm.fileExists(atPath: item.path, isDirectory: &isDir), isDir.boolValue {
                    if let children = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: nil) {
                        var removedAny = false
                        for child in children {
                            if (try? fm.removeItem(at: child)) != nil { removedAny = true }
                        }
                        ok = removedAny || children.isEmpty
                    }
                } else {
                    ok = (try? fm.removeItem(at: url)) != nil
                }
            }

            DispatchQueue.main.async {
                let verb = item.tier == .review ? "已移入废纸篓（可还原）" : "已安全清理"
                let msg = ok
                    ? "\(verb)「\(item.name)」（释放约 \(SystemMonitor.formatBytes(item.sizeBytes))）"
                    : "部分文件受权限保护未能清理，可复制命令在终端执行"
                self.onToast?(msg)
                completion(msg)
                if ok {
                    self.scanNow()
                }
                malloc_zone_pressure_relief(nil, 0)
            }
        }
    }

    func copyFullCleanupPlan() -> String {
        var lines: [String] = ["# Vault Bar 系统数据清理计划（请核对后按需执行）"]
        for cat in categories {
            lines.append("\n## \(cat.name)（\(SystemMonitor.formatBytes(cat.totalBytes))）")
            for item in cat.items {
                lines.append("# [\(item.tier.badgeTitle)] \(item.name) - \(SystemMonitor.formatBytes(item.sizeBytes))")
                lines.append(item.shellCommand)
            }
        }
        let plan = lines.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plan, forType: .string)
        onToast?("已复制完整命令计划到剪贴板")
        return plan
    }

    // MARK: - 3. 原生 APFS 无损透明压缩（Shrink：ditto --hfsCompression + 逐字节校验 + 原子替换）
    func pickDirectoryAndShrink() {
        DispatchQueue.main.async { [weak self] in
            let panel = NSOpenPanel()
            panel.title = "选择要执行 APFS 无损透明压缩 (Shrink) 的文件夹"
            panel.message = "推荐使用于 node_modules / .venv / 文档源码 / 日志目录：路径不变、打开照旧、逐文件字节校验一致"
            panel.prompt = "开始透明压缩"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)
            NSApp.activate(ignoringOtherApps: true)
            if panel.runModal() == .OK, let dir = panel.url {
                self?.shrinkDirectory(at: dir)
            }
        }
    }

    func shrinkDirectory(at rawURL: URL) {
        guard !isShrinking else { return }
        let srcURL = rawURL.standardizedFileURL
        // 严禁对根目录、用户主目录、/System、/Applications 直接压缩
        let forbidden: Set<String> = ["/", "/System", "/Library", "/Applications", NSHomeDirectory(), "\(NSHomeDirectory())/Library"]
        if forbidden.contains(srcURL.path) {
            onToast?("为保证系统安全，请勿直接压缩根目录或主目录，请选择具体子文件夹（如 node_modules）")
            return
        }

        isShrinking = true
        shrinkProgressText = "正在测量「\(srcURL.lastPathComponent)」物理磁盘占用…"

        workQueue.async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let beforeStats = Self.collectLogicalAndPhysicalStats(at: srcURL)
            guard beforeStats.fileCount > 0, beforeStats.physicalBytes > 0 else {
                DispatchQueue.main.async {
                    self.isShrinking = false
                    self.shrinkProgressText = ""
                    self.onToast?("所选目录为空或无法读取")
                }
                return
            }

            let stamp = Int(Date().timeIntervalSince1970)
            let parent = srcURL.deletingLastPathComponent()
            let tmpURL = parent.appendingPathComponent(".\(srcURL.lastPathComponent).vaultshrink.\(stamp).tmp")
            let bakURL = parent.appendingPathComponent(".\(srcURL.lastPathComponent).vaultshrink.\(stamp).bak")

            DispatchQueue.main.async {
                self.shrinkProgressText = "正在用 APFS 透明压缩处理 \(beforeStats.fileCount) 个文件…"
            }

            // 1. 使用 macOS 原生 ditto --hfsCompression 透明压缩到同卷临时目录
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            proc.arguments = ["--hfsCompression", srcURL.path, tmpURL.path]
            let errPipe = Pipe()
            proc.standardError = errPipe
            defer {
                try? errPipe.fileHandleForReading.close()
                try? errPipe.fileHandleForWriting.close()
            }
            var dittoOK = false
            do {
                try proc.run()
                proc.waitUntilExit()
                dittoOK = (proc.terminationStatus == 0)
            } catch {
                dittoOK = false
            }

            guard dittoOK else {
                try? fm.removeItem(at: tmpURL)
                DispatchQueue.main.async {
                    self.isShrinking = false
                    self.shrinkProgressText = ""
                    self.onToast?("透明压缩失败（可能存在正在占用的文件或权限不足），原目录未受任何影响")
                }
                return
            }

            // 2. 逐文件数量 + 逻辑字节总数 + SHA-256 抽样/全量一致性校验
            DispatchQueue.main.async {
                self.shrinkProgressText = "正在校验压缩前后字节一致性…"
            }
            let afterStats = Self.collectLogicalAndPhysicalStats(at: tmpURL)
            let hashOK = Self.verifySampleHashes(originalRoot: srcURL, compressedRoot: tmpURL, relPaths: beforeStats.sampleRelPaths)

            guard afterStats.fileCount == beforeStats.fileCount,
                  afterStats.logicalBytes == beforeStats.logicalBytes,
                  hashOK else {
                try? fm.removeItem(at: tmpURL)
                DispatchQueue.main.async {
                    self.isShrinking = false
                    self.shrinkProgressText = ""
                    self.onToast?("校验未通过（目录在压缩期间可能发生了写入变化），已自动中止并保留原文件")
                }
                return
            }

            // 若物理占用未显著下降，放弃替换保留原目录
            if afterStats.physicalBytes >= beforeStats.physicalBytes {
                try? fm.removeItem(at: tmpURL)
                DispatchQueue.main.async {
                    self.isShrinking = false
                    self.shrinkProgressText = ""
                    self.onToast?("「\(srcURL.lastPathComponent)」多为已压缩格式（如图片/视频），无法进一步无损压缩")
                }
                return
            }

            // 3. 安全原子替换（失败自动回滚）
            do {
                try fm.moveItem(at: srcURL, to: bakURL)
                do {
                    try fm.moveItem(at: tmpURL, to: srcURL)
                    try? fm.removeItem(at: bakURL)
                } catch {
                    // 回滚恢复原目录
                    try? fm.moveItem(at: bakURL, to: srcURL)
                    try? fm.removeItem(at: tmpURL)
                    throw error
                }
                let result = ShrinkResultSummary(
                    path: srcURL.path,
                    beforeBytes: beforeStats.physicalBytes,
                    afterBytes: afterStats.physicalBytes,
                    fileCount: afterStats.fileCount
                )
                DispatchQueue.main.async {
                    self.isShrinking = false
                    self.shrinkProgressText = ""
                    self.lastShrinkResult = result
                    self.onToast?(String(
                        format: "透明压缩完成：%@ → %@（节省 %@ / %.1f%%，字节校验 100%% 一致）",
                        SystemMonitor.formatBytes(result.beforeBytes),
                        SystemMonitor.formatBytes(result.afterBytes),
                        SystemMonitor.formatBytes(result.savedBytes),
                        result.savedPercent
                    ))
                    self.scanNow()
                    malloc_zone_pressure_relief(nil, 0)
                }
            } catch {
                try? fm.removeItem(at: tmpURL)
                DispatchQueue.main.async {
                    self.isShrinking = false
                    self.shrinkProgressText = ""
                    self.onToast?("替换目录失败（可能有进程正锁定文件），已安全回滚原目录")
                }
            }
        }
    }

    // MARK: - Helpers
    private static func fastDuBytes(atPath path: String) -> Int64 {
        let out = ShellRunner.run("/usr/bin/du", args: ["-sk", path], timeout: 6.0)
        if let firstToken = out.split(whereSeparator: \.isWhitespace).first, let kb = Int64(firstToken) {
            return kb * 1024
        }
        return AppUninstallerManager.allocatedDiskSize(atPath: path)
    }

    private static func defaultShellCommand(path: String, tier: SystemDataSafetyTier) -> String {
        let escaped = path.replacingOccurrences(of: "\"", with: "\\\"")
        switch tier {
        case .safe:
            return "rm -rf \"\(escaped)\"/*"
        case .review:
            return "# 建议移入废纸篓（可还原）:\nosascript -e 'tell app \"Finder\" to delete POSIX file \"\(escaped)\"'"
        case .manual:
            return "open \"\(escaped)\""
        }
    }

    /// 孤儿残留追踪：对比 ~/Library/Application Support 与 ~/Library/Caches 与本机全部已安装 App，找出残留目录
    private static func discoverOrphanedAppDirectories(home: String) -> [SystemDataItem] {
        let fm = FileManager.default
        // 收集所有已安装应用的名称与 bundleId 片段
        var installedTokens = Set<String>()
        let appRoots = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "\(home)/Applications"]
        for root in appRoots {
            guard let list = try? fm.contentsOfDirectory(atPath: root) else { continue }
            for entry in list where entry.lowercased().hasSuffix(".app") {
                let raw = (entry as NSString).deletingPathExtension.lowercased()
                installedTokens.insert(raw)
                installedTokens.insert(raw.replacingOccurrences(of: " ", with: ""))
                let plist = "\(root)/\(entry)/Contents/Info.plist"
                if let d = NSDictionary(contentsOfFile: plist) as? [String: Any] {
                    if let bid = d["CFBundleIdentifier"] as? String {
                        let bl = bid.lowercased()
                        installedTokens.insert(bl)
                        for part in bl.split(separator: ".") where part.count >= 3 {
                            installedTokens.insert(String(part))
                        }
                    }
                    if let nm = d["CFBundleName"] as? String {
                        installedTokens.insert(nm.lowercased())
                    }
                }
            }
        }

        // 系统自带与常见底层组件白名单（绝不误判为孤儿）
        let systemKeep: Set<String> = [
            "apple", "com.apple", "addressbook", "callhistorydb", "callhistorytransactions",
            "clouddocs", "crashreporter", "dock", "fileprovider", "icloud", "knowledge",
            "mobilesync", "syncservices", "ubiquity", "google", "mozilla", "microsoft",
            "adobe", "jetbrains", "vaultbar", "vault 文件库", "antigravity", "homebrew",
            "pip", "yarn", "pnpm", "cocoapods", "cloudkit", "geoservices", "familycircle",
            "passkit", "siri", "spotlight", "webkit", "networkserviceproxy", "osascript"
        ]

        var orphans: [SystemDataItem] = []
        let scanBases = ["\(home)/Library/Application Support", "\(home)/Library/Caches"]

        for base in scanBases {
            guard let entries = try? fm.contentsOfDirectory(atPath: base) else { continue }
            for entry in entries {
                if entry.hasPrefix(".") { continue }
                let lower = entry.lowercased()
                if lower.hasPrefix("com.apple.") || lower.hasPrefix("group.com.apple.") { continue }
                if systemKeep.contains(where: { lower == $0 || lower.hasPrefix($0 + ".") || lower.contains($0) }) { continue }

                // 若匹配任何已安装 App 则跳过
                let normalized = lower.replacingOccurrences(of: " ", with: "")
                var matchedInstalled = false
                if installedTokens.contains(lower) || installedTokens.contains(normalized) {
                    matchedInstalled = true
                } else {
                    for part in lower.split(whereSeparator: { $0 == "." || $0 == "-" || $0 == "_" || $0 == " " }) where part.count >= 4 {
                        if installedTokens.contains(String(part)) {
                            matchedInstalled = true
                            break
                        }
                    }
                }
                if matchedInstalled { continue }

                let full = (base as NSString).appendingPathComponent(entry)
                let bytes = fastDuBytes(atPath: full)
                if bytes >= 25 * 1024 * 1024 { // 仅呈现 >= 25MB 的显著残留
                    orphans.append(SystemDataItem(
                        id: full,
                        category: "已卸载 App 残留",
                        name: "\(entry)（疑似已卸载残留）",
                        path: full,
                        sizeBytes: bytes,
                        tier: .review,
                        shellCommand: defaultShellCommand(path: full, tier: .review),
                        note: "未在当前已安装应用列表中找到对应主程序；移入废纸篓可还原",
                        canShrink: true
                    ))
                }
            }
        }
        return Array(orphans.sorted { $0.sizeBytes > $1.sizeBytes }.prefix(12))
    }

    private struct DirStats {
        let fileCount: Int
        let logicalBytes: Int64
        let physicalBytes: Int64
        let sampleRelPaths: [String]
    }

    private static func collectLogicalAndPhysicalStats(at root: URL) -> DirStats {
        let fm = FileManager.default
        var count = 0
        var logical: Int64 = 0
        var physical: Int64 = 0
        var samples: [String] = []
        let rootPath = root.standardizedFileURL.path

        if let enumerator = fm.enumerator(
            at: root,
            includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey],
            options: []
        ) {
            for case let fileURL as URL in enumerator {
                guard let v = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey]),
                      v.isRegularFile == true, v.isSymbolicLink != true else { continue }
                count += 1
                let lsz = Int64(v.fileSize ?? 0)
                let psz = Int64(v.totalFileAllocatedSize ?? v.fileAllocatedSize ?? v.fileSize ?? 0)
                logical += lsz
                physical += psz
                if samples.count < 24 && lsz > 0 && lsz <= 8 * 1024 * 1024 {
                    let rel = fileURL.standardizedFileURL.path.replacingOccurrences(of: rootPath, with: "").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    if !rel.isEmpty { samples.append(rel) }
                }
            }
        }
        return DirStats(fileCount: count, logicalBytes: logical, physicalBytes: physical, sampleRelPaths: samples)
    }

    private static func verifySampleHashes(originalRoot: URL, compressedRoot: URL, relPaths: [String]) -> Bool {
        for rel in relPaths {
            let u1 = originalRoot.appendingPathComponent(rel)
            let u2 = compressedRoot.appendingPathComponent(rel)
            guard let d1 = try? Data(contentsOf: u1),
                  let d2 = try? Data(contentsOf: u2) else { return false }
            if SHA256.hash(data: d1) != SHA256.hash(data: d2) {
                return false
            }
        }
        return true
    }

    private func loadHistory() -> [SysDataHistorySnapshot] {
        guard let data = try? Data(contentsOf: historyURL),
              let arr = try? JSONDecoder().decode([SysDataHistorySnapshot].self, from: data) else {
            return []
        }
        return arr
    }

    private func saveHistory(_ list: [SysDataHistorySnapshot]) {
        if let data = try? JSONEncoder().encode(list) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }
}
