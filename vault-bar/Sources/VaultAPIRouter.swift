import Foundation
import AppKit
import Darwin

/// 36 个 Vault REST API 路由 + 静态 Web 资源完整分发器（100% 兼容 app.js 与 server.js 协议）
final class VaultAPIRouter {
    static let shared = VaultAPIRouter()

    private static let staticFiles: [String: String] = [
        "/": "index.html",
        "/index.html": "index.html",
        "/styles.css": "styles.css",
        "/app.js": "app.js"
    ]

    private init() {}

    func handle(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let method = req.method
        let pathname = req.pathname

        if method == "OPTIONS" {
            res.sendRaw(status: 204, headers: [], body: Data())
            return
        }

        if (method == "GET" || method == "HEAD") && !pathname.hasPrefix("/api/") {
            if serveStatic(req: req, res: res, pathname: pathname) { return }
            res.sendError(status: 404, message: "页面不存在")
            return
        }

        VaultStoreEngine.shared.ensureLoaded()

        // 保险库锁态强制保护：已锁定状态下，除健康探测外所有 /api/* 均返回 423 Locked，杜绝绕过界面直接读取或修改文件
        if VaultStoreEngine.shared.isVaultLockedCheck?() == true && pathname != "/api/status" {
            res.sendJSON(status: 423, payload: [
                "ok": false,
                "locked": true,
                "error": "Vault 保险库已锁定，请先在 Vault Bar 中通过身份验证解锁"
            ])
            return
        }

        switch (method, pathname) {
        case ("GET", "/api/status"):              handleStatus(res: res)
        case ("GET", "/api/library"):             handleLibrary(res: res)
        case ("POST", "/api/import"):             try handleImport(req: req, res: res)
        case ("POST", "/api/import-desktop"):     try handleImportDesktop(req: req, res: res)
        case ("GET", "/api/desktop"):             handleDesktopList(res: res)
        case ("GET", "/api/apps"):                handleAppsList(res: res)
        case ("POST", "/api/import-apps"):        try handleImportApps(req: req, res: res)
        case ("GET", "/api/content"), ("HEAD", "/api/content"):
                                                  try handleContent(req: req, res: res)
        case ("GET", "/api/office-preview"):      try handleOfficePreview(req: req, res: res)
        case ("GET", "/api/thumb"):               try handleThumb(req: req, res: res)
        case ("POST", "/api/save"):               try handleSave(req: req, res: res)
        case ("POST", "/api/save-xlsx"):          try handleSaveXlsx(req: req, res: res)
        case ("GET", "/api/versions"):            try handleVersions(req: req, res: res)
        case ("GET", "/api/version-content"):     try handleVersionContent(req: req, res: res)
        case ("POST", "/api/revert"):             try handleRevert(req: req, res: res)
        case ("POST", "/api/rename"):             try handleRename(req: req, res: res)
        case ("POST", "/api/meta"):               try handleMeta(req: req, res: res)
        case ("POST", "/api/trash"):              try handleTrash(req: req, res: res)
        case ("POST", "/api/restore"):            try handleRestore(req: req, res: res)
        case ("POST", "/api/purge"):              try handlePurge(req: req, res: res)
        case ("POST", "/api/clear"):              try handleClear(req: req, res: res)
        case ("POST", "/api/sync-to-desktop"):    try handleSyncToDesktop(req: req, res: res)
        case ("POST", "/api/open"):               try handleOpen(req: req, res: res)
        case ("POST", "/api/reveal"):             try handleReveal(req: req, res: res)
        case ("POST", "/api/clean-thumbs"):       handleCleanThumbs(res: res)
        case ("POST", "/api/folders"):            try handleCreateFolder(req: req, res: res)
        case ("POST", "/api/folders/rename"):     try handleRenameFolder(req: req, res: res)
        case ("POST", "/api/folders/move"):       try handleMoveFolder(req: req, res: res)
        case ("POST", "/api/folders/delete"):     try handleDeleteFolder(req: req, res: res)
        case ("POST", "/api/folders/auto-organize"):
                                                  try handleAutoOrganizeFolders(req: req, res: res)
        case ("POST", "/api/move"):               try handleMoveFiles(req: req, res: res)
        case ("GET", "/api/relations"):           try handleRelations(req: req, res: res)
        case ("POST", "/api/links"):              try handleLinks(req: req, res: res)
        case ("POST", "/api/sync-config"):        try handleSyncConfig(req: req, res: res)
        case ("POST", "/api/sync-relink"):        handleSyncRelink(res: res)
        case ("GET", "/api/backup"):              try handleBackup(res: res)
        default:
            if method == "GET" && pathname.hasPrefix("/api/ql-preview/") {
                try handleQlPreview(req: req, res: res, pathname: pathname)
            } else {
                res.sendError(status: 404, message: "未知接口：\(method) \(pathname)")
            }
        }
    }

    // MARK: - 静态资源
    private func serveStatic(req: VaultHTTPRequest, res: VaultHTTPResponse, pathname: String) -> Bool {
        guard let mapped = Self.staticFiles[pathname] else { return false }
        let webDir = VaultStoreEngine.shared.resolveWebAssetsDir()
        guard let target = try? VaultStoreEngine.resolveInside(baseDir: webDir, segments: mapped),
              FileManager.default.fileExists(atPath: target) else {
            res.sendError(status: 404, message: "静态资源不存在")
            return true
        }
        res.sendFile(
            path: target,
            mime: VaultStoreEngine.getMime(mapped),
            cacheControl: "no-cache",
            headOnly: req.method == "HEAD"
        )
        return true
    }

    // MARK: - 1. GET /api/status
    private func handleStatus(res: VaultHTTPResponse) {
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = store.storeQueue.sync {
            var activeCount = 0
            var trashedCount = 0
            var activeSize: Int64 = 0
            var trashedSize: Int64 = 0
            var linkedDesktopCount = 0
            for it in store.libraryItems {
                let sz = (it["size"] as? NSNumber)?.int64Value ?? 0
                if (it["trashed"] as? Bool) == true {
                    trashedCount += 1
                    trashedSize += sz
                } else {
                    activeCount += 1
                    activeSize += sz
                    if !store.getLinkedDesktopRel(it).isEmpty { linkedDesktopCount += 1 }
                }
            }
            return [
                "ok": true,
                "count": activeCount,
                "activeCount": activeCount,
                "trashedCount": trashedCount,
                "totalCount": store.libraryItems.count,
                "totalSize": activeSize + trashedSize,
                "activeSize": activeSize,
                "trashedSize": trashedSize,
                "thumbCount": store.getCachedThumbCount(forceRefresh: false),
                "twoWaySyncEnabled": store.twoWaySyncEnabled,
                "syncRevision": store.syncRevision,
                "syncEventSeq": store.syncEventSeq,
                "recentSyncEvents": Array(store.recentSyncEvents.suffix(15)),
                "linkedDesktopCount": linkedDesktopCount,
                "qaExpertMode": store.qaExpertMode,
                "platform": "darwin",
                "storePath": store.storeDir,
                "desktopPath": store.desktopDir
            ]
        }
        res.sendJSON(payload: payload)
    }

    // MARK: - 2. GET /api/library
    private func handleLibrary(res: VaultHTTPResponse) {
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = store.storeQueue.sync {
            var files: [[String: Any]] = []
            var trash: [[String: Any]] = []
            for it in store.libraryItems {
                let enriched = store.enrichItemLocked(it)
                if (it["trashed"] as? Bool) == true {
                    trash.append(enriched)
                } else {
                    files.append(enriched)
                }
            }
            return [
                "ok": true,
                "files": files,
                "trash": trash,
                "folders": store.libraryFolders,
                "categories": VaultStoreEngine.categories
            ]
        }
        res.sendJSON(payload: payload)
    }

