import Foundation
import CryptoKit
import Darwin

struct VaultHTTPError: Error {
    let status: Int
    let message: String
}

final class VaultHTTPRequest {
    let method: String
    let rawTarget: String
    let pathname: String
    let queryParams: [String: String]
    let headers: [String: String]
    let clientFD: Int32
    private var initialBodyData: Data
    private var totalReadFromInitial: Int = 0
    private var bodyConsumed: Bool = false

    init(method: String, rawTarget: String, headers: [String: String], initialBodyData: Data, clientFD: Int32) {
        self.method = method
        self.rawTarget = rawTarget
        self.headers = headers
        self.initialBodyData = initialBodyData
        self.clientFD = clientFD

        if let qIdx = rawTarget.firstIndex(of: "?") {
            let rawPath = String(rawTarget[..<qIdx])
            self.pathname = rawPath
            let queryStr = String(rawTarget[rawTarget.index(after: qIdx)...])
            var params: [String: String] = [:]
            for pair in queryStr.split(separator: "&") {
                if let eqIdx = pair.firstIndex(of: "=") {
                    let k = String(pair[..<eqIdx]).removingPercentEncoding ?? String(pair[..<eqIdx])
                    let rawV = String(pair[pair.index(after: eqIdx)...]).replacingOccurrences(of: "+", with: " ")
                    let v = rawV.removingPercentEncoding ?? rawV
                    params[k] = v
                } else {
                    let k = String(pair).removingPercentEncoding ?? String(pair)
                    params[k] = ""
                }
            }
            self.queryParams = params
        } else {
            self.pathname = rawTarget
            self.queryParams = [:]
        }
    }

    var contentLength: Int64? {
        guard let cl = headers["content-length"], let v = Int64(cl.trimmingCharacters(in: .whitespaces)) else { return nil }
        return v
    }

    var isChunked: Bool {
        (headers["transfer-encoding"] ?? "").lowercased().contains("chunked")
    }

    func header(_ name: String) -> String? {
        headers[name.lowercased()]
    }

    func query(_ name: String) -> String {
        queryParams[name] ?? ""
    }

    func readRawBody(maxBytes: Int = 8 * 1024 * 1024) throws -> Data {
        guard !bodyConsumed else { return Data() }
        bodyConsumed = true

        if isChunked {
            return try readChunkedBody(maxBytes: maxBytes)
        }

        let expected = contentLength ?? Int64(initialBodyData.count)
        if expected > Int64(maxBytes) {
            throw VaultHTTPError(status: 413, message: "请求体过大")
        }
        guard expected > 0 else { return Data() }

        var buf = Data()
        buf.reserveCapacity(Int(min(expected, Int64(maxBytes))))
        if !initialBodyData.isEmpty {
            let take = min(initialBodyData.count, Int(expected))
            buf.append(initialBodyData.prefix(take))
        }

        var tmp = [UInt8](repeating: 0, count: 65536)
        while Int64(buf.count) < expected {
            let remain = Int(expected - Int64(buf.count))
            let toRead = min(tmp.count, remain)
            let n = recv(clientFD, &tmp, toRead, 0)
            if n <= 0 { break }
            buf.append(contentsOf: tmp[0..<n])
            if buf.count > maxBytes {
                throw VaultHTTPError(status: 413, message: "请求体过大")
            }
        }
        return buf
    }

