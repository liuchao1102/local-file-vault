import Foundation
import AppKit
import Darwin

/// 原生缩略图、macOS 应用程序扫描/图标提取、Office XML 解析/原地保存 与 QuickLook HTML 预览引擎
final class VaultMediaAndOffice {
    static let shared = VaultMediaAndOffice()

    static let thumbSipsExts: Set<String> = [
        "jpg", "jpeg", "png", "gif", "webp", "bmp", "tiff", "tif", "heic", "heif", "ico", "psd"
    ]
    static let thumbAudioExts: Set<String> = [
        "mp3", "wav", "flac", "aac", "ogg", "m4a", "wma", "aiff", "opus"
    ]
    static let videoThumbExts: Set<String> = [
        "mp4", "mov", "m4v", "webm", "mkv", "avi", "flv", "wmv", "mpg", "mpeg", "ts"
    ]
    static let richTextSvgExts: Set<String> = [
        "md", "markdown", "txt", "log", "rst", "tex",
        "json", "jsonc", "js", "jsx", "mjs", "cjs", "ts", "tsx", "py", "sql",
        "css", "scss", "sass", "less", "xml", "yaml", "yml", "toml", "ini", "conf", "cfg", "env",
        "sh", "bash", "zsh", "java", "c", "cpp", "h", "go", "rs", "rb", "php", "swift", "kt", "vue", "svelte"
    ]
    static let thumbQlExts: Set<String> = [
        "mp4", "mov", "m4v", "webm", "mkv", "avi", "flv", "wmv", "mpg", "mpeg", "ts",
        "pdf", "xlsx", "xls", "xlsm", "ods", "numbers", "csv", "tsv",
        "docx", "doc", "rtf", "odt", "pages", "pptx", "ppt", "odp", "key",
        "html", "htm", "md", "markdown", "txt", "log", "rst", "tex",
        "json", "jsonc", "js", "jsx", "ts", "tsx", "py", "sql", "css", "scss", "less",
        "xml", "yaml", "yml", "toml", "ini", "conf", "sh", "bash", "zsh",
        "java", "c", "cpp", "h", "go", "rs", "rb", "php", "swift", "kt", "vue",
        "ttf", "otf", "woff", "woff2"
    ]

    private let thumbSemaphore = DispatchSemaphore(value: 4)
    private let jobsLock = NSLock()
    private var inFlightThumbWaits: [String: DispatchGroup] = [:]
    private var inFlightThumbResults: [String: (path: String, mime: String)?] = [:]
    private var inFlightQlWaits: [String: DispatchGroup] = [:]
    private var inFlightQlResults: [String: Result<String, Error>] = [:]

