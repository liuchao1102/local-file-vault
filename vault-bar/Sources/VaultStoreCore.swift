import Foundation
import CryptoKit
import Darwin

/// 原生 Swift Vault 文件库存储、索引、虚拟目录树、双向同步与 QA 4 阶段链路引擎
/// 与 vault-store/index.json & folders.json 100% 兼容
final class VaultStoreEngine {
    static let shared = VaultStoreEngine()

    // MARK: - 常量配置
    static let maxUploadBytes: Int64 = 2 * 1024 * 1024 * 1024
    static let maxEditBytes: Int64 = 4 * 1024 * 1024
    static let maxXlsxEditBytes: Int64 = 20 * 1024 * 1024
    static let maxJSONBytes: Int = 8 * 1024 * 1024
    static let maxVersions: Int = 30

    static let categories: [String] = [
        "应用程序", "文档", "表格", "演示", "PDF", "图片", "视频", "音频", "压缩包", "代码", "字体", "其他"
    ]

    static let categoryExtMap: [String: Set<String>] = [
        "应用程序": ["app", "exe", "lnk", "url", "msi"],
        "文档": ["doc", "docx", "rtf", "odt", "pages", "txt", "md", "markdown", "tex", "epub", "mobi", "log", "rst"],
        "表格": ["xls", "xlsx", "xlsm", "csv", "tsv", "ods", "numbers"],
        "演示": ["ppt", "pptx", "key", "odp"],
        "PDF": ["pdf"],
        "图片": ["jpg", "jpeg", "png", "gif", "webp", "svg", "bmp", "ico", "tiff", "tif", "heic", "heif", "avif", "psd", "ai", "raw"],
        "视频": ["mp4", "mov", "mkv", "avi", "webm", "m4v", "flv", "wmv", "mpg", "mpeg", "ts"],
        "音频": ["mp3", "wav", "flac", "aac", "ogg", "m4a", "wma", "aiff", "opus"],
        "压缩包": ["zip", "rar", "7z", "tar", "gz", "tgz", "bz2", "xz", "dmg", "iso", "pkg"],
        "代码": [
            "js", "jsx", "mjs", "cjs", "ts", "tsx", "py", "java", "c", "cpp", "cc", "h", "hpp",
            "cs", "go", "rs", "rb", "php", "swift", "kt", "kts", "html", "htm", "css", "scss",
            "sass", "less", "vue", "svelte", "json", "jsonc", "yaml", "yml", "toml", "xml",
            "sql", "sh", "bash", "zsh", "fish", "ps1", "bat", "dockerfile", "makefile", "ini",
            "conf", "cfg", "env", "properties", "graphql", "proto", "lua", "r", "dart", "scala", "zig"
        ],
        "字体": ["ttf", "otf", "woff", "woff2", "eot"]
    ]

    static let editableExts: Set<String> = [
        "txt", "md", "markdown", "csv", "tsv", "json", "jsonc",
        "js", "jsx", "mjs", "cjs", "ts", "tsx", "py", "sql",
        "html", "htm", "css", "scss", "sass", "less", "xml", "svg",
        "yaml", "yml", "toml", "ini", "conf", "cfg", "env",
        "sh", "bash", "zsh", "fish", "java", "c", "cpp", "h", "hpp",
        "go", "rs", "rb", "php", "swift", "kt", "vue", "svelte",
        "log", "rst", "properties", "graphql", "proto", "dockerfile", "makefile"
    ]

    static let mimeMap: [String: String] = [
        "html": "text/html; charset=utf-8", "htm": "text/html; charset=utf-8",
        "css": "text/css; charset=utf-8", "js": "application/javascript; charset=utf-8",
        "mjs": "application/javascript; charset=utf-8", "json": "application/json; charset=utf-8",
        "txt": "text/plain; charset=utf-8", "md": "text/markdown; charset=utf-8",
        "markdown": "text/markdown; charset=utf-8", "csv": "text/csv; charset=utf-8",
        "xml": "application/xml; charset=utf-8", "svg": "image/svg+xml",
        "png": "image/png", "jpg": "image/jpeg", "jpeg": "image/jpeg",
        "gif": "image/gif", "webp": "image/webp", "bmp": "image/bmp",
        "ico": "image/x-icon", "avif": "image/avif", "heic": "image/heic",
        "pdf": "application/pdf", "mp4": "video/mp4", "m4v": "video/mp4",
        "mov": "video/quicktime", "webm": "video/webm", "mkv": "video/x-matroska",
        "avi": "video/x-msvideo", "mp3": "audio/mpeg", "wav": "audio/wav",
        "ogg": "audio/ogg", "m4a": "audio/mp4", "flac": "audio/flac",
        "aac": "audio/aac", "opus": "audio/opus", "zip": "application/zip",
        "gz": "application/gzip", "woff": "font/woff", "woff2": "font/woff2",
        "ttf": "font/ttf", "otf": "font/otf"
    ]

    static let folderPalette: [String] = [
        "#818cf8", "#38bdf8", "#10b981", "#f59e0b",
        "#f43f5e", "#a855f7", "#ec4899", "#06b6d4",
        "#3b82f6", "#fb923c", "#14b8a6", "#84cc16"
    ]