    // MARK: - 3. POST /api/import
    private func handleImport(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        guard let rawHeaderName = req.header("x-file-name"), !rawHeaderName.isEmpty else {
            throw VaultHTTPError(status: 400, message: "缺少 X-File-Name 请求头")
        }
        let decodedName = rawHeaderName.removingPercentEncoding ?? rawHeaderName
        let fileName = VaultStoreEngine.sanitizeFilename(decodedName)

        let rawFolderPath = req.header("x-folder-path") ?? ""
        let folderPathHeader = rawFolderPath.removingPercentEncoding ?? rawFolderPath
        let baseFolderIdHeader = (req.header("x-folder-id") ?? "").trimmingCharacters(in: .whitespaces)
        let rawSuiteKey = req.header("x-suite-key") ?? ""
        let suiteKeyHeader = String((rawSuiteKey.removingPercentEncoding ?? rawSuiteKey).trimmingCharacters(in: .whitespaces).prefix(64))

        let store = VaultStoreEngine.shared

        // 快速路径判重
        if let declaredLen = req.contentLength {
            if declaredLen > VaultStoreEngine.maxUploadBytes {
                throw VaultHTTPError(status: 413, message: "文件大小超过 2GB 上限")
            }
            if declaredLen >= 0 {
                let dupId: String? = store.storeQueue.sync {
                    store.findDuplicateActiveLocked(name: fileName, size: declaredLen)?["id"] as? String
                }
                if let existingId = dupId {
                    res.sendJSON(payload: [
                        "ok": true, "skipped": true, "duplicate": true,
                        "name": fileName, "size": declaredLen, "existingId": existingId,
                        "message": "已跳过重复文件：\(fileName)"
                    ])
                    return
                }
            }
        }

        store.ensureStoreDirs()
        let id = VaultStoreEngine.generateId()
        let tmpPath = try VaultStoreEngine.resolveInside(baseDir: store.storeDir, segments: ".upload_\(id).tmp")
        let tmpURL = URL(fileURLWithPath: tmpPath)
        defer { try? FileManager.default.removeItem(at: tmpURL) }

        let (bytes, digest) = try req.streamBodyToFile(tmpURL, maxBytes: VaultStoreEngine.maxUploadBytes)

        // 落地入索引
        let earlyDup: [String: Any]? = store.storeQueue.sync {
            if let dup = store.findDuplicateActiveLocked(name: fileName, size: bytes) {
                return [
                    "ok": true, "skipped": true, "duplicate": true,
                    "name": fileName, "size": bytes, "existingId": dup["id"] ?? "",
                    "message": "已跳过重复文件：\(fileName)"
                ]
            }
            return nil
        }
        if let dupPayload = earlyDup {
            res.sendJSON(payload: dupPayload)
            return
        }

        let ext = VaultStoreEngine.getExt(fileName)
        let itemDir = try store.getItemDir(id)
        try FileManager.default.createDirectory(atPath: itemDir, withIntermediateDirectories: true)
        let finalPath = try VaultStoreEngine.resolveInside(baseDir: itemDir, segments: fileName)
        if rename(tmpPath, finalPath) != 0 {
            try FileManager.default.moveItem(atPath: tmpPath, toPath: finalPath)
        }

        if VaultStoreEngine.isEditableExt(ext) && bytes <= VaultStoreEngine.maxEditBytes {
            let vPath = try store.getVersionPath(id, v: 1)
            try? VaultStoreEngine.copyFileSmart(from: finalPath, to: vPath)
        }

        // 定位本地原文件（在锁外执行避免阻塞）
        let matched = store.locateLocalSourceFile(fileName: fileName, expectedSize: bytes, expectedHash: digest, relHint: folderPathHeader)

        let payload: [String: Any] = store.storeQueue.sync {
            var targetFolderId: String? = (!baseFolderIdHeader.isEmpty && store.findFolderByIdLocked(baseFolderIdHeader) != nil) ? baseFolderIdHeader : nil
            if !folderPathHeader.isEmpty {
                if let ensured = store.ensureFolderPathLocked(folderPathHeader, baseParentId: targetFolderId),
                   let fid = ensured["id"] as? String {
                    targetFolderId = fid
                }
            } else {
                let mediaKind = VaultStoreEngine.detectMediaKind(name: fileName, ext: ext)
                let qaOn = VaultStoreEngine.isQAExpertModeEnabled
                let mediaRootNames = qaOn
                    ? ["audio": "测试音频", "image": "测试图片", "video": "测试视频"]
                    : ["audio": "音频", "image": "图片", "video": "视频"]
                let allKnownMediaRoots: Set<String> = ["音频", "图片", "视频", "测试音频", "测试图片", "测试视频"]
                if let defaultRoot = mediaRootNames[mediaKind] {
                    let targetFolderObj = store.findFolderByIdLocked(targetFolderId)
                    let targetName = targetFolderObj?["name"] as? String
                    let isMediaRoot = targetFolderObj == nil || (targetName != nil && allKnownMediaRoots.contains(targetName!))
                    if isMediaRoot {
                        let rootName = targetName ?? defaultRoot
                        if let rootFolder = store.ensureFolderPathLocked(rootName, baseParentId: nil),
                           let rootId = rootFolder["id"] as? String {
                            let subSegs = VaultStoreEngine.computeAutoPathForItem(name: fileName, ext: ext, note: "", kind: mediaKind, mode: "format-attr", ancestorNames: [rootName], dynamicPersonGender: [:])
                            if !subSegs.isEmpty,
                               let finalFolder = store.ensureFolderPathLocked(subSegs.joined(separator: "/"), baseParentId: rootId),
                               let fid = finalFolder["id"] as? String {
                                targetFolderId = fid
                            } else {
                                targetFolderId = rootId
                            }
                        }
                    }
                }
            }

            let now = VaultStoreEngine.nowMs()
            let item: [String: Any] = [
                "id": id,
                "name": fileName,
                "ext": ext,
                "size": bytes,
                "hash": digest,
                "createdAt": now,
                "updatedAt": now,
                "starred": false,
                "trashed": false,
                "trashedAt": NSNull(),
                "from": "upload",
                "srcPath": folderPathHeader.isEmpty ? "" : "\(folderPathHeader)/\(fileName)",
                "localPath": matched?.fullPath ?? "",
                "desktopIno": matched?.ino ?? NSNull(),
                "desktopMtime": matched?.mtimeMs ?? NSNull(),
                "folderId": targetFolderId ?? NSNull(),
                "suiteKey": suiteKeyHeader,
                "links": [String](),
                "note": "",
                "tags": VaultStoreEngine.inferSmartTags(fileName),
                "versions": 1,
                "history": [["v": 1, "size": bytes, "hash": digest, "at": now]],
                "syncedAt": matched != nil ? now : NSNull(),
                "syncedTo": ""
            ]
            store.libraryItems.insert(item, at: 0)
            store.scheduleSaveIndexLocked()
            return [
                "ok": true,
                "skipped": false,
                "localLinked": matched != nil,
                "localDisplayPath": matched?.displayPath ?? "",
                "item": store.enrichItemLocked(item)
            ]
        }
        res.sendJSON(payload: payload)
    }

    // MARK: - 4. POST /api/import-desktop
    private func handleImportDesktop(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let rels = (body["rels"] as? [String]) ?? []
        guard !rels.isEmpty else {
            throw VaultHTTPError(status: 400, message: "请选择要从桌面导入的文件")
        }
        let requestedFolderId = body["folderId"] as? String
        let store = VaultStoreEngine.shared
        store.ensureStoreDirs()

        var imported: [[String: Any]] = []
        var skipped: [[String: Any]] = []
        var errors: [[String: Any]] = []

        for rawRel in rels {
            let trimmed = rawRel.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            let rel = trimmed.replacingOccurrences(of: "\\", with: "/").trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            let srcPath: String
            do {
                srcPath = try VaultStoreEngine.resolveInside(baseDir: store.desktopDir, segments: rel)
            } catch {
                throw VaultHTTPError(status: 403, message: "非法桌面路径：\(rel)")
            }

            var lst = stat()
            guard lstat(srcPath, &lst) == 0 else {
                errors.append(["rel": rel, "error": "源文件不存在"])
                continue
            }
            let mode = lst.st_mode & S_IFMT

            if srcPath.lowercased().hasSuffix(".app") && (mode == S_IFDIR || mode == S_IFLNK) {
                do {
                    let r = try importMacAppLockedHelper(rawAppPath: srcPath, from: "desktop", folderId: requestedFolderId)
                    if r.skipped, let ex = r.existing {
                        skipped.append(["rel": rel, "name": ex["name"] ?? "", "size": 0, "reason": "duplicate", "existingId": ex["id"] ?? ""])
                    } else if let it = r.enriched {
                        imported.append(it)
                    }
                } catch {
                    errors.append(["rel": rel, "error": error.localizedDescription])
                }
                continue
            }

            guard mode != S_IFLNK && mode == S_IFREG else {
                errors.append(["rel": rel, "error": "仅支持导入普通文件或应用程序"])
                continue
            }
            let sz = Int64(lst.st_size)
            if sz > VaultStoreEngine.maxUploadBytes {
                errors.append(["rel": rel, "error": "文件超过 2GB 上限"])
                continue
            }

            let fileName = VaultStoreEngine.sanitizeFilename((srcPath as NSString).lastPathComponent)
            let dup: [String: Any]? = store.storeQueue.sync { store.findDuplicateActiveLocked(name: fileName, size: sz) }
            if let d = dup {
                skipped.append(["rel": rel, "name": fileName, "size": sz, "reason": "duplicate", "existingId": d["id"] ?? ""])
                continue
            }

            do {
                let id = VaultStoreEngine.generateId()
                let itemDir = try store.getItemDir(id)
                try FileManager.default.createDirectory(atPath: itemDir, withIntermediateDirectories: true)
                let destPath = try VaultStoreEngine.resolveInside(baseDir: itemDir, segments: fileName)
                try VaultStoreEngine.copyFileSmart(from: srcPath, to: destPath)
                let digest = VaultStoreEngine.hashFile(atPath: destPath) ?? ""
                let ext = VaultStoreEngine.getExt(fileName)
                let now = VaultStoreEngine.nowMs()
                let relDir = (rel as NSString).deletingLastPathComponent

                if VaultStoreEngine.isEditableExt(ext) && sz <= VaultStoreEngine.maxEditBytes {
                    let vPath = try store.getVersionPath(id, v: 1)
                    try? VaultStoreEngine.copyFileSmart(from: destPath, to: vPath)
                }

                let mtimeMs = Double(lst.st_mtimespec.tv_sec) * 1000.0 + Double(lst.st_mtimespec.tv_nsec) / 1_000_000.0
                let enriched: [String: Any] = store.storeQueue.sync {
                    var folderId: String? = (requestedFolderId != nil && store.findFolderByIdLocked(requestedFolderId) != nil) ? requestedFolderId : nil
                    if !relDir.isEmpty && relDir != "." {
                        if let ensured = store.ensureFolderPathLocked(relDir, baseParentId: folderId),
                           let fid = ensured["id"] as? String {
                            folderId = fid
                        }
                    }
                    let item: [String: Any] = [
                        "id": id, "name": fileName, "ext": ext, "size": sz, "hash": digest,
                        "createdAt": now, "updatedAt": now,
                        "starred": false, "trashed": false, "trashedAt": NSNull(),
                        "from": "desktop", "srcPath": rel, "localPath": "",
                        "folderId": folderId ?? NSNull(),
                        "desktopIno": UInt64(lst.st_ino), "desktopMtime": mtimeMs,
                        "suiteKey": "", "links": [String](), "note": "",
                        "tags": VaultStoreEngine.inferSmartTags(fileName),
                        "versions": 1, "history": [["v": 1, "size": sz, "hash": digest, "at": now]],
                        "syncedAt": NSNull(), "syncedTo": ""
                    ]
                    store.libraryItems.insert(item, at: 0)
                    return store.enrichItemLocked(item)
                }
                imported.append(enriched)
            } catch {
                errors.append(["rel": rel, "error": error.localizedDescription])
            }
        }

        if !imported.isEmpty {
            store.storeQueue.sync { store.scheduleSaveIndexLocked() }
        }
        res.sendJSON(payload: ["ok": true, "imported": imported, "skipped": skipped, "errors": errors])
    }