    // 预编译 Office / HTML / SVG 正则
    private static let hexEntityRegex = try! NSRegularExpression(pattern: #"&#x([0-9a-fA-F]+);"#)
    private static let decEntityRegex = try! NSRegularExpression(pattern: #"&#(\d+);"#)
    private static let siRegex = try! NSRegularExpression(pattern: #"<si\b[^>]*>([\s\S]*?)</si>"#)
    private static let rphRegex = try! NSRegularExpression(pattern: #"<rPh\b[^>]*>[\s\S]*?</rPh>"#)
    private static let tTagRegex = try! NSRegularExpression(pattern: #"<t\b[^>]*>([\s\S]*?)</t>"#)
    private static let relTagRegex = try! NSRegularExpression(pattern: #"<Relationship\b[^>]*>"#)
    private static let sheetTagRegex = try! NSRegularExpression(pattern: #"<sheet\b[^>]*>"#)
    private static let rowTagRegex = try! NSRegularExpression(pattern: #"<row\b([^>]*)>([\s\S]*?)</row>"#)
    private static let rowAnyTagRegex = try! NSRegularExpression(pattern: #"<row\b([^>]*?)(?:/>|>([\s\S]*?)</row>)"#)
    private static let cellTagRegex = try! NSRegularExpression(pattern: #"<c\b([^>]*?)(?:/>|>([\s\S]*?)</c>)"#)
    private static let vTagRegex = try! NSRegularExpression(pattern: #"<v\b[^>]*>([\s\S]*?)</v>"#)
    private static let colLettersRegex = try! NSRegularExpression(pattern: #"^([A-Za-z]+)"#)
    private static let safeNumRegex = try! NSRegularExpression(pattern: #"^-?(?:0|[1-9]\d*)(?:\.\d+)?$"#)
    private static let sheetFallbackRegex = try! NSRegularExpression(pattern: #"^xl/worksheets/sheet\d+\.xml$"#, options: [.caseInsensitive])
    private static let slideEntryRegex = try! NSRegularExpression(pattern: #"^ppt/slides/slide\d+\.xml$"#, options: [.caseInsensitive])

    private static let wBodyRegex = try! NSRegularExpression(pattern: #"<w:body\b[^>]*>([\s\S]*?)</w:body>"#)
    private static let wTokenRegex = try! NSRegularExpression(pattern: #"<w:tbl\b[^>]*>[\s\S]*?</w:tbl>|<w:p\b[^>]*>[\s\S]*?</w:p>"#)
    private static let wTrRegex = try! NSRegularExpression(pattern: #"<w:tr\b[^>]*>([\s\S]*?)</w:tr>"#)
    private static let wTcRegex = try! NSRegularExpression(pattern: #"<w:tc\b[^>]*>([\s\S]*?)</w:tc>"#)
    private static let wPRegex = try! NSRegularExpression(pattern: #"<w:p\b[^>]*>([\s\S]*?)</w:p>"#)
    private static let wTabRegex = try! NSRegularExpression(pattern: #"<w:tab\b[^>]*/>"#)
    private static let wBrRegex = try! NSRegularExpression(pattern: #"<w:br\b[^>]*/>"#)
    private static let wTRegex = try! NSRegularExpression(pattern: #"<w:t\b[^>]*>([\s\S]*?)</w:t>"#)
    private static let wStyleRegex = try! NSRegularExpression(pattern: #"<w:pStyle\b[^>]*w:val="([^"]+)""#, options: [.caseInsensitive])
    private static let headingLvRegex = try! NSRegularExpression(pattern: #"^(?:Heading|标题)(\d)"#, options: [.caseInsensitive])
    private static let aPRegex = try! NSRegularExpression(pattern: #"<a:p\b[^>]*>([\s\S]*?)</a:p>"#)
    private static let aTRegex = try! NSRegularExpression(pattern: #"<a:t\b[^>]*>([\s\S]*?)</a:t>"#)

    private static let base64MediaRegex = try! NSRegularExpression(pattern: #"data:(?:video|audio)/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\s]+"#, options: [.caseInsensitive])
    private static let base64ImageRegex = try! NSRegularExpression(pattern: #"data:image/[a-z0-9.+-]+;base64,[A-Za-z0-9+/=\s]+"#, options: [.caseInsensitive])
    private static let htmlScriptRegex = try! NSRegularExpression(pattern: #"<script[\s\S]*?</script>"#, options: [.caseInsensitive])
    private static let htmlStyleRegex = try! NSRegularExpression(pattern: #"<style[\s\S]*?</style>"#, options: [.caseInsensitive])
    private static let htmlTagRegex = try! NSRegularExpression(pattern: #"<[^>]+>"#)
    private static let htmlH1Regex = try! NSRegularExpression(pattern: #"<h1[^>]*>([\s\S]*?)</h1>"#, options: [.caseInsensitive])
    private static let htmlTitleRegex = try! NSRegularExpression(pattern: #"<title[^>]*>([\s\S]*?)</title>"#, options: [.caseInsensitive])
    private static let htmlKpiRegex = try! NSRegularExpression(pattern: #"class="[^"]*(?:kpi|stat-card|metric|summary-card)[^"]*"[^>]*>([\s\S]{1,500}?)</div>\s*(?=<div|</div>)"#, options: [.caseInsensitive])
    private static let htmlKpiLblRegex = try! NSRegularExpression(pattern: #"class="[^"]*(?:lbl|label|title)[^"]*"[^>]*>([\s\S]*?)</div>"#, options: [.caseInsensitive])
    private static let htmlKpiValRegex = try! NSRegularExpression(pattern: #"class="[^"]*(?:val|value|num)[^"]*"[^>]*>([\s\S]*?)</div>"#, options: [.caseInsensitive])
    private static let htmlEmbeddedImgRegex = try! NSRegularExpression(pattern: #"src="(data:image/(?:jpeg|jpg|png|webp);base64,[A-Za-z0-9+/=\s]{200,190000})""#, options: [.caseInsensitive])
    private static let htmlSectionRegex = try! NSRegularExpression(pattern: #"<(h2|h3|th|p|li)[^>]*>([\s\S]{1,260}?)</\1>"#, options: [.caseInsensitive])
    private static let mdHeadingRegex = try! NSRegularExpression(pattern: #"^(#{1,3})\s+"#)
    private static let mdBulletRegex = try! NSRegularExpression(pattern: #"^[-*+]\s+"#)
    private static let mdTableSepRegex = try! NSRegularExpression(pattern: #"^\|[\s:-]+\|"#)
    private static let codeKwRegex = try! NSRegularExpression(pattern: #"^(import|export|const|let|var|function|class|def|from|SELECT|CREATE|async|return)\b"#)

    private init() {}

    // MARK: - macOS 应用程序扫描、元数据读取与原生图标提取
    private static var appScanRoots: [(dir: String, label: String, priority: Int)] {
        let store = VaultStoreEngine.shared
        return [
            (store.desktopDir, "桌面应用", 0),
            ("/Applications", "应用程序", 1),
            ((store.homeDir as NSString).appendingPathComponent("Applications"), "用户应用", 2),
            ("/System/Applications", "系统应用", 3),
            ("/System/Applications/Utilities", "实用工具", 4)
        ]
    }

    static func resolveAppBundle(_ fullPath: String) -> String? {
        let url = URL(fileURLWithPath: fullPath).resolvingSymlinksInPath()
        let real = url.path
        guard real.lowercased().hasSuffix(".app") else { return nil }
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: real, isDirectory: &isDir), isDir.boolValue else { return nil }
        return real
    }

    static func readAppBundleInfo(_ appPath: String) -> (displayName: String, bundleId: String, appVersion: String, iconFile: String) {
        let base = (appPath as NSString).lastPathComponent
        let fallbackName = base.lowercased().hasSuffix(".app") ? String(base.dropLast(4)) : base
        let plistPath = (appPath as NSString).appendingPathComponent("Contents/Info.plist")
        var bundleId = ""
        var appVersion = ""
        var iconFile = ""
        var displayName = fallbackName

        if let data = try? Data(contentsOf: URL(fileURLWithPath: plistPath)),
           let dict = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any] {
            bundleId = (dict["CFBundleIdentifier"] as? String) ?? ""
            appVersion = (dict["CFBundleShortVersionString"] as? String) ?? (dict["CFBundleVersion"] as? String) ?? ""
            iconFile = (dict["CFBundleIconFile"] as? String) ?? (dict["CFBundleIconName"] as? String) ?? ""
            if displayName.isEmpty {
                displayName = (dict["CFBundleDisplayName"] as? String) ?? (dict["CFBundleName"] as? String) ?? ""
            }
        }
        return (displayName, bundleId, appVersion, iconFile)
    }

    static func findMacAppByName(_ appName: String) -> (appPath: String, sourceLabel: String)? {
        let clean = (appName.trimmingCharacters(in: .whitespacesAndNewlines) as NSString).lastPathComponent
        guard !clean.isEmpty else { return nil }
        let withExt = clean.lowercased().hasSuffix(".app") ? clean : "\(clean).app"
        let lowerTarget = withExt.lowercased()
        let fm = FileManager.default

        for root in appScanRoots {
            guard fm.fileExists(atPath: root.dir) else { continue }
            let direct = (root.dir as NSString).appendingPathComponent(withExt)
            if let resolved = resolveAppBundle(direct) {
                return (resolved, root.label)
            }
            if let ents = try? fm.contentsOfDirectory(atPath: root.dir) {
                for name in ents where name.lowercased() == lowerTarget {
                    if let resolved = resolveAppBundle((root.dir as NSString).appendingPathComponent(name)) {
                        return (resolved, root.label)
                    }
                }
            }
        }
        return nil
    }

    static func scanMacApps(activeAppPathsLower: Set<String>) -> [[String: Any]] {
        let fm = FileManager.default
        var seenReal = Set<String>()
        var list: [[String: Any]] = []

        for root in appScanRoots {
            guard let ents = try? fm.contentsOfDirectory(atPath: root.dir) else { continue }
            for name in ents {
                if name.hasPrefix(".") || !name.lowercased().hasSuffix(".app") { continue }
                let fullPath = (root.dir as NSString).appendingPathComponent(name)
                guard let real = resolveAppBundle(fullPath) else { continue }
                let key = real.lowercased()
                guard seenReal.insert(key).inserted else { continue }
                var st = stat()
                let mtime = stat(real, &st) == 0 ? Double(st.st_mtimespec.tv_sec) * 1000.0 : 0
                let display = String(name.dropLast(4))
                list.append([
                    "name": display,
                    "fileName": name,
                    "appPath": real,
                    "sourceLabel": root.label,
                    "priority": root.priority,
                    "mtime": mtime,
                    "imported": activeAppPathsLower.contains(key)
                ])
            }
        }
        list.sort {
            let pa = ($0["priority"] as? Int) ?? 99
            let pb = ($1["priority"] as? Int) ?? 99
            if pa != pb { return pa < pb }
            return (($0["name"] as? String) ?? "").localizedCompare(($1["name"] as? String) ?? "") == .orderedAscending
        }
        return list
    }

    /// 原生零子进程提取 macOS .app 高清 256×256 PNG 图标（兼容 macOS 26+ Asset Catalog .car）
    private func renderAppIconPNGNative(appPath: String, destPath: String) -> Bool {
        let icon = NSWorkspace.shared.icon(forFile: appPath)
        let size = NSSize(width: 256, height: 256)
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: 256,
            pixelsHigh: 256,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return false }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGraphicsContext.current?.imageInterpolation = .high
        icon.draw(in: NSRect(origin: .zero, size: size), from: .zero, operation: .sourceOver, fraction: 1.0)
        NSGraphicsContext.restoreGraphicsState()

        guard let pngData = rep.representation(using: .png, properties: [:]) else { return false }
        do {
            try VaultStoreEngine.writeFileAtomic(toPath: destPath, data: pngData)
            return true
        } catch {
            return false
        }
    }

    // MARK: - 缩略图调度与生成
    private func runThumbDedup(key: String, work: () -> (path: String, mime: String)?) -> (path: String, mime: String)? {
        jobsLock.lock()
        if let existingGroup = inFlightThumbWaits[key] {
            jobsLock.unlock()
            existingGroup.wait()
            jobsLock.lock()
            let res = inFlightThumbResults[key] ?? nil
            jobsLock.unlock()
            return res
        }
        let grp = DispatchGroup()
        grp.enter()
        inFlightThumbWaits[key] = grp
        jobsLock.unlock()

        thumbSemaphore.wait()
        let result = work()
        thumbSemaphore.signal()

        jobsLock.lock()
        inFlightThumbResults[key] = result
        inFlightThumbWaits.removeValue(forKey: key)
        jobsLock.unlock()
        grp.leave()

        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.jobsLock.lock()
            self?.inFlightThumbResults.removeValue(forKey: key)
            self?.jobsLock.unlock()
        }
        return result
    }

    func getOrCreateThumb(item: [String: Any]) -> (path: String, mime: String)? {
        let store = VaultStoreEngine.shared
        let id = (item["id"] as? String) ?? ""
        let name = (item["name"] as? String) ?? ""
        let fm = FileManager.default

        if (item["kind"] as? String) == "app" {
            let appPath = (item["appPath"] as? String) ?? ""
            let pngName = "v3_app_\(id).png"
            guard let pngPath = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: pngName) else { return nil }
            if fm.fileExists(atPath: pngPath) { return (pngPath, "image/png") }
            guard !appPath.isEmpty && fm.fileExists(atPath: appPath) else { return nil }
            return runThumbDedup(key: pngName) {
                try? fm.createDirectory(atPath: store.thumbsDir, withIntermediateDirectories: true)
                if self.renderAppIconPNGNative(appPath: appPath, destPath: pngPath) {
                    store.invalidateThumbCountCache()
                    return (pngPath, "image/png")
                }
                return nil
            }
        }

        guard let srcPath = try? store.getItemFilePath(item), fm.fileExists(atPath: srcPath) else { return nil }
        let ext = ((item["ext"] as? String) ?? VaultStoreEngine.getExt(name)).lowercased()
        if ext == "svg" { return (srcPath, "image/svg+xml") }

        let hashStr = (item["hash"] as? String) ?? ""
        let hashPart = hashStr.isEmpty ? "0" : String(hashStr.prefix(10))

        // 音频能量声波 SVG
        if Self.thumbAudioExts.contains(ext) {
            let svgName = "v5_aud_\(id)_\(hashPart).svg"
            guard let svgPath = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: svgName) else { return nil }
            if fm.fileExists(atPath: svgPath) { return (svgPath, "image/svg+xml") }
            return runThumbDedup(key: svgName) {
                try? fm.createDirectory(atPath: store.thumbsDir, withIntermediateDirectories: true)
                return self.generateAudioWaveformSvg(srcPath: srcPath, destPath: svgPath)
            }
        }

        // Markdown / TXT / 代码暗黑实景 SVG
        if Self.richTextSvgExts.contains(ext) {
            let svgName = "v8_txt_\(id)_\(hashPart).svg"
            guard let svgPath = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: svgName) else { return nil }
            if fm.fileExists(atPath: svgPath) { return (svgPath, "image/svg+xml") }
            return runThumbDedup(key: svgName) {
                try? fm.createDirectory(atPath: store.thumbsDir, withIntermediateDirectories: true)
                return self.generateTextPreviewSvg(name: name, ext: ext, srcPath: srcPath, destPath: svgPath)
            }
        }

        let isImage = Self.thumbSipsExts.contains(ext)
        let isQL = Self.thumbQlExts.contains(ext)
        guard isImage || isQL else { return nil }

        let isVideo = Self.videoThumbExts.contains(ext)
        let keepPng = isQL && !isVideo
        let thumbExt = keepPng ? "png" : "jpg"
        let thumbMime = keepPng ? "image/png" : "image/jpeg"
        let thumbName = "v3_\(id)_\(hashPart).\(thumbExt)"
        guard let thumbPath = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: thumbName) else { return nil }

        if fm.fileExists(atPath: thumbPath) { return (thumbPath, thumbMime) }
        if ext == "html" || ext == "htm" {
            if let fbPath = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: "v4_htmlfb_\(id)_\(hashPart).svg"),
               fm.fileExists(atPath: fbPath) {
                return (fbPath, "image/svg+xml")
            }
        }

        return runThumbDedup(key: thumbName) {
            try? fm.createDirectory(atPath: store.thumbsDir, withIntermediateDirectories: true)
            if isImage {
                let tmpOut = (store.thumbsDir as NSString).appendingPathComponent("\(thumbName).tmp.\(getpid()).\(VaultStoreEngine.nowMs()).jpg")
                let res = VaultStoreEngine.runProcess("/usr/bin/sips", args: ["-Z", "600", "-s", "format", "jpeg", srcPath, "--out", tmpOut], timeout: 15.0)
                if res.status == 0 && fm.fileExists(atPath: tmpOut) {
                    _ = rename(tmpOut, thumbPath)
                    store.invalidateThumbCountCache()
                    return (thumbPath, "image/jpeg")
                }
                try? fm.removeItem(atPath: tmpOut)
                return nil
            }
            if isQL {
                if let ql = self.generateQuickLookThumb(srcPath: srcPath, thumbPath: thumbPath, thumbName: thumbName, preserveAlphaPng: keepPng) {
                    store.invalidateThumbCountCache()
                    return ql
                }
                if ext == "html" || ext == "htm" {
                    let itemSize = (item["size"] as? NSNumber)?.int64Value ?? 0
                    if let fbPath = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: "v4_htmlfb_\(id)_\(hashPart).svg") {
                        return self.generateHtmlReportSvg(name: name, size: itemSize, srcPath: srcPath, destPath: fbPath)
                    }
                }
            }
            return nil
        }
    }

    private func escapeSvgText(_ str: String) -> String {
        str.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private func generateAudioWaveformSvg(srcPath: String, destPath: String) -> (path: String, mime: String)? {
        var st = stat()
        guard stat(srcPath, &st) == 0 else { return nil }
        let totalSize = Int64(st.st_size)
        let barCount = 44
        var bars = [Double](repeating: 0.18, count: barCount)

        if totalSize > 128, let fh = FileHandle(forReadingAtPath: srcPath) {
            defer { try? fh.close() }
            let startOffset = min(Int64(256), Int64(Double(totalSize) * 0.05))
            let span = max(Int64(1), totalSize - startOffset)
            var energies: [Double] = []
            var maxEnergy = 0.001

            for i in 0..<barCount {
                let pos = startOffset + Int64((Double(i) / Double(barCount)) * Double(span))
                let len = Int(min(Int64(512), max(Int64(0), totalSize - pos)))
                if len <= 1 {
                    energies.append(0.15)
                    continue
                }
                try? fh.seek(toOffset: UInt64(pos))
                let chunk = fh.readData(ofLength: len)
                if chunk.count <= 1 {
                    energies.append(0.15)
                    continue
                }
                var sum = 0.0
                var sumSq = 0.0
                for b in chunk {
                    let v = Double(Int(b) - 128)
                    sum += abs(v)
                    sumSq += v * v
                }
                let n = Double(chunk.count)
                let energy = sqrt(sumSq / n) * 0.65 + (sum / n) * 0.35
                energies.append(energy)
                if energy > maxEnergy { maxEnergy = energy }
            }
            let minE = energies.min() ?? 0
            let range = max(1.0, maxEnergy - minE)
            for i in 0..<barCount {
                let norm = (energies[i] - minE) / range
                let env = 0.45 + 0.55 * sin((Double(i + 1) / Double(barCount + 1)) * Double.pi)
                bars[i] = max(0.12, min(1.0, (0.2 + 0.8 * pow(norm, 0.72)) * env))
            }
        }

        let w = 360.0, midY = 240.0
        let barCountUse = 34
        let gap = 8.4
        let startX = (w - Double(barCountUse - 1) * gap) / 2.0
        var rects = ""
        for i in 0..<barCountUse {
            let srcIdx = min(barCount - 1, Int((Double(i) / Double(barCountUse)) * Double(barCount)))
            let val = bars[srcIdx]
            let bh = Double(Int(round(20.0 + val * 188.0)))
            let x = String(format: "%.1f", startX + Double(i) * gap - 2.3)
            let y = String(format: "%.1f", midY - bh / 2.0)
            let op = String(format: "%.2f", 0.48 + val * 0.52)
            rects += "<rect x=\"\(x)\" y=\"\(y)\" width=\"4.6\" height=\"\(Int(bh))\" rx=\"2.3\" fill=\"url(#wg)\" opacity=\"\(op)\"/>"
        }

        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 360 480">
          <defs>
            <radialGradient id="bg" cx="50%" cy="48%" r="64%">
              <stop offset="0%" stop-color="#143542"/>
              <stop offset="56%" stop-color="#101820"/>
              <stop offset="100%" stop-color="#0b0d11"/>
            </radialGradient>
            <linearGradient id="wg" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#7dd3fc"/>
              <stop offset="50%" stop-color="#22d3ee"/>
              <stop offset="100%" stop-color="#0284c7"/>
            </linearGradient>
          </defs>
          <rect width="360" height="480" fill="url(#bg)"/>
          <line x1="36" y1="240" x2="324" y2="240" stroke="rgba(103,232,249,0.16)" stroke-width="1"/>
          \(rects)
        </svg>
        """
        guard let data = svg.data(using: .utf8),
              (try? VaultStoreEngine.writeFileAtomic(toPath: destPath, data: data)) != nil else { return nil }
        return (destPath, "image/svg+xml")
    }

    private func charVisualPx(_ ch: Character, fontSize: Double, isMono: Bool) -> Double {
        let code = ch.unicodeScalars.first?.value ?? 65
        if code > 0x2e7f { return fontSize * (isMono ? 1.08 : 1.05) }
        if isMono { return fontSize * 0.64 }
        if "WMmw@%&".contains(ch) { return fontSize * 0.84 }
        if "ilI1.,:;'!|/()[] -".contains(ch) { return fontSize * 0.38 }
        if ch >= "A" && ch <= "Z" { return fontSize * 0.68 }
        return fontSize * 0.58
    }

    private func truncateByPx(_ str: String, maxPx: Double, fontSize: Double, isMono: Bool) -> String {
        var px = 0.0
        var out = ""
        let ellPx = fontSize * 0.9
        for ch in str {
            let w = charVisualPx(ch, fontSize: fontSize, isMono: isMono)
            if px + w > maxPx - ellPx {
                return out.replacingOccurrences(of: #"\s+$"#, with: "", options: .regularExpression) + "…"
            }
            px += w
            out.append(ch)
        }
        return out
    }

    private func wrapLinesByPx(_ str: String, maxPx: Double, fontSize: Double, isMono: Bool, maxLines: Int) -> [String] {
        if str.isEmpty { return [""] }
        var lines: [String] = []
        var cur = ""
        var px = 0.0
        for ch in str {
            let w = charVisualPx(ch, fontSize: fontSize, isMono: isMono)
            if !cur.isEmpty && px + w > maxPx {
                lines.append(cur)
                if lines.count >= maxLines {
                    let last = lines[lines.count - 1]
                    lines[lines.count - 1] = truncateByPx(last + String(ch), maxPx: maxPx, fontSize: fontSize, isMono: isMono)
                    return lines
                }
                cur = ch == " " ? "" : String(ch)
                px = ch == " " ? 0 : w
            } else {
                cur.append(ch)
                px += w
            }
        }
        if !cur.isEmpty { lines.append(cur) }
        return lines
    }

    private func generateTextPreviewSvg(name: String, ext: String, srcPath: String, destPath: String) -> (path: String, mime: String)? {
        guard let fh = FileHandle(forReadingAtPath: srcPath) else { return nil }
        let chunk = fh.readData(ofLength: 16384)
        try? fh.close()
        var raw = String(decoding: chunk, as: UTF8.self)
        if raw.hasPrefix("\u{FEFF}") { raw.removeFirst() }
        raw = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let isMd = ext == "md" || ext == "markdown"

        var blocks: [(kind: String, text: String)] = []
        var prevBlank = false
        for rawLine in raw.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if !prevBlank && !blocks.isEmpty {
                    blocks.append(("blank", ""))
                    prevBlank = true
                }
                continue
            }
            prevBlank = false
            let tNS = trimmed as NSString
            let tRange = NSRange(location: 0, length: tNS.length)
            if isMd, let m = Self.mdHeadingRegex.firstMatch(in: trimmed, range: tRange) {
                let lv = m.range(at: 1).length
                let clean = tNS.substring(from: m.range.location + m.range.length)
                    .replacingOccurrences(of: "**", with: "")
                    .replacingOccurrences(of: "`", with: "")
                blocks.append((lv == 1 ? "h1" : "h2", clean))
            } else if isMd, let m = Self.mdBulletRegex.firstMatch(in: trimmed, range: tRange) {
                let clean = tNS.substring(from: m.range.location + m.range.length)
                    .replacingOccurrences(of: "**", with: "")
                    .replacingOccurrences(of: "`", with: "")
                blocks.append(("bullet", clean))
            } else if isMd && trimmed.hasPrefix("|") && Self.mdTableSepRegex.firstMatch(in: trimmed, range: tRange) == nil {
                let inner = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "|"))
                let clean = inner.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.joined(separator: " · ")
                blocks.append(("table", clean))
            } else if !isMd && Self.codeKwRegex.firstMatch(in: trimmed, range: tRange) != nil {
                blocks.append(("code-kw", rawLine.replacingOccurrences(of: "\t", with: "  ")))
            } else {
                let clean = isMd ? trimmed.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "") : rawLine.replacingOccurrences(of: "\t", with: "  ")
                blocks.append(("body", clean))
            }
            if blocks.count >= 28 { break }
        }

        let H = 480.0, padX = 20.0, contentW = 320.0, maxY = H - 24.0
        var y = 62.0
        var bodySvg = ""

        for row in blocks {
            if y > maxY { break }
            switch row.kind {
            case "blank":
                y += 6
            case "h1":
                for wl in wrapLinesByPx(row.text, maxPx: contentW, fontSize: 13.5, isMono: false, maxLines: 3) {
                    if y > maxY { break }
                    bodySvg += "<text x=\"20\" y=\"\(y)\" fill=\"#f8fafc\" font-size=\"13.5\" font-weight=\"700\" font-family=\"SF Pro Display,PingFang SC,-apple-system,sans-serif\">\(escapeSvgText(wl))</text>"
                    y += 19
                }
                if y <= maxY {
                    bodySvg += "<line x1=\"20\" y1=\"\(y - 9)\" x2=\"340\" y2=\"\(y - 9)\" stroke=\"rgba(148,163,184,0.2)\" stroke-width=\"1\"/>"
                    y += 4
                }
            case "h2":
                for wl in wrapLinesByPx(row.text, maxPx: contentW, fontSize: 11.8, isMono: false, maxLines: 2) {
                    if y > maxY { break }
                    bodySvg += "<text x=\"20\" y=\"\(y)\" fill=\"#93c5fd\" font-size=\"11.8\" font-weight=\"600\" font-family=\"SF Pro Display,PingFang SC,-apple-system,sans-serif\">\(escapeSvgText(wl))</text>"
                    y += 17
                }
                y += 2
            case "bullet":
                let wrapped = wrapLinesByPx(row.text, maxPx: contentW - 13, fontSize: 10.6, isMono: false, maxLines: 3)
                for (idx, wl) in wrapped.enumerated() {
                    if y > maxY { break }
                    if idx == 0 {
                        bodySvg += "<circle cx=\"24\" cy=\"\(y - 3.5)\" r=\"2\" fill=\"#60a5fa\"/>"
                    }
                    bodySvg += "<text x=\"33\" y=\"\(y)\" fill=\"#dbe2ee\" font-size=\"10.6\" font-family=\"SF Pro Text,PingFang SC,-apple-system,sans-serif\">\(escapeSvgText(wl))</text>"
                    y += 16
                }
                y += 2
            case "table":
                let wrapped = wrapLinesByPx(row.text, maxPx: contentW - 12, fontSize: 10, isMono: true, maxLines: 2)
                let boxH = Double(wrapped.count) * 14.5 + 4
                if y + boxH - 12 <= maxY + 8 {
                    bodySvg += "<rect x=\"\(padX - 2)\" y=\"\(y - 11)\" width=\"\(contentW + 4)\" height=\"\(boxH)\" rx=\"4\" fill=\"rgba(255,255,255,0.045)\"/>"
                    for wl in wrapped {
                        if y > maxY { break }
                        bodySvg += "<text x=\"\(padX + 5)\" y=\"\(y)\" fill=\"#cbd5e1\" font-size=\"10\" font-family=\"SF Mono,PingFang SC,monospace\">\(escapeSvgText(wl))</text>"
                        y += 14.5
                    }
                    y += 5
                }
            case "code-kw":
                for wl in wrapLinesByPx(row.text, maxPx: contentW, fontSize: 10.2, isMono: true, maxLines: 3) {
                    if y > maxY { break }
                    bodySvg += "<text x=\"20\" y=\"\(y)\" fill=\"#7dd3fc\" font-size=\"10.2\" font-family=\"SF Mono,Menlo,monospace\">\(escapeSvgText(wl))</text>"
                    y += 15.5
                }
            default:
                let isMono = !isMd
                let fs = isMd ? 10.6 : 10.2
                let font = isMd ? "SF Pro Text,PingFang SC,-apple-system,sans-serif" : "SF Mono,Menlo,PingFang SC,monospace"
                for wl in wrapLinesByPx(row.text, maxPx: contentW, fontSize: fs, isMono: isMono, maxLines: 4) {
                    if y > maxY { break }
                    bodySvg += "<text x=\"20\" y=\"\(y)\" fill=\"#cbd5e1\" font-size=\"\(fs)\" font-family=\"\(font)\">\(escapeSvgText(wl))</text>"
                    y += 15.5
                }
                y += 2
            }
        }

        let accent = isMd ? "#8b5cf6" : "#3b82f6"
        let headerTitle = truncateByPx(name, maxPx: 184, fontSize: 10.5, isMono: false)
        let svg = """
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 360 480" preserveAspectRatio="xMidYMin meet">
          <defs>
            <linearGradient id="tbg" x1="0" y1="0" x2="0.35" y2="1">
              <stop offset="0%" stop-color="#1b1e28"/>
              <stop offset="100%" stop-color="#111319"/>
            </linearGradient>
            <linearGradient id="fade" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#111319" stop-opacity="0"/>
              <stop offset="100%" stop-color="#111319" stop-opacity="0.96"/>
            </linearGradient>
            <clipPath id="safe-text-clip">
              <rect x="0" y="38" width="348" height="442"/>
            </clipPath>
          </defs>
          <rect width="360" height="480" fill="url(#tbg)"/>
          <rect x="0" y="0" width="360" height="38" fill="rgba(255,255,255,0.035)"/>
          <line x1="0" y1="38" x2="360" y2="38" stroke="rgba(255,255,255,0.07)" stroke-width="1"/>
          <circle cx="19" cy="19" r="3.8" fill="#ef4444" opacity="0.72"/>
          <circle cx="32" cy="19" r="3.8" fill="#f59e0b" opacity="0.72"/>
          <circle cx="45" cy="19" r="3.8" fill="#22c55e" opacity="0.72"/>
          <rect x="59" y="13" width="3.5" height="12" rx="1.75" fill="\(accent)"/>
          <text x="69" y="22.5" fill="#94a3b8" font-size="10.5" font-family="SF Pro Text,PingFang SC,sans-serif">\(escapeSvgText(headerTitle))</text>
          <g clip-path="url(#safe-text-clip)">\(bodySvg)</g>
          <rect x="0" y="434" width="360" height="46" fill="url(#fade)"/>
        </svg>
        """
        guard let data = svg.data(using: .utf8),
              (try? VaultStoreEngine.writeFileAtomic(toPath: destPath, data: data)) != nil else { return nil }
        return (destPath, "image/svg+xml")
    }

    private func prepareHtmlForQuickLook(srcPath: String, tmpDir: String) -> String {
        var st = stat()
        guard stat(srcPath, &st) == 0, Int64(st.st_size) > Int64(1.5 * 1024 * 1024) else { return srcPath }
        guard let fh = FileHandle(forReadingAtPath: srcPath) else { return srcPath }
        let chunk = fh.readData(ofLength: 2 * 1024 * 1024)
        try? fh.close()

        var cleaned = String(decoding: chunk, as: UTF8.self)
        cleaned = Self.base64MediaRegex.stringByReplacingMatches(in: cleaned, range: NSRange(location: 0, length: (cleaned as NSString).length), withTemplate: "")

        let tinySvg = "data:image/svg+xml,%3Csvg xmlns=%22http://www.w3.org/2000/svg%22 viewBox=%220 0 16 9%22%3E%3Crect width=%2216%22 height=%229%22 fill=%22%23e2e8f0%22/%3E%3C/svg%3E"
        let ns = cleaned as NSString
        let matches = Self.base64ImageRegex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
        if !matches.isEmpty {
            var keptImgs = 0
            var keptBytes = 0
            var rebuilt = ""
            var cursor = 0
            for m in matches {
                if m.range.location > cursor {
                    rebuilt += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
                }
                let matchStr = ns.substring(with: m.range)
                if keptImgs < 4 && keptBytes + matchStr.count <= 680 * 1024 {
                    keptImgs += 1
                    keptBytes += matchStr.count
                    rebuilt += matchStr
                } else {
                    rebuilt += tinySvg
                }
                cursor = m.range.location + m.range.length
            }
            if cursor < ns.length {
                rebuilt += ns.substring(from: cursor)
            }
            cleaned = rebuilt
        }

        if cleaned.utf8.count > 900 * 1024 {
            let prefix = String(cleaned.prefix(900 * 1024))
            if let cut = prefix.lastIndex(of: ">") {
                cleaned = String(prefix[...cut]) + "\n</body></html>"
            } else {
                cleaned = prefix + "\n</body></html>"
            }
        }
        let trimPath = (tmpDir as NSString).appendingPathComponent("preview_fold.html")
        try? cleaned.write(toFile: trimPath, atomically: true, encoding: .utf8)
        return trimPath
    }

    private func stripHtmlTags(_ s: String) -> String {
        var r = Self.htmlScriptRegex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: (s as NSString).length), withTemplate: " ")
        r = Self.htmlStyleRegex.stringByReplacingMatches(in: r, range: NSRange(location: 0, length: (r as NSString).length), withTemplate: " ")
        r = Self.htmlTagRegex.stringByReplacingMatches(in: r, range: NSRange(location: 0, length: (r as NSString).length), withTemplate: " ")
        r = r.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
        return r.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func generateHtmlReportSvg(name: String, size: Int64, srcPath: String, destPath: String) -> (path: String, mime: String)? {
        guard let fh = FileHandle(forReadingAtPath: srcPath) else { return nil }
        let chunk = fh.readData(ofLength: 650 * 1024)
        try? fh.close()
        let headText = String(decoding: chunk, as: UTF8.self)
        let ns = headText as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        let titleRaw: String
        if let m = Self.htmlH1Regex.firstMatch(in: headText, range: fullRange) {
            titleRaw = stripHtmlTags(ns.substring(with: m.range(at: 1)))
        } else if let m = Self.htmlTitleRegex.firstMatch(in: headText, range: fullRange) {
            titleRaw = stripHtmlTags(ns.substring(with: m.range(at: 1)))
        } else {
            titleRaw = name.replacingOccurrences(of: #"\.html?$"#, with: "", options: [.regularExpression, .caseInsensitive])
        }

        var kpis: [(lbl: String, val: String)] = []
        for m in Self.htmlKpiRegex.matches(in: headText, range: fullRange).prefix(4) {
            let inner = ns.substring(with: m.range(at: 1))
            let iNS = inner as NSString
            let iRange = NSRange(location: 0, length: iNS.length)
            if let lm = Self.htmlKpiLblRegex.firstMatch(in: inner, range: iRange),
               let vm = Self.htmlKpiValRegex.firstMatch(in: inner, range: iRange) {
                kpis.append((stripHtmlTags(iNS.substring(with: lm.range(at: 1))), stripHtmlTags(iNS.substring(with: vm.range(at: 1)))))
            } else {
                let txt = stripHtmlTags(inner)
                if txt.count >= 2 { kpis.append(("", String(txt.prefix(26)))) }
            }
        }

        var embeddedImgs: [String] = []
        for m in Self.htmlEmbeddedImgRegex.matches(in: headText, range: fullRange).prefix(2) {
            let uri = ns.substring(with: m.range(at: 1)).components(separatedBy: .whitespacesAndNewlines).joined()
            embeddedImgs.append(uri)
        }

        var sections: [(isHeading: Bool, text: String)] = []
        var seenSec = Set<String>()
        for m in Self.htmlSectionRegex.matches(in: headText, range: fullRange) {
            if sections.count >= 16 { break }
            let tag = ns.substring(with: m.range(at: 1)).lowercased()
            let txt = stripHtmlTags(ns.substring(with: m.range(at: 2)))
            if txt.count < 3 || txt == titleRaw || !seenSec.insert(txt).inserted { continue }
            sections.append((tag == "h2" || tag == "h3", txt))
        }

        let W = 420.0, H = 560.0
        var y = 66.0
        var titleSvg = ""
        for tl in wrapLinesByPx(titleRaw.isEmpty ? name : titleRaw, maxPx: W - 48, fontSize: 14.5, isMono: false, maxLines: 2) {
            titleSvg += "<text x=\"24\" y=\"\(y)\" fill=\"#f8fafc\" font-size=\"14.5\" font-weight=\"700\" font-family=\"SF Pro Display,PingFang SC,-apple-system,sans-serif\">\(escapeSvgText(tl))</text>"
            y += 20
        }

        var kpiSvg = ""
        let kpiY = max(102.0, y + 6.0)
        if !kpis.isEmpty {
            let cols = min(2, kpis.count)
            let cardW = (W - 48.0 - Double(cols - 1) * 10.0) / Double(cols)
            for (idx, kp) in kpis.prefix(4).enumerated() {
                let col = idx % cols
                let row = idx / cols
                let cx = 24.0 + Double(col) * (cardW + 10.0)
                let cy = kpiY + Double(row) * 46.0
                kpiSvg += "<rect x=\"\(cx)\" y=\"\(cy)\" width=\"\(cardW)\" height=\"38\" rx=\"8\" fill=\"rgba(255,255,255,0.08)\" stroke=\"rgba(255,255,255,0.14)\"/>"
                if !kp.lbl.isEmpty {
                    kpiSvg += "<text x=\"\(cx + 10)\" y=\"\(cy + 14.5)\" fill=\"#94a3b8\" font-size=\"9\" font-family=\"SF Pro Text,PingFang SC,sans-serif\">\(escapeSvgText(truncateByPx(kp.lbl, maxPx: cardW - 20, fontSize: 9, isMono: false)))</text>"
                    kpiSvg += "<text x=\"\(cx + 10)\" y=\"\(cy + 30)\" fill=\"#f8fafc\" font-size=\"12\" font-weight=\"700\" font-family=\"SF Pro Display,PingFang SC,sans-serif\">\(escapeSvgText(truncateByPx(kp.val, maxPx: cardW - 20, fontSize: 12, isMono: false)))</text>"
                } else {
                    kpiSvg += "<text x=\"\(cx + 10)\" y=\"\(cy + 23)\" fill=\"#e2e8f0\" font-size=\"10.5\" font-weight=\"600\" font-family=\"SF Pro Text,PingFang SC,sans-serif\">\(escapeSvgText(truncateByPx(kp.val, maxPx: cardW - 20, fontSize: 10.5, isMono: false)))</text>"
                }
            }
        }

        let headerH = kpis.count > 2 ? (kpiY + 100.0) : (!kpis.isEmpty ? (kpiY + 54.0) : (y + 18.0))
        var bodyY = headerH + 20.0
        var bodySvg = ""

        if !embeddedImgs.isEmpty {
            let cols = embeddedImgs.count
            let imgW = (W - 48.0 - Double(cols - 1) * 10.0) / Double(cols)
            let imgH = cols == 1 ? 150.0 : 122.0
            for (idx, dataUri) in embeddedImgs.enumerated() {
                let ix = 24.0 + Double(idx) * (imgW + 10.0)
                let clipId = "himg_\(idx)"
                bodySvg += "<defs><clipPath id=\"\(clipId)\"><rect x=\"\(ix)\" y=\"\(bodyY)\" width=\"\(imgW)\" height=\"\(imgH)\" rx=\"8\"/></clipPath></defs>"
                bodySvg += "<rect x=\"\(ix)\" y=\"\(bodyY)\" width=\"\(imgW)\" height=\"\(imgH)\" rx=\"8\" fill=\"#e2e8f0\" stroke=\"#cbd5e1\"/>"
                bodySvg += "<image href=\"\(dataUri)\" x=\"\(ix)\" y=\"\(bodyY)\" width=\"\(imgW)\" height=\"\(imgH)\" preserveAspectRatio=\"xMidYMid slice\" clip-path=\"url(#\(clipId))\"/>"
            }
            bodyY += imgH + 22.0
        }

        for sec in sections {
            if bodyY > H - 24 { break }
            let lines = wrapLinesByPx(sec.text, maxPx: W - 56, fontSize: sec.isHeading ? 12 : 10.6, isMono: false, maxLines: sec.isHeading ? 1 : 2)
            if sec.isHeading {
                bodySvg += "<rect x=\"22\" y=\"\(bodyY - 11)\" width=\"3.5\" height=\"13\" rx=\"1.75\" fill=\"#2563eb\"/>"
                bodySvg += "<text x=\"32\" y=\"\(bodyY)\" fill=\"#0f172a\" font-size=\"12\" font-weight=\"700\" font-family=\"SF Pro Text,PingFang SC,sans-serif\">\(escapeSvgText(lines.first ?? ""))</text>"
                bodyY += 20
            } else {
                for ln in lines {
                    if bodyY > H - 22 { break }
                    bodySvg += "<text x=\"24\" y=\"\(bodyY)\" fill=\"#475569\" font-size=\"10.6\" font-family=\"SF Pro Text,PingFang SC,sans-serif\">\(escapeSvgText(ln))</text>"
                    bodyY += 15.5
                }
                bodyY += 4
            }
        }

        let sizeLabel = size > 1_048_576 ? String(format: "%.1f MB", Double(size) / 1_048_576.0) : "\(Int(round(Double(size) / 1024.0))) KB"
        let svg = """
        <?xml version="1.0" encoding="UTF-8"?>
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 420 560" width="420" height="560">
          <defs>
            <linearGradient id="hdr" x1="0" y1="0" x2="1" y2="1">
              <stop offset="0%" stop-color="#0f172a"/>
              <stop offset="100%" stop-color="#1e293b"/>
            </linearGradient>
            <linearGradient id="fade" x1="0" y1="0" x2="0" y2="1">
              <stop offset="0%" stop-color="#f8fafc" stop-opacity="0"/>
              <stop offset="100%" stop-color="#f8fafc" stop-opacity="1"/>
            </linearGradient>
          </defs>
          <rect width="420" height="560" fill="#f8fafc"/>
          <rect width="420" height="\(headerH)" fill="url(#hdr)"/>
          <circle cx="24" cy="24" r="4" fill="#ef4444" opacity="0.85"/>
          <circle cx="38" cy="24" r="4" fill="#f59e0b" opacity="0.85"/>
          <circle cx="52" cy="24" r="4" fill="#22c55e" opacity="0.85"/>
          <rect x="302" y="15" width="96" height="18" rx="9" fill="rgba(59,130,246,0.22)" stroke="rgba(96,165,250,0.4)"/>
          <text x="350" y="27.5" text-anchor="middle" fill="#93c5fd" font-size="9.5" font-weight="600" font-family="SF Mono,Menlo,monospace">HTML · \(escapeSvgText(sizeLabel))</text>
          \(titleSvg)
          \(kpiSvg)
          \(bodySvg)
          <rect x="0" y="518" width="420" height="42" fill="url(#fade)"/>
        </svg>
        """
        guard let data = svg.data(using: .utf8),
              (try? VaultStoreEngine.writeFileAtomic(toPath: destPath, data: data)) != nil else { return nil }
        return (destPath, "image/svg+xml")
    }

    private func generateQuickLookThumb(srcPath: String, thumbPath: String, thumbName: String, preserveAlphaPng: Bool) -> (path: String, mime: String)? {
        let store = VaultStoreEngine.shared
        let fm = FileManager.default
        let tmpDir = (store.thumbsDir as NSString).appendingPathComponent(".qltmp_\(getpid())_\(VaultStoreEngine.nowMs())_\(VaultStoreEngine.generateId(byteCount: 3))")
        defer { try? fm.removeItem(atPath: tmpDir) }
        try? fm.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)

        let lower = srcPath.lowercased()
        let targetSrc = (lower.hasSuffix(".html") || lower.hasSuffix(".htm")) ? prepareHtmlForQuickLook(srcPath: srcPath, tmpDir: tmpDir) : srcPath
        let ql = VaultStoreEngine.runProcess("/usr/bin/qlmanage", args: ["-t", "-s", "600", "-o", tmpDir, targetSrc], timeout: 20.0)
        guard ql.status == 0,
              let entries = try? fm.contentsOfDirectory(atPath: tmpDir),
              let produced = entries.first(where: { $0.lowercased().hasSuffix(".png") || $0.lowercased().hasSuffix(".jpg") || $0.lowercased().hasSuffix(".jpeg") }) else {
            return nil
        }
        let rawFile = (tmpDir as NSString).appendingPathComponent(produced)
        let fmt = preserveAlphaPng ? "png" : "jpeg"
        let extOut = preserveAlphaPng ? "png" : "jpg"
        let tmpOut = (store.thumbsDir as NSString).appendingPathComponent("\(thumbName).tmp.\(getpid()).\(VaultStoreEngine.nowMs()).\(extOut)")
        let sips = VaultStoreEngine.runProcess("/usr/bin/sips", args: ["-Z", "600", "-s", "format", fmt, rawFile, "--out", tmpOut], timeout: 15.0)
        if sips.status == 0 && fm.fileExists(atPath: tmpOut) {
            _ = rename(tmpOut, thumbPath)
            return (thumbPath, preserveAlphaPng ? "image/png" : "image/jpeg")
        }
        try? fm.removeItem(atPath: tmpOut)
        return nil
    }

    // MARK: - Office XML 解析、编辑保存与 QuickLook HTML 预览
    static func decodeXmlEntities(_ str: String) -> String {
        var s = str
        let hexMatches = hexEntityRegex.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length)).reversed()
        for m in hexMatches {
            let ns = s as NSString
            let hexStr = ns.substring(with: m.range(at: 1))
            if let code = UInt32(hexStr, radix: 16), let scalar = UnicodeScalar(code) {
                s = ns.replacingCharacters(in: m.range, with: String(scalar))
            }
        }
        let decMatches = decEntityRegex.matches(in: s, range: NSRange(location: 0, length: (s as NSString).length)).reversed()
        for m in decMatches {
            let ns = s as NSString
            let decStr = ns.substring(with: m.range(at: 1))
            if let code = UInt32(decStr, radix: 10), let scalar = UnicodeScalar(code) {
                s = ns.replacingCharacters(in: m.range, with: String(scalar))
            }
        }
        return s.replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    static func escapeXmlText(_ str: String) -> String {
        let filtered = String(str.unicodeScalars.filter { sc in
            let v = sc.value
            return v == 0x09 || v == 0x0A || v == 0x0D || v >= 0x20
        })
        return filtered
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    static func getXmlAttr(_ tag: String, name: String) -> String {
        guard let re = try? NSRegularExpression(pattern: "(?:^|\\s)\(NSRegularExpression.escapedPattern(for: name))\\s*=\\s*\"([^\"]*)\"", options: [.caseInsensitive]) else { return "" }
        let ns = tag as NSString
        guard let m = re.firstMatch(in: tag, range: NSRange(location: 0, length: ns.length)) else { return "" }
        return decodeXmlEntities(ns.substring(with: m.range(at: 1)))
    }

    static func colLettersToIndex(_ letters: String) -> Int {
        var idx = 0
        for ch in letters.uppercased().utf8 {
            idx = idx * 26 + (Int(ch) - 64)
        }
        return max(0, idx - 1)
    }

    static func indexToExcelCol(_ idx: Int) -> String {
        var n = idx + 1
        var out = ""
        while n > 0 {
            let rem = (n - 1) % 26
            out = String(UnicodeScalar(65 + rem)!) + out
            n = (n - 1) / 26
        }
        return out
    }

    private static func unzipList(_ filePath: String) -> [String] {
        let res = VaultStoreEngine.runProcess("/usr/bin/unzip", args: ["-Z1", filePath], timeout: 15.0)
        guard let out = String(data: res.stdout, encoding: .utf8) else { return [] }
        return out.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private static func unzipReadEntry(_ filePath: String, entry: String) -> String {
        let res = VaultStoreEngine.runProcess("/usr/bin/unzip", args: ["-p", filePath, entry], timeout: 15.0)
        guard res.status == 0 else { return "" }
        return String(decoding: res.stdout, as: UTF8.self)
    }

    func parseXlsxFile(_ filePath: String) -> [String: Any] {
        let entries = Self.unzipList(filePath)
        let entrySet = Set(entries)

        var sharedStrings: [String] = []
        if entrySet.contains("xl/sharedStrings.xml") {
            let ssXml = Self.unzipReadEntry(filePath, entry: "xl/sharedStrings.xml")
            let ns = ssXml as NSString
            for m in Self.siRegex.matches(in: ssXml, range: NSRange(location: 0, length: ns.length)) {
                var body = ns.substring(with: m.range(at: 1))
                body = Self.rphRegex.stringByReplacingMatches(in: body, range: NSRange(location: 0, length: (body as NSString).length), withTemplate: "")
                let bNS = body as NSString
                var text = ""
                for tm in Self.tTagRegex.matches(in: body, range: NSRange(location: 0, length: bNS.length)) {
                    text += Self.decodeXmlEntities(bNS.substring(with: tm.range(at: 1)))
                }
                sharedStrings.append(text)
            }
        }

        var relMap: [String: String] = [:]
        if entrySet.contains("xl/_rels/workbook.xml.rels") {
            let relXml = Self.unzipReadEntry(filePath, entry: "xl/_rels/workbook.xml.rels")
            let ns = relXml as NSString
            for m in Self.relTagRegex.matches(in: relXml, range: NSRange(location: 0, length: ns.length)) {
                let tag = ns.substring(with: m.range)
                let rid = Self.getXmlAttr(tag, name: "Id")
                var target = Self.getXmlAttr(tag, name: "Target")
                if !rid.isEmpty && !target.isEmpty {
                    target = target.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
                    if target.hasPrefix("./") { target = String(target.dropFirst(2)) }
                    if !target.hasPrefix("xl/") { target = "xl/" + target }
                    relMap[rid] = target
                }
            }
        }

        var sheetDefs: [(name: String, target: String)] = []
        if entrySet.contains("xl/workbook.xml") {
            let wbXml = Self.unzipReadEntry(filePath, entry: "xl/workbook.xml")
            let ns = wbXml as NSString
            for m in Self.sheetTagRegex.matches(in: wbXml, range: NSRange(location: 0, length: ns.length)) {
                let tag = ns.substring(with: m.range)
                let name = Self.getXmlAttr(tag, name: "name")
                let rId = Self.getXmlAttr(tag, name: "r:id").isEmpty ? Self.getXmlAttr(tag, name: "id") : Self.getXmlAttr(tag, name: "r:id")
                if let target = relMap[rId], entrySet.contains(target) {
                    sheetDefs.append((name.isEmpty ? "Sheet\(sheetDefs.count + 1)" : name, target))
                }
            }
        }
        if sheetDefs.isEmpty {
            let fallbacks = entries.filter {
                Self.sheetFallbackRegex.firstMatch(in: $0, range: NSRange(location: 0, length: ($0 as NSString).length)) != nil
            }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            for (idx, t) in fallbacks.enumerated() {
                sheetDefs.append(("Sheet\(idx + 1)", t))
            }
        }

        let maxRows = 500
        let maxCols = 60
        var sheets: [[String: Any]] = []

        for def in sheetDefs.prefix(20) {
            let xml = Self.unzipReadEntry(filePath, entry: def.target)
            let ns = xml as NSString
            var rows: [[Int: String]] = []
            var rowNums: [Int] = []
            var totalRows = 0
            var maxCol = 0
            var lastRowNum = 0

            for rm in Self.rowTagRegex.matches(in: xml, range: NSRange(location: 0, length: ns.length)) {
                totalRows += 1
                let rowAttrs = ns.substring(with: rm.range(at: 1))
                let curRowNum = Int(Self.getXmlAttr(rowAttrs, name: "r")) ?? (lastRowNum + 1)
                lastRowNum = curRowNum
                if rows.count >= maxRows { continue }

                let rowContent = ns.substring(with: rm.range(at: 2))
                let rcNS = rowContent as NSString
                var cells: [Int: String] = [:]
                var autoCol = 0

                for cm in Self.cellTagRegex.matches(in: rowContent, range: NSRange(location: 0, length: rcNS.length)) {
                    let attrs = rcNS.substring(with: cm.range(at: 1))
                    let inner = cm.range(at: 2).location != NSNotFound ? rcNS.substring(with: cm.range(at: 2)) : ""
                    let ref = Self.getXmlAttr(attrs, name: "r")
                    let colIdx: Int
                    if let clm = Self.colLettersRegex.firstMatch(in: ref, range: NSRange(location: 0, length: (ref as NSString).length)) {
                        colIdx = Self.colLettersToIndex((ref as NSString).substring(with: clm.range(at: 1)))
                    } else {
                        colIdx = autoCol
                    }
                    autoCol = colIdx + 1
                    if colIdx >= maxCols { continue }

                    let type = Self.getXmlAttr(attrs, name: "t")
                    var value = ""
                    let iNS = inner as NSString
                    if type == "inlineStr" {
                        for tm in Self.tTagRegex.matches(in: inner, range: NSRange(location: 0, length: iNS.length)) {
                            value += Self.decodeXmlEntities(iNS.substring(with: tm.range(at: 1)))
                        }
                    } else if let vm = Self.vTagRegex.firstMatch(in: inner, range: NSRange(location: 0, length: iNS.length)) {
                        let rawV = Self.decodeXmlEntities(iNS.substring(with: vm.range(at: 1)))
                        if type == "s", let si = Int(rawV), si >= 0, si < sharedStrings.count {
                            value = sharedStrings[si]
                        } else if type == "b" {
                            value = rawV == "1" ? "TRUE" : "FALSE"
                        } else {
                            value = rawV
                        }
                    }
                    cells[colIdx] = value
                    if !value.isEmpty && colIdx + 1 > maxCol { maxCol = colIdx + 1 }
                }

                if !cells.isEmpty {
                    rows.append(cells)
                    rowNums.append(curRowNum)
                }
            }

            while let last = rows.last, last.values.allSatisfy({ $0.isEmpty }) {
                rows.removeLast()
                rowNums.removeLast()
            }
            let colCount = max(1, maxCol)
            let normalized: [[String]] = rows.map { r in
                (0..<colCount).map { r[$0] ?? "" }
            }
            sheets.append([
                "name": def.name,
                "target": def.target,
                "rows": normalized,
                "rowNums": rowNums,
                "colCount": colCount,
                "totalRows": totalRows,
                "truncated": totalRows > maxRows
            ])
        }
        return ["kind": "xlsx", "sheets": sheets]
    }

    private func buildOoxmlCellXml(ref: String, styleAttr: String, rawVal: String) -> String {
        let sPart = styleAttr.isEmpty ? "" : " s=\"\(styleAttr)\""
        if rawVal.isEmpty { return "<c r=\"\(ref)\"\(sPart)/>" }
        let digitCount = rawVal.replacingOccurrences(of: "-", with: "").replacingOccurrences(of: ".", with: "").count
        if digitCount <= 15 && Self.safeNumRegex.firstMatch(in: rawVal, range: NSRange(location: 0, length: (rawVal as NSString).length)) != nil {
            return "<c r=\"\(ref)\"\(sPart)><v>\(rawVal)</v></c>"
        }
        return "<c r=\"\(ref)\"\(sPart) t=\"inlineStr\"><is><t xml:space=\"preserve\">\(Self.escapeXmlText(rawVal))</t></is></c>"
    }

    private func patchRowXmlCells(_ rowInner: String, rowNum: Int, colEdits: [Int: String]) -> String {
        let ns = rowInner as NSString
        var nodes: [(colIdx: Int, xml: String)] = []
        var seenCols = Set<Int>()
        var autoCol = 0

        for cm in Self.cellTagRegex.matches(in: rowInner, range: NSRange(location: 0, length: ns.length)) {
            let fullMatch = ns.substring(with: cm.range)
            let attrs = ns.substring(with: cm.range(at: 1))
            let ref = Self.getXmlAttr(attrs, name: "r")
            let colIdx: Int
            if let clm = Self.colLettersRegex.firstMatch(in: ref, range: NSRange(location: 0, length: (ref as NSString).length)) {
                colIdx = Self.colLettersToIndex((ref as NSString).substring(with: clm.range(at: 1)))
            } else {
                colIdx = autoCol
            }
            autoCol = colIdx + 1
            seenCols.insert(colIdx)

            if let newVal = colEdits[colIdx] {
                let styleAttr = Self.getXmlAttr(attrs, name: "s")
                let cellRef = "\(Self.indexToExcelCol(colIdx))\(rowNum)"
                nodes.append((colIdx, buildOoxmlCellXml(ref: cellRef, styleAttr: styleAttr, rawVal: newVal)))
            } else {
                nodes.append((colIdx, fullMatch))
            }
        }

        for (colIdx, val) in colEdits where !seenCols.contains(colIdx) {
            let cellRef = "\(Self.indexToExcelCol(colIdx))\(rowNum)"
            nodes.append((colIdx, buildOoxmlCellXml(ref: cellRef, styleAttr: "", rawVal: val)))
        }
        nodes.sort { $0.colIdx < $1.colIdx }
        return nodes.map { $0.xml }.joined()
    }

    func patchXlsxSheetXml(_ xml: String, edits: [[String: Any]]) -> String {
        var byRow: [Int: [Int: String]] = [:]
        for ed in edits {
            guard let r = (ed["rowNum"] as? NSNumber)?.intValue, r >= 1,
                  let c = (ed["colIdx"] as? NSNumber)?.intValue, c >= 0, c <= 200 else { continue }
            let v: String
            if let s = ed["value"] as? String { v = s }
            else if let n = ed["value"] as? NSNumber { v = n.stringValue }
            else { v = "" }
            byRow[r, default: [:]][c] = v
        }
        if byRow.isEmpty { return xml }

        let ns = xml as NSString
        let matches = Self.rowAnyTagRegex.matches(in: xml, range: NSRange(location: 0, length: ns.length))
        var handledRows = Set<Int>()
        var lastRowNum = 0
        var rebuilt = ""
        var cursor = 0

        for m in matches {
            if m.range.location > cursor {
                rebuilt += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            }
            let full = ns.substring(with: m.range)
            let attrs = ns.substring(with: m.range(at: 1))
            let inner = m.range(at: 2).location != NSNotFound ? ns.substring(with: m.range(at: 2)) : ""
            let rowNum = Int(Self.getXmlAttr(attrs, name: "r")) ?? (lastRowNum + 1)
            lastRowNum = rowNum
            if let colEdits = byRow[rowNum] {
                handledRows.insert(rowNum)
                let nextInner = patchRowXmlCells(inner, rowNum: rowNum, colEdits: colEdits)
                rebuilt += "<row\(attrs)>\(nextInner)</row>"
            } else {
                rebuilt += full
            }
            cursor = m.range.location + m.range.length
        }
        if cursor < ns.length {
            rebuilt += ns.substring(from: cursor)
        }

        let extraRows = byRow.keys.filter { !handledRows.contains($0) }.sorted()
        if !extraRows.isEmpty {
            let extraXml = extraRows.map { r in
                "<row r=\"\(r)\">\(patchRowXmlCells("", rowNum: r, colEdits: byRow[r] ?? [:]))</row>"
            }.joined()
            if let range = rebuilt.range(of: "</sheetData>") {
                rebuilt.replaceSubrange(range, with: "\(extraXml)</sheetData>")
            } else if let range = rebuilt.range(of: #"<sheetData\s*/>"#, options: .regularExpression) {
                rebuilt.replaceSubrange(range, with: "<sheetData>\(extraXml)</sheetData>")
            }
        }
        return rebuilt
    }

    private func extractDocxParagraphText(_ pXml: String) -> String {
        var cleaned = Self.wTabRegex.stringByReplacingMatches(in: pXml, range: NSRange(location: 0, length: (pXml as NSString).length), withTemplate: "  ")
        cleaned = Self.wBrRegex.stringByReplacingMatches(in: cleaned, range: NSRange(location: 0, length: (cleaned as NSString).length), withTemplate: "\n")
        let ns = cleaned as NSString
        var out = ""
        for tm in Self.wTRegex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length)) {
            out += Self.decodeXmlEntities(ns.substring(with: tm.range(at: 1)))
        }
        return out
    }

    func parseDocxFile(_ filePath: String) throws -> [String: Any] {
        let xml = Self.unzipReadEntry(filePath, entry: "word/document.xml")
        guard !xml.isEmpty else { throw VaultHTTPError(status: 422, message: "无法读取 docx 文档正文") }
        let ns = xml as NSString
        let body: String
        if let bm = Self.wBodyRegex.firstMatch(in: xml, range: NSRange(location: 0, length: ns.length)) {
            body = ns.substring(with: bm.range(at: 1))
        } else {
            body = xml
        }
        let bNS = body as NSString
        var blocks: [[String: Any]] = []
        for m in Self.wTokenRegex.matches(in: body, range: NSRange(location: 0, length: bNS.length)) {
            let chunk = bNS.substring(with: m.range)
            if chunk.hasPrefix("<w:tbl") {
                var rows: [[String]] = []
                let cNS = chunk as NSString
                for trm in Self.wTrRegex.matches(in: chunk, range: NSRange(location: 0, length: cNS.length)) {
                    let trStr = cNS.substring(with: trm.range(at: 1))
                    let trNS = trStr as NSString
                    var row: [String] = []
                    for tcm in Self.wTcRegex.matches(in: trStr, range: NSRange(location: 0, length: trNS.length)) {
                        let tcStr = trNS.substring(with: tcm.range(at: 1))
                        let tcNS = tcStr as NSString
                        var pTexts: [String] = []
                        for pm in Self.wPRegex.matches(in: tcStr, range: NSRange(location: 0, length: tcNS.length)) {
                            let pt = extractDocxParagraphText(tcNS.substring(with: pm.range(at: 1))).trimmingCharacters(in: .whitespacesAndNewlines)
                            if !pt.isEmpty { pTexts.append(pt) }
                        }
                        row.append(pTexts.joined(separator: "\n"))
                    }
                    if !row.isEmpty { rows.append(row) }
                }
                if !rows.isEmpty { blocks.append(["type": "table", "rows": rows]) }
            } else {
                let text = extractDocxParagraphText(chunk).trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty { continue }
                let cNS = chunk as NSString
                let styleVal: String
                if let sm = Self.wStyleRegex.firstMatch(in: chunk, range: NSRange(location: 0, length: cNS.length)) {
                    styleVal = cNS.substring(with: sm.range(at: 1))
                } else {
                    styleVal = ""
                }
                var headingLevel = 0
                if let hm = Self.headingLvRegex.firstMatch(in: styleVal, range: NSRange(location: 0, length: (styleVal as NSString).length)) {
                    let lv = Int((styleVal as NSString).substring(with: hm.range(at: 1))) ?? 1
                    headingLevel = min(4, max(1, lv))
                } else if styleVal.lowercased() == "title" {
                    headingLevel = 1
                }
                blocks.append(["type": headingLevel > 0 ? "heading" : "paragraph", "level": headingLevel, "text": text])
            }
            if blocks.count >= 1200 { break }
        }
        return ["kind": "docx", "blocks": blocks]
    }

    func parsePptxFile(_ filePath: String) -> [String: Any] {
        let entries = Self.unzipList(filePath)
        let slideEntries = entries.filter {
            Self.slideEntryRegex.firstMatch(in: $0, range: NSRange(location: 0, length: ($0 as NSString).length)) != nil
        }.sorted { $0.localizedStandardCompare($1) == .orderedAscending }

        var slides: [[String: Any]] = []
        for (idx, entry) in slideEntries.prefix(120).enumerated() {
            let xml = Self.unzipReadEntry(filePath, entry: entry)
            let ns = xml as NSString
            var paras: [String] = []
            for pm in Self.aPRegex.matches(in: xml, range: NSRange(location: 0, length: ns.length)) {
                let pBody = ns.substring(with: pm.range(at: 1))
                let pNS = pBody as NSString
                var line = ""
                for tm in Self.aTRegex.matches(in: pBody, range: NSRange(location: 0, length: pNS.length)) {
                    line += Self.decodeXmlEntities(pNS.substring(with: tm.range(at: 1)))
                }
                let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { paras.append(trimmed) }
            }
            slides.append([
                "index": idx + 1,
                "title": paras.first ?? "第 \(idx + 1) 页",
                "lines": Array(paras.dropFirst())
            ])
        }
        return ["kind": "pptx", "slides": slides]
    }

    func parseCsvRows(_ text: String, delimiter: Character) -> [[String: Any]] {
        var str = text
        if str.hasPrefix("\u{FEFF}") { str.removeFirst() }
        var rows: [[String]] = []
        var row: [String] = []
        var cell = ""
        var inQuotes = false
        let chars = Array(str)
        var i = 0
        while i < chars.count {
            let ch = chars[i]
            if inQuotes {
                if ch == "\"" && i + 1 < chars.count && chars[i + 1] == "\"" {
                    cell.append("\""); i += 1
                } else if ch == "\"" {
                    inQuotes = false
                } else {
                    cell.append(ch)
                }
            } else if ch == "\"" {
                inQuotes = true
            } else if ch == delimiter {
                row.append(cell); cell = ""
            } else if ch == "\r" {
                if i + 1 < chars.count && chars[i + 1] == "\n" { i += 1 }
                row.append(cell); rows.append(row); row = []; cell = ""
                if rows.count >= 1000 { break }
            } else if ch == "\n" {
                row.append(cell); rows.append(row); row = []; cell = ""
                if rows.count >= 1000 { break }
            } else {
                cell.append(ch)
            }
            i += 1
        }
        if !cell.isEmpty || !row.isEmpty { row.append(cell); rows.append(row) }
        let maxCols = min(80, max(1, rows.map(\.count).max() ?? 1))
        let norm: [[String]] = rows.map { r in
            (0..<maxCols).map { $0 < r.count ? r[$0] : "" }
        }
        return [["name": "Sheet1", "rows": norm, "colCount": maxCols]]
    }

    func buildWpsSpreadsheetHtml(title: String, sheets: [[String: Any]]) -> String {
        let safeSheets: [[String: Any]] = sheets.isEmpty ? [["name": "Sheet1", "rows": [["（空表）"]], "colCount": 1]] : sheets
        let jsonData = (try? JSONSerialization.data(withJSONObject: safeSheets)) ?? Data("[]".utf8)
        let sheetsJson = String(decoding: jsonData, as: UTF8.self).replacingOccurrences(of: "<", with: "\\u003c")
        let escTitle = escapeSvgText(title)
        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
        <meta charset="UTF-8" />
        <title>\(escTitle) - WPS 原样式预览</title>
        <style>
          * { box-sizing: border-box; margin: 0; padding: 0; }
          html, body { height: 100%; font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif; background: #f3f5f8; color: #1f2329; overflow: hidden; display: flex; flex-direction: column; }
          .wps-fx { height: 34px; background: #ffffff; border-bottom: 1px solid #d8dee6; display: flex; align-items: center; padding: 0 12px; gap: 10px; flex-shrink: 0; font-size: 12.5px; }
          .wps-coord { min-width: 58px; height: 22px; padding: 0 8px; border: 1px solid #d0d7de; border-radius: 4px; background: #f8fafc; color: #334155; font-family: ui-monospace, Menlo, monospace; font-size: 11.5px; display: inline-flex; align-items: center; justify-content: center; font-weight: 600; }
          .wps-fx-badge { color: #107c41; font-style: italic; font-weight: 700; font-family: Georgia, serif; font-size: 13px; padding: 0 4px; }
          .wps-fx-val { flex: 1; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; color: #1f2329; font-size: 12.5px; }
          .wps-grid-wrap { flex: 1; overflow: auto; background: #ffffff; }
          table { border-collapse: separate; border-spacing: 0; width: max-content; min-width: 100%; font-size: 13px; font-variant-numeric: tabular-nums; }
          th, td { border-right: 1px solid #e1e5ec; border-bottom: 1px solid #e1e5ec; padding: 6px 11px; text-align: left; vertical-align: middle; max-width: 380px; white-space: pre-wrap; word-break: break-word; }
          thead th { position: sticky; top: 0; z-index: 4; background: #f4f6f9; color: #475569; font-weight: 600; font-size: 11.5px; text-align: center; border-bottom: 1px solid #cbd5e1; height: 28px; user-select: none; }
          .rn { position: sticky; left: 0; z-index: 3; width: 46px; min-width: 46px; text-align: center; background: #f4f6f9; color: #64748b; font-family: ui-monospace, Menlo, monospace; font-size: 11.5px; border-right: 1px solid #cbd5e1; user-select: none; }
          thead th.rn { z-index: 6; background: #edf0f5; }
          tbody tr:first-child td:not(.rn) { background: #f8fafc; font-weight: 600; color: #0f172a; }
          tbody tr:hover td:not(.rn) { background: #f5f9ff; }
          td.sel { outline: 2px solid #107c41; outline-offset: -2px; background: #edf9f2 !important; }
          .wps-bar { height: 34px; background: #eef1f5; border-top: 1px solid #d5dbe3; display: flex; align-items: center; justify-content: space-between; padding: 0 12px; gap: 12px; flex-shrink: 0; }
          .wps-tabs { display: flex; align-items: center; gap: 4px; overflow-x: auto; height: 100%; }
          .wps-tab { border: none; background: transparent; color: #475569; font-size: 12px; padding: 0 14px; height: 27px; margin-top: 4px; border-radius: 6px 6px 0 0; cursor: pointer; font-weight: 500; }
          .wps-tab.active { background: #ffffff; color: #107c41; font-weight: 600; border: 1px solid #d5dbe3; border-bottom: 2px solid #107c41; }
          .wps-stat { font-size: 11.5px; color: #64748b; font-family: ui-monospace, Menlo, monospace; white-space: nowrap; }
        </style>
        </head>
        <body>
          <div class="wps-fx"><span id="coord" class="wps-coord">A1</span><span class="wps-fx-badge">fx</span><span id="fxval" class="wps-fx-val"></span></div>
          <div class="wps-grid-wrap" id="wrap"></div>
          <div class="wps-bar"><div class="wps-tabs" id="tabs"></div><div class="wps-stat" id="stat"></div></div>
        <script>
          var SHEETS = \(sheetsJson);
          var active = 0;
          function colName(i){var n=i+1,s='';while(n>0){var r=(n-1)%26;s=String.fromCharCode(65+r)+s;n=Math.floor((n-1)/26);}return s;}
          function esc(s){return String(s==null?'':s).replace(/&/g,'&amp;').replace(/</g,'&lt;').replace(/>/g,'&gt;');}
          function render(){
            var sh = SHEETS[active] || SHEETS[0];
            var rows = sh.rows || [];
            var cols = sh.colCount || (rows[0] ? rows[0].length : 1);
            document.getElementById('tabs').innerHTML = SHEETS.map(function(s, i){
              return '<button class="wps-tab'+(i===active?' active':'')+'" data-i="'+i+'">'+esc(s.name)+'</button>';
            }).join('');
            var h = '<table><thead><tr><th class="rn"></th>';
            for(var c=0;c<cols;c++) h += '<th>'+colName(c)+'</th>';
            h += '</tr></thead><tbody>';
            for(var r=0;r<rows.length;r++){
              h += '<tr><td class="rn">'+(r+1)+'</td>';
              for(var c2=0;c2<cols;c2++){
                var v = rows[r][c2] == null ? '' : rows[r][c2];
                h += '<td data-r="'+(r+1)+'" data-c="'+colName(c2)+'">'+esc(v)+'</td>';
              }
              h += '</tr>';
            }
            h += '</tbody></table>';
            document.getElementById('wrap').innerHTML = h;
            document.getElementById('stat').textContent = '共 '+rows.length+' 行 × '+cols+' 列';
            var first = document.querySelector('tbody td:not(.rn)');
            if(first){ first.classList.add('sel'); document.getElementById('coord').textContent='A1'; document.getElementById('fxval').textContent=first.textContent; }
          }
          document.getElementById('tabs').addEventListener('click', function(e){
            var b = e.target.closest('.wps-tab'); if(!b) return; active = Number(b.getAttribute('data-i')) || 0; render();
          });
          document.getElementById('wrap').addEventListener('click', function(e){
            var td = e.target.closest('td:not(.rn)'); if(!td) return;
            document.querySelectorAll('td.sel').forEach(function(x){ x.classList.remove('sel'); });
            td.classList.add('sel');
            document.getElementById('coord').textContent = td.getAttribute('data-c') + td.getAttribute('data-r');
            document.getElementById('fxval').textContent = td.textContent;
          });
          render();
        </script>
        </body>
        </html>
        """
    }

    func ensureQlPreviewDir(item: [String: Any]) throws -> String {
        let store = VaultStoreEngine.shared
        let fm = FileManager.default
        let srcPath = try store.getItemFilePath(item)
        guard fm.fileExists(atPath: srcPath) else {
            throw VaultHTTPError(status: 404, message: "文件不存在")
        }
        let id = (item["id"] as? String) ?? ""
        let name = (item["name"] as? String) ?? ""
        let ext = ((item["ext"] as? String) ?? VaultStoreEngine.getExt(name)).lowercased()
        let hashStr = (item["hash"] as? String) ?? ""
        let hashPart = hashStr.isEmpty ? "0" : String(hashStr.prefix(10))
        let cacheKey = "v2_\(id)_\(hashPart)"
        let targetDir = try VaultStoreEngine.resolveInside(baseDir: store.qlPreviewRoot, segments: cacheKey)
        let previewHtml = (targetDir as NSString).appendingPathComponent("Preview.html")

        if fm.fileExists(atPath: previewHtml) { return targetDir }

        jobsLock.lock()
        if let existing = inFlightQlWaits[cacheKey] {
            jobsLock.unlock()
            existing.wait()
            jobsLock.lock()
            let res = inFlightQlResults[cacheKey]
            jobsLock.unlock()
            if case .success(let dir) = res { return dir }
            if case .failure(let err) = res { throw err }
            throw VaultHTTPError(status: 422, message: "系统 QuickLook 未生成 HTML 预览")
        }
        let grp = DispatchGroup()
        grp.enter()
        inFlightQlWaits[cacheKey] = grp
        jobsLock.unlock()

        let result: Result<String, Error> = {
            let tmpDir = (store.qlPreviewRoot as NSString).appendingPathComponent(".tmp_\(cacheKey)_\(getpid())_\(VaultStoreEngine.nowMs())")
            defer { try? fm.removeItem(atPath: tmpDir) }
            do {
                try fm.createDirectory(atPath: store.qlPreviewRoot, withIntermediateDirectories: true)
                try fm.createDirectory(atPath: tmpDir, withIntermediateDirectories: true)

                if ext == "csv" || ext == "tsv" {
                    let text = (try? String(contentsOfFile: srcPath, encoding: .utf8)) ?? ""
                    let sheets = parseCsvRows(text, delimiter: ext == "tsv" ? "\t" : ",")
                    try fm.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
                    let html = buildWpsSpreadsheetHtml(title: name, sheets: sheets)
                    try VaultStoreEngine.writeFileAtomic(toPath: previewHtml, data: Data(html.utf8))
                    return .success(targetDir)
                }

                let ql = VaultStoreEngine.runProcess("/usr/bin/qlmanage", args: ["-p", "-o", tmpDir, srcPath], timeout: 25.0)
                if ql.status == 0, let entries = try? fm.contentsOfDirectory(atPath: tmpDir),
                   let bundle = entries.first(where: { $0.hasSuffix(".qlpreview") }) {
                    let producedDir = (tmpDir as NSString).appendingPathComponent(bundle)
                    if fm.fileExists(atPath: (producedDir as NSString).appendingPathComponent("Preview.html")) {
                        try? fm.removeItem(atPath: targetDir)
                        try fm.moveItem(atPath: producedDir, toPath: targetDir)
                        return .success(targetDir)
                    }
                }

                if ext == "xlsx" || ext == "xlsm" {
                    let parsed = parseXlsxFile(srcPath)
                    let sheets = (parsed["sheets"] as? [[String: Any]]) ?? []
                    try fm.createDirectory(atPath: targetDir, withIntermediateDirectories: true)
                    let html = buildWpsSpreadsheetHtml(title: name, sheets: sheets)
                    try VaultStoreEngine.writeFileAtomic(toPath: previewHtml, data: Data(html.utf8))
                    return .success(targetDir)
                }

                return .failure(VaultHTTPError(status: 422, message: "系统 QuickLook 未生成 HTML 预览"))
            } catch {
                return .failure(error)
            }
        }()

        jobsLock.lock()
        inFlightQlResults[cacheKey] = result
        inFlightQlWaits.removeValue(forKey: cacheKey)
        jobsLock.unlock()
        grp.leave()

        DispatchQueue.global(qos: .background).asyncAfter(deadline: .now() + 2.0) { [weak self] in
            self?.jobsLock.lock()
            self?.inFlightQlResults.removeValue(forKey: cacheKey)
            self?.jobsLock.unlock()
        }

        switch result {
        case .success(let dir): return dir
        case .failure(let err): throw err
        }
    }
}