    func readJSONBody(maxBytes: Int = 8 * 1024 * 1024) throws -> [String: Any] {
        let data = try readRawBody(maxBytes: maxBytes)
        if data.isEmpty { return [:] }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw VaultHTTPError(status: 400, message: "无效的 JSON 请求体")
        }
        return obj
    }

    /// 流式将请求体写入磁盘文件并同步计算 SHA-256（支持最高 2GB 上传，恒定 64KB 内存占用）
    func streamBodyToFile(_ targetURL: URL, maxBytes: Int64) throws -> (bytes: Int64, sha256: String) {
        guard !bodyConsumed else { return (0, "") }
        bodyConsumed = true

        FileManager.default.createFile(atPath: targetURL.path, contents: nil, attributes: nil)
        guard let fh = try? FileHandle(forWritingTo: targetURL) else {
            throw VaultHTTPError(status: 500, message: "写入临时文件失败")
        }
        defer { try? fh.close() }

        var hasher = SHA256()
        var total: Int64 = 0

        if isChunked {
            let data = try readChunkedBody(maxBytes: Int(min(maxBytes, 128 * 1024 * 1024)))
            hasher.update(data: data)
            try fh.write(contentsOf: data)
            total = Int64(data.count)
        } else {
            let expected = contentLength
            if let exp = expected, exp > maxBytes {
                throw VaultHTTPError(status: 413, message: "文件大小超过 2GB 上限")
            }
            if !initialBodyData.isEmpty {
                let slice: Data
                if let exp = expected {
                    slice = initialBodyData.prefix(Int(min(Int64(initialBodyData.count), exp)))
                } else {
                    slice = initialBodyData
                }
                if !slice.isEmpty {
                    hasher.update(data: slice)
                    try fh.write(contentsOf: slice)
                    total += Int64(slice.count)
                }
            }

            if let exp = expected {
                var tmp = [UInt8](repeating: 0, count: 65536)
                while total < exp {
                    let remain = Int(min(Int64(tmp.count), exp - total))
                    let n = recv(clientFD, &tmp, remain, 0)
                    if n <= 0 {
                        if n < 0 && errno == EINTR { continue }
                        break
                    }
                    total += Int64(n)
                    if total > maxBytes {
                        throw VaultHTTPError(status: 413, message: "文件大小超过 2GB 上限")
                    }
                    let chunk = Data(bytesNoCopy: &tmp, count: n, deallocator: .none)
                    hasher.update(data: chunk)
                    try fh.write(contentsOf: chunk)
                }
            }
        }

        let digest = hasher.finalize().map { String(format: "%02x", $0) }.joined()
        return (total, digest)
    }

    private func readChunkedBody(maxBytes: Int) throws -> Data {
        var raw = initialBodyData
        var out = Data()
        var tmp = [UInt8](repeating: 0, count: 65536)

        func ensureBytes(_ minNeeded: Int) -> Bool {
            while raw.count < minNeeded {
                let n = recv(clientFD, &tmp, tmp.count, 0)
                if n <= 0 {
                    if n < 0 && errno == EINTR { continue }
                    return false
                }
                raw.append(contentsOf: tmp[0..<n])
            }
            return true
        }

        let crlf = Data([13, 10])
        while true {
            while raw.range(of: crlf) == nil {
                let n = recv(clientFD, &tmp, tmp.count, 0)
                if n <= 0 {
                    if n < 0 && errno == EINTR { continue }
                    return out
                }
                raw.append(contentsOf: tmp[0..<n])
            }
            guard let lineRange = raw.range(of: crlf) else { break }
            let sizeLine = String(data: raw[..<lineRange.lowerBound], encoding: .utf8) ?? ""
            raw.removeSubrange(..<lineRange.upperBound)
            let hexPart = sizeLine.split(separator: ";").first.map(String.init)?.trimmingCharacters(in: .whitespaces) ?? "0"
            guard let chunkSize = Int(hexPart, radix: 16) else {
                throw VaultHTTPError(status: 400, message: "无效的分块编码")
            }
            if chunkSize == 0 { break }
            if out.count + chunkSize > maxBytes {
                throw VaultHTTPError(status: 413, message: "请求体过大")
            }
            guard ensureBytes(chunkSize + 2) else { break }
            out.append(raw.prefix(chunkSize))
            raw.removeFirst(min(raw.count, chunkSize + 2))
        }
        return out
    }
}

final class VaultHTTPResponse {
    private let fd: Int32
    private(set) var sent: Bool = false

    init(fd: Int32) {
        self.fd = fd
    }

