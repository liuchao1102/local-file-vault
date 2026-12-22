import Foundation
import SwiftUI

enum AIProviderPreset: String, CaseIterable, Identifiable, Codable {
    case antigravityLocal = "antigravity_local"
    case codexLocal       = "codex_local"
    case claudeLocal      = "claude_local"
    case deepseekAPI      = "deepseek_api"
    case openrouterAPI    = "openrouter_api"
    case siliconflowAPI   = "siliconflow_api"
    case customAPI        = "custom_api"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .antigravityLocal: return "Antigravity 反重力（本机统计）"
        case .codexLocal:       return "Codex（本机自动）"
        case .claudeLocal:      return "Claude Code（本机自动）"
        case .deepseekAPI:      return "DeepSeek API"
        case .openrouterAPI:    return "OpenRouter API"
        case .siliconflowAPI:   return "硅基流动 API"
        case .customAPI:        return "自定义 AI 接口"
        }
    }

    var shortTag: String {
        switch self {
        case .antigravityLocal: return "AGY"
        case .codexLocal:       return "Codex"
        case .claudeLocal:      return "Claude"
        case .deepseekAPI:      return "DS"
        case .openrouterAPI:    return "OR"
        case .siliconflowAPI:   return "SF"
        case .customAPI:        return "AI"
        }
    }

    var needsAPIKey: Bool {
        switch self {
        case .antigravityLocal, .codexLocal, .claudeLocal: return false
        default: return true
        }
    }

    var isCurrencyBalance: Bool {
        switch self {
        case .deepseekAPI, .openrouterAPI, .siliconflowAPI: return true
        default: return false
        }
    }

    var defaultEndpoint: String {
        switch self {
        case .deepseekAPI:    return "https://api.deepseek.com/user/balance"
        case .openrouterAPI:  return "https://openrouter.ai/api/v1/auth/key"
        case .siliconflowAPI: return "https://api.siliconflow.cn/v1/user/info"
        case .customAPI:      return ""
        default:              return ""
        }
    }
}