    static let smartTagRules: [(tag: String, regex: NSRegularExpression)] = {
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

    static let testStageDefs: [(name: String, regex: NSRegularExpression)] = {
        let defs: [(String, String)] = [
            ("测试计划", #"测试计划|复测计划|验收计划|排期计划|测试方案|test[\s_-]*plan"#),
            ("测试点", #"测试点|测试大纲|测试清单|验收清单|检查点|复测清单|待测项|test[\s_-]*point|checklist"#),
            ("测试用例", #"测试用例|复测用例|用例集|用例表|待复测项|test[\s_-]*case"#),
            ("测试报告", #"测试报告|验收报告|复测报告|回归报告|巡检报告|验证报告|评估报告|测试总结|质量报告|压测报告|缺陷报告|test[\s_-]*report"#)
        ]
        return defs.compactMap { n, p in
            guard let re = try? NSRegularExpression(pattern: p, options: [.caseInsensitive]) else { return nil }
            return (n, re)
        }
    }()

    static let traceStopWords: Set<String> = [
        "测试", "测试计划", "测试点", "测试用例", "测试报告", "验收报告", "复测报告", "测试总结", "质量报告",
        "验收", "功能", "性能", "测试服", "真机", "服务端", "客户端", "文档", "报告", "清单", "模板", "数据",
        "html", "md", "txt", "xlsx", "csv", "pdf", "json", "zip", "doc", "docx", "test", "report", "case", "plan", "point"
    ]

    private static let safeIdRegex = try! NSRegularExpression(pattern: #"^[a-zA-Z0-9_-]{4,64}$"#)
    private static let hexColorRegex = try! NSRegularExpression(pattern: #"^#[0-9a-fA-F]{3,8}$"#)
    private static let compactDateTagRegex = try! NSRegularExpression(pattern: #"(?:^|[_\-\s])(20\d{2})(0[1-9]|1[0-2])(?:0[1-9]|[12]\d|3[01])?(?=[_\-\s.]|$)"#)
    private static let sepDateTagRegex = try! NSRegularExpression(pattern: #"(?:^|[_\-\s])(20\d{2})[-_.](0[1-9]|1[0-2])(?:[-_.](?:0[1-9]|[12]\d|3[01]))?(?=[_\-\s.]|$)"#)
    private static let unsafeLocalDirRegex = try! NSRegularExpression(pattern: #"/(\.Trash|node_modules|\.git|Library|\.gemini)/"#)
    private static let ticketRegex = try! NSRegularExpression(pattern: #"[A-Z]{2,12}-\d{1,6}"#)
    private static let extStripRegex = try! NSRegularExpression(pattern: #"\.[a-z0-9]{1,6}\b"#, options: [.caseInsensitive])
    private static let dateStripRegex = try! NSRegularExpression(pattern: #"20\d{2}[-_.]?(0[1-9]|1[0-2])[-_.]?(0[1-9]|[12]\d|3[01])?"#)
    private static let docTypeStripRegex = try! NSRegularExpression(pattern: #"(测试报告|验收报告|复测报告|测试计划|测试点|测试用例|测试总结|功能与性能|安装包)"#)
    private static let enTokenRegex = try! NSRegularExpression(pattern: #"[A-Za-z][A-Za-z0-9.+-]{1,24}"#)
    private static let zhChunkRegex = try! NSRegularExpression(pattern: #"[\u4e00-\u9fa5]{2,8}"#)
    private static let test90Regex = try! NSRegularExpression(pattern: #"test[\s-]*9\.?0"#, options: [.caseInsensitive])
    private static let testAssetNameRegex = try! NSRegularExpression(pattern: #"测试包|测试数据|测试模板"#)
    private static let femaleRegex = try! NSRegularExpression(pattern: #"(?:^|[^a-z])female(?:[^a-z]|$)|女声|女性|女主播|李姐|苏瑶|婷婷"#, options: [.caseInsensitive])
    private static let maleRegex = try! NSRegularExpression(pattern: #"(?:^|[^a-z])male(?:[^a-z]|$)|男声|男性|老张"#, options: [.caseInsensitive])
    private static let person20Regex = try! NSRegularExpression(pattern: #"(?:批测20人_音色_|PERSON-)(\d{2})"#, options: [.caseInsensitive])
    private static let dhPrefixRegex = try! NSRegularExpression(pattern: #"^数字人音色_(\d{2})_"#)
    private static let personGenderRegex = try! NSRegularExpression(pattern: #"PERSON-(\d{2})_(male|female)(?:[^a-z]|$)"#, options: [.caseInsensitive])
    private static let batch30Regex = try! NSRegularExpression(pattern: #"^批测30人_音色_"#)
    private static let boundaryRegex = try! NSRegularExpression(pattern: #"边界|质检|异常|超限|格式_"#)
    private static let autoVoiceRegex = try! NSRegularExpression(pattern: #"自动化语音|接口音频|基础样本"#)
    private static let person30Regex = try! NSRegularExpression(pattern: #"PERSON30-"#, options: [.caseInsensitive])

    private static let appDevRegex = try! NSRegularExpression(pattern: #"(xcode|visual studio|vscode|cursor|antigravity|pycharm|intellij|idea|webstorm|goland|datagrip|clion|rider|apifox|postman|terminal|iterm|warp|windterm|docker|github|sourcetree|charles|wireshark|proxyman|navicat|dbeaver|tableplus|android studio|simulator|devtools|wechatwebdevtools|hbuilder|sublime|neovim|alacritty|kitty|orbstack|redis|mongodb|mysql|switchhosts)"#, options: [.caseInsensitive])
    private static let appDesignRegex = try! NSRegularExpression(pattern: #"(figma|sketch|photoshop|illustrator|premiere|after effects|indesign|lightroom|blender|cinema 4d|canva|pixelmator|affinity|keynote|剪映|capcut|final cut|mastergo|即时设计|jsdesign|eagle|xmind|mindnode|procreate|davinci|screenflow)"#, options: [.caseInsensitive])
    private static let appMediaRegex = try! NSRegularExpression(pattern: #"(music|音乐|netease|网易云|spotify|qqmusic|酷狗|酷我|抖音|douyin|tiktok|bilibili|哔哩|爱奇艺|优酷|腾讯视频|vlc|iina|quicktime|podcast|播客|photos|照片|obs|garageband|logic pro|infuse|steam|epic|game)"#, options: [.caseInsensitive])
    private static let appCommonRegex = try! NSRegularExpression(pattern: #"(wechat|微信|dingtalk|钉钉|feishu|飞书|lark|qq|telegram|whatsapp|slack|discord|zoom|腾讯会议|teams|chrome|safari|arc|edge|firefox|brave|opera|浏览器|豆包|doubao|clash|shadowrocket|surge|v2ray|mihomo|flclash|mail|邮件|messages|信息|facetime|chatgpt|claude|kimi|deepseek)"#, options: [.caseInsensitive])
    private static let appEffRegex = try! NSRegularExpression(pattern: #"(notion|obsidian|typora|bear|logseq|notes|备忘录|calendar|日历|reminders|提醒|excel|word|powerpoint|wps|office|numbers|pages|onenote|todesk|sunlogin|向日葵|uuremote|teamviewer|anydesk|raycast|alfred|vault|pdf|snipaste|pixpin|shottr|cleanmymac|keka|unarchiver|baidu|网盘|阿里云盘|夸克|迅雷|motrix|downie|1password|bitwarden|bob|沉浸式|翻译|dictionary|词典)"#, options: [.caseInsensitive])

    private static let folderColorRules: [(regex: NSRegularExpression, color: String)] = {
        let defs: [(String, String)] = [
            (#"应用|软件|程序|(?:^|[^a-z])apps?(?:[^a-z]|$)"#, "#6366f1"),
            (#"女声|女性|(?:^|[^a-z])female(?:[^a-z]|$)"#, "#ec4899"),
            (#"男声|男性|(?:^|[^a-z])male(?:[^a-z]|$)"#, "#3b82f6"),
            (#"视频|影片|录屏|剪辑|video|mp4|mov|mkv|avi|webm"#, "#f43f5e"),
            (#"音频|音色|语音|声音|配音|播客|audio|voice|mp3|wav|m4a|flac|aac|ogg"#, "#06b6d4"),
            (#"图片|图像|人像|形象|海报|照片|视觉|设计|figma|image|img|photo|jpg|jpeg|png|webp|svg"#, "#8b5cf6"),
            (#"文本|文案|文档|笔记|需求|方案|合同|协议|prd|doc|txt|md"#, "#10b981"),
            (#"表格|数据|统计|报表|预算|财务|excel|xls|csv|tsv"#, "#22c55e"),
            (#"密码|口令|隐私|保密|password|passwd|secret"#, "#f59e0b"),
            (#"api[\s_-]*key|apikey|密钥|凭据|token|cert|证书|(?:^|[^a-z])key(?:[^a-z]|$)"#, "#a855f7"),
            (#"服务器|主机|集群|节点|运维|server|vps|host|infra|ops"#, "#0ea5e9"),
            (#"代码|接口|脚本|前端|后端|工程|api|code|dev|sql|json"#, "#6366f1"),
            (#"测试|用例|计划|报告|质检|边界|压测|批测|验收|qa|test"#, "#14b8a6"),
            (#"压缩|备份|归档|安装包|zip|rar|7z|dmg|backup"#, "#94a3b8"),
            (#"pdf|演示|ppt|幻灯片"#, "#fb923c")
        ]
        return defs.compactMap { pat, col in
            guard let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]) else { return nil }
            return (re, col)
        }
    }()

    static let autoOrgSubColors: [String: String] = [
        "音频": "#06b6d4", "图片": "#818cf8", "视频": "#f43f5e",
        "测试音频": "#06b6d4", "测试图片": "#818cf8", "测试视频": "#f43f5e",
        "MP3": "#38bdf8", "WAV": "#14b8a6", "M4A": "#a855f7", "FLAC": "#f59e0b",
        "JPG": "#6366f1", "JPEG": "#6366f1", "PNG": "#ec4899", "WEBP": "#10b981",
        "MP4": "#f43f5e", "MOV": "#fb923c",
        "男声": "#3b82f6", "男性": "#3b82f6", "女声": "#ec4899", "女性": "#ec4899",
        "批测30人音色": "#a855f7", "新增30形象": "#a855f7",
        "自动化与接口语音": "#10b981", "边界与质检样本": "#f59e0b", "其他数字人音色": "#818cf8"
    ]

    static let person20GenderHint: [String: String] = [
        "01": "male", "02": "male", "03": "male", "04": "female", "05": "female",
        "06": "male", "07": "male", "08": "male", "09": "female", "10": "male",
        "11": "female", "12": "female", "13": "female", "14": "female", "15": "female",
        "16": "female", "17": "female", "18": "female", "19": "female", "20": "female"
    ]

    static let prefixGenderHint: [String: String] = [
        "01": "female", "02": "female", "03": "male", "04": "male", "06": "male", "07": "male",
        "08": "female", "09": "female", "12": "male", "17": "female", "18": "female",
        "22": "female", "24": "female", "25": "female", "26": "female", "27": "female"
    ]

    // MARK: - 目录路径（支持运行时动态切换至 iCloud Drive / 外置盘 / 任意本地目录）
    static let customStoreDirDefaultsKey = "VBPrefVaultCustomStoreDir"

    let homeDir: String
    let desktopDir: String
    private(set) var storeDir: String
    private(set) var filesDir: String
    private(set) var thumbsDir: String
    private(set) var qlPreviewRoot: String
    private(set) var indexPath: String
    private(set) var foldersPath: String
    let vaultBarAppsMetaPath: String

    /// 供进程内安全锁模块注入实时锁态回调（默认未锁定，保持独立测试驱动零耦合）
    var isVaultLockedCheck: (() -> Bool)? = nil

    /// QA 专家模式开关（默认关闭；通用用户采用中性「音频/图片/视频」与按格式归类，不暴露内部 QA 术语）
    static var isQAExpertModeEnabled: Bool {
        UserDefaults.standard.bool(forKey: "VBPrefQAExpertMode")
    }

    var qaExpertMode: Bool { Self.isQAExpertModeEnabled }

    // MARK: - 内存状态（均由 storeQueue 串行保护）
    let storeQueue = DispatchQueue(label: "com.vault.bar.store.engine")
    var libraryItems: [[String: Any]] = []
    var libraryFolders: [[String: Any]] = []
    private var loaded: Bool = false
    private var indexDirty: Bool = false
    private var foldersDirty: Bool = false
    private var saveWorkItem: DispatchWorkItem?
    var twoWaySyncEnabled: Bool = true
    var syncRevision: Int = 1
    var syncEventSeq: Int = 0
    var recentSyncEvents: [[String: Any]] = []
    private var selfSyncWriteAt: [String: Int64] = [:]

    private var cachedThumbCount: Int = 0
    private var cachedThumbCountAt: Int64 = 0
    private var cachedVaultBarMeta: [String: Any] = [:]
    private var cachedVaultBarMetaAt: Int64 = 0

    private var syncTimer: DispatchSourceTimer?
    private var cachePruneScheduled = false

    private init() {
        let home = URL(fileURLWithPath: NSHomeDirectory()).resolvingSymlinksInPath().path
        self.homeDir = home
        self.desktopDir = (home as NSString).appendingPathComponent("Desktop")
        self.vaultBarAppsMetaPath = (home as NSString).appendingPathComponent("Library/Application Support/VaultBar/apps-meta.json")

        let resolvedStore = Self.resolveStoreDirectory(home: home)
        self.storeDir = resolvedStore
        self.filesDir = (resolvedStore as NSString).appendingPathComponent("files")
        self.thumbsDir = (resolvedStore as NSString).appendingPathComponent(".thumbs")
        self.qlPreviewRoot = (self.thumbsDir as NSString).appendingPathComponent("qlpreview")
        self.indexPath = (resolvedStore as NSString).appendingPathComponent("index.json")
        self.foldersPath = (resolvedStore as NSString).appendingPathComponent("folders.json")
    }

    private static func resolveStoreDirectory(home: String) -> String {
        let fm = FileManager.default
        if let envStore = ProcessInfo.processInfo.environment["VAULT_STORE_DIR"], !envStore.isEmpty {
            let p = URL(fileURLWithPath: envStore).resolvingSymlinksInPath().path
            try? fm.createDirectory(atPath: p, withIntermediateDirectories: true)
            return p
        }
        if let custom = UserDefaults.standard.string(forKey: customStoreDirDefaultsKey), !custom.isEmpty {
            try? fm.createDirectory(atPath: custom, withIntermediateDirectories: true)
            return URL(fileURLWithPath: custom).resolvingSymlinksInPath().path
        }
        let bundleParent = URL(fileURLWithPath: Bundle.main.bundlePath).deletingLastPathComponent().path
        let grandParent = URL(fileURLWithPath: bundleParent).deletingLastPathComponent().path
        let appSupportStore = (home as NSString).appendingPathComponent("Library/Application Support/Vault 文件库/vault-store")
        let scratchStore = (home as NSString).appendingPathComponent(".gemini/antigravity/scratch/local-file-vault/vault-store")

        let candidates = [
            (bundleParent as NSString).appendingPathComponent("vault-store"),
            (grandParent as NSString).appendingPathComponent("vault-store"),
            appSupportStore,
            scratchStore
        ]
        for cand in candidates {
            if fm.fileExists(atPath: cand) {
                return URL(fileURLWithPath: cand).resolvingSymlinksInPath().path
            }
        }
        try? fm.createDirectory(atPath: appSupportStore, withIntermediateDirectories: true)
        return URL(fileURLWithPath: appSupportStore).resolvingSymlinksInPath().path
    }

    /// 运行时动态切换 Vault 存储根目录（支持迁往 iCloud Drive / 外置硬盘；可选自动拷贝现有库文件）
    func switchStoreDirectory(to newDirPath: String, migrateExisting: Bool) throws {
        let fm = FileManager.default
        try fm.createDirectory(atPath: newDirPath, withIntermediateDirectories: true)
        let resolvedNew = URL(fileURLWithPath: newDirPath).resolvingSymlinksInPath().path

        try storeQueue.sync {
            flushIndexSyncLocked()
            let oldDir = self.storeDir
            if migrateExisting && oldDir != resolvedNew {
                for entry in ["index.json", "folders.json", "files"] {
                    let src = (oldDir as NSString).appendingPathComponent(entry)
                    let dst = (resolvedNew as NSString).appendingPathComponent(entry)
                    if fm.fileExists(atPath: src) && !fm.fileExists(atPath: dst) {
                        try fm.copyItem(atPath: src, toPath: dst)
                    }
                }
            }
            UserDefaults.standard.set(resolvedNew, forKey: Self.customStoreDirDefaultsKey)
            self.applyStoreDirectoryPathsLocked(resolvedNew)
            self.loadIndexLocked()
            self.loaded = true
            self.syncRevision += 1
        }
    }

    func resetStoreDirectoryToDefault() {
        UserDefaults.standard.removeObject(forKey: Self.customStoreDirDefaultsKey)
        let defPath = Self.resolveStoreDirectory(home: homeDir)
        storeQueue.sync {
            flushIndexSyncLocked()
            applyStoreDirectoryPathsLocked(defPath)
            loadIndexLocked()
            loaded = true
            syncRevision += 1
        }
    }

    private func applyStoreDirectoryPathsLocked(_ resolvedStore: String) {
        self.storeDir = resolvedStore
        self.filesDir = (resolvedStore as NSString).appendingPathComponent("files")
        self.thumbsDir = (resolvedStore as NSString).appendingPathComponent(".thumbs")
        self.qlPreviewRoot = (self.thumbsDir as NSString).appendingPathComponent("qlpreview")
        self.indexPath = (resolvedStore as NSString).appendingPathComponent("index.json")
        self.foldersPath = (resolvedStore as NSString).appendingPathComponent("folders.json")
        self.cachedThumbCountAt = 0
    }

    /// 一键导出整个 Vault 文件库为可移植 .zip 完整归档（包含 index.json、folders.json 与全部 files/，自动排除可重建的 .thumbs 缓存）
    func exportFullBackupZip(to destURL: URL) throws -> Int64 {
        let currentStoreDir: String = storeQueue.sync {
            flushIndexSyncLocked()
            return self.storeDir
        }
        let fm = FileManager.default
        if fm.fileExists(atPath: destURL.path) {
            try fm.removeItem(at: destURL)
        }
        var args = ["-qr", destURL.path]
        var targets: [String] = []
        for name in ["index.json", "folders.json", "files"] {
            if fm.fileExists(atPath: (currentStoreDir as NSString).appendingPathComponent(name)) {
                targets.append(name)
            }
        }
        if targets.isEmpty {
            throw VaultHTTPError(status: 400, message: "当前 Vault 文件库为空，暂无可备份内容")
        }
        args.append(contentsOf: targets)
        let res = Self.runProcess("/usr/bin/zip", args: args, cwd: currentStoreDir, timeout: 120.0)
        guard res.status == 0, fm.fileExists(atPath: destURL.path) else {
            throw VaultHTTPError(status: 500, message: "生成备份压缩包失败")
        }
        var st = stat()
        return stat(destURL.path, &st) == 0 ? Int64(st.st_size) : 0
    }

    /// 从 .zip 完整备份一键恢复 Vault 文件库（先校验 index.json 合法性并自动留存恢复前快照，绝不损坏现有数据）
    func restoreFromBackupZip(from zipURL: URL) throws -> Int {
        let fm = FileManager.default
        guard fm.fileExists(atPath: zipURL.path) else {
            throw VaultHTTPError(status: 404, message: "备份文件不存在")
        }
        let tmpDir = (NSTemporaryDirectory() as NSString).appendingPathComponent("vault_restore_\(getpid())_\(Self.nowMs())")
        defer { try? fm.removeItem(atPath: tmpDir) }
        try fm.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)

        let unz = Self.runProcess("/usr/bin/unzip", args: ["-oq", zipURL.path, "-d", tmpDir], timeout: 120.0)
        guard unz.status == 0 else {
            throw VaultHTTPError(status: 400, message: "无法解压该备份压缩包")
        }

        let extractedIndex = (tmpDir as NSString).appendingPathComponent("index.json")
        guard fm.fileExists(atPath: extractedIndex),
              let idxData = try? Data(contentsOf: URL(fileURLWithPath: extractedIndex)),
              let parsed = try? JSONSerialization.jsonObject(with: idxData) as? [[String: Any]] else {
            throw VaultHTTPError(status: 400, message: "不是有效的 Vault 备份包（缺少合法的 index.json）")
        }

        try storeQueue.sync {
            flushIndexSyncLocked()
            let targetDir = self.storeDir
            let backupBeforeRestore = "\(targetDir)_pre_restore_\(Self.nowMs())"
            try? fm.createDirectory(atPath: backupBeforeRestore, withIntermediateDirectories: true)

            for entry in ["index.json", "folders.json", "files"] {
                let dst = (targetDir as NSString).appendingPathComponent(entry)
                let bak = (backupBeforeRestore as NSString).appendingPathComponent(entry)
                if fm.fileExists(atPath: dst) {
                    try? fm.moveItem(atPath: dst, toPath: bak)
                }
                let src = (tmpDir as NSString).appendingPathComponent(entry)
                if fm.fileExists(atPath: src) {
                    try fm.copyItem(atPath: src, toPath: dst)
                }
            }
            if fm.fileExists(atPath: self.thumbsDir) {
                try? fm.removeItem(atPath: self.thumbsDir)
            }
            ensureStoreDirs()
            loadIndexLocked()
            loaded = true
            syncRevision += 1
        }
        return parsed.count
    }

    /// 定位静态 Web 资源目录（开发期优先仓库目录，正式包回退 Bundle Resources/web 或 Resources/server）
    func resolveWebAssetsDir() -> String {
        let fm = FileManager.default
        let bundleParent = URL(fileURLWithPath: Bundle.main.bundlePath).deletingLastPathComponent().path
        let grandParent = URL(fileURLWithPath: bundleParent).deletingLastPathComponent().path
        var cands: [String] = []
        if let envDir = ProcessInfo.processInfo.environment["VAULT_PROJECT_DIR"], !envDir.isEmpty {
            cands.append(envDir)
        }
        cands.append(bundleParent)
        cands.append(grandParent)
        if let resPath = Bundle.main.resourcePath {
            cands.append((resPath as NSString).appendingPathComponent("web"))
            cands.append((resPath as NSString).appendingPathComponent("server"))
        }
        cands.append((homeDir as NSString).appendingPathComponent(".gemini/antigravity/scratch/local-file-vault"))
        for dir in cands {
            if fm.fileExists(atPath: (dir as NSString).appendingPathComponent("index.html")) {
                return dir
            }
        }
        return Bundle.main.resourcePath ?? bundleParent
    }

    // MARK: - 生命周期与定时任务
    func ensureLoaded() {
        storeQueue.sync {
            if !loaded {
                loadIndexLocked()
                loaded = true
            }
        }
    }

    func reloadFromDisk() {
        storeQueue.sync {
            loadIndexLocked()
            loaded = true
        }
    }

    func startBackgroundTasks() {
        storeQueue.sync {
            // 每次唤醒服务时重载磁盘索引，确保外部离线写入（如 CLI 归档）立即可见
            loadIndexLocked()
            loaded = true

            if syncTimer == nil {
                let t = DispatchSource.makeTimerSource(queue: storeQueue)
                t.schedule(deadline: .now() + 3.5, repeating: 3.5, leeway: .milliseconds(300))
                t.setEventHandler { [weak self] in
                    self?.runDesktopToVaultSyncPassLocked()
                }
                t.resume()
                syncTimer = t
            }
            if !cachePruneScheduled {
                cachePruneScheduled = true
                DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 5.0) { [weak self] in
                    self?.pruneThumbCacheBudget()
                }
            }
        }
    }

    func stopBackgroundTasksAndFlush() {
        storeQueue.sync {
            syncTimer?.cancel()
            syncTimer = nil
            flushIndexSyncLocked()
        }
    }

    // MARK: - 基础工具方法
    static func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000.0)
    }

    static func generateId(byteCount: Int = 8) -> String {
        var bytes = [UInt8](repeating: 0, count: byteCount)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func isSafeId(_ id: String) -> Bool {
        let range = NSRange(location: 0, length: (id as NSString).length)
        return safeIdRegex.firstMatch(in: id, range: range) != nil
    }

    static func assertSafeId(_ id: String) throws -> String {
        guard isSafeId(id) else {
            throw VaultHTTPError(status: 403, message: "非法文件 ID")
        }
        return id
    }

    static func resolveInside(baseDir: String, segments: String...) throws -> String {
        let baseURL = URL(fileURLWithPath: baseDir).standardizedFileURL
        var targetURL = baseURL
        for seg in segments {
            targetURL.appendPathComponent(seg)
        }
        let basePath = baseURL.path
        let targetPath = targetURL.standardizedFileURL.path
        if targetPath != basePath && !targetPath.hasPrefix(basePath + "/") {
            throw VaultHTTPError(status: 403, message: "非法路径访问")
        }
        return targetPath
    }

    static func sanitizeFilename(_ rawName: String) -> String {
        var name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
        if let last = name.split(separator: "/").last {
            name = String(last)
        } else {
            name = ""
        }
        name = String(name.unicodeScalars.filter { $0.value >= 0x20 && $0.value != 0x7f })
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if name.isEmpty || name == "." || name == ".." {
            name = "unnamed_\(nowMs())"
        }
        return name
    }

    static func sanitizeFolderName(_ raw: String) -> String {
        let replaced = raw.unicodeScalars.map { sc -> Character in
            if sc == "\r" || sc == "\n" || sc == "\t" || sc == "\0" || sc == "/" || sc == "\\" {
                return " "
            }
            return Character(sc)
        }
        let collapsed = String(replaced)
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespaces)
        if collapsed.isEmpty || collapsed == "." || collapsed == ".." { return "" }
        return String(collapsed.prefix(80))
    }

    static func getExt(_ filename: String) -> String {
        let base = (filename as NSString).lastPathComponent
        let lower = base.lowercased()
        if lower == "dockerfile" || lower == "makefile" { return lower }
        guard let dot = base.lastIndex(of: "."), dot != base.startIndex else { return "" }
        let after = base.index(after: dot)
        if after == base.endIndex { return "" }
        return String(base[after...]).lowercased()
    }

    static func getCategory(_ ext: String) -> String {
        let e = ext.lowercased()
        for cat in categories {
            if let set = categoryExtMap[cat], set.contains(e) {
                return cat
            }
        }
        return "其他"
    }

    static func isEditableExt(_ ext: String) -> Bool {
        editableExts.contains(ext.lowercased())
    }

    static func isXlsxEditable(_ ext: String) -> Bool {
        let e = ext.lowercased()
        return e == "xlsx" || e == "xlsm"
    }

    static func getMime(_ filename: String) -> String {
        let ext = getExt(filename)
        if let m = mimeMap[ext] { return m }
        if isEditableExt(ext) { return "text/plain; charset=utf-8" }
        return "application/octet-stream"
    }

    static func inferSmartTags(_ filename: String) -> [String] {
        let base = (filename as NSString).lastPathComponent
        let ns = base as NSString
        let range = NSRange(location: 0, length: ns.length)
        var tags: [String] = []
        var seen = Set<String>()
        for rule in smartTagRules {
            if rule.regex.firstMatch(in: base, range: range) != nil, seen.insert(rule.tag).inserted {
                tags.append(rule.tag)
            }
        }
        if let m = compactDateTagRegex.firstMatch(in: base, range: range) {
            let y = ns.substring(with: m.range(at: 1))
            let mo = Int(ns.substring(with: m.range(at: 2))) ?? 0
            if mo > 0 {
                let dt = "\(y)年\(mo)月"
                if seen.insert(dt).inserted { tags.append(dt) }
            }
        } else if let m = sepDateTagRegex.firstMatch(in: base, range: range) {
            let y = ns.substring(with: m.range(at: 1))
            let mo = Int(ns.substring(with: m.range(at: 2))) ?? 0
            if mo > 0 {
                let dt = "\(y)年\(mo)月"
                if seen.insert(dt).inserted { tags.append(dt) }
            }
        }
        return tags
    }

    static func hashData(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    static func hashFile(atPath path: String) -> String? {
        guard let fh = FileHandle(forReadingAtPath: path) else { return nil }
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

    static func writeFileAtomic(toPath targetPath: String, data: Data) throws {
        let fm = FileManager.default
        let dir = (targetPath as NSString).deletingLastPathComponent
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let tmpPath = "\(targetPath).tmp.\(getpid()).\(nowMs()).\(generateId(byteCount: 3))"
        try data.write(to: URL(fileURLWithPath: tmpPath))
        if rename(tmpPath, targetPath) != 0 {
            try? fm.removeItem(atPath: tmpPath)
            throw VaultHTTPError(status: 500, message: "原子写入文件失败")
        }
    }

    static func copyFileSmart(from src: String, to dest: String) throws {
        let fm = FileManager.default
        let dir = (dest as NSString).deletingLastPathComponent
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        if fm.fileExists(atPath: dest) {
            try fm.removeItem(atPath: dest)
        }
        // APFS 写时零拷贝 clonefile，失败则自动回退常规拷贝
        if clonefile(src, dest, 0) == 0 {
            return
        }
        try fm.copyItem(atPath: src, toPath: dest)
    }

    static func formatDateCompact(_ date: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d%02d%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    static func formatVersionFile(_ v: Int) -> String {
        String(format: "v%04d", v)
    }

    static func runProcess(_ executable: String, args: [String], cwd: String? = nil, timeout: TimeInterval = 20.0) -> (status: Int32, stdout: Data, stderr: Data) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = args
        if let cwd = cwd {
            proc.currentDirectoryURL = URL(fileURLWithPath: cwd)
        }
        let outPipe = Pipe()
        let errPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = errPipe

        var outData = Data()
        var errData = Data()
        let grp = DispatchGroup()

        do {
            try proc.run()
        } catch {
            return (-1, Data(), Data())
        }

        grp.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            grp.leave()
        }
        grp.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            errData = errPipe.fileHandleForReading.readDataToEndOfFile()
            grp.leave()
        }

        let deadline = Date().addingTimeInterval(timeout)
        while proc.isRunning && Date() < deadline {
            Thread.sleep(forTimeInterval: 0.02)
        }
        if proc.isRunning {
            proc.terminate()
            Thread.sleep(forTimeInterval: 0.05)
            if proc.isRunning { kill(proc.processIdentifier, SIGKILL) }
        }
        _ = grp.wait(timeout: .now() + 2.0)
        return (proc.terminationStatus, outData, errData)
    }

    func ensureStoreDirs() {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: storeDir, withIntermediateDirectories: true)
        try? fm.createDirectory(atPath: filesDir, withIntermediateDirectories: true)
        try? fm.createDirectory(atPath: thumbsDir, withIntermediateDirectories: true)
    }

    func getItemDir(_ id: String) throws -> String {
        _ = try Self.assertSafeId(id)
        return try Self.resolveInside(baseDir: filesDir, segments: id)
    }

    func getItemFilePath(_ item: [String: Any]) throws -> String {
        let id = (item["id"] as? String) ?? ""
        let name = (item["name"] as? String) ?? ""
        let dir = try getItemDir(id)
        let safe = Self.sanitizeFilename(name)
        return try Self.resolveInside(baseDir: dir, segments: safe)
    }

    func getVersionsDir(_ id: String) throws -> String {
        let dir = try getItemDir(id)
        return try Self.resolveInside(baseDir: dir, segments: ".versions")
    }

    func getVersionPath(_ id: String, v: Int) throws -> String {
        guard v >= 1 && v <= 999999 else {
            throw VaultHTTPError(status: 400, message: "无效的版本号")
        }
        let vDir = try getVersionsDir(id)
        return try Self.resolveInside(baseDir: vDir, segments: Self.formatVersionFile(v))
    }

    // MARK: - 缩略图计数与预算清理
    func getCachedThumbCount(forceRefresh: Bool) -> Int {
        let now = Self.nowMs()
        if !forceRefresh && now - cachedThumbCountAt < 30_000 {
            return cachedThumbCount
        }
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: thumbsDir)) ?? []
        cachedThumbCount = entries.count
        cachedThumbCountAt = now
        return cachedThumbCount
    }

    func invalidateThumbCountCache() {
        cachedThumbCountAt = 0
    }

    func removeThumbForId(_ id: String) {
        guard Self.isSafeId(id) else { return }
        let fm = FileManager.default
        if let entries = try? fm.contentsOfDirectory(atPath: thumbsDir) {
            for f in entries {
                if f == "\(id).jpg" || f.hasPrefix("\(id)_") || f.contains("_\(id)_") || f == "v3_app_\(id).png" {
                    if let tp = try? Self.resolveInside(baseDir: thumbsDir, segments: f) {
                        try? fm.removeItem(atPath: tp)
                    }
                }
            }
        }
        if let qlEntries = try? fm.contentsOfDirectory(atPath: qlPreviewRoot) {
            for f in qlEntries where f.hasPrefix("\(id)_") || f.contains("_\(id)_") {
                if let qp = try? Self.resolveInside(baseDir: qlPreviewRoot, segments: f) {
                    try? fm.removeItem(atPath: qp)
                }
            }
        }
        cachedThumbCountAt = 0
    }

    func pruneThumbCacheBudget() {
        let fm = FileManager.default
        guard fm.fileExists(atPath: thumbsDir) else { return }
        let maxBytes: Int64 = 64 * 1024 * 1024
        let maxAge: TimeInterval = 14 * 24 * 3600
        let now = Date()
        var entries: [(path: String, size: Int64, mtime: Date)] = []
        var totalBytes: Int64 = 0

        if let names = try? fm.contentsOfDirectory(atPath: thumbsDir) {
            for name in names {
                guard let full = try? Self.resolveInside(baseDir: thumbsDir, segments: name),
                      let attrs = try? fm.attributesOfItem(atPath: full) else { continue }
                let type = attrs[.type] as? FileAttributeType
                let mtime = (attrs[.modificationDate] as? Date) ?? now
                if type == .typeRegular {
                    let sz = (attrs[.size] as? NSNumber)?.int64Value ?? 0
                    entries.append((full, sz, mtime))
                    totalBytes += sz
                } else if type == .typeDirectory && name == "qlpreview" {
                    if let subs = try? fm.contentsOfDirectory(atPath: full) {
                        for sub in subs {
                            if let subPath = try? Self.resolveInside(baseDir: full, segments: sub),
                               let sAttrs = try? fm.attributesOfItem(atPath: subPath),
                               let sm = sAttrs[.modificationDate] as? Date,
                               now.timeIntervalSince(sm) > maxAge {
                                try? fm.removeItem(atPath: subPath)
                            }
                        }
                    }
                }
            }
        }
        entries.sort { $0.mtime < $1.mtime }
        for ent in entries {
            if now.timeIntervalSince(ent.mtime) > maxAge || totalBytes > maxBytes {
                try? fm.removeItem(atPath: ent.path)
                totalBytes -= ent.size
            }
        }
        cachedThumbCountAt = 0
    }

    // MARK: - 索引加载与原子持久化
    private func loadIndexLocked() {
        ensureStoreDirs()
        let fm = FileManager.default

        if fm.fileExists(atPath: indexPath),
           let data = try? Data(contentsOf: URL(fileURLWithPath: indexPath)),
           let parsed = try? JSONSerialization.jsonObject(with: data) {
            if let arr = parsed as? [[String: Any]] {
                libraryItems = arr
            } else if let dict = parsed as? [String: Any], let arr = dict["items"] as? [[String: Any]] {
                libraryItems = arr
            } else {
                libraryItems = []
            }
            var healed = false
            for i in 0..<libraryItems.count {
                let it = libraryItems[i]
                let kind = (it["kind"] as? String) ?? ""
                let from = (it["from"] as? String) ?? ""
                let ext = (it["ext"] as? String) ?? ""
                if kind == "app" || from == "app" || ext == "app" || ext == "lnk" {
                    if kind != "app" {
                        libraryItems[i]["kind"] = "app"
                        healed = true
                    }
                    if ((it["appPath"] as? String) ?? "").isEmpty,
                       let sp = it["srcPath"] as? String, !sp.isEmpty {
                        libraryItems[i]["appPath"] = sp
                        healed = true
                    }
                }
            }
            if healed { indexDirty = true }
        } else {
            libraryItems = []
        }

        if fm.fileExists(atPath: foldersPath),
           let data = try? Data(contentsOf: URL(fileURLWithPath: foldersPath)),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            libraryFolders = arr
        } else {
            libraryFolders = []
        }
    }

    func flushIndexSyncLocked() {
        saveWorkItem?.cancel()
        saveWorkItem = nil

        if indexDirty || !FileManager.default.fileExists(atPath: indexPath) {
            let clean: [[String: Any]] = libraryItems.map { it in
                var rec: [String: Any] = [
                    "id": it["id"] ?? "",
                    "name": it["name"] ?? "",
                    "ext": it["ext"] ?? "",
                    "size": it["size"] ?? 0,
                    "hash": it["hash"] ?? "",
                    "createdAt": it["createdAt"] ?? Self.nowMs(),
                    "updatedAt": it["updatedAt"] ?? Self.nowMs(),
                    "starred": (it["starred"] as? Bool) ?? false,
                    "trashed": (it["trashed"] as? Bool) ?? false,
                    "trashedAt": it["trashedAt"] ?? NSNull(),
                    "from": (it["from"] as? String) ?? "upload",
                    "srcPath": (it["srcPath"] as? String) ?? "",
                    "localPath": (it["localPath"] as? String) ?? "",
                    "folderId": it["folderId"] ?? NSNull(),
                    "desktopIno": it["desktopIno"] ?? NSNull(),
                    "desktopMtime": it["desktopMtime"] ?? NSNull(),
                    "suiteKey": (it["suiteKey"] as? String) ?? "",
                    "links": (it["links"] as? [String]) ?? [],
                    "note": (it["note"] as? String) ?? "",
                    "tags": (it["tags"] as? [String]) ?? [],
                    "versions": (it["versions"] as? NSNumber)?.intValue ?? 1,
                    "history": (it["history"] as? [[String: Any]]) ?? [],
                    "syncedAt": it["syncedAt"] ?? NSNull(),
                    "syncedTo": (it["syncedTo"] as? String) ?? ""
                ]
                if let k = it["kind"] as? String, !k.isEmpty { rec["kind"] = k }
                if let ap = it["appPath"] as? String, !ap.isEmpty { rec["appPath"] = ap }
                if let av = it["appVersion"] as? String, !av.isEmpty { rec["appVersion"] = av }
                if let bi = it["bundleId"] as? String, !bi.isEmpty { rec["bundleId"] = bi }
                return rec
            }
            if let data = try? JSONSerialization.data(withJSONObject: clean, options: [.prettyPrinted]) {
                try? Self.writeFileAtomic(toPath: indexPath, data: data)
                indexDirty = false
            }
        }

        if foldersDirty {
            let cleanF: [[String: Any]] = libraryFolders.map { f in
                var rec: [String: Any] = [
                    "id": f["id"] ?? "",
                    "name": f["name"] ?? "",
                    "parentId": f["parentId"] ?? NSNull(),
                    "color": (f["color"] as? String) ?? "#818cf8",
                    "createdAt": f["createdAt"] ?? Self.nowMs()
                ]
                if let starred = f["starred"] as? Bool {
                    rec["starred"] = starred
                }
                return rec
            }
            if let data = try? JSONSerialization.data(withJSONObject: cleanF, options: [.prettyPrinted]) {
                try? Self.writeFileAtomic(toPath: foldersPath, data: data)
                foldersDirty = false
            }
        }
    }

    func scheduleSaveIndexLocked() {
        indexDirty = true
        scheduleFlushLocked()
    }

    func scheduleSaveFoldersLocked() {
        foldersDirty = true
        scheduleFlushLocked()
    }

    private func scheduleFlushLocked() {
        saveWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.flushIndexSyncLocked()
        }
        saveWorkItem = work
        storeQueue.asyncAfter(deadline: .now() + 0.1, execute: work)
    }

    // MARK: - 双向同步与本地路径安全解析
    func pushSyncEventLocked(_ ev: [String: Any]) {
        syncEventSeq += 1
        var copy = ev
        copy["seq"] = syncEventSeq
        copy["at"] = Self.nowMs()
        recentSyncEvents.append(copy)
        if recentSyncEvents.count > 30 {
            recentSyncEvents.removeFirst(recentSyncEvents.count - 30)
        }
    }

    func isSafeLocalUserPath(_ p: String) -> Bool {
        if p.isEmpty { return false }
        let resolved = URL(fileURLWithPath: p).standardizedFileURL.path
        if resolved != homeDir && !resolved.hasPrefix(homeDir + "/") { return false }
        if resolved == storeDir || resolved.hasPrefix(storeDir + "/") { return false }
        let range = NSRange(location: 0, length: (resolved as NSString).length)
        if Self.unsafeLocalDirRegex.firstMatch(in: resolved, range: range) != nil { return false }
        return true
    }

    func formatLocalDisplayPath(_ fullPath: String) -> String {
        if fullPath.isEmpty { return "" }
        let resolved = URL(fileURLWithPath: fullPath).standardizedFileURL.path
        if resolved.hasPrefix(homeDir + "/") {
            let rel = String(resolved.dropFirst(homeDir.count + 1))
            return "~/\(rel)"
        }
        return resolved
    }

    func getLinkedDesktopRel(_ item: [String: Any]) -> String {
        if (item["trashed"] as? Bool) == true { return "" }
        if let lp = item["localPath"] as? String, !lp.isEmpty, isSafeLocalUserPath(lp) {
            return formatLocalDisplayPath(lp)
        }
        if (item["from"] as? String) == "desktop", let sp = item["srcPath"] as? String, !sp.isEmpty {
            return sp.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        if let st = item["syncedTo"] as? String, !st.isEmpty {
            return st.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        }
        return ""
    }

    func resolveLinkedDesktopPath(_ item: [String: Any]) -> (rel: String, displayPath: String, fullPath: String)? {
        if (item["trashed"] as? Bool) == true { return nil }
        if let lp = item["localPath"] as? String, !lp.isEmpty, isSafeLocalUserPath(lp) {
            let full = URL(fileURLWithPath: lp).standardizedFileURL.path
            let disp = formatLocalDisplayPath(full)
            return (disp, disp, full)
        }
        let rel: String
        if (item["from"] as? String) == "desktop", let sp = item["srcPath"] as? String, !sp.isEmpty {
            rel = sp.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else if let st = item["syncedTo"] as? String, !st.isEmpty {
            rel = st.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        } else {
            return nil
        }
        guard let full = try? Self.resolveInside(baseDir: desktopDir, segments: rel) else { return nil }
        return (rel, formatLocalDisplayPath(full), full)
    }

    private func pickBestMatchingLocalFile(candidates: [String], expectedSize: Int64?, expectedHash: String?, relHint: String) -> (fullPath: String, ino: UInt64, mtimeMs: Double, displayPath: String)? {
        let cleanRel = relHint.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
        let docsDir = (homeDir as NSString).appendingPathComponent("Documents")
        let dlDir = (homeDir as NSString).appendingPathComponent("Downloads")

        var scored: [(fullPath: String, ino: UInt64, mtimeMs: Double, score: Int)] = []
        for fullPath in candidates {
            var lst = stat()
            guard lstat(fullPath, &lst) == 0 else { continue }
            let mode = lst.st_mode & S_IFMT
            if mode == S_IFLNK || mode != S_IFREG { continue }
            if let exp = expectedSize, Int64(lst.st_size) != exp { continue }
            var score = 0
            let norm = fullPath.lowercased()
            if !cleanRel.isEmpty && norm.hasSuffix("/\(cleanRel)") { score += 120 }
            else if !cleanRel.isEmpty && norm.contains("/\(cleanRel)/") { score += 80 }
            if fullPath.hasPrefix(desktopDir + "/") { score += 30 }
            else if fullPath.hasPrefix(docsDir + "/") { score += 20 }
            else if fullPath.hasPrefix(dlDir + "/") { score += 15 }
            let mtimeMs = Double(lst.st_mtimespec.tv_sec) * 1000.0 + Double(lst.st_mtimespec.tv_nsec) / 1_000_000.0
            scored.append((fullPath, UInt64(lst.st_ino), mtimeMs, score))
        }
        scored.sort { $0.score > $1.score }
        for cand in scored.prefix(12) {
            if let expHash = expectedHash, !expHash.isEmpty {
                if Self.hashFile(atPath: cand.fullPath) == expHash {
                    return (cand.fullPath, cand.ino, cand.mtimeMs, formatLocalDisplayPath(cand.fullPath))
                }
            } else {
                return (cand.fullPath, cand.ino, cand.mtimeMs, formatLocalDisplayPath(cand.fullPath))
            }
        }
        return nil
    }

    func locateLocalSourceFile(fileName: String, expectedSize: Int64?, expectedHash: String?, relHint: String, allowSpotlight: Bool = true) -> (fullPath: String, ino: UInt64, mtimeMs: Double, displayPath: String)? {
        guard !fileName.isEmpty else { return nil }
        var candidates: [String] = []
        var seen = Set<String>()
        func addCand(_ p: String) {
            if p.isEmpty { return }
            let r = URL(fileURLWithPath: p).standardizedFileURL.path
            if !seen.contains(r) && isSafeLocalUserPath(r) {
                seen.insert(r)
                candidates.append(r)
            }
        }
        let cleanRel = relHint.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let roots = [
            desktopDir,
            (homeDir as NSString).appendingPathComponent("Documents"),
            (homeDir as NSString).appendingPathComponent("Downloads")
        ]
        for root in roots {
            if !cleanRel.isEmpty {
                addCand((root as NSString).appendingPathComponent(cleanRel))
                if !cleanRel.hasSuffix("/\(fileName)") && cleanRel != fileName {
                    addCand(((root as NSString).appendingPathComponent(cleanRel) as NSString).appendingPathComponent(fileName))
                }
            }
            addCand((root as NSString).appendingPathComponent(fileName))
        }
        if let quick = pickBestMatchingLocalFile(candidates: candidates, expectedSize: expectedSize, expectedHash: expectedHash, relHint: relHint) {
            return quick
        }
        guard allowSpotlight else { return nil }

        let escaped = fileName.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        let res = Self.runProcess("/usr/bin/mdfind", args: ["-onlyin", homeDir, "kMDItemFSName == \"\(escaped)\""], timeout: 2.0)
        if res.status == 0, let out = String(data: res.stdout, encoding: .utf8) {
            for line in out.split(whereSeparator: \.isNewline) {
                addCand(String(line).trimmingCharacters(in: .whitespaces))
            }
        }
        return pickBestMatchingLocalFile(candidates: candidates, expectedSize: expectedSize, expectedHash: expectedHash, relHint: relHint)
    }

    func syncContentToDesktopLocked(itemIndex: Int, data: Data, prevHash: String?, prevSize: Int64?) -> (synced: Bool, displayPath: String) {
        guard twoWaySyncEnabled else { return (false, "") }
        var item = libraryItems[itemIndex]
        var target = resolveLinkedDesktopPath(item)
        if target == nil, let ph = prevHash, !ph.isEmpty {
            let name = (item["name"] as? String) ?? ""
            let src = (item["srcPath"] as? String) ?? ""
            if let found = locateLocalSourceFile(fileName: name, expectedSize: prevSize, expectedHash: ph, relHint: src) {
                item["localPath"] = found.fullPath
                item["desktopIno"] = found.ino
                item["desktopMtime"] = found.mtimeMs
                libraryItems[itemIndex] = item
                target = resolveLinkedDesktopPath(item)
            }
        }
        guard let tgt = target else { return (false, "") }
        var lst = stat()
        guard lstat(tgt.fullPath, &lst) == 0 else { return (false, "") }
        let mode = lst.st_mode & S_IFMT
        guard mode != S_IFLNK && mode == S_IFREG else { return (false, "") }

        let itemId = (item["id"] as? String) ?? ""
        selfSyncWriteAt[itemId] = Self.nowMs()
        do {
            try Self.writeFileAtomic(toPath: tgt.fullPath, data: data)
            var st = stat()
            if stat(tgt.fullPath, &st) == 0 {
                libraryItems[itemIndex]["localPath"] = tgt.fullPath
                libraryItems[itemIndex]["desktopIno"] = UInt64(st.st_ino)
                libraryItems[itemIndex]["desktopMtime"] = Double(st.st_mtimespec.tv_sec) * 1000.0 + Double(st.st_mtimespec.tv_nsec) / 1_000_000.0
                libraryItems[itemIndex]["syncedAt"] = Self.nowMs()
            }
            return (true, tgt.displayPath)
        } catch {
            return (false, "")
        }
    }

    func syncRenameToDesktopLocked(itemIndex: Int, newName: String) -> (synced: Bool, displayPath: String) {
        guard twoWaySyncEnabled else { return (false, "") }
        var item = libraryItems[itemIndex]
        var target = resolveLinkedDesktopPath(item)
        if target == nil {
            let name = (item["name"] as? String) ?? ""
            let sz = (item["size"] as? NSNumber)?.int64Value
            let hash = item["hash"] as? String
            let src = (item["srcPath"] as? String) ?? ""
            if let found = locateLocalSourceFile(fileName: name, expectedSize: sz, expectedHash: hash, relHint: src) {
                item["localPath"] = found.fullPath
                item["desktopIno"] = found.ino
                item["desktopMtime"] = found.mtimeMs
                libraryItems[itemIndex] = item
                target = resolveLinkedDesktopPath(item)
            }
        }
        guard let tgt = target else { return (false, "") }
        var lst = stat()
        guard lstat(tgt.fullPath, &lst) == 0 else { return (false, "") }
        let mode = lst.st_mode & S_IFMT
        guard mode != S_IFLNK && mode == S_IFREG else { return (false, "") }

        let dir = (tgt.fullPath as NSString).deletingLastPathComponent
        let nextFullPath = URL(fileURLWithPath: (dir as NSString).appendingPathComponent(Self.sanitizeFilename(newName))).standardizedFileURL.path
        guard isSafeLocalUserPath(nextFullPath), nextFullPath != tgt.fullPath else { return (false, "") }
        if FileManager.default.fileExists(atPath: nextFullPath) { return (false, "") }

        let itemId = (item["id"] as? String) ?? ""
        selfSyncWriteAt[itemId] = Self.nowMs()
        guard rename(tgt.fullPath, nextFullPath) == 0 else { return (false, "") }

        libraryItems[itemIndex]["localPath"] = nextFullPath
        if nextFullPath.hasPrefix(desktopDir + "/") {
            let nextRel = String(nextFullPath.dropFirst(desktopDir.count + 1))
            if (libraryItems[itemIndex]["from"] as? String) == "desktop" {
                libraryItems[itemIndex]["srcPath"] = nextRel
            }
            if !((libraryItems[itemIndex]["syncedTo"] as? String) ?? "").isEmpty {
                libraryItems[itemIndex]["syncedTo"] = nextRel
            }
        }
        var st = stat()
        if stat(nextFullPath, &st) == 0 {
            libraryItems[itemIndex]["desktopIno"] = UInt64(st.st_ino)
            libraryItems[itemIndex]["desktopMtime"] = Double(st.st_mtimespec.tv_sec) * 1000.0 + Double(st.st_mtimespec.tv_nsec) / 1_000_000.0
        }
        libraryItems[itemIndex]["syncedAt"] = Self.nowMs()
        return (true, formatLocalDisplayPath(nextFullPath))
    }

    func runDesktopToVaultSyncPassLocked() {
        guard twoWaySyncEnabled else { return }
        var changedAny = false
        let now = Self.nowMs()

        if selfSyncWriteAt.count > 32 {
            selfSyncWriteAt = selfSyncWriteAt.filter { now - $0.value <= 60_000 }
        }

        let fm = FileManager.default
        for i in 0..<libraryItems.count {
            let item = libraryItems[i]
            if (item["trashed"] as? Bool) == true { continue }
            guard let id = item["id"] as? String else { continue }
            if let lastSelf = selfSyncWriteAt[id], now - lastSelf < 2200 { continue }
            guard let target = resolveLinkedDesktopPath(item) else { continue }

            var lst = stat()
            if lstat(target.fullPath, &lst) == 0 {
                let mode = lst.st_mode & S_IFMT
                if mode == S_IFLNK || mode != S_IFREG { continue }
                let curIno = UInt64(lst.st_ino)
                let curMtime = Double(lst.st_mtimespec.tv_sec) * 1000.0 + Double(lst.st_mtimespec.tv_nsec) / 1_000_000.0
                let curSize = Int64(lst.st_size)
                if item["desktopIno"] == nil || item["desktopIno"] is NSNull {
                    libraryItems[i]["desktopIno"] = curIno
                }
                let oldMtime = (item["desktopMtime"] as? NSNumber)?.doubleValue ?? -1
                let oldSize = (item["size"] as? NSNumber)?.int64Value ?? -1
                if abs(oldMtime - curMtime) < 0.5 && curSize == oldSize { continue }

                guard let newHash = Self.hashFile(atPath: target.fullPath) else { continue }
                libraryItems[i]["desktopMtime"] = curMtime
                libraryItems[i]["desktopIno"] = curIno
                if newHash == (item["hash"] as? String) { continue }

                guard let vaultPath = try? getItemFilePath(item) else { continue }
                ensureInitialSnapshotLocked(itemIndex: i, filePath: vaultPath)
                try? Self.copyFileSmart(from: target.fullPath, to: vaultPath)

                let nextV = ((libraryItems[i]["versions"] as? NSNumber)?.intValue ?? 1) + 1
                let ext = ((item["ext"] as? String) ?? Self.getExt((item["name"] as? String) ?? "")).lowercased()
                if (Self.isEditableExt(ext) && curSize <= Self.maxEditBytes) || (Self.isXlsxEditable(ext) && curSize <= Self.maxXlsxEditBytes) {
                    if let vPath = try? getVersionPath(id, v: nextV) {
                        try? Self.copyFileSmart(from: vaultPath, to: vPath)
                    }
                }

                libraryItems[i]["size"] = curSize
                libraryItems[i]["hash"] = newHash
                libraryItems[i]["updatedAt"] = now
                libraryItems[i]["syncedAt"] = now
                libraryItems[i]["versions"] = nextV
                var hist = (libraryItems[i]["history"] as? [[String: Any]]) ?? []
                hist.append(["v": nextV, "size": curSize, "hash": newHash, "at": now, "fromDesktopSync": true])
                libraryItems[i]["history"] = hist
                pruneOldVersionsLocked(itemIndex: i)
                removeThumbForId(id)
                pushSyncEventLocked([
                    "type": "content",
                    "id": id,
                    "name": item["name"] ?? "",
                    "path": target.displayPath,
                    "versions": nextV
                ])
                changedAny = true
            } else if let trackedIno = (item["desktopIno"] as? NSNumber)?.uint64Value, trackedIno > 0 {
                let parentDir = (target.fullPath as NSString).deletingLastPathComponent
                guard let siblings = try? fm.contentsOfDirectory(atPath: parentDir) else { continue }
                for sib in siblings where !sib.hasPrefix(".") {
                    let candPath = (parentDir as NSString).appendingPathComponent(sib)
                    var cst = stat()
                    guard lstat(candPath, &cst) == 0 else { continue }
                    let cMode = cst.st_mode & S_IFMT
                    if cMode == S_IFLNK || cMode != S_IFREG { continue }
                    if UInt64(cst.st_ino) == trackedIno {
                        let oldName = (item["name"] as? String) ?? ""
                        let nextName = Self.sanitizeFilename(sib)
                        if nextName.isEmpty || nextName == oldName { break }
                        if let oldVaultPath = try? getItemFilePath(item),
                           let itemDir = try? getItemDir(id),
                           let newVaultPath = try? Self.resolveInside(baseDir: itemDir, segments: nextName),
                           fm.fileExists(atPath: oldVaultPath) {
                            _ = rename(oldVaultPath, newVaultPath)
                        }
                        libraryItems[i]["name"] = nextName
                        libraryItems[i]["ext"] = Self.getExt(nextName)
                        libraryItems[i]["localPath"] = candPath
                        if candPath.hasPrefix(desktopDir + "/") {
                            let nextRel = String(candPath.dropFirst(desktopDir.count + 1))
                            if (item["from"] as? String) == "desktop" { libraryItems[i]["srcPath"] = nextRel }
                            if !((item["syncedTo"] as? String) ?? "").isEmpty { libraryItems[i]["syncedTo"] = nextRel }
                        }
                        libraryItems[i]["updatedAt"] = now
                        libraryItems[i]["syncedAt"] = now
                        libraryItems[i]["desktopMtime"] = Double(cst.st_mtimespec.tv_sec) * 1000.0 + Double(cst.st_mtimespec.tv_nsec) / 1_000_000.0
                        var tags = (item["tags"] as? [String]) ?? []
                        var seen = Set(tags)
                        for t in Self.inferSmartTags(nextName) where seen.insert(t).inserted { tags.append(t) }
                        libraryItems[i]["tags"] = tags
                        removeThumbForId(id)
                        pushSyncEventLocked([
                            "type": "rename",
                            "id": id,
                            "oldName": oldName,
                            "name": nextName,
                            "path": formatLocalDisplayPath(candPath)
                        ])
                        changedAny = true
                        break
                    }
                }
            }
        }

        if changedAny {
            syncRevision += 1
            scheduleSaveIndexLocked()
        }
    }

    // MARK: - 版本管理
    func ensureInitialSnapshotLocked(itemIndex: Int, filePath: String) {
        let item = libraryItems[itemIndex]
        guard let id = item["id"] as? String,
              let vDir = try? getVersionsDir(id) else { return }
        try? FileManager.default.createDirectory(atPath: vDir, withIntermediateDirectories: true)
        var hist = (item["history"] as? [[String: Any]]) ?? []
        if hist.isEmpty {
            let sz = (item["size"] as? NSNumber)?.int64Value ?? 0
            let h = (item["hash"] as? String) ?? ""
            let at = item["createdAt"] ?? Self.nowMs()
            hist = [["v": 1, "size": sz, "hash": h, "at": at]]
            libraryItems[itemIndex]["versions"] = 1
            libraryItems[itemIndex]["history"] = hist
        }
        if let latestV = (hist.last?["v"] as? NSNumber)?.intValue,
           let latestPath = try? getVersionPath(id, v: latestV),
           !FileManager.default.fileExists(atPath: latestPath),
           FileManager.default.fileExists(atPath: filePath) {
            try? Self.copyFileSmart(from: filePath, to: latestPath)
        }
    }

    func pruneOldVersionsLocked(itemIndex: Int) {
        guard let id = libraryItems[itemIndex]["id"] as? String,
              var hist = libraryItems[itemIndex]["history"] as? [[String: Any]] else { return }
        while hist.count > Self.maxVersions {
            let removed = hist.removeFirst()
            if let v = (removed["v"] as? NSNumber)?.intValue,
               let vp = try? getVersionPath(id, v: v) {
                try? FileManager.default.removeItem(atPath: vp)
            }
        }
        libraryItems[itemIndex]["history"] = hist
    }

    // MARK: - 应用分组与条目富化
    private func readVaultBarAppsMetaLocked() -> [String: Any] {
        let now = Self.nowMs()
        if now - cachedVaultBarMetaAt < 4000 { return cachedVaultBarMeta }
        cachedVaultBarMetaAt = now
        if let data = try? Data(contentsOf: URL(fileURLWithPath: vaultBarAppsMetaPath)),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            cachedVaultBarMeta = obj
        } else {
            cachedVaultBarMeta = [:]
        }
        return cachedVaultBarMeta
    }

    func inferAppGroupLocked(name: String, appPath: String) -> String {
        let stdPath = appPath.isEmpty ? "" : URL(fileURLWithPath: appPath).standardizedFileURL.path
        let sharedMeta = readVaultBarAppsMetaLocked()
        if !stdPath.isEmpty,
           let custom = sharedMeta[stdPath] as? [String: Any],
           let cat = custom["category"] as? String,
           !cat.trimmingCharacters(in: .whitespaces).isEmpty {
            return cat.trimmingCharacters(in: .whitespaces)
        }
        let hay = "\(name) \((stdPath as NSString).lastPathComponent)".lowercased()
        let range = NSRange(location: 0, length: (hay as NSString).length)
        if Self.appDevRegex.firstMatch(in: hay, range: range) != nil { return "开发" }
        if Self.appDesignRegex.firstMatch(in: hay, range: range) != nil { return "设计" }
        if Self.appMediaRegex.firstMatch(in: hay, range: range) != nil { return "影音" }
        if Self.appCommonRegex.firstMatch(in: hay, range: range) != nil { return "常用" }
        if Self.appEffRegex.firstMatch(in: hay, range: range) != nil { return "效率" }
        if stdPath.lowercased().hasPrefix("/system/applications") { return "系统" }
        return "效率"
    }

    func enrichItemLocked(_ item: [String: Any]) -> [String: Any] {
        let isApp = (item["kind"] as? String) == "app"
        let name = (item["name"] as? String) ?? ""
        let rawExt = (item["ext"] as? String) ?? ""
        let ext = isApp ? (rawExt.isEmpty ? "app" : rawExt) : (rawExt.isEmpty ? Self.getExt(name) : rawExt)
        let appPath = (item["appPath"] as? String) ?? ""
        let linked = isApp ? nil : resolveLinkedDesktopPath(item)
        let appGroup = isApp ? inferAppGroupLocked(name: name, appPath: appPath) : ""

        var out = item
        out["ext"] = ext
        out["isApp"] = isApp
        out["appPath"] = appPath
        out["appVersion"] = (item["appVersion"] as? String) ?? ""
        out["bundleId"] = (item["bundleId"] as? String) ?? ""
        out["appGroup"] = appGroup
        out["category"] = isApp ? "应用程序" : Self.getCategory(ext)
        out["testStage"] = isApp ? "" : Self.detectTestStage(item)
        out["suiteKey"] = (item["suiteKey"] as? String) ?? ""
        out["links"] = (item["links"] as? [String]) ?? []
        out["localLinked"] = isApp ? (!appPath.isEmpty && FileManager.default.fileExists(atPath: appPath)) : (linked != nil)
        out["localDisplayPath"] = isApp ? appPath : (linked?.displayPath ?? "")
        out["editable"] = isApp ? false : Self.isEditableExt(ext)
        out["xlsxEditable"] = isApp ? false : Self.isXlsxEditable(ext)
        return out
    }

    // MARK: - 虚拟文件夹管理
    func findFolderIndexLocked(id: String?) -> Int? {
        guard let id = id, !id.isEmpty else { return nil }
        return libraryFolders.firstIndex { ($0["id"] as? String) == id }
    }

    func findFolderByIdLocked(_ id: String?) -> [String: Any]? {
        guard let idx = findFolderIndexLocked(id: id) else { return nil }
        return libraryFolders[idx]
    }

    func isDescendantFolderLocked(candidateParentId: String?, folderId: String) -> Bool {
        var cur = candidateParentId
        var seen = Set<String>()
        while let c = cur, !c.isEmpty {
            if c == folderId { return true }
            if !seen.insert(c).inserted { return true }
            cur = findFolderByIdLocked(c)?["parentId"] as? String
        }
        return false
    }

    static func inferFolderColorByName(_ name: String) -> String {
        let s = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { return "#818cf8" }
        let range = NSRange(location: 0, length: (s as NSString).length)
        for rule in folderColorRules {
            if rule.regex.firstMatch(in: s, range: range) != nil {
                return rule.color
            }
        }
        var hash: Int32 = 0
        for u in s.utf16 {
            hash = ((hash &<< 5) &- hash &+ Int32(u))
        }
        let idx = Int(abs(Int64(hash))) % folderPalette.count
        return folderPalette[idx]
    }

    static func isValidHexColor(_ s: String) -> Bool {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return hexColorRegex.firstMatch(in: trimmed, range: NSRange(location: 0, length: (trimmed as NSString).length)) != nil
    }

    @discardableResult
    func ensureFolderPathLocked(_ relPath: String, baseParentId: String?) -> [String: Any]? {
        let parts = relPath.replacingOccurrences(of: "\\", with: "/")
            .split(separator: "/")
            .map { Self.sanitizeFolderName(String($0)) }
            .filter { !$0.isEmpty }
        var parentId: String? = (baseParentId != nil && findFolderByIdLocked(baseParentId) != nil) ? baseParentId : nil
        var lastFolder: [String: Any]? = parentId != nil ? findFolderByIdLocked(parentId) : nil
        var createdAny = false

        for seg in parts {
            let lowSeg = seg.lowercased()
            if let existing = libraryFolders.first(where: {
                let p = $0["parentId"] as? String
                let n = (($0["name"] as? String) ?? "").lowercased()
                return p == parentId && n == lowSeg
            }) {
                parentId = existing["id"] as? String
                lastFolder = existing
            } else {
                let newId = "fld_" + Self.generateId(byteCount: 6)
                let created: [String: Any] = [
                    "id": newId,
                    "name": seg,
                    "parentId": parentId ?? NSNull(),
                    "color": Self.inferFolderColorByName(seg),
                    "createdAt": Self.nowMs()
                ]
                libraryFolders.append(created)
                parentId = newId
                lastFolder = created
                createdAny = true
            }
        }
        if createdAny {
            scheduleSaveFoldersLocked()
        }
        return lastFolder
    }

    func getFolderAncestorNamesLocked(_ folderId: String?) -> [String] {
        var names: [String] = []
        var cur = findFolderByIdLocked(folderId)
        var guardCount = 0
        while let f = cur, guardCount < 24 {
            guardCount += 1
            if let n = f["name"] as? String { names.append(n) }
            cur = findFolderByIdLocked(f["parentId"] as? String)
        }
        return names
    }

    func getSubtreeFolderIdsLocked(_ rootId: String) -> Set<String> {
        var set: Set<String> = [rootId]
        var changed = true
        while changed {
            changed = false
            for f in libraryFolders {
                if let pid = f["parentId"] as? String, set.contains(pid),
                   let fid = f["id"] as? String, !set.contains(fid) {
                    set.insert(fid)
                    changed = true
                }
            }
        }
        return set
    }

    static func detectMediaKind(name: String, ext: String) -> String {
        let e = (ext.isEmpty ? getExt(name) : ext).lowercased()
        if categoryExtMap["音频"]?.contains(e) == true { return "audio" }
        if categoryExtMap["图片"]?.contains(e) == true { return "image" }
        if categoryExtMap["视频"]?.contains(e) == true { return "video" }
        return "other"
    }

    static func detectItemGender(name: String, note: String, kind: String, ancestorNames: [String], dynamicPersonGender: [String: String]) -> String {
        let text = "\(name) \(note)"
        let range = NSRange(location: 0, length: (text as NSString).length)
        if femaleRegex.firstMatch(in: text, range: range) != nil { return "female" }
        if maleRegex.firstMatch(in: text, range: range) != nil { return "male" }

        let nameNS = name as NSString
        let nameRange = NSRange(location: 0, length: nameNS.length)
        if let m = person20Regex.firstMatch(in: name, range: nameRange) {
            let code = nameNS.substring(with: m.range(at: 1))
            if let g = dynamicPersonGender[code] { return g }
            if let g = person20GenderHint[code] { return g }
        }
        if kind == "audio", let m = dhPrefixRegex.firstMatch(in: name, range: nameRange) {
            let code = nameNS.substring(with: m.range(at: 1))
            if let g = prefixGenderHint[code] { return g }
        }
        if ancestorNames.contains("女性") || ancestorNames.contains("女声") { return "female" }
        if ancestorNames.contains("男性") || ancestorNames.contains("男声") { return "male" }
        return ""
    }

    static func computeAutoPathForItem(name: String, ext: String, note: String, kind: String, mode: String, ancestorNames: [String], dynamicPersonGender: [String: String]) -> [String] {
        let extRaw = (ext.isEmpty ? getExt(name) : ext).uppercased()
        let extLabel = extRaw.isEmpty ? "OTHER" : (extRaw == "JPEG" ? "JPG" : extRaw)
        // 通用用户模式：直接按清晰的文件格式归类，不注入内部 QA 音色/人像/人名分组
        if !isQAExpertModeEnabled || mode == "format" {
            return [extLabel]
        }

        let gender = detectItemGender(name: name, note: note, kind: kind, ancestorNames: ancestorNames, dynamicPersonGender: dynamicPersonGender)
        let nameRange = NSRange(location: 0, length: (name as NSString).length)
        if kind == "audio" {
            var scene = gender == "male" ? "男声" : (gender == "female" ? "女声" : "")
            if scene.isEmpty {
                if batch30Regex.firstMatch(in: name, range: nameRange) != nil { scene = "批测30人音色" }
                else if boundaryRegex.firstMatch(in: name, range: nameRange) != nil { scene = "边界与质检样本" }
                else if autoVoiceRegex.firstMatch(in: name, range: nameRange) != nil { scene = "自动化与接口语音" }
                else { scene = "其他数字人音色" }
            }
            if mode == "gender" { return [scene] }
            if extLabel == "M4A" || extLabel == "FLAC" { return [extLabel] }
            return [extLabel, scene]
        }
        if kind == "image" {
            var sub = gender == "male" ? "男性" : (gender == "female" ? "女性" : "")
            if sub.isEmpty {
                if person30Regex.firstMatch(in: name, range: nameRange) != nil || ancestorNames.contains("新增30形象") {
                    sub = "新增30形象"
                } else {
                    sub = "其他图片"
                }
            }
            if mode == "gender" { return [sub] }
            return [extLabel, sub]
        }
        if kind == "video" {
            let sub = gender == "male" ? "男性" : (gender == "female" ? "女性" : "其他视频")
            if mode == "gender" { return [sub] }
            return [extLabel, sub]
        }
        return [extLabel]
    }

    @discardableResult
    func ensureAutoChildFolderLocked(parentId: String?, name: String) -> [String: Any] {
        let low = name.lowercased()
        if let idx = libraryFolders.firstIndex(where: {
            ($0["parentId"] as? String) == parentId && (($0["name"] as? String) ?? "").lowercased() == low
        }) {
            if let c = Self.autoOrgSubColors[name] {
                libraryFolders[idx]["color"] = c
            }
            return libraryFolders[idx]
        }
        let color = Self.autoOrgSubColors[name] ?? Self.folderPalette[libraryFolders.count % Self.folderPalette.count]
        let f: [String: Any] = [
            "id": "fld_" + Self.generateId(byteCount: 6),
            "name": name,
            "parentId": parentId ?? NSNull(),
            "color": color,
            "createdAt": Self.nowMs()
        ]
        libraryFolders.append(f)
        return f
    }

    func pruneEmptySubfoldersLocked(rootId: String) -> Int {
        var removed = 0
        var changed = true
        while changed {
            changed = false
            let subSet = getSubtreeFolderIdsLocked(rootId)
            for fid in subSet where fid != rootId {
                let hasChild = libraryFolders.contains { ($0["parentId"] as? String) == fid }
                let hasFile = libraryItems.contains { ($0["trashed"] as? Bool) != true && ($0["folderId"] as? String) == fid }
                if !hasChild && !hasFile {
                    libraryFolders.removeAll { ($0["id"] as? String) == fid }
                    removed += 1
                    changed = true
                }
            }
        }
        return removed
    }

    func autoOrganizeFoldersLocked(mode: String, scope: String, folderId: String, keepOnlyThreeMediaRoots: Bool) throws -> [String: Any] {
        var dynamicPersonGender: [String: String] = [:]
        for it in libraryItems where (it["trashed"] as? Bool) != true {
            let name = (it["name"] as? String) ?? ""
            let ns = name as NSString
            if let m = Self.personGenderRegex.firstMatch(in: name, range: NSRange(location: 0, length: ns.length)) {
                dynamicPersonGender[ns.substring(with: m.range(at: 1))] = ns.substring(with: m.range(at: 2)).lowercased()
            }
        }

        var itemAncMap: [String: [String]] = [:]
        for it in libraryItems where (it["trashed"] as? Bool) != true {
            if let id = it["id"] as? String {
                itemAncMap[id] = getFolderAncestorNamesLocked(it["folderId"] as? String)
            }
        }

        var organizedFiles = 0
        var touchedRoots = Set<String>()

        if scope == "all-media" {
            let qaOn = Self.isQAExpertModeEnabled
            let rootAudio = ensureAutoChildFolderLocked(parentId: nil, name: qaOn ? "测试音频" : "音频")
            let rootImage = ensureAutoChildFolderLocked(parentId: nil, name: qaOn ? "测试图片" : "图片")
            let rootVideo = ensureAutoChildFolderLocked(parentId: nil, name: qaOn ? "测试视频" : "视频")
            let audioId = (rootAudio["id"] as? String) ?? ""
            let imageId = (rootImage["id"] as? String) ?? ""
            let videoId = (rootVideo["id"] as? String) ?? ""
            let keepRootIds: Set<String> = [audioId, imageId, videoId]
            touchedRoots.formUnion(keepRootIds)

            for i in 0..<libraryItems.count {
                let it = libraryItems[i]
                if (it["trashed"] as? Bool) == true { continue }
                let name = (it["name"] as? String) ?? ""
                let ext = (it["ext"] as? String) ?? ""
                let note = (it["note"] as? String) ?? ""
                let kind = Self.detectMediaKind(name: name, ext: ext)
                guard kind == "audio" || kind == "image" || kind == "video" else { continue }
                let rootId = kind == "audio" ? audioId : (kind == "image" ? imageId : videoId)
                let id = (it["id"] as? String) ?? ""
                let parts = Self.computeAutoPathForItem(name: name, ext: ext, note: note, kind: kind, mode: mode, ancestorNames: itemAncMap[id] ?? [], dynamicPersonGender: dynamicPersonGender)
                var parentId = rootId
                for seg in parts {
                    parentId = (ensureAutoChildFolderLocked(parentId: parentId, name: seg)["id"] as? String) ?? parentId
                }
                libraryItems[i]["folderId"] = parentId
                organizedFiles += 1
            }

            if keepOnlyThreeMediaRoots {
                var allowed = Set<String>()
                for rid in keepRootIds { allowed.formUnion(getSubtreeFolderIdsLocked(rid)) }
                for i in 0..<libraryItems.count {
                    if let fid = libraryItems[i]["folderId"] as? String, !allowed.contains(fid) {
                        libraryItems[i]["folderId"] = NSNull()
                    }
                }
                libraryFolders.removeAll { !allowed.contains(($0["id"] as? String) ?? "") }
            }
        } else {
            guard let target = findFolderByIdLocked(folderId), let tid = target["id"] as? String else {
                throw VaultHTTPError(status: 404, message: "目标文件夹不存在")
            }
            touchedRoots.insert(tid)
            let subIds = getSubtreeFolderIdsLocked(tid)
            for i in 0..<libraryItems.count {
                let it = libraryItems[i]
                if (it["trashed"] as? Bool) == true { continue }
                guard let curF = it["folderId"] as? String, subIds.contains(curF) else { continue }
                let name = (it["name"] as? String) ?? ""
                let ext = (it["ext"] as? String) ?? ""
                let note = (it["note"] as? String) ?? ""
                let kind = Self.detectMediaKind(name: name, ext: ext)
                let id = (it["id"] as? String) ?? ""
                let parts = Self.computeAutoPathForItem(name: name, ext: ext, note: note, kind: kind, mode: mode, ancestorNames: itemAncMap[id] ?? [], dynamicPersonGender: dynamicPersonGender)
                var parentId = tid
                for seg in parts {
                    parentId = (ensureAutoChildFolderLocked(parentId: parentId, name: seg)["id"] as? String) ?? parentId
                }
                libraryItems[i]["folderId"] = parentId
                organizedFiles += 1
            }
        }

        var prunedFolders = 0
        for rid in touchedRoots {
            prunedFolders += pruneEmptySubfoldersLocked(rootId: rid)
        }
        syncRevision += 1
        scheduleSaveFoldersLocked()
        scheduleSaveIndexLocked()
        return [
            "ok": true,
            "scope": scope,
            "mode": mode,
            "organizedFiles": organizedFiles,
            "prunedFolders": prunedFolders,
            "folders": libraryFolders
        ]
    }

    // MARK: - 测试文档 4 阶段链路映射引擎
    static func detectTestStage(_ item: [String: Any]) -> String {
        let tags = (item["tags"] as? [String]) ?? []
        for def in testStageDefs {
            if tags.contains(def.name) { return def.name }
        }
        let text = "\((item["name"] as? String) ?? "") \((item["note"] as? String) ?? "") \(tags.joined(separator: " "))"
        let range = NSRange(location: 0, length: (text as NSString).length)
        for def in testStageDefs {
            if def.regex.firstMatch(in: text, range: range) != nil { return def.name }
        }
        return ""
    }

    static func extractTraceSignals(_ item: [String: Any]) -> (tickets: Set<String>, tokens: Set<String>) {
        let tags = (item["tags"] as? [String]) ?? []
        let raw = "\((item["name"] as? String) ?? "") \((item["note"] as? String) ?? "") \(tags.joined(separator: " "))"
        let rawNS = raw as NSString
        var tickets = Set<String>()
        for m in ticketRegex.matches(in: raw, range: NSRange(location: 0, length: rawNS.length)) {
            tickets.insert(rawNS.substring(with: m.range).uppercased())
        }

        var stripped = extStripRegex.stringByReplacingMatches(in: raw, range: NSRange(location: 0, length: rawNS.length), withTemplate: " ")
        stripped = dateStripRegex.stringByReplacingMatches(in: stripped, range: NSRange(location: 0, length: (stripped as NSString).length), withTemplate: " ")
        stripped = docTypeStripRegex.stringByReplacingMatches(in: stripped, range: NSRange(location: 0, length: (stripped as NSString).length), withTemplate: " ")

        var tokens = Set<String>()
        let stNS = stripped as NSString
        for m in enTokenRegex.matches(in: stripped, range: NSRange(location: 0, length: stNS.length)) {
            let tok = stNS.substring(with: m.range).lowercased()
            let norm = test90Regex.stringByReplacingMatches(in: tok, range: NSRange(location: 0, length: (tok as NSString).length), withTemplate: "test90")
            if norm.count >= 2 && !traceStopWords.contains(norm) {
                tokens.insert(norm)
            }
        }
        let zhKeywords = [
            "升级管理", "升级一期", "升级二期", "客户端升级", "一期", "二期", "小程序",
            "管理后台", "子任务", "复测", "数字人", "特效包装", "音色", "语音", "登录", "支付", "订单", "权限"
        ]
        for kw in zhKeywords where raw.contains(kw) { tokens.insert(kw) }
        for m in zhChunkRegex.matches(in: stripped, range: NSRange(location: 0, length: stNS.length)) {
            let ch = stNS.substring(with: m.range)
            if ch.count >= 2 && !traceStopWords.contains(ch) {
                tokens.insert(ch)
                if ch.count >= 4 { tokens.insert(String(ch.prefix(4))) }
            }
        }
        return (tickets, tokens)
    }

    static func inferSuiteKeyForItem(_ item: [String: Any]) -> String {
        if let sk = item["suiteKey"] as? String, !sk.isEmpty { return sk }
        var name = (item["name"] as? String) ?? ""
        if let dot = name.lastIndex(of: ".") {
            name = String(name[..<dot])
        }
        let patterns = [
            (#"^(测试计划|测试点|测试用例|测试报告|测试包|测试数据|测试模板)[_\-\s]+"#, ""),
            (#"[_\-\s]*(功能与性能|Mac真机)?(验收报告|复测报告|测试报告|测试用例|测试计划|测试点)[_\-\s]*"#, " "),
            (#"[_\-\s]*20\d{2}[-_.]?\d{2}[-_.]?\d{2}"#, "")
        ]
        for (p, repl) in patterns {
            if let re = try? NSRegularExpression(pattern: p) {
                name = re.stringByReplacingMatches(in: name, range: NSRange(location: 0, length: (name as NSString).length), withTemplate: repl)
            }
        }
        let cleaned = name.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
        return String(cleaned.prefix(28))
    }

    func computeItemRelationsLocked(_ item: [String: Any]) -> [String: Any] {
        let itemId = (item["id"] as? String) ?? ""
        let stage = Self.detectTestStage(item)
        let myManual = Set((item["links"] as? [String]) ?? [])
        let mySuiteRaw = (item["suiteKey"] as? String) ?? ""
        let mySuite = mySuiteRaw.trimmingCharacters(in: .whitespaces).lowercased()
        let mySig = Self.extractTraceSignals(item)
        let myTime = (item["createdAt"] as? NSNumber)?.doubleValue ?? (item["updatedAt"] as? NSNumber)?.doubleValue ?? 0

        var chain: [String: [[String: Any]]] = [
            "测试计划": [], "测试点": [], "测试用例": [], "测试报告": [], "相关文件": []
        ]
        var totalLinked = 0

        for other in libraryItems {
            if (other["trashed"] as? Bool) == true { continue }
            guard let oid = other["id"] as? String, oid != itemId else { continue }
            let otherStage = Self.detectTestStage(other)
            let otherLinks = (other["links"] as? [String]) ?? []
            let isManual = myManual.contains(oid) || otherLinks.contains(itemId)
            let otherSuite = ((other["suiteKey"] as? String) ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            let isSameSuite = !mySuite.isEmpty && !otherSuite.isEmpty && mySuite == otherSuite

            var score = 0
            var relationType = ""
            var reasons: [String] = []

            if isManual {
                score += 120
                relationType = "manual"
                reasons.append("手动关联")
            }
            if isSameSuite {
                score += 100
                if relationType.isEmpty { relationType = "suite" }
                reasons.append("同批次「\(mySuiteRaw)」")
            }

            let oName = (other["name"] as? String) ?? ""
            let bothTest = !stage.isEmpty && (!otherStage.isEmpty || Self.testAssetNameRegex.firstMatch(in: oName, range: NSRange(location: 0, length: (oName as NSString).length)) != nil)
            if bothTest {
                let oSig = Self.extractTraceSignals(other)
                let sharedTickets = mySig.tickets.intersection(oSig.tickets).sorted()
                if !sharedTickets.isEmpty {
                    score += 85
                    reasons.append("同单号 \(sharedTickets.prefix(2).joined(separator: "/"))")
                }
                let sharedTokens = mySig.tokens.intersection(oSig.tokens).sorted()
                if !sharedTokens.isEmpty {
                    score += min(72, sharedTokens.count * 24)
                    reasons.append("关联主题：\(sharedTokens.prefix(3).joined(separator: " / "))")
                }
                let oTime = (other["createdAt"] as? NSNumber)?.doubleValue ?? (other["updatedAt"] as? NSNumber)?.doubleValue ?? 0
                if !sharedTokens.isEmpty && myTime > 0 && oTime > 0 && abs(myTime - oTime) <= 36 * 3600 * 1000 {
                    score += 14
                }
                if relationType.isEmpty && score >= 36 { relationType = "auto" }
            }

            if !isManual && !isSameSuite && score < 36 { continue }
            let bucket = (!otherStage.isEmpty && chain[otherStage] != nil) ? otherStage : "相关文件"
            let oExt = (other["ext"] as? String) ?? Self.getExt(oName)
            let oUpdated = (other["updatedAt"] as? NSNumber)?.doubleValue ?? (other["createdAt"] as? NSNumber)?.doubleValue ?? 0
            chain[bucket]?.append([
                "id": oid,
                "name": oName,
                "ext": oExt,
                "size": (other["size"] as? NSNumber)?.int64Value ?? 0,
                "updatedAt": oUpdated,
                "stage": otherStage.isEmpty ? Self.getCategory(oExt) : otherStage,
                "suiteKey": (other["suiteKey"] as? String) ?? "",
                "relationType": relationType.isEmpty ? "auto" : relationType,
                "isManual": isManual,
                "score": score,
                "reason": reasons.isEmpty ? "智能匹配" : reasons.joined(separator: " · ")
            ])
            totalLinked += 1
        }

        for k in chain.keys {
            chain[k]?.sort {
                let sa = ($0["score"] as? Int) ?? 0
                let sb = ($1["score"] as? Int) ?? 0
                if sa != sb { return sa > sb }
                let ua = ($0["updatedAt"] as? Double) ?? 0
                let ub = ($1["updatedAt"] as? Double) ?? 0
                return ua > ub
            }
        }

        var suiteSet = Set<String>()
        for it in libraryItems where (it["trashed"] as? Bool) != true {
            if let sk = it["suiteKey"] as? String, !sk.isEmpty { suiteSet.insert(sk) }
        }
        let existingSuites = suiteSet.sorted { $0.localizedCompare($1) == .orderedAscending }

        return [
            "id": itemId,
            "name": item["name"] ?? "",
            "stage": stage,
            "suiteKey": mySuiteRaw,
            "inferredSuiteKey": Self.inferSuiteKeyForItem(item),
            "totalLinked": totalLinked,
            "chain": chain,
            "existingSuites": existingSuites
        ]
    }

    // MARK: - 查重与查找
    func findItemIndexOrThrowLocked(_ id: String) throws -> Int {
        _ = try Self.assertSafeId(id)
        guard let idx = libraryItems.firstIndex(where: { ($0["id"] as? String) == id }) else {
            throw VaultHTTPError(status: 404, message: "文件不存在")
        }
        return idx
    }

    func findDuplicateActiveLocked(name: String, size: Int64) -> [String: Any]? {
        libraryItems.first {
            ($0["trashed"] as? Bool) != true &&
            ($0["name"] as? String) == name &&
            (($0["size"] as? NSNumber)?.int64Value ?? -1) == size
        }
    }

    // MARK: - 扫描桌面（只读）
    func scanDesktopFilesLocked() -> [[String: Any]] {
        let fm = FileManager.default
        guard fm.fileExists(atPath: desktopDir) else { return [] }

        var activeBySrc = Set<String>()
        var activeByNameSize = Set<String>()
        var activeApps = Set<String>()
        for it in libraryItems where (it["trashed"] as? Bool) != true {
            if let sp = it["srcPath"] as? String, !sp.isEmpty { activeBySrc.insert(sp) }
            let n = (it["name"] as? String) ?? ""
            let sz = (it["size"] as? NSNumber)?.int64Value ?? 0
            activeByNameSize.insert("\(n)::\(sz)")
            if (it["kind"] as? String) == "app", let ap = it["appPath"] as? String {
                activeApps.insert(ap)
            }
        }

        var results: [[String: Any]] = []
        let maxScan = 5000

        func walk(_ currentDir: String, relPrefix: String) {
            if results.count >= maxScan { return }
            guard let names = try? fm.contentsOfDirectory(atPath: currentDir) else { return }
            for name in names {
                if results.count >= maxScan { break }
                if name.hasPrefix(".") { continue }
                let fullPath = (currentDir as NSString).appendingPathComponent(name)
                let rel = relPrefix.isEmpty ? name : "\(relPrefix)/\(name)"

                var lst = stat()
                guard lstat(fullPath, &lst) == 0 else { continue }
                let mode = lst.st_mode & S_IFMT

                if mode == S_IFLNK {
                    if name.lowercased().hasSuffix(".app"),
                       let realApp = VaultMediaAndOffice.resolveAppBundle(fullPath) {
                        var st = stat()
                        let mtime = stat(realApp, &st) == 0 ? Double(st.st_mtimespec.tv_sec) * 1000.0 : 0
                        results.append([
                            "rel": rel, "name": name, "ext": "app", "kind": "app",
                            "appPath": realApp, "size": 0, "mtime": mtime,
                            "category": "应用程序", "imported": activeApps.contains(realApp)
                        ])
                    }
                    continue
                }

                if mode == S_IFDIR {
                    let low = name.lowercased()
                    if low.hasSuffix(".app") {
                        if let realApp = VaultMediaAndOffice.resolveAppBundle(fullPath) {
                            var st = stat()
                            let mtime = stat(realApp, &st) == 0 ? Double(st.st_mtimespec.tv_sec) * 1000.0 : 0
                            results.append([
                                "rel": rel, "name": name, "ext": "app", "kind": "app",
                                "appPath": realApp, "size": 0, "mtime": mtime,
                                "category": "应用程序", "imported": activeApps.contains(realApp)
                            ])
                        }
                        continue
                    }
                    if low.hasSuffix(".bundle") || low.hasSuffix(".framework") || low.hasSuffix(".xcodeproj") || low.hasSuffix(".xcworkspace") {
                        continue
                    }
                    walk(fullPath, relPrefix: rel)
                } else if mode == S_IFREG {
                    let sz = Int64(lst.st_size)
                    let mtime = Double(lst.st_mtimespec.tv_sec) * 1000.0 + Double(lst.st_mtimespec.tv_nsec) / 1_000_000.0
                    let ext = Self.getExt(name)
                    let imported = activeBySrc.contains(rel) || activeByNameSize.contains("\(name)::\(sz)")
                    results.append([
                        "rel": rel, "name": name, "ext": ext, "size": sz,
                        "mtime": mtime, "category": Self.getCategory(ext), "imported": imported
                    ])
                }
            }
        }

        walk(desktopDir, relPrefix: "")
        results.sort { (($0["mtime"] as? Double) ?? 0) > (($1["mtime"] as? Double) ?? 0) }
        return results
    }
}