    private static func statusText(_ code: Int) -> String {
        switch code {
        case 200: return "OK"
        case 204: return "No Content"
        case 206: return "Partial Content"
        case 400: return "Bad Request"
        case 403: return "Forbidden"
        case 404: return "Not Found"
        case 409: return "Conflict"
        case 413: return "Payload Too Large"
        case 415: return "Unsupported Media Type"
        case 416: return "Range Not Satisfiable"
        case 422: return "Unprocessable Entity"
        case 423: return "Locked"
        default: return code >= 500 ? "Internal Server Error" : "OK"
        }
    }

    @discardableResult
    private func writeAll(_ bytes: UnsafeRawPointer, count: Int) -> Bool {
        var offset = 0
        while offset < count {
            let n = send(fd, bytes.advanced(by: offset), count - offset, 0)
            if n < 0 {
                if errno == EINTR { continue }
                return false
            }
            if n == 0 { return false }
            offset += n
        }
        return true
    }

    @discardableResult
    private func writeData(_ data: Data) -> Bool {
        if data.isEmpty { return true }
        return data.withUnsafeBytes { rawBuf in
            guard let base = rawBuf.baseAddress else { return true }
            return writeAll(base, count: data.count)
        }
    }

    func sendRaw(status: Int, headers: [(String, String)], body: Data) {
        guard !sent else { return }
        sent = true
        var head = "HTTP/1.1 \(status) \(Self.statusText(status))\r\n"
        var hasContentLength = false
        var hasConnection = false
        for (k, v) in headers {
            let low = k.lowercased()
            if low == "content-length" { hasContentLength = true }
            if low == "connection" { hasConnection = true }
            head += "\(k): \(v)\r\n"
        }
        if !hasContentLength {
            head += "Content-Length: \(body.count)\r\n"
        }
        if !hasConnection {
            head += "Connection: close\r\n"
        }
        head += "\r\n"
        if let hData = head.data(using: .utf8) {
            _ = writeData(hData)
        }
        if !body.isEmpty {
            _ = writeData(body)
        }
    }

    func sendJSON(status: Int = 200, payload: Any) {
        let data: Data
        if JSONSerialization.isValidJSONObject(payload),
           let encoded = try? JSONSerialization.data(withJSONObject: payload, options: []) {
            data = encoded
        } else {
            data = Data("{\"ok\":false,\"error\":\"JSON 序列化失败\"}".utf8)
        }
        sendRaw(
            status: status,
            headers: [
                ("Content-Type", "application/json; charset=utf-8"),
                ("Cache-Control", "no-store")
            ],
            body: data
        )
    }

    func sendError(status: Int, message: String) {
        sendJSON(status: status, payload: ["ok": false, "error": message])
    }

    func sendFile(
        path: String,
        mime: String,
        cacheControl: String = "no-cache",
        disposition: String? = nil,
        rangeHeader: String? = nil,
        headOnly: Bool = false
    ) {
        guard !sent else { return }
        var st = stat()
        guard stat(path, &st) == 0 else {
            sendError(status: 404, message: "文件不存在")
            return
        }
        let total = Int64(st.st_size)

        var start: Int64 = 0
        var end: Int64 = max(0, total - 1)
        var status = 200
        var extraHeaders: [(String, String)] = [
            ("Content-Type", mime),
            ("Accept-Ranges", "bytes"),
            ("Cache-Control", cacheControl)
        ]
        if let disp = disposition {
            extraHeaders.append(("Content-Disposition", disp))
        }

        if let rh = rangeHeader?.trimmingCharacters(in: .whitespacesAndNewlines), !rh.isEmpty, total > 0 {
            let parsed = parseByteRange(rh, total: total)
            guard let r = parsed else {
                sendRaw(status: 416, headers: [("Content-Range", "bytes */\(total)")], body: Data())
                return
            }
            start = r.start
            end = r.end
            status = 206
            extraHeaders.append(("Content-Range", "bytes \(start)-\(end)/\(total)"))
        }

        let length: Int64 = total == 0 ? 0 : (end - start + 1)
        extraHeaders.append(("Content-Length", "\(length)"))
        extraHeaders.append(("Connection", "close"))

        sent = true
        var head = "HTTP/1.1 \(status) \(Self.statusText(status))\r\n"
        for (k, v) in extraHeaders {
            head += "\(k): \(v)\r\n"
        }
        head += "\r\n"
        if let hData = head.data(using: .utf8) {
            guard writeData(hData) else { return }
        }
        if headOnly || length <= 0 { return }

        let fileFD = open(path, O_RDONLY)
        guard fileFD >= 0 else { return }
        defer { close(fileFD) }
        if start > 0 {
            lseek(fileFD, off_t(start), SEEK_SET)
        }

        var remaining = length
        var chunk = [UInt8](repeating: 0, count: 65536)
        while remaining > 0 {
            let toRead = Int(min(Int64(chunk.count), remaining))
            let n = read(fileFD, &chunk, toRead)
            if n <= 0 { break }
            let ok = chunk.withUnsafeBytes { ptr -> Bool in
                guard let base = ptr.baseAddress else { return false }
                return writeAll(base, count: n)
            }
            if !ok { break }
            remaining -= Int64(n)
        }
    }