    // MARK: - 5. GET /api/desktop & GET /api/apps & POST /api/import-apps
    private func handleDesktopList(res: VaultHTTPResponse) {
        let store = VaultStoreEngine.shared
        let files = store.storeQueue.sync { store.scanDesktopFilesLocked() }
        res.sendJSON(payload: [
            "ok": true, "desktopPath": store.desktopDir, "count": files.count, "files": files
        ])
    }

    private func handleAppsList(res: VaultHTTPResponse) {
        let store = VaultStoreEngine.shared
        let activePaths: Set<String> = store.storeQueue.sync {
            var s = Set<String>()
            for it in store.libraryItems where (it["trashed"] as? Bool) != true && (it["kind"] as? String) == "app" {
                if let ap = it["appPath"] as? String, !ap.isEmpty { s.insert(ap.lowercased()) }
            }
            return s
        }
        let apps = VaultMediaAndOffice.scanMacApps(activeAppPathsLower: activePaths)
        res.sendJSON(payload: ["ok": true, "count": apps.count, "apps": apps])
    }

    private func importMacAppLockedHelper(rawAppPath: String, from: String, folderId: String?) throws -> (skipped: Bool, existing: [String: Any]?, enriched: [String: Any]?) {
        guard let resolved = VaultMediaAndOffice.resolveAppBundle(rawAppPath) else {
            throw VaultHTTPError(status: 400, message: "无效的 macOS 应用程序包（.app）")
        }
        let info = VaultMediaAndOffice.readAppBundleInfo(resolved)
        let store = VaultStoreEngine.shared
        return store.storeQueue.sync {
            if let existing = store.libraryItems.first(where: {
                ($0["trashed"] as? Bool) != true &&
                ($0["kind"] as? String) == "app" &&
                (($0["appPath"] as? String) ?? "").lowercased() == resolved.lowercased()
            }) {
                return (true, existing, nil)
            }
            let now = VaultStoreEngine.nowMs()
            let id = VaultStoreEngine.generateId()
            var targetFolderId: String? = (folderId != nil && store.findFolderByIdLocked(folderId) != nil) ? folderId : nil
            if targetFolderId == nil, let appFolder = store.ensureFolderPathLocked("应用程序", baseParentId: nil) {
                targetFolderId = appFolder["id"] as? String
            }
            let note = info.appVersion.isEmpty ? resolved : "版本 \(info.appVersion) · \(resolved)"
            let item: [String: Any] = [
                "id": id, "kind": "app", "name": info.displayName, "ext": "app",
                "appPath": resolved, "bundleId": info.bundleId, "appVersion": info.appVersion,
                "size": 0, "hash": VaultStoreEngine.hashData(Data(resolved.utf8)),
                "createdAt": now, "updatedAt": now,
                "starred": false, "trashed": false, "trashedAt": NSNull(),
                "from": from, "srcPath": resolved, "localPath": "",
                "folderId": targetFolderId ?? NSNull(),
                "desktopIno": NSNull(), "desktopMtime": NSNull(),
                "suiteKey": "", "links": [String](),
                "note": note, "tags": ["应用程序"],
                "versions": 1, "history": [[String: Any]](),
                "syncedAt": NSNull(), "syncedTo": ""
            ]
            store.libraryItems.insert(item, at: 0)
            DispatchQueue.global(qos: .utility).async {
                _ = VaultMediaAndOffice.shared.getOrCreateThumb(item: item)
            }
            return (false, nil, store.enrichItemLocked(item))
        }
    }

    private func handleImportApps(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        // 同时兼容 appPaths 与历史调用方传入的 paths 字段
        let appPaths = (body["appPaths"] as? [String]) ?? (body["paths"] as? [String]) ?? []
        let appNames = (body["appNames"] as? [String]) ?? []
        let folderId = body["folderId"] as? String
        let store = VaultStoreEngine.shared
        store.ensureStoreDirs()

        var imported: [[String: Any]] = []
        var skipped: [[String: Any]] = []
        var errors: [[String: Any]] = []

        for rawPath in appPaths {
            let p = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
            if p.isEmpty { continue }
            do {
                let r = try importMacAppLockedHelper(rawAppPath: p, from: "app", folderId: folderId)
                if r.skipped, let ex = r.existing {
                    skipped.append(["name": ex["name"] ?? "", "reason": "duplicate", "existingId": ex["id"] ?? ""])
                } else if let en = r.enriched {
                    imported.append(en)
                }
            } catch {
                errors.append(["name": (p as NSString).lastPathComponent, "error": error.localizedDescription])
            }
        }

        for rawName in appNames {
            let n = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
            if n.isEmpty { continue }
            guard let found = VaultMediaAndOffice.findMacAppByName(n) else {
                errors.append(["name": rawName, "error": "未在桌面或应用程序目录中找到该应用"])
                continue
            }
            do {
                let from = found.sourceLabel == "桌面应用" ? "desktop" : "app"
                let r = try importMacAppLockedHelper(rawAppPath: found.appPath, from: from, folderId: folderId)
                if r.skipped, let ex = r.existing {
                    skipped.append(["name": ex["name"] ?? "", "reason": "duplicate", "existingId": ex["id"] ?? ""])
                } else if let en = r.enriched {
                    imported.append(en)
                }
            } catch {
                errors.append(["name": rawName, "error": error.localizedDescription])
            }
        }

        if !imported.isEmpty {
            store.storeQueue.sync { store.scheduleSaveIndexLocked() }
        }
        res.sendJSON(payload: ["ok": true, "imported": imported, "skipped": skipped, "errors": errors])
    }

    // MARK: - 6. GET /api/content & 7. GET /api/thumb
    private func handleContent(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let store = VaultStoreEngine.shared
        let item: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.libraryItems[idx]
        }
        let filePath = try store.getItemFilePath(item)
        guard FileManager.default.fileExists(atPath: filePath) else {
            throw VaultHTTPError(status: 404, message: "文件内容不存在于存储库中")
        }
        let name = (item["name"] as? String) ?? "file"
        let download = req.query("download") == "1"
        let rfc5987Allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~"))
        let encodedName = name.addingPercentEncoding(withAllowedCharacters: rfc5987Allowed) ?? "file"
        let disposition = "\(download ? "attachment" : "inline"); filename*=UTF-8''\(encodedName)"