/// 极低功耗 AI 软件 Token 剩余量 / API 余额实时监测引擎
/// - 支持本机 Codex / Claude Code 日志增量解析（零子进程、仅读近期文件尾部、0ms 缓存）
/// - 支持 DeepSeek / OpenRouter / 硅基流动 / 任意 OneAPI/NewAPI 自定义余额查询接口
final class AITokenUsageManager: ObservableObject {
    @Published var provider: AIProviderPreset {
        didSet {
            UserDefaults.standard.set(provider.rawValue, forKey: "VaultBarAIProviderV2")
            refreshNow()
        }
    }
    @Published var apiKey: String {
        didSet {
            UserDefaults.standard.set(apiKey, forKey: "VaultBarAIApiKey")
        }
    }
    @Published var customEndpoint: String {
        didSet {
            UserDefaults.standard.set(customEndpoint, forKey: "VaultBarAICustomEndpoint")
        }
    }
    @Published var customJsonPath: String {
        didSet {
            UserDefaults.standard.set(customJsonPath, forKey: "VaultBarAICustomJsonPath")
        }
    }
    /// 预算总额：Token 模式单位为「百万 Tokens (M)」，余额模式单位为「元/美元」
    @Published var budgetTotal: Double {
        didSet {
            let clamped = max(1.0, budgetTotal)
            if abs(clamped - budgetTotal) > 0.001 {
                budgetTotal = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: "VaultBarAIBudgetTotalV2")
            recomputeDerived()
        }
    }
    /// Antigravity 反重力周额度基准校准（自动叠加本机完整对话日志增量扣减，并支持两点自动学习真实消耗速率）
    @Published var agyCalibratedPercent: Double {
        didSet {
            let clamped = max(0, min(100, round(agyCalibratedPercent)))
            if abs(clamped - agyCalibratedPercent) > 0.05 {
                agyCalibratedPercent = clamped
                return
            }
            UserDefaults.standard.set(clamped, forKey: "VaultBarAGYCalibratedPct")
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "VaultBarAGYCalibratedAt")
            if provider == .antigravityLocal {
                refreshNow()
            }
        }
    }
    /// 供设置页输入框实时绑定的字符串（避免 macOS TextField(value:format:) 未按回车不提交导致点击校准仍读旧值）
    @Published var agyCalibrateInputText: String = "30"

    // 实时展示数据
    @Published var remainingPercent: Double = 1.0       // 0.0 ... 1.0
    @Published var compactBadgeText: String = "AI --"   // 如 "剩 86%" / "¥42.6" / "$18.4"
    @Published var detailText: String = "未检测到用量"
    @Published var usedTokensThisMonth: Int64 = 0
    @Published var usedTokensToday: Int64 = 0
    @Published var balanceAmount: Double? = nil
    @Published var balanceCurrency: String = "¥"
    @Published var isRefreshing: Bool = false
    @Published var lastError: String = ""
    @Published var lastUpdatedAt: Date? = nil

    private var pollTimer: Timer?
    private var pollingEnabled: Bool = false
    private let workQueue = DispatchQueue(label: "com.vault.bar.aitoken", qos: .utility)

    private static func detectDefaultProvider() -> AIProviderPreset {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser.path
        if fm.fileExists(atPath: "\(home)/.claude") { return .claudeLocal }
        if fm.fileExists(atPath: "\(home)/.codex") { return .codexLocal }
        if fm.fileExists(atPath: "\(home)/.gemini/antigravity") { return .antigravityLocal }
        return .deepseekAPI
    }

    init() {
        if let savedProv = UserDefaults.standard.string(forKey: "VaultBarAIProviderV2"),
           let preset = AIProviderPreset(rawValue: savedProv) {
            self.provider = preset
        } else {
            self.provider = Self.detectDefaultProvider()
        }
        self.apiKey = UserDefaults.standard.string(forKey: "VaultBarAIApiKey") ?? ""
        self.customEndpoint = UserDefaults.standard.string(forKey: "VaultBarAICustomEndpoint") ?? ""
        self.customJsonPath = UserDefaults.standard.string(forKey: "VaultBarAICustomJsonPath") ?? "data.remaining"
        let savedBudget = UserDefaults.standard.double(forKey: "VaultBarAIBudgetTotalV2")
        self.budgetTotal = savedBudget > 0 ? savedBudget : 50.0 // 默认 50M tokens 或 50 元/美元
        if UserDefaults.standard.object(forKey: "VaultBarAGYCalibratedPct") != nil {
            let saved = UserDefaults.standard.double(forKey: "VaultBarAGYCalibratedPct")
            self.agyCalibratedPercent = saved
            self.agyCalibrateInputText = "\(Int(round(saved)))"
        } else {
            self.agyCalibratedPercent = 30.0
            self.agyCalibrateInputText = "30"
            UserDefaults.standard.set(30.0, forKey: "VaultBarAGYCalibratedPct")
            UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "VaultBarAGYCalibratedAt")
        }
    }

    func calibrateAntigravityWeeklyPercent(_ pct: Double) {
        let clamped = max(0, min(100, round(pct)))
        let defaults = UserDefaults.standard
        let curBytes = Int64(currentAntigravityWeekBytesSync())
        let prevBytes = Int64(defaults.integer(forKey: "VaultBarAGYFullBaseBytesV2"))
        let prevPct = defaults.double(forKey: "VaultBarAGYCalibratedPct")

        // 两点自动学习真实消耗速率（每 1% 周额度对应多少字节完整对话日志）
        if prevBytes > 0, curBytes > prevBytes + 1_000_000, prevPct > clamped + 2.0 {
            let learned = Double(curBytes - prevBytes) / (prevPct - clamped)
            let bounded = max(200_000.0, min(2_500_000.0, learned))
            defaults.set(bounded, forKey: "VaultBarAGYBytesPerPercent")
        } else if clamped < 95.0, curBytes > 2_000_000 {
            let implied = Double(curBytes) / max(5.0, 100.0 - clamped)
            let bounded = max(250_000.0, min(1_800_000.0, implied))
            defaults.set(bounded, forKey: "VaultBarAGYBytesPerPercent")
        }

        defaults.set(Int(curBytes), forKey: "VaultBarAGYFullBaseBytesV2")
        defaults.set(Int(curBytes), forKey: "VaultBarAGYBaseBytes")
        agyCalibrateInputText = "\(Int(clamped))"
        agyCalibratedPercent = clamped
        refreshNow()
    }

    private func currentAntigravityWeekBytesSync() -> Int64 {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let brainDir = home.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
        let fm = FileManager.default
        let cutoff = Date().addingTimeInterval(-7 * 86400)
        var weekBytes: Int64 = 0
        if let convDirs = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
            for convDir in convDirs {
                let fullURL = convDir.appendingPathComponent(".system_generated/logs/transcript_full.jsonl")
                let compactURL = convDir.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                let logURL = fm.fileExists(atPath: fullURL.path) ? fullURL : compactURL
                guard let vals = try? logURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                      let mdate = vals.contentModificationDate, mdate >= cutoff else { continue }
                weekBytes += Int64(vals.fileSize ?? 0)
            }
        }
        return weekBytes
    }

    func setActivePolling(_ enabled: Bool) {
        pollingEnabled = enabled
        pollTimer?.invalidate()
        pollTimer = nil
        guard enabled else { return }
        refreshNow()
        let t = Timer.scheduledTimer(withTimeInterval: 25.0, repeats: true) { [weak self] _ in
            self?.refreshNow()
        }
        t.tolerance = 5.0
        pollTimer = t
    }

    func refreshNow() {
        guard !isRefreshing else { return }
        DispatchQueue.main.async {
            self.isRefreshing = true
            self.lastError = ""
        }
        switch provider {
        case .antigravityLocal:
            scanAntigravityLocalUsage()
        case .codexLocal:
            scanCodexLocalUsage()
        case .claudeLocal:
            scanClaudeLocalUsage()
        case .deepseekAPI:
            fetchDeepSeekBalance()
        case .openrouterAPI:
            fetchOpenRouterBalance()
        case .siliconflowAPI:
            fetchSiliconFlowBalance()
        case .customAPI:
            fetchCustomEndpoint()
        }
    }

    // MARK: - 0. Antigravity 反重力 7 日周额度追踪（基于用户校准周剩余 % + 本机新增对话增量自动扣减，不触碰任何云端私有凭据）
    private func scanAntigravityLocalUsage() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let home = FileManager.default.homeDirectoryForCurrentUser
            let brainDir = home.appendingPathComponent(".gemini/antigravity/brain", isDirectory: true)
            let fm = FileManager.default
            let now = Date()
            let weekCutoff = now.addingTimeInterval(-7 * 86400)
            let todayStart = Calendar.current.startOfDay(for: now)

            var weekBytes: Int64 = 0
            var todayBytes: Int64 = 0
            var activeSessions = 0

            if let convDirs = try? fm.contentsOfDirectory(at: brainDir, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsHiddenFiles]) {
                for convDir in convDirs {
                    let fullURL = convDir.appendingPathComponent(".system_generated/logs/transcript_full.jsonl")
                    let compactURL = convDir.appendingPathComponent(".system_generated/logs/transcript.jsonl")
                    let logURL = fm.fileExists(atPath: fullURL.path) ? fullURL : compactURL
                    guard let vals = try? logURL.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey]),
                          let mdate = vals.contentModificationDate, mdate >= weekCutoff else { continue }
                    let sz = Int64(vals.fileSize ?? 0)
                    weekBytes += sz
                    activeSessions += 1
                    if mdate >= todayStart {
                        todayBytes += sz
                    }
                }
            }

            // 基于完整对话日志体积基线自动反推账户周总容量，随每次新增对话真实扣减剩余 %
            let defaults = UserDefaults.standard
            let baseKey = "VaultBarAGYFullBaseBytesV2"
            var baseBytes = Int64(defaults.integer(forKey: baseKey))
            if defaults.object(forKey: baseKey) == nil || baseBytes <= 0 {
                // 兼容从旧 compact 基线平滑迁移：若存在旧记录则按约 1.9x 比例换算保留已有增量，避免瞬间归零
                let oldCompact = Int64(defaults.integer(forKey: "VaultBarAGYBaseBytes"))
                if oldCompact > 0 && weekBytes > oldCompact {
                    baseBytes = min(weekBytes, Int64(Double(oldCompact) * 1.92))
                } else {
                    baseBytes = weekBytes
                }
                defaults.set(Int(baseBytes), forKey: baseKey)
            }
            let deltaBytes = max(0, weekBytes - baseBytes)
            let weekTokens = weekBytes / 3
            let todayTokens = todayBytes / 3

            DispatchQueue.main.async {
                self.usedTokensThisMonth = weekTokens
                self.usedTokensToday = todayTokens
                self.balanceAmount = nil
                self.isRefreshing = false
                self.lastUpdatedAt = Date()

                // 优先使用两点学习到的真实消耗速率（每 1% 对应约 605KB 完整对话日志，对应周总容量 ~60.5MB）
                let learnedRate = UserDefaults.standard.double(forKey: "VaultBarAGYBytesPerPercent")
                let bytesPerPercent: Double = {
                    if learnedRate >= 200_000.0 && learnedRate <= 2_500_000.0 {
                        return learnedRate
                    }
                    if baseBytes > 2_000_000 && self.agyCalibratedPercent < 95.0 {
                        let usedPct = max(5.0, 100.0 - self.agyCalibratedPercent)
                        return max(250_000.0, min(1_500_000.0, Double(baseBytes) / usedPct))
                    }
                    return 605_000.0
                }()
                let deltaPct = Double(deltaBytes) / max(1.0, bytesPerPercent)
                let liveRemainPct = max(0.0, min(100.0, self.agyCalibratedPercent - deltaPct))
                let remainInt = Int(round(liveRemainPct))
                self.remainingPercent = liveRemainPct / 100.0
                self.compactBadgeText = "周剩 \(remainInt)%"
                let deltaLabel = deltaPct >= 0.1 ? String(format: " · 校准后消耗 %.1f%%", deltaPct) : ""
                self.detailText = "AGY 周剩 \(String(format: "%.1f", liveRemainPct))%\(deltaLabel) · 近 7 日 \(Self.formatTokens(weekTokens))（\(activeSessions) 会话）"
            }
        }
    }

    // MARK: - 1. Codex 本机日志自动解析（读取 ~/.codex/sessions 近期会话最新 token_count & rate_limits）
    private func scanCodexLocalUsage() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let home = FileManager.default.homeDirectoryForCurrentUser
            let sessionsDir = home.appendingPathComponent(".codex/sessions", isDirectory: true)
            let cal = Calendar.current
            let now = Date()
            let curYM = cal.dateComponents([.year, .month], from: now)
            let curYMD = cal.dateComponents([.year, .month, .day], from: now)

            var monthTotal: Int64 = 0
            var todayTotal: Int64 = 0
            var rateLimitRemainPct: Double? = nil
            var newestRateLimitTime: Date = .distantPast
            var filesScanned = 0

            if let enumerator = FileManager.default.enumerator(
                at: sessionsDir,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey, .fileSizeKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let url as URL in enumerator {
                    guard url.pathExtension == "jsonl" else { continue }
                    guard let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                          vals.isRegularFile == true,
                          let mdate = vals.contentModificationDate else { continue }
                    let comp = cal.dateComponents([.year, .month, .day], from: mdate)
                    guard comp.year == curYM.year && comp.month == curYM.month else { continue }
                    filesScanned += 1
                    if filesScanned > 120 { break }

                    // 仅读取文件末尾 96KB 以获取该会话累计 total_tokens 与最新 rate_limits（极低内存）
                    let parsed = Self.parseCodexSessionTail(url: url)
                    monthTotal += parsed.sessionTokens
                    if comp.day == curYMD.day {
                        todayTotal += parsed.sessionTokens
                    }
                    if let rl = parsed.remainingPercent, mdate > newestRateLimitTime {
                        newestRateLimitTime = mdate
                        rateLimitRemainPct = rl
                    }
                }
            }

            DispatchQueue.main.async {
                self.usedTokensThisMonth = monthTotal
                self.usedTokensToday = todayTotal
                self.balanceAmount = nil
                self.isRefreshing = false
                self.lastUpdatedAt = Date()
                if let rl = rateLimitRemainPct {
                    self.remainingPercent = max(0, min(1, rl))
                    self.compactBadgeText = "剩 \(Int(round(self.remainingPercent * 100)))%"
                    self.detailText = "Codex 额度剩 \(Int(round(self.remainingPercent * 100)))% · 本月 \(Self.formatTokens(monthTotal))"
                } else {
                    self.recomputeTokenBudgetDerived(label: "Codex")
                }
            }
        }
    }

    private static func parseCodexSessionTail(url: URL) -> (sessionTokens: Int64, remainingPercent: Double?) {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return (0, nil) }
        defer { try? fh.close() }
        let fileSize = (try? fh.seekToEnd()) ?? 0
        let readLen: UInt64 = min(fileSize, 96 * 1024)
        if fileSize > readLen {
            try? fh.seek(toOffset: fileSize - readLen)
        } else {
            try? fh.seek(toOffset: 0)
        }
        guard let data = try? fh.readToEnd(), let text = String(data: data, encoding: .utf8) else {
            return (0, nil)
        }
        var maxSessionTok: Int64 = 0
        var remainPct: Double? = nil

        for line in text.split(separator: "\n").reversed() {
            if !line.contains("\"token_count\"") { continue }
            guard let ldata = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: ldata) as? [String: Any],
                  let payload = obj["payload"] as? [String: Any] else { continue }
            if maxSessionTok == 0,
               let info = payload["info"] as? [String: Any],
               let total = info["total_token_usage"] as? [String: Any],
               let tok = (total["total_tokens"] as? NSNumber)?.int64Value {
                maxSessionTok = tok
            }
            if remainPct == nil,
               let rl = payload["rate_limits"] as? [String: Any],
               let primary = rl["primary"] as? [String: Any],
               let usedPct = (primary["used_percent"] as? NSNumber)?.doubleValue {
                remainPct = max(0, min(100, 100.0 - usedPct)) / 100.0
            }
            if maxSessionTok > 0 { break }
        }
        return (maxSessionTok, remainPct)
    }

    // MARK: - 2. Claude Code 本机日志自动解析（读取 ~/.claude/projects/**/*.jsonl）
    private func scanClaudeLocalUsage() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let home = FileManager.default.homeDirectoryForCurrentUser
            let projectsDir = home.appendingPathComponent(".claude/projects", isDirectory: true)
            let cal = Calendar.current
            let now = Date()
            let curYM = cal.dateComponents([.year, .month], from: now)
            let curYMD = cal.dateComponents([.year, .month, .day], from: now)

            var monthTotal: Int64 = 0
            var todayTotal: Int64 = 0
            var filesScanned = 0

            if let enumerator = FileManager.default.enumerator(
                at: projectsDir,
                includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey],
                options: [.skipsHiddenFiles]
            ) {
                for case let url as URL in enumerator {
                    guard url.pathExtension == "jsonl" else { continue }
                    guard let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                          vals.isRegularFile == true,
                          let mdate = vals.contentModificationDate else { continue }
                    let comp = cal.dateComponents([.year, .month, .day], from: mdate)
                    guard comp.year == curYM.year && comp.month == curYM.month else { continue }
                    filesScanned += 1
                    if filesScanned > 100 { break }

                    let tok = Self.parseClaudeSessionTokens(url: url)
                    monthTotal += tok
                    if comp.day == curYMD.day { todayTotal += tok }
                }
            }

            DispatchQueue.main.async {
                self.usedTokensThisMonth = monthTotal
                self.usedTokensToday = todayTotal
                self.balanceAmount = nil
                self.isRefreshing = false
                self.lastUpdatedAt = Date()
                self.recomputeTokenBudgetDerived(label: "Claude")
            }
        }
    }

    private static func parseClaudeSessionTokens(url: URL) -> Int64 {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return 0 }
        defer { try? fh.close() }
        let fileSize = (try? fh.seekToEnd()) ?? 0
        let cap: UInt64 = min(fileSize, 256 * 1024)
        if fileSize > cap { try? fh.seek(toOffset: fileSize - cap) } else { try? fh.seek(toOffset: 0) }
        guard let data = try? fh.readToEnd(), let text = String(data: data, encoding: .utf8) else { return 0 }
        var sum: Int64 = 0
        for line in text.split(separator: "\n") {
            if !line.contains("\"usage\"") { continue }
            guard let ldata = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: ldata) as? [String: Any] else { continue }
            let msg = (obj["message"] as? [String: Any]) ?? obj
            if let usage = msg["usage"] as? [String: Any] {
                let inp = (usage["input_tokens"] as? NSNumber)?.int64Value ?? 0
                let out = (usage["output_tokens"] as? NSNumber)?.int64Value ?? 0
                let cacheRead = (usage["cache_read_input_tokens"] as? NSNumber)?.int64Value ?? 0
                sum += inp + out + cacheRead
            }
        }
        return sum
    }

    // MARK: - 3. DeepSeek API 实时余额查询
    private func fetchDeepSeekBalance() {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let url = URL(string: provider.defaultEndpoint) else {
            finishWithError("请先填写 DeepSeek API Key")
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            guard err == nil, let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let infos = obj["balance_infos"] as? [[String: Any]],
                  let first = infos.first else {
                self.finishWithError("DeepSeek 查询失败，请检查 Key")
                return
            }
            let bal = Double((first["total_balance"] as? String) ?? "") ?? (first["total_balance"] as? Double) ?? 0
            let cur = ((first["currency"] as? String) ?? "CNY") == "USD" ? "$" : "¥"
            DispatchQueue.main.async {
                self.balanceAmount = bal
                self.balanceCurrency = cur
                self.isRefreshing = false
                self.lastUpdatedAt = Date()
                self.recomputeBalanceDerived(label: "DeepSeek")
            }
        }.resume()
    }

    // MARK: - 4. OpenRouter API 实时额度查询
    private func fetchOpenRouterBalance() {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let url = URL(string: provider.defaultEndpoint) else {
            finishWithError("请先填写 OpenRouter API Key")
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            guard err == nil, let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let d = obj["data"] as? [String: Any] else {
                self.finishWithError("OpenRouter 查询失败")
                return
            }
            let limit = (d["limit"] as? NSNumber)?.doubleValue
            let remain = (d["limit_remaining"] as? NSNumber)?.doubleValue
            let usage = (d["usage"] as? NSNumber)?.doubleValue ?? 0
            DispatchQueue.main.async {
                self.balanceCurrency = "$"
                if let r = remain, let l = limit, l > 0 {
                    self.balanceAmount = r
                    self.remainingPercent = max(0, min(1, r / l))
                    self.compactBadgeText = String(format: "$%.2f", r)
                    self.detailText = String(format: "OpenRouter 剩 $%.2f / $%.2f", r, l)
                } else {
                    self.balanceAmount = max(0, self.budgetTotal - usage)
                    self.recomputeBalanceDerived(label: "OpenRouter")
                }
                self.isRefreshing = false
                self.lastUpdatedAt = Date()
            }
        }.resume()
    }

    // MARK: - 5. 硅基流动 API 实时余额查询
    private func fetchSiliconFlowBalance() {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, let url = URL(string: provider.defaultEndpoint) else {
            finishWithError("请先填写硅基流动 API Key")
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            guard err == nil, let http = resp as? HTTPURLResponse, http.statusCode == 200,
                  let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let d = obj["data"] as? [String: Any] else {
                self.finishWithError("硅基流动查询失败")
                return
            }
            let bal = Double((d["totalBalance"] as? String) ?? "") ?? (d["totalBalance"] as? Double) ?? 0
            DispatchQueue.main.async {
                self.balanceAmount = bal
                self.balanceCurrency = "¥"
                self.isRefreshing = false
                self.lastUpdatedAt = Date()
                self.recomputeBalanceDerived(label: "硅基流动")
            }
        }.resume()
    }

    // MARK: - 6. 自定义兼容接口（支持任意 JSON 路径提取剩余额度）
    private func fetchCustomEndpoint() {
        let ep = customEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !ep.isEmpty, let url = URL(string: ep) else {
            finishWithError("请填写自定义查询 URL")
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 8)
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            guard err == nil, let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                  let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) else {
                self.finishWithError("自定义接口请求失败")
                return
            }
            let val = Self.extractNumber(from: obj, path: self.customJsonPath)
            DispatchQueue.main.async {
                self.isRefreshing = false
                self.lastUpdatedAt = Date()
                if let num = val {
                    self.balanceAmount = num
                    self.balanceCurrency = ""
                    self.remainingPercent = max(0, min(1, num / max(1, self.budgetTotal)))
                    self.compactBadgeText = num >= 1000 ? Self.formatTokens(Int64(num)) : String(format: "%.1f", num)
                    self.detailText = "自定义额度剩 \(self.compactBadgeText) / \(Int(self.budgetTotal))"
                } else {
                    self.lastError = "未在 JSON 路径「\(self.customJsonPath)」找到数值"
                    self.compactBadgeText = "解析失败"
                }
            }
        }.resume()
    }

    private static func extractNumber(from root: Any, path: String) -> Double? {
        var cur: Any? = root
        for part in path.split(separator: ".") {
            let key = String(part)
            if let dict = cur as? [String: Any] {
                cur = dict[key]
            } else if let arr = cur as? [Any], let idx = Int(key), idx < arr.count {
                cur = arr[idx]
            } else {
                return nil
            }
        }
        if let n = cur as? NSNumber { return n.doubleValue }
        if let s = cur as? String { return Double(s) }
        return nil
    }

    private func recomputeDerived() {
        if provider.isCurrencyBalance {
            recomputeBalanceDerived(label: provider.shortTag)
        } else {
            recomputeTokenBudgetDerived(label: provider.shortTag)
        }
    }

    private func recomputeTokenBudgetDerived(label: String) {
        let budgetTokens = max(100_000, Int64(budgetTotal * 1_000_000))
        let remain = max(0, budgetTokens - usedTokensThisMonth)
        let pct = Double(remain) / Double(budgetTokens)
        remainingPercent = max(0, min(1, pct))
        compactBadgeText = "剩 \(Int(round(remainingPercent * 100)))%"
        detailText = "\(label) 剩 \(Self.formatTokens(remain)) · 本月已用 \(Self.formatTokens(usedTokensThisMonth))"
    }

    private func recomputeBalanceDerived(label: String) {
        let bal = balanceAmount ?? 0
        remainingPercent = max(0, min(1, bal / max(1, budgetTotal)))
        compactBadgeText = String(format: "%@%.1f", balanceCurrency, bal)
        detailText = "\(label) 余额 \(balanceCurrency)\(String(format: "%.2f", bal)) · 预算 \(balanceCurrency)\(Int(budgetTotal))"
    }

    private func finishWithError(_ msg: String) {
        DispatchQueue.main.async {
            self.isRefreshing = false
            self.lastError = msg
            self.compactBadgeText = "待配置"
            self.detailText = msg
        }
    }

    static func formatTokens(_ n: Int64) -> String {
        if n >= 1_000_000_000 { return String(format: "%.1fB", Double(n) / 1e9) }
        if n >= 1_000_000 { return String(format: "%.1fM", Double(n) / 1e6) }
        if n >= 1_000 { return String(format: "%.0fK", Double(n) / 1e3) }
        return "\(n)"
    }
}