    private func parseByteRange(_ header: String, total: Int64) -> (start: Int64, end: Int64)? {
        guard header.hasPrefix("bytes=") else { return nil }
        let spec = String(header.dropFirst(6))
        let parts = spec.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
        guard parts.count == 2 else { return nil }
        let sStr = String(parts[0])
        let eStr = String(parts[1])
        var start: Int64
        var end: Int64
        if sStr.isEmpty && !eStr.isEmpty {
            guard let suffix = Int64(eStr), suffix > 0 else { return nil }
            start = max(0, total - suffix)
            end = total - 1
        } else {
            guard let sVal = Int64(sStr) else { return nil }
            start = sVal
            if eStr.isEmpty {
                end = total - 1
            } else {
                guard let eVal = Int64(eStr) else { return nil }
                end = eVal
            }
        }
        if start < 0 || start > end || start >= total { return nil }
        end = min(end, total - 1)
        return (start, end)
    }
}

/// 纯原生 POSIX TCP HTTP/1.1 本地服务（127.0.0.1:7788，零外部 Node 依赖，毫秒级瞬启/瞬关）
final class VaultHTTPServer {
    static let shared = VaultHTTPServer()

    let host = "127.0.0.1"
    let port: UInt16 = 7788

    private let stateLock = NSLock()
    private var listenFD: Int32 = -1
    private var running: Bool = false
    private let acceptQueue = DispatchQueue(label: "com.vault.bar.http.accept", qos: .userInitiated)
    private let workerQueue = DispatchQueue(label: "com.vault.bar.http.worker", qos: .userInitiated, attributes: .concurrent)

    var isRunning: Bool {
        stateLock.lock()
        let v = running && listenFD >= 0
        stateLock.unlock()
        return v
    }

    private init() {
        signal(SIGPIPE, SIG_IGN)
    }

    @discardableResult
    func start() -> Bool {
        stateLock.lock()
        if running && listenFD >= 0 {
            stateLock.unlock()
            return true
        }
        stateLock.unlock()

        // 确保索引已加载并启动双向同步引擎
        VaultStoreEngine.shared.startBackgroundTasks()

        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }

        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = port.bigEndian
        inet_pton(AF_INET, host, &addr.sin_addr)