        res.sendFile(
            path: filePath,
            mime: VaultStoreEngine.getMime(name),
            cacheControl: "no-cache",
            disposition: disposition,
            rangeHeader: req.header("range"),
            headOnly: req.method == "HEAD"
        )
    }

    private func handleThumb(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let store = VaultStoreEngine.shared
        let item: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.libraryItems[idx]
        }
        guard let result = VaultMediaAndOffice.shared.getOrCreateThumb(item: item),
              FileManager.default.fileExists(atPath: result.path) else {
            res.sendJSON(status: 404, payload: ["ok": false, "fallback": true, "error": "无法生成缩略图"])
            return
        }
        res.sendFile(path: result.path, mime: result.mime, cacheControl: "public, max-age=86400")
    }

    // MARK: - 8. Office Preview & QuickLook HTML Preview
    private func handleOfficePreview(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let store = VaultStoreEngine.shared
        let item: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.libraryItems[idx]
        }
        let filePath = try store.getItemFilePath(item)
        guard FileManager.default.fileExists(atPath: filePath) else {
            throw VaultHTTPError(status: 404, message: "文件不存在")
        }
        let name = (item["name"] as? String) ?? ""
        let ext = ((item["ext"] as? String) ?? VaultStoreEngine.getExt(name)).lowercased()

        if ext == "xlsx" || ext == "xlsm" {
            var data = VaultMediaAndOffice.shared.parseXlsxFile(filePath)
            data["ok"] = true; data["id"] = id; data["name"] = name
            res.sendJSON(payload: data)
            return
        }
        if ext == "docx" {
            var data = try VaultMediaAndOffice.shared.parseDocxFile(filePath)
            data["ok"] = true; data["id"] = id; data["name"] = name
            res.sendJSON(payload: data)
            return
        }
        if ext == "pptx" {
            var data = VaultMediaAndOffice.shared.parsePptxFile(filePath)
            data["ok"] = true; data["id"] = id; data["name"] = name
            res.sendJSON(payload: data)
            return
        }
        if ext == "doc" || ext == "rtf" || ext == "odt" {
            let proc = VaultStoreEngine.runProcess("/usr/bin/textutil", args: ["-convert", "txt", "-stdout", filePath], timeout: 15.0)
            let stdout = String(decoding: proc.stdout, as: UTF8.self)
            let blocks: [[String: Any]] = stdout.components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(1200)
                .map { ["type": "paragraph", "text": $0] }
            res.sendJSON(payload: ["ok": true, "id": id, "name": name, "kind": "docx", "blocks": blocks])
            return
        }
        throw VaultHTTPError(status: 415, message: "暂不支持直接解析 .\(ext) 格式")
    }

    private func handleQlPreview(req: VaultHTTPRequest, res: VaultHTTPResponse, pathname: String) throws {
        let rest = String(pathname.dropFirst("/api/ql-preview/".count))
        let id: String
        let rawAsset: String
        if let slash = rest.firstIndex(of: "/") {
            id = String(rest[..<slash])
            let tail = String(rest[rest.index(after: slash)...])
            rawAsset = tail.isEmpty ? "Preview.html" : tail
        } else {
            id = rest
            rawAsset = "Preview.html"
        }
        let asset = rawAsset.removingPercentEncoding ?? rawAsset

        let store = VaultStoreEngine.shared
        let item: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.libraryItems[idx]
        }
        let previewDir = try VaultMediaAndOffice.shared.ensureQlPreviewDir(item: item)
        let filePath = try VaultStoreEngine.resolveInside(baseDir: previewDir, segments: asset)
        var isDir: ObjCBool = false
        guard FileManager.default.fileExists(atPath: filePath, isDirectory: &isDir), !isDir.boolValue else {
            throw VaultHTTPError(status: 404, message: "预览资源不存在")
        }
        res.sendFile(path: filePath, mime: VaultStoreEngine.getMime(filePath), cacheControl: "no-cache")
    }

    // MARK: - 9. POST /api/save & POST /api/save-xlsx
    private func handleSave(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        guard let content = body["content"] as? String else {
            throw VaultHTTPError(status: 400, message: "缺少文本内容 content")
        }
        let buf = Data(content.utf8)
        if Int64(buf.count) > VaultStoreEngine.maxEditBytes {
            throw VaultHTTPError(status: 413, message: "单文件编辑上限为 4MB，请改用本地编辑器")
        }

        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            let item = store.libraryItems[idx]
            let ext = (item["ext"] as? String) ?? VaultStoreEngine.getExt((item["name"] as? String) ?? "")
            guard VaultStoreEngine.isEditableExt(ext) else {
                throw VaultHTTPError(status: 400, message: "该文件类型不支持应用内编辑")
            }
            let filePath = try store.getItemFilePath(item)
            let newHash = VaultStoreEngine.hashData(buf)
            let curV = (item["versions"] as? NSNumber)?.intValue ?? 1
            if newHash == (item["hash"] as? String) && FileManager.default.fileExists(atPath: filePath) {
                return ["ok": true, "unchanged": true, "version": curV, "item": store.enrichItemLocked(item)]
            }

            store.ensureInitialSnapshotLocked(itemIndex: idx, filePath: filePath)
            let nextV = ((store.libraryItems[idx]["versions"] as? NSNumber)?.intValue ?? 1) + 1
            let now = VaultStoreEngine.nowMs()
            let vPath = try store.getVersionPath(id, v: nextV)

            try VaultStoreEngine.writeFileAtomic(toPath: filePath, data: buf)
            try VaultStoreEngine.writeFileAtomic(toPath: vPath, data: buf)

            let prevHash = store.libraryItems[idx]["hash"] as? String
            let prevSize = (store.libraryItems[idx]["size"] as? NSNumber)?.int64Value
            store.libraryItems[idx]["size"] = Int64(buf.count)
            store.libraryItems[idx]["hash"] = newHash
            store.libraryItems[idx]["updatedAt"] = now
            store.libraryItems[idx]["versions"] = nextV
            var hist = (store.libraryItems[idx]["history"] as? [[String: Any]]) ?? []
            hist.append(["v": nextV, "size": Int64(buf.count), "hash": newHash, "at": now])
            store.libraryItems[idx]["history"] = hist
            store.pruneOldVersionsLocked(itemIndex: idx)

            let syncRes = store.syncContentToDesktopLocked(itemIndex: idx, data: buf, prevHash: prevHash, prevSize: prevSize)
            store.removeThumbForId(id)
            store.syncRevision += 1
            store.scheduleSaveIndexLocked()
            return [
                "ok": true, "unchanged": false, "version": nextV,
                "syncedDesktop": syncRes.synced, "syncedPath": syncRes.displayPath,
                "item": store.enrichItemLocked(store.libraryItems[idx])
            ]
        }
        res.sendJSON(payload: payload)
    }

    private func handleSaveXlsx(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        let edits = (body["edits"] as? [[String: Any]]) ?? []
        let store = VaultStoreEngine.shared

        let (filePath, curItem): (String, [String: Any]) = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            let it = store.libraryItems[idx]
            let ext = ((it["ext"] as? String) ?? VaultStoreEngine.getExt((it["name"] as? String) ?? "")).lowercased()
            guard VaultStoreEngine.isXlsxEditable(ext) else {
                throw VaultHTTPError(status: 400, message: "仅支持 .xlsx / .xlsm 表格在线编辑")
            }
            let fp = try store.getItemFilePath(it)
            guard FileManager.default.fileExists(atPath: fp) else {
                throw VaultHTTPError(status: 404, message: "文件不存在")
            }
            return (fp, it)
        }

        if edits.isEmpty {
            let enriched = store.storeQueue.sync { store.enrichItemLocked(curItem) }
            res.sendJSON(payload: ["ok": true, "unchanged": true, "version": (curItem["versions"] as? NSNumber)?.intValue ?? 1, "item": enriched])
            return
        }

        var st = stat()
        if stat(filePath, &st) == 0 && Int64(st.st_size) > VaultStoreEngine.maxXlsxEditBytes {
            throw VaultHTTPError(status: 413, message: "表格文件超过 20MB 在线编辑上限，请用本地 Excel / WPS 打开编辑")
        }

        let parsedOrig = VaultMediaAndOffice.shared.parseXlsxFile(filePath)
        let origSheets = (parsedOrig["sheets"] as? [[String: Any]]) ?? []
        var editsByTarget: [String: [[String: Any]]] = [:]
        for ed in edits {
            guard let sIdx = (ed["sheetIndex"] as? NSNumber)?.intValue, sIdx >= 0, sIdx < origSheets.count,
                  let target = origSheets[sIdx]["target"] as? String, !target.isEmpty else { continue }
            editsByTarget[target, default: []].append(ed)
        }
        guard !editsByTarget.isEmpty else {
            throw VaultHTTPError(status: 400, message: "未找到可保存的有效工作表修改")
        }

        let fm = FileManager.default
        let workDir = (NSTemporaryDirectory() as NSString).appendingPathComponent("vault_xlsx_\(id)_\(getpid())_\(VaultStoreEngine.nowMs())")
        let outXlsx = "\(workDir).xlsx"
        defer {
            try? fm.removeItem(atPath: workDir)
            try? fm.removeItem(atPath: outXlsx)
        }
        try fm.createDirectory(atPath: workDir, withIntermediateDirectories: true)
        let unz = VaultStoreEngine.runProcess("/usr/bin/unzip", args: ["-oq", filePath, "-d", workDir], timeout: 15.0)
        guard unz.status == 0 else { throw VaultHTTPError(status: 500, message: "解压工作簿失败") }

        for (relTarget, sheetEdits) in editsByTarget {
            let full = try VaultStoreEngine.resolveInside(baseDir: workDir, segments: relTarget)
            guard fm.fileExists(atPath: full),
                  let xml = try? String(contentsOfFile: full, encoding: .utf8) else { continue }
            let nextXml = VaultMediaAndOffice.shared.patchXlsxSheetXml(xml, edits: sheetEdits)
            try nextXml.write(toFile: full, atomically: true, encoding: .utf8)
        }

        let zipRes = VaultStoreEngine.runProcess("/usr/bin/zip", args: ["-qr", outXlsx, "."], cwd: workDir, timeout: 20.0)
        guard zipRes.status == 0, fm.fileExists(atPath: outXlsx) else {
            throw VaultHTTPError(status: 500, message: "重新打包工作簿失败")
        }

        let verified = VaultMediaAndOffice.shared.parseXlsxFile(outXlsx)
        let newBuf = try Data(contentsOf: URL(fileURLWithPath: outXlsx))
        let newHash = VaultStoreEngine.hashData(newBuf)

        let payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            if newHash == (store.libraryItems[idx]["hash"] as? String) {
                return [
                    "ok": true, "unchanged": true,
                    "version": (store.libraryItems[idx]["versions"] as? NSNumber)?.intValue ?? 1,
                    "sheets": verified["sheets"] ?? [],
                    "item": store.enrichItemLocked(store.libraryItems[idx])
                ]
            }
            store.ensureInitialSnapshotLocked(itemIndex: idx, filePath: filePath)
            let nextV = ((store.libraryItems[idx]["versions"] as? NSNumber)?.intValue ?? 1) + 1
            let now = VaultStoreEngine.nowMs()
            let vPath = try store.getVersionPath(id, v: nextV)

            let prevHash = store.libraryItems[idx]["hash"] as? String
            let prevSize = (store.libraryItems[idx]["size"] as? NSNumber)?.int64Value
            try VaultStoreEngine.writeFileAtomic(toPath: filePath, data: newBuf)
            try VaultStoreEngine.writeFileAtomic(toPath: vPath, data: newBuf)

            store.libraryItems[idx]["size"] = Int64(newBuf.count)
            store.libraryItems[idx]["hash"] = newHash
            store.libraryItems[idx]["updatedAt"] = now
            store.libraryItems[idx]["versions"] = nextV
            var hist = (store.libraryItems[idx]["history"] as? [[String: Any]]) ?? []
            hist.append(["v": nextV, "size": Int64(newBuf.count), "hash": newHash, "at": now])
            store.libraryItems[idx]["history"] = hist
            store.pruneOldVersionsLocked(itemIndex: idx)

            let syncRes = store.syncContentToDesktopLocked(itemIndex: idx, data: newBuf, prevHash: prevHash, prevSize: prevSize)
            store.removeThumbForId(id)
            store.syncRevision += 1
            store.scheduleSaveIndexLocked()
            return [
                "ok": true, "unchanged": false, "version": nextV,
                "syncedDesktop": syncRes.synced, "syncedPath": syncRes.displayPath,
                "sheets": verified["sheets"] ?? [],
                "item": store.enrichItemLocked(store.libraryItems[idx])
            ]
        }
        res.sendJSON(payload: payload)
    }

    // MARK: - 10. 版本列表 / 版本内容 / 还原
    private func handleVersions(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            let item = store.libraryItems[idx]
            let curV = (item["versions"] as? NSNumber)?.intValue ?? 1
            let hist = (item["history"] as? [[String: Any]]) ?? []
            let list: [[String: Any]] = hist.sorted {
                (($0["v"] as? NSNumber)?.intValue ?? 0) > (($1["v"] as? NSNumber)?.intValue ?? 0)
            }.map { h in
                var copy = h
                copy["isCurrent"] = ((h["v"] as? NSNumber)?.intValue ?? 0) == curV
                return copy
            }
            return ["ok": true, "id": id, "name": item["name"] ?? "", "currentVersion": curV, "versions": list]
        }
        res.sendJSON(payload: payload)
    }

    private func handleVersionContent(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        guard let v = Int(req.query("v")) else { throw VaultHTTPError(status: 400, message: "无效的版本号") }
        let store = VaultStoreEngine.shared
        let (targetPath, item): (String, [String: Any]) = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            let it = store.libraryItems[idx]
            let vp = try store.getVersionPath(id, v: v)
            if FileManager.default.fileExists(atPath: vp) { return (vp, it) }
            if v == ((it["versions"] as? NSNumber)?.intValue ?? 1) {
                return (try store.getItemFilePath(it), it)
            }
            return (vp, it)
        }
        _ = item
        guard FileManager.default.fileExists(atPath: targetPath) else {
            throw VaultHTTPError(status: 404, message: "版本 v\(v) 快照不存在")
        }
        var st = stat()
        guard stat(targetPath, &st) == 0 else { throw VaultHTTPError(status: 404, message: "版本快照不可读") }
        if Int64(st.st_size) > VaultStoreEngine.maxEditBytes {
            throw VaultHTTPError(status: 413, message: "该版本文件超过 4MB，无法在线读取文本")
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: targetPath))
        let content = String(decoding: data, as: UTF8.self)
        res.sendJSON(payload: ["ok": true, "id": id, "v": v, "size": Int64(st.st_size), "content": content])
    }

    private func handleRevert(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        guard let targetV = (body["v"] as? NSNumber)?.intValue else {
            throw VaultHTTPError(status: 400, message: "无效的版本号")
        }
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            let targetPath = try store.getVersionPath(id, v: targetV)
            guard FileManager.default.fileExists(atPath: targetPath) else {
                throw VaultHTTPError(status: 404, message: "目标版本 v\(targetV) 不存在")
            }
            let filePath = try store.getItemFilePath(store.libraryItems[idx])
            store.ensureInitialSnapshotLocked(itemIndex: idx, filePath: filePath)

            if FileManager.default.fileExists(atPath: filePath),
               let curBuf = try? Data(contentsOf: URL(fileURLWithPath: filePath)) {
                let curHash = VaultStoreEngine.hashData(curBuf)
                let hist = (store.libraryItems[idx]["history"] as? [[String: Any]]) ?? []
                if (hist.last?["hash"] as? String) != curHash {
                    let backupV = ((store.libraryItems[idx]["versions"] as? NSNumber)?.intValue ?? 1) + 1
                    let backupPath = try store.getVersionPath(id, v: backupV)
                    try VaultStoreEngine.writeFileAtomic(toPath: backupPath, data: curBuf)
                    store.libraryItems[idx]["versions"] = backupV
                    var h2 = hist
                    h2.append(["v": backupV, "size": Int64(curBuf.count), "hash": curHash, "at": VaultStoreEngine.nowMs()])
                    store.libraryItems[idx]["history"] = h2
                }
            }

            let restoredBuf = try Data(contentsOf: URL(fileURLWithPath: targetPath))
            let restoredHash = VaultStoreEngine.hashData(restoredBuf)
            let nextV = ((store.libraryItems[idx]["versions"] as? NSNumber)?.intValue ?? 1) + 1
            let now = VaultStoreEngine.nowMs()
            let nextVPath = try store.getVersionPath(id, v: nextV)

            try VaultStoreEngine.writeFileAtomic(toPath: filePath, data: restoredBuf)
            try VaultStoreEngine.writeFileAtomic(toPath: nextVPath, data: restoredBuf)

            let prevHash = store.libraryItems[idx]["hash"] as? String
            let prevSize = (store.libraryItems[idx]["size"] as? NSNumber)?.int64Value
            store.libraryItems[idx]["size"] = Int64(restoredBuf.count)
            store.libraryItems[idx]["hash"] = restoredHash
            store.libraryItems[idx]["updatedAt"] = now
            store.libraryItems[idx]["versions"] = nextV
            var hist = (store.libraryItems[idx]["history"] as? [[String: Any]]) ?? []
            hist.append(["v": nextV, "size": Int64(restoredBuf.count), "hash": restoredHash, "at": now, "revertedFrom": targetV])
            store.libraryItems[idx]["history"] = hist
            store.pruneOldVersionsLocked(itemIndex: idx)

            let syncRes = store.syncContentToDesktopLocked(itemIndex: idx, data: restoredBuf, prevHash: prevHash, prevSize: prevSize)
            store.removeThumbForId(id)
            store.syncRevision += 1
            store.scheduleSaveIndexLocked()

            let ext = (store.libraryItems[idx]["ext"] as? String) ?? VaultStoreEngine.getExt((store.libraryItems[idx]["name"] as? String) ?? "")
            let isSheet = VaultStoreEngine.isXlsxEditable(ext)
            return [
                "ok": true, "version": nextV, "revertedFrom": targetV, "isSpreadsheet": isSheet,
                "syncedDesktop": syncRes.synced, "syncedPath": syncRes.displayPath,
                "content": isSheet ? "" : String(decoding: restoredBuf, as: UTF8.self),
                "item": store.enrichItemLocked(store.libraryItems[idx])
            ]
        }
        res.sendJSON(payload: payload)
    }

    // MARK: - 11. 重命名 & 元信息 & 回收站操作
    private func handleRename(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        let rawName = (body["name"] as? String) ?? ""
        let inputName = VaultStoreEngine.sanitizeFilename(rawName)
        guard !rawName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw VaultHTTPError(status: 400, message: "新文件名不能为空")
        }

        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            let item = store.libraryItems[idx]
            let curName = (item["name"] as? String) ?? ""

            if (item["kind"] as? String) == "app" {
                let clean = inputName.replacingOccurrences(of: #"\.app$"#, with: "", options: [.regularExpression, .caseInsensitive]).trimmingCharacters(in: .whitespaces)
                guard !clean.isEmpty else { throw VaultHTTPError(status: 400, message: "应用名称不能为空") }
                if clean == curName {
                    return ["ok": true, "unchanged": true, "item": store.enrichItemLocked(item)]
                }
                store.libraryItems[idx]["name"] = clean
                store.libraryItems[idx]["updatedAt"] = VaultStoreEngine.nowMs()
                store.scheduleSaveIndexLocked()
                return ["ok": true, "syncedDesktop": false, "syncedPath": "", "item": store.enrichItemLocked(store.libraryItems[idx])]
            }

            let origExt = ((item["ext"] as? String) ?? "").isEmpty ? VaultStoreEngine.getExt(curName) : (item["ext"] as? String ?? "")
            var newName = inputName
            if !origExt.isEmpty {
                let suffix = ".\(origExt)"
                if !newName.lowercased().hasSuffix(suffix.lowercased()) {
                    let baseOnly = newName.replacingOccurrences(of: #"\.+$"#, with: "", options: .regularExpression)
                    newName = "\(baseOnly)\(suffix)"
                } else {
                    newName = String(newName.dropLast(suffix.count)) + suffix
                }
            }
            if newName == curName {
                return ["ok": true, "unchanged": true, "item": store.enrichItemLocked(item)]
            }

            let oldPath = try store.getItemFilePath(item)
            let dir = try store.getItemDir(id)
            let newPath = try VaultStoreEngine.resolveInside(baseDir: dir, segments: newName)
            if FileManager.default.fileExists(atPath: oldPath) {
                _ = rename(oldPath, newPath)
            }
            let syncRes = store.syncRenameToDesktopLocked(itemIndex: idx, newName: newName)
            store.libraryItems[idx]["name"] = newName
            store.libraryItems[idx]["updatedAt"] = VaultStoreEngine.nowMs()
            var tags = (store.libraryItems[idx]["tags"] as? [String]) ?? []
            var seen = Set(tags)
            for t in VaultStoreEngine.inferSmartTags(newName) where seen.insert(t).inserted { tags.append(t) }
            store.libraryItems[idx]["tags"] = tags
            store.removeThumbForId(id)
            store.syncRevision += 1
            store.scheduleSaveIndexLocked()
            return [
                "ok": true, "syncedDesktop": syncRes.synced, "syncedPath": syncRes.displayPath,
                "item": store.enrichItemLocked(store.libraryItems[idx])
            ]
        }
        res.sendJSON(payload: payload)
    }

    private func handleMeta(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            if let starred = body["starred"] as? Bool { store.libraryItems[idx]["starred"] = starred }
            if let note = body["note"] as? String { store.libraryItems[idx]["note"] = String(note.prefix(5000)) }
            if let sk = body["suiteKey"] as? String { store.libraryItems[idx]["suiteKey"] = String(sk.trimmingCharacters(in: .whitespaces).prefix(64)) }
            if let rawTags = body["tags"] as? [Any] {
                var clean: [String] = []
                var seen = Set<String>()
                for r in rawTags {
                    let t = String("\(r)".trimmingCharacters(in: .whitespaces).prefix(32))
                    if !t.isEmpty && seen.insert(t).inserted { clean.append(t) }
                }
                store.libraryItems[idx]["tags"] = clean
            }
            store.scheduleSaveIndexLocked()
            return ["ok": true, "item": store.enrichItemLocked(store.libraryItems[idx])]
        }
        res.sendJSON(payload: payload)
    }

    private func handleTrash(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let ids = (body["ids"] as? [String]) ?? []
        let store = VaultStoreEngine.shared
        let moved: [String] = try store.storeQueue.sync {
            let now = VaultStoreEngine.nowMs()
            var out: [String] = []
            for id in ids {
                _ = try VaultStoreEngine.assertSafeId(id)
                if let idx = store.libraryItems.firstIndex(where: { ($0["id"] as? String) == id }),
                   (store.libraryItems[idx]["trashed"] as? Bool) != true {
                    store.libraryItems[idx]["trashed"] = true
                    store.libraryItems[idx]["trashedAt"] = now
                    out.append(id)
                }
            }
            if !out.isEmpty { store.scheduleSaveIndexLocked() }
            return out
        }
        res.sendJSON(payload: ["ok": true, "count": moved.count, "ids": moved])
    }

    private func handleRestore(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let ids = (body["ids"] as? [String]) ?? []
        let store = VaultStoreEngine.shared
        let restored: [String] = try store.storeQueue.sync {
            var out: [String] = []
            for id in ids {
                _ = try VaultStoreEngine.assertSafeId(id)
                if let idx = store.libraryItems.firstIndex(where: { ($0["id"] as? String) == id }),
                   (store.libraryItems[idx]["trashed"] as? Bool) == true {
                    store.libraryItems[idx]["trashed"] = false
                    store.libraryItems[idx]["trashedAt"] = NSNull()
                    out.append(id)
                }
            }
            if !out.isEmpty { store.scheduleSaveIndexLocked() }
            return out
        }
        res.sendJSON(payload: ["ok": true, "count": restored.count, "ids": restored])
    }

    private func handlePurge(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let ids = (body["ids"] as? [String]) ?? []
        var idSet = Set<String>()
        for id in ids {
            _ = try VaultStoreEngine.assertSafeId(id)
            idSet.insert(id)
        }
        let store = VaultStoreEngine.shared
        let purged: [String] = try store.storeQueue.sync {
            var out: [String] = []
            var remaining: [[String: Any]] = []
            for it in store.libraryItems {
                if let id = it["id"] as? String, idSet.contains(id) {
                    let itemDir = try store.getItemDir(id)
                    try? FileManager.default.removeItem(atPath: itemDir)
                    store.removeThumbForId(id)
                    out.append(id)
                } else {
                    remaining.append(it)
                }
            }
            store.libraryItems = remaining
            if !out.isEmpty { store.scheduleSaveIndexLocked() }
            return out
        }
        res.sendJSON(payload: ["ok": true, "count": purged.count, "ids": purged])
    }

    private func handleClear(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let scope = (body["scope"] as? String) ?? ""
        guard scope == "trash" || scope == "all" else {
            throw VaultHTTPError(status: 400, message: "scope 必须为 \"all\" 或 \"trash\"")
        }
        let store = VaultStoreEngine.shared
        let removedCount: Int = try store.storeQueue.sync {
            var removed = 0
            if scope == "trash" {
                var remaining: [[String: Any]] = []
                for it in store.libraryItems {
                    if (it["trashed"] as? Bool) == true, let id = it["id"] as? String {
                        let itemDir = try store.getItemDir(id)
                        try? FileManager.default.removeItem(atPath: itemDir)
                        store.removeThumbForId(id)
                        removed += 1
                    } else {
                        remaining.append(it)
                    }
                }
                store.libraryItems = remaining
            } else {
                removed = store.libraryItems.count
                store.libraryItems = []
                store.libraryFolders = []
                store.scheduleSaveFoldersLocked()
                let fm = FileManager.default
                if let ents = try? fm.contentsOfDirectory(atPath: store.filesDir) {
                    for e in ents {
                        if let t = try? VaultStoreEngine.resolveInside(baseDir: store.filesDir, segments: e) {
                            try? fm.removeItem(atPath: t)
                        }
                    }
                }
                if let ents = try? fm.contentsOfDirectory(atPath: store.thumbsDir) {
                    for e in ents {
                        if let t = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: e) {
                            try? fm.removeItem(atPath: t)
                        }
                    }
                }
                store.invalidateThumbCountCache()
            }
            store.scheduleSaveIndexLocked()
            return removed
        }
        res.sendJSON(payload: ["ok": true, "scope": scope, "removedCount": removedCount])
    }

    // MARK: - 12. 同步到桌面 / 打开 / 在访达显示 / 清理缩略图
    private func handleSyncToDesktop(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let ids = (body["ids"] as? [String]) ?? []
        guard !ids.isEmpty else { throw VaultHTTPError(status: 400, message: "请选择要同步到桌面的文件") }

        let store = VaultStoreEngine.shared
        let subDir = ((body["dir"] as? String) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let targetDir = subDir.isEmpty ? store.desktopDir : try VaultStoreEngine.resolveInside(baseDir: store.desktopDir, segments: subDir)
        try FileManager.default.createDirectory(atPath: targetDir, withIntermediateDirectories: true)

        let dateTag = VaultStoreEngine.formatDateCompact()
        var results: [[String: Any]] = []
        var errors: [[String: Any]] = []

        store.storeQueue.sync {
            let fm = FileManager.default
            for id in ids {
                do {
                    let idx = try store.findItemIndexOrThrowLocked(id)
                    let item = store.libraryItems[idx]
                    let name = (item["name"] as? String) ?? ""
                    let srcPath = try store.getItemFilePath(item)
                    guard fm.fileExists(atPath: srcPath) else {
                        errors.append(["id": id, "name": name, "error": "库内文件缺失"])
                        continue
                    }
                    let safeName = VaultStoreEngine.sanitizeFilename(name)
                    let baseName: String
                    let extWithDot: String
                    if let dot = safeName.lastIndex(of: "."), dot != safeName.startIndex {
                        baseName = String(safeName[..<dot])
                        extWithDot = String(safeName[dot...])
                    } else {
                        baseName = safeName
                        extWithDot = ""
                    }
                    var finalName = safeName
                    var destPath = try VaultStoreEngine.resolveInside(baseDir: targetDir, segments: finalName)
                    var renamed = false
                    if fm.fileExists(atPath: destPath) {
                        renamed = true
                        finalName = "\(baseName)_\(dateTag)\(extWithDot)"
                        destPath = try VaultStoreEngine.resolveInside(baseDir: targetDir, segments: finalName)
                        var seq = 2
                        while fm.fileExists(atPath: destPath) {
                            finalName = "\(baseName)_\(dateTag)_\(seq)\(extWithDot)"
                            destPath = try VaultStoreEngine.resolveInside(baseDir: targetDir, segments: finalName)
                            seq += 1
                        }
                    }
                    try VaultStoreEngine.copyFileSmart(from: srcPath, to: destPath)
                    let relOut = destPath.hasPrefix(store.desktopDir + "/")
                        ? String(destPath.dropFirst(store.desktopDir.count + 1))
                        : finalName
                    var st = stat()
                    if stat(destPath, &st) == 0 {
                        store.libraryItems[idx]["desktopIno"] = UInt64(st.st_ino)
                        store.libraryItems[idx]["desktopMtime"] = Double(st.st_mtimespec.tv_sec) * 1000.0 + Double(st.st_mtimespec.tv_nsec) / 1_000_000.0
                    }
                    store.libraryItems[idx]["syncedAt"] = VaultStoreEngine.nowMs()
                    store.libraryItems[idx]["syncedTo"] = relOut
                    results.append([
                        "id": id, "name": name, "finalName": finalName,
                        "targetPath": destPath, "relPath": relOut, "renamed": renamed
                    ])
                } catch {
                    errors.append(["id": id, "error": error.localizedDescription])
                }
            }
            if !results.isEmpty { store.scheduleSaveIndexLocked() }
        }
        res.sendJSON(payload: ["ok": true, "count": results.count, "results": results, "errors": errors])
    }

    private func handleOpen(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let id = (body["id"] as? String) ?? req.query("id")
        let store = VaultStoreEngine.shared
        let item: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.libraryItems[idx]
        }
        if (item["kind"] as? String) == "app" {
            let ap = (item["appPath"] as? String) ?? ""
            guard !ap.isEmpty && FileManager.default.fileExists(atPath: ap) else {
                throw VaultHTTPError(status: 404, message: "应用程序已移动或不存在：\(ap.isEmpty ? ((item["name"] as? String) ?? "") : ap)")
            }
            DispatchQueue.main.async {
                NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: ap), configuration: NSWorkspace.OpenConfiguration())
            }
            res.sendJSON(payload: ["ok": true, "id": id, "launched": true, "appName": item["name"] ?? ""])
            return
        }
        let fp = try store.getItemFilePath(item)
        guard FileManager.default.fileExists(atPath: fp) else {
            throw VaultHTTPError(status: 404, message: "文件不存在")
        }
        DispatchQueue.main.async {
            NSWorkspace.shared.open(URL(fileURLWithPath: fp))
        }
        res.sendJSON(payload: ["ok": true, "id": id])
    }

    private func handleReveal(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let id = (body["id"] as? String) ?? req.query("id")
        let store = VaultStoreEngine.shared
        let item: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.libraryItems[idx]
        }
        let targetPath: String
        if (item["kind"] as? String) == "app" {
            targetPath = (item["appPath"] as? String) ?? ""
            guard !targetPath.isEmpty && FileManager.default.fileExists(atPath: targetPath) else {
                throw VaultHTTPError(status: 404, message: "应用程序不存在")
            }
        } else {
            targetPath = try store.getItemFilePath(item)
            guard FileManager.default.fileExists(atPath: targetPath) else {
                throw VaultHTTPError(status: 404, message: "文件不存在")
            }
        }
        DispatchQueue.main.async {
            NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: targetPath)])
        }
        res.sendJSON(payload: ["ok": true, "id": id])
    }

    private func handleCleanThumbs(res: VaultHTTPResponse) {
        let store = VaultStoreEngine.shared
        var removedCount = 0
        let fm = FileManager.default
        if let ents = try? fm.contentsOfDirectory(atPath: store.thumbsDir) {
            for e in ents {
                if let t = try? VaultStoreEngine.resolveInside(baseDir: store.thumbsDir, segments: e),
                   (try? fm.removeItem(atPath: t)) != nil {
                    removedCount += 1
                }
            }
        }
        store.invalidateThumbCountCache()
        res.sendJSON(payload: ["ok": true, "removedCount": removedCount])
    }

    // MARK: - 13. 虚拟文件夹管理与智能分类
    private func handleCreateFolder(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let rawPid = body["parentId"] as? String
            let parentId: String? = (rawPid != nil && store.findFolderByIdLocked(rawPid) != nil) ? rawPid : nil
            if let pathStr = body["path"] as? String, !pathStr.trimmingCharacters(in: .whitespaces).isEmpty {
                guard let leaf = store.ensureFolderPathLocked(pathStr, baseParentId: parentId) else {
                    throw VaultHTTPError(status: 400, message: "文件夹路径无效")
                }
                return ["ok": true, "folder": leaf, "folders": store.libraryFolders]
            }
            let name = VaultStoreEngine.sanitizeFolderName((body["name"] as? String) ?? "")
            guard !name.isEmpty else { throw VaultHTTPError(status: 400, message: "文件夹名称不能为空") }
            if store.libraryFolders.contains(where: { ($0["parentId"] as? String) == parentId && (($0["name"] as? String) ?? "").lowercased() == name.lowercased() }) {
                throw VaultHTTPError(status: 409, message: "同级目录下已存在「\(name)」")
            }
            let rawColor = (body["color"] as? String) ?? ""
            let color = VaultStoreEngine.isValidHexColor(rawColor) ? rawColor.trimmingCharacters(in: .whitespaces) : VaultStoreEngine.inferFolderColorByName(name)
            let folder: [String: Any] = [
                "id": "fld_" + VaultStoreEngine.generateId(byteCount: 6),
                "name": name,
                "parentId": parentId ?? NSNull(),
                "color": color,
                "createdAt": VaultStoreEngine.nowMs()
            ]
            store.libraryFolders.append(folder)
            store.scheduleSaveFoldersLocked()
            return ["ok": true, "folder": folder, "folders": store.libraryFolders]
        }
        res.sendJSON(payload: payload)
    }

    private func handleRenameFolder(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            guard let idx = store.findFolderIndexLocked(id: id) else {
                throw VaultHTTPError(status: 404, message: "文件夹不存在")
            }
            if let rawName = body["name"] as? String {
                let name = VaultStoreEngine.sanitizeFolderName(rawName)
                guard !name.isEmpty else { throw VaultHTTPError(status: 400, message: "文件夹名称不能为空") }
                let pid = store.libraryFolders[idx]["parentId"] as? String
                if store.libraryFolders.contains(where: { ($0["id"] as? String) != id && ($0["parentId"] as? String) == pid && (($0["name"] as? String) ?? "").lowercased() == name.lowercased() }) {
                    throw VaultHTTPError(status: 409, message: "同级目录下已存在「\(name)」")
                }
                store.libraryFolders[idx]["name"] = name
                store.libraryFolders[idx]["color"] = VaultStoreEngine.inferFolderColorByName(name)
            }
            if let c = body["color"] as? String, VaultStoreEngine.isValidHexColor(c) {
                store.libraryFolders[idx]["color"] = c.trimmingCharacters(in: .whitespaces)
            }
            if let starred = body["starred"] as? Bool {
                store.libraryFolders[idx]["starred"] = starred
            }
            store.scheduleSaveFoldersLocked()
            return ["ok": true, "folder": store.libraryFolders[idx], "folders": store.libraryFolders]
        }
        res.sendJSON(payload: payload)
    }

    private func handleMoveFolder(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let body = try req.readJSONBody()
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            guard let idx = store.findFolderIndexLocked(id: id) else {
                throw VaultHTTPError(status: 404, message: "文件夹不存在")
            }
            let nextParentId = (body["parentId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            if let np = nextParentId {
                guard store.findFolderByIdLocked(np) != nil else {
                    throw VaultHTTPError(status: 404, message: "目标父文件夹不存在")
                }
                if np == id || store.isDescendantFolderLocked(candidateParentId: np, folderId: id) {
                    throw VaultHTTPError(status: 400, message: "不能将文件夹移动到自身或其子文件夹内")
                }
            }
            store.libraryFolders[idx]["parentId"] = nextParentId ?? NSNull()
            store.scheduleSaveFoldersLocked()
            return ["ok": true, "folder": store.libraryFolders[idx], "folders": store.libraryFolders]
        }
        res.sendJSON(payload: payload)
    }

    private func handleDeleteFolder(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            guard let folder = store.findFolderByIdLocked(id) else {
                throw VaultHTTPError(status: 404, message: "文件夹不存在")
            }
            let parentId = folder["parentId"] ?? NSNull()
            for i in 0..<store.libraryFolders.count where (store.libraryFolders[i]["parentId"] as? String) == id {
                store.libraryFolders[i]["parentId"] = parentId
            }
            var movedFiles = 0
            for i in 0..<store.libraryItems.count where (store.libraryItems[i]["folderId"] as? String) == id {
                store.libraryItems[i]["folderId"] = parentId
                movedFiles += 1
            }
            store.libraryFolders.removeAll { ($0["id"] as? String) == id }
            store.scheduleSaveFoldersLocked()
            if movedFiles > 0 { store.scheduleSaveIndexLocked() }
            return ["ok": true, "id": id, "movedFiles": movedFiles, "folders": store.libraryFolders]
        }
        res.sendJSON(payload: payload)
    }

    private func handleMoveFiles(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let ids = (body["ids"] as? [String]) ?? []
        guard !ids.isEmpty else { throw VaultHTTPError(status: 400, message: "请选择要移动的文件") }
        let folderId = (body["folderId"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        let store = VaultStoreEngine.shared
        let moved: Int = try store.storeQueue.sync {
            if let fid = folderId, store.findFolderByIdLocked(fid) == nil {
                throw VaultHTTPError(status: 404, message: "目标文件夹不存在")
            }
            let now = VaultStoreEngine.nowMs()
            var count = 0
            for id in ids {
                if let idx = store.libraryItems.firstIndex(where: { ($0["id"] as? String) == id }) {
                    store.libraryItems[idx]["folderId"] = folderId ?? NSNull()
                    store.libraryItems[idx]["updatedAt"] = now
                    count += 1
                }
            }
            if count > 0 { store.scheduleSaveIndexLocked() }
            return count
        }
        let folderIdVal: Any = folderId ?? NSNull()
        res.sendJSON(payload: ["ok": true, "moved": moved, "folderId": folderIdVal])
    }

    private func handleAutoOrganizeFolders(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let rawMode = (body["mode"] as? String) ?? ""
        let mode = (rawMode == "format" || rawMode == "gender") ? rawMode : "format-attr"
        let scope = (body["scope"] as? String) == "all-media" ? "all-media" : "folder"
        let folderId = (body["folderId"] as? String) ?? ""
        let keepOnly = (body["keepOnlyThreeMediaRoots"] as? Bool) ?? false

        let store = VaultStoreEngine.shared
        let payload = try store.storeQueue.sync {
            try store.autoOrganizeFoldersLocked(mode: mode, scope: scope, folderId: folderId, keepOnlyThreeMediaRoots: keepOnly)
        }
        res.sendJSON(payload: payload)
    }

    // MARK: - 14. 链路关系与同步配置
    private func handleRelations(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let id = req.query("id")
        let store = VaultStoreEngine.shared
        var payload: [String: Any] = try store.storeQueue.sync {
            let idx = try store.findItemIndexOrThrowLocked(id)
            return store.computeItemRelationsLocked(store.libraryItems[idx])
        }
        payload["ok"] = true
        res.sendJSON(payload: payload)
    }

    private func handleLinks(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let sourceId = (body["sourceId"] as? String) ?? ""
        let targetId = (body["targetId"] as? String) ?? ""
        let action = (body["action"] as? String) == "remove" ? "remove" : "add"
        guard !sourceId.isEmpty && !targetId.isEmpty && sourceId != targetId else {
            throw VaultHTTPError(status: 400, message: "请选择有效的两个不同文件进行关联")
        }
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = try store.storeQueue.sync {
            let sIdx = try store.findItemIndexOrThrowLocked(sourceId)
            let dIdx = try store.findItemIndexOrThrowLocked(targetId)
            var sLinks = (store.libraryItems[sIdx]["links"] as? [String]) ?? []
            var dLinks = (store.libraryItems[dIdx]["links"] as? [String]) ?? []
            if action == "add" {
                if !sLinks.contains(targetId) { sLinks.append(targetId) }
                if !dLinks.contains(sourceId) { dLinks.append(sourceId) }
            } else {
                sLinks.removeAll { $0 == targetId }
                dLinks.removeAll { $0 == sourceId }
            }
            store.libraryItems[sIdx]["links"] = sLinks
            store.libraryItems[dIdx]["links"] = dLinks
            store.syncRevision += 1
            store.scheduleSaveIndexLocked()
            return ["ok": true, "action": action, "relations": store.computeItemRelationsLocked(store.libraryItems[sIdx])]
        }
        res.sendJSON(payload: payload)
    }

    private func handleSyncConfig(req: VaultHTTPRequest, res: VaultHTTPResponse) throws {
        let body = try req.readJSONBody()
        let store = VaultStoreEngine.shared
        let payload: [String: Any] = store.storeQueue.sync {
            if let enabled = body["enabled"] as? Bool {
                store.twoWaySyncEnabled = enabled
            }
            if store.twoWaySyncEnabled {
                store.runDesktopToVaultSyncPassLocked()
            }
            return ["ok": true, "twoWaySyncEnabled": store.twoWaySyncEnabled, "syncRevision": store.syncRevision]
        }
        res.sendJSON(payload: payload)
    }

    private func handleSyncRelink(res: VaultHTTPResponse) {
        let store = VaultStoreEngine.shared
        let snapshot: [(id: String, name: String, size: Int64?, hash: String?, srcPath: String, linkedExists: Bool)] = store.storeQueue.sync {
            store.libraryItems.compactMap { it in
                if (it["trashed"] as? Bool) == true { return nil }
                guard let id = it["id"] as? String else { return nil }
                let existing = store.resolveLinkedDesktopPath(it)
                let exists = existing != nil && FileManager.default.fileExists(atPath: existing!.fullPath)
                return (
                    id: id,
                    name: (it["name"] as? String) ?? "",
                    size: (it["size"] as? NSNumber)?.int64Value,
                    hash: it["hash"] as? String,
                    srcPath: (it["srcPath"] as? String) ?? "",
                    linkedExists: exists
                )
            }
        }

        var newlyLinked = 0
        var totalLinked = 0
        var updates: [(id: String, fullPath: String, ino: UInt64, mtimeMs: Double)] = []
        for entry in snapshot {
            if entry.linkedExists {
                totalLinked += 1
                continue
            }
            if let found = store.locateLocalSourceFile(fileName: entry.name, expectedSize: entry.size, expectedHash: entry.hash, relHint: entry.srcPath) {
                updates.append((entry.id, found.fullPath, found.ino, found.mtimeMs))
                newlyLinked += 1
                totalLinked += 1
            }
        }

        let rev: Int = store.storeQueue.sync {
            if !updates.isEmpty {
                let now = VaultStoreEngine.nowMs()
                for u in updates {
                    if let idx = store.libraryItems.firstIndex(where: { ($0["id"] as? String) == u.id }) {
                        store.libraryItems[idx]["localPath"] = u.fullPath
                        store.libraryItems[idx]["desktopIno"] = u.ino
                        store.libraryItems[idx]["desktopMtime"] = u.mtimeMs
                        if store.libraryItems[idx]["syncedAt"] == nil || store.libraryItems[idx]["syncedAt"] is NSNull {
                            store.libraryItems[idx]["syncedAt"] = now
                        }
                    }
                }
                store.syncRevision += 1
                store.scheduleSaveIndexLocked()
            }
            return store.syncRevision
        }
        res.sendJSON(payload: ["ok": true, "newlyLinked": newlyLinked, "totalLinked": totalLinked, "syncRevision": rev])
    }

    // MARK: - 15. GET /api/backup（一键导出完整 Vault 备份归档 .zip）
    private func handleBackup(res: VaultHTTPResponse) throws {
        let store = VaultStoreEngine.shared
        let dateStr = VaultStoreEngine.formatDateCompact()
        let fileName = "Vault_Backup_\(dateStr).zip"
        let tmpZip = URL(fileURLWithPath: (NSTemporaryDirectory() as NSString).appendingPathComponent("vault_backup_\(getpid())_\(VaultStoreEngine.nowMs()).zip"))
        defer { try? FileManager.default.removeItem(at: tmpZip) }
        _ = try store.exportFullBackupZip(to: tmpZip)
        res.sendFile(
            path: tmpZip.path,
            mime: "application/zip",
            cacheControl: "no-store",
            disposition: "attachment; filename*=UTF-8''\(fileName)"
        )
    }
}