        let bindRes = withUnsafePointer(to: &addr) { ptr in
            ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                bind(fd, sockPtr, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        if bindRes != 0 {
            close(fd)
            return false
        }
        if listen(fd, 128) != 0 {
            close(fd)
            return false
        }

        stateLock.lock()
        self.listenFD = fd
        self.running = true
        stateLock.unlock()

        acceptQueue.async { [weak self] in
            self?.acceptLoop(fd: fd)
        }
        return true
    }

    func stop() {
        stateLock.lock()
        let fd = listenFD
        listenFD = -1
        running = false
        stateLock.unlock()

        if fd >= 0 {
            shutdown(fd, SHUT_RDWR)
            close(fd)
        }
        VaultStoreEngine.shared.stopBackgroundTasksAndFlush()
    }

    private func acceptLoop(fd: Int32) {
        while true {
            var clientAddr = sockaddr_in()
            var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockPtr in
                    accept(fd, sockPtr, &addrLen)
                }
            }
            if clientFD < 0 {
                if errno == EINTR { continue }
                stateLock.lock()
                let stillRunning = running && listenFD == fd
                stateLock.unlock()
                if !stillRunning { break }
                usleep(10_000)
                continue
            }

            var yes: Int32 = 1
            setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &yes, socklen_t(MemoryLayout<Int32>.size))
            var tv = timeval(tv_sec: 30, tv_usec: 0)
            setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))
            setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

            workerQueue.async {
                self.handleConnection(clientFD: clientFD)
            }
        }
    }

    private func handleConnection(clientFD: Int32) {
        defer { close(clientFD) }

        var raw = Data()
        var buf = [UInt8](repeating: 0, count: 16384)
        let sep = Data([13, 10, 13, 10]) // \r\n\r\n
        var headerEndRange: Range<Data.Index>? = nil

        while raw.count < 65536 {
            let n = recv(clientFD, &buf, buf.count, 0)
            if n <= 0 {
                if n < 0 && errno == EINTR { continue }
                return
            }
            raw.append(contentsOf: buf[0..<n])
            if let r = raw.range(of: sep) {
                headerEndRange = r
                break
            }
        }

        let res = VaultHTTPResponse(fd: clientFD)
        guard let hRange = headerEndRange,
              let headerStr = String(data: raw[..<hRange.lowerBound], encoding: .utf8) else {
            res.sendError(status: 400, message: "无效的 HTTP 请求")
            return
        }

        let lines = headerStr.components(separatedBy: "\r\n")
        guard let firstLine = lines.first else {
            res.sendError(status: 400, message: "无效的请求行")
            return
        }
        let reqParts = firstLine.split(separator: " ", maxSplits: 2)
        guard reqParts.count >= 2 else {
            res.sendError(status: 400, message: "无效的请求行")
            return
        }
        let method = String(reqParts[0]).uppercased()
        let rawTarget = String(reqParts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let colon = line.firstIndex(of: ":") {
                let k = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                let v = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }

        let leftover = Data(raw[hRange.upperBound...])
        let req = VaultHTTPRequest(method: method, rawTarget: rawTarget, headers: headers, initialBodyData: leftover, clientFD: clientFD)

        // 安全防线：拦截 DNS Rebinding（非法 Host）与第三方网页跨站 CSRF（非法 Origin / cross-site）
        if let hostHeader = req.header("host")?.lowercased(), !hostHeader.isEmpty {
            let allowedHosts: Set<String> = [
                "127.0.0.1", "127.0.0.1:\(port)",
                "localhost", "localhost:\(port)",
                "[::1]", "[::1]:\(port)"
            ]
            if !allowedHosts.contains(hostHeader) {
                res.sendError(status: 403, message: "禁止非本机 Host 访问本地 Vault 服务")
                shutdown(clientFD, SHUT_WR)
                return
            }
        }
        if req.pathname.hasPrefix("/api/") {
            if let origin = req.header("origin")?.lowercased(), !origin.isEmpty, origin != "null" {
                let okOrigin = origin == "http://127.0.0.1:\(port)" || origin == "http://localhost:\(port)"
                if !okOrigin {
                    res.sendError(status: 403, message: "禁止跨站访问本地 Vault 接口")
                    shutdown(clientFD, SHUT_WR)
                    return
                }
            }
            if let fetchSite = req.header("sec-fetch-site")?.lowercased(), fetchSite == "cross-site" {
                res.sendError(status: 403, message: "禁止跨站请求访问本地 Vault 接口")
                shutdown(clientFD, SHUT_WR)
                return
            }
        }

        do {
            try VaultAPIRouter.shared.handle(req: req, res: res)
        } catch let err as VaultHTTPError {
            res.sendError(status: err.status, message: err.message)
        } catch {
            res.sendError(status: 500, message: error.localizedDescription)
        }
        // 半关闭写端，确保客户端（WKWebView / curl / URLSession）在连接关闭前完整读取响应体
        shutdown(clientFD, SHUT_WR)
    }
}
