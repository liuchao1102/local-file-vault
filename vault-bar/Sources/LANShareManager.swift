import Foundation
import AppKit
import SwiftUI
import Network
import CryptoKit

struct LANPeer: Identifiable, Hashable {
    let id: String
    let name: String
    let host: String
    let port: Int
    let isManual: Bool
    var isWebPeer: Bool = false
    var platformLabel: String = "Mac"
    var lastSeen: Date
}

struct LANSharedFile: Identifiable, Hashable {
    let id: String
    let name: String
    let path: String
    let size: Int64
    var senderName: String = ""
    var isAppBundle: Bool = false
    var status: String = "pending" // "pending" | "accepted"
    var isTempArchive: Bool = false
    let addedAt: Date
}

struct LANReceivedItem: Identifiable, Hashable {
    let id: String
    let kind: String      // "file" | "text"
    let title: String
    let sender: String
    let filePath: String?
    let textContent: String?
    let size: Int64
    let sha256: String?
    let receivedAt: Date
}

struct IncomingTransferOffer: Identifiable {
    let id: String
    let senderName: String
    let fileName: String
    let fileSize: Int64
    var isAppBundle: Bool = false
    let createdAt: Date
}

/// 纯原生零依赖高速局域网互传引擎（Network.framework + CryptoKit + BSD UDP 局域网广播）：
/// - 双通道发现（Apple Bonjour _vaultbar._tcp. + UDP 47789 局域网广播心跳）：同 Wi-Fi/子网 1~3 秒极速互发现
/// - 自定义昵称：修改后立即广播，1~2 秒内对端实时更新
/// - 隐身开关（隐藏本机）：关闭可见后立刻停播 Bonjour + 发送下线广播，对端秒级移除，不再被发现
/// - 任意格式 + 严格 2GB 限制：发送端预检拦截 + 接收端 Content-Length 与流式字节双重防伪拦截
/// - 两阶段确认握手（Offer -> 接收/拒绝）：接收方弹出 AirDrop 风格悬浮确认卡，拒绝后发送方收到明确提示
/// - 流式 512KB 分块 + CryptoKit SHA-256 端到端校验 + 取消自动清理 .part 临时文件 + 同名自动顺延重命名
/// - 千兆局域网高速吞吐 + 100ms 节流进度与 MB/s 速率刷新不卡顿
final class LANShareManager: NSObject, ObservableObject, URLSessionTaskDelegate {
    static let maxFileSizeBytes: Int64 = 2 * 1024 * 1024 * 1024 // 2 GB
    static let discoveryUDPPort: UInt16 = 47789

    @Published var isEnabled: Bool = false
    @Published var isRunning: Bool = false
    @Published var listenPort: Int = 7789
    @Published var localIP: String = "未连接"
    @Published var nickname: String = ""
    @Published var isDiscoverable: Bool = true
    @Published var autoAcceptIncoming: Bool = false
    @Published var autoSaveToVault: Bool = true

    @Published var peers: [LANPeer] = []
    @Published var sharedFiles: [LANSharedFile] = []
    @Published var receivedItems: [LANReceivedItem] = []
    @Published var pendingOffer: IncomingTransferOffer? = nil
    @Published var offerSaveDirectory: URL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads/VaultBar快传", isDirectory: true)

    @Published var isSending: Bool = false
    @Published var sendProgress: Double = 0
    @Published var sendSpeedText: String = ""
    @Published var transferStatus: String = ""

    var onToast: ((String) -> Void)?
    var onFileReceivedForVault: ((URL) -> Void)?
    var onTextReceived: ((String, String) -> Void)?

    let deviceId: String
    private let queue = DispatchQueue(label: "com.vault.bar.lanshare.net", qos: .userInitiated)
    private let ioQueue = DispatchQueue(label: "com.vault.bar.lanshare.io", qos: .userInitiated)
    private var listener: NWListener?
    private var browser: NWBrowser?

    private var bonjourPeers: [String: LANPeer] = [:]
    private var udpPeers: [String: LANPeer] = [:]
    private var webPeers: [String: LANPeer] = [:]
    private var webPeerInbox: [String: [LANSharedFile]] = [:]
    private var manualPeers: [LANPeer] = []

    // UDP 广播收发
    private var udpRecvSock: Int32 = -1
    private var udpReadSource: DispatchSourceRead?
    private var heartbeatTimer: DispatchSourceTimer?

    // 两阶段 Offer 审批与取消管理
    private let stateLock = NSLock()
    private var offerSemaphores: [String: DispatchSemaphore] = [:]
    private var offerDecisions: [String: Bool] = [:]
    private var approvedTransferTokens: [String: Date] = [:]
    private var approvedTransferSaveDirs: [String: URL] = [:]
    private var approvedTransferIsApp: [String: Bool] = [:]
    private var cancelledTransferIds = Set<String>()
    private var activeIncomingTempPaths: [String: URL] = [:]
    private var activeIncomingConnections: [String: NWConnection] = [:]

    // 发送端取消与 100ms 进度节流
    private var sendCancelled = false
    private var activeUploadTask: URLSessionUploadTask?
    private var activeTransferPeer: LANPeer?
    private var activeTransferId: String?
    private var uploadStartTime: CFAbsoluteTime = 0
    private var lastProgressEmitTime: CFAbsoluteTime = 0

    // 独立桌面来件确认浮窗（即便 Popover 关闭，接收方也能立即点「接受/拒绝」）
    private var offerPanel: NSPanel?
    private var isPickingSaveDirectory: Bool = false

    private lazy var uploadSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 300
        cfg.timeoutIntervalForResource = 3600
        cfg.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    var shareURLString: String {
        guard localIP != "未连接", !localIP.isEmpty else { return "" }
        return "http://\(localIP):\(listenPort)"
    }

    var receiveDirectory: URL {
        let dl = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads", isDirectory: true)
        let dir = dl.appendingPathComponent("VaultBar快传", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    override init() {
        if let saved = UserDefaults.standard.string(forKey: "VaultBarLANPeerId"), !saved.isEmpty {
            self.deviceId = saved
        } else {
            let fresh = String(UUID().uuidString.prefix(12)).lowercased()
            UserDefaults.standard.set(fresh, forKey: "VaultBarLANPeerId")
            self.deviceId = fresh
        }
        let savedNick = UserDefaults.standard.string(forKey: "VaultBarLANNickname")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let defaultName = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        self.nickname = savedNick.isEmpty ? defaultName : savedNick
        if UserDefaults.standard.object(forKey: "VaultBarLANDiscoverable") != nil {
            self.isDiscoverable = UserDefaults.standard.bool(forKey: "VaultBarLANDiscoverable")
        }
        self.autoAcceptIncoming = UserDefaults.standard.bool(forKey: "VaultBarLANAutoAccept")
        // 全新安装默认关闭局域网监听（零冷启动本地网络权限弹窗、零空闲端口占用）；老用户若曾显式开启则沿用
        if UserDefaults.standard.object(forKey: "VaultBarLANEnabled") != nil {
            self.isEnabled = UserDefaults.standard.bool(forKey: "VaultBarLANEnabled")
        } else {
            self.isEnabled = false
        }
        self.localIP = Self.detectLocalIP()
        super.init()
    }

    func setServiceEnabled(_ enabled: Bool) {
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "VaultBarLANEnabled")
        if enabled {
            start()
            onToast?("已开启局域网互传服务")
        } else {
            stop()
            onToast?("已关闭局域网互传，端口与广播已释放")
        }
    }

    // MARK: - 生命周期与配置变更
    func start() {
        refreshLocalIP()
        startListener(port: 7789)
        startPeerDiscovery()
        startUDPDiscovery()
    }

    func stop() {
        if isDiscoverable {
            broadcastUDPBeacon(offline: true)
        }
        heartbeatTimer?.cancel()
        heartbeatTimer = nil
        udpReadSource?.cancel()
        udpReadSource = nil
        if udpRecvSock >= 0 {
            close(udpRecvSock)
            udpRecvSock = -1
        }
        listener?.cancel()
        listener = nil
        browser?.cancel()
        browser = nil
        DispatchQueue.main.async {
            self.isRunning = false
            self.dismissOfferPanel()
        }
    }

    func refreshLocalIP() {
        let ip = Self.detectLocalIP()
        DispatchQueue.main.async {
            self.localIP = ip
        }
    }

    func updateNickname(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallback = Host.current().localizedName ?? ProcessInfo.processInfo.hostName
        let finalName = trimmed.isEmpty ? fallback : String(trimmed.prefix(24))
        nickname = finalName
        UserDefaults.standard.set(finalName, forKey: "VaultBarLANNickname")
        updateBonjourAdvertisement()
        // 连续 3 次快速广播，确保对端 1~2 秒内秒级刷新昵称
        if isDiscoverable {
            queue.async { [weak self] in
                self?.broadcastUDPBeacon(offline: false)
                self?.queue.asyncAfter(deadline: .now() + 0.35) { self?.broadcastUDPBeacon(offline: false) }
                self?.queue.asyncAfter(deadline: .now() + 0.85) { self?.broadcastUDPBeacon(offline: false) }
            }
        }
        onToast?("局域网昵称已更新：\(finalName)")
    }

    func setDiscoverable(_ visible: Bool) {
        isDiscoverable = visible
        UserDefaults.standard.set(visible, forKey: "VaultBarLANDiscoverable")
        updateBonjourAdvertisement()
        queue.async { [weak self] in
            guard let self = self else { return }
            if visible {
                self.broadcastUDPBeacon(offline: false)
                self.queue.asyncAfter(deadline: .now() + 0.35) { self.broadcastUDPBeacon(offline: false) }
            } else {
                // 发送 2 次下线信号，让同网段对端秒级移除本机
                self.broadcastUDPBeacon(offline: true)
                self.queue.asyncAfter(deadline: .now() + 0.25) { self.broadcastUDPBeacon(offline: true) }
            }
        }
        onToast?(visible ? "已开启局域网可见，其他设备可发现本机" : "已隐藏本机，其他设备将无法发现你")
    }

    func setAutoAccept(_ enabled: Bool) {
        autoAcceptIncoming = enabled
        UserDefaults.standard.set(enabled, forKey: "VaultBarLANAutoAccept")
    }

    func refreshPeers() {
        refreshLocalIP()
        updateBonjourAdvertisement()
        startPeerDiscovery()
        queue.async { [weak self] in
            guard let self = self else { return }
            if self.isDiscoverable {
                self.broadcastUDPBeacon(offline: false)
            }
            self.pruneStalePeers()
        }
        for p in manualPeers {
            probePeer(host: p.host, port: p.port)
        }
    }

    // MARK: - 1. 本地 TCP/HTTP 监听服务（0.0.0.0:7789 + Bonjour _vaultbar._tcp.）
    private func makeBonjourService(port: UInt16) -> NWListener.Service {
        var txt = NWTXTRecord()
        txt["id"] = deviceId
        txt["name"] = String(nickname.prefix(40))
        txt["port"] = "\(port)"
        txt["ip"] = Self.detectLocalIP()
        return NWListener.Service(name: "\(nickname)-\(deviceId.prefix(4))", type: "_vaultbar._tcp", txtRecord: txt)
    }

    private func updateBonjourAdvertisement() {
        queue.async { [weak self] in
            guard let self = self, let l = self.listener else { return }
            if self.isDiscoverable {
                let port = l.port?.rawValue ?? UInt16(self.listenPort)
                l.service = self.makeBonjourService(port: port)
            } else {
                l.service = nil
            }
        }
    }

    private func startListener(port: UInt16) {
        listener?.cancel()
        let params = NWParameters.tcp
        params.allowLocalEndpointReuse = true

        guard let nwPort = NWEndpoint.Port(rawValue: port),
              let newListener = try? NWListener(using: params, on: nwPort) else {
            if port == 7789 {
                startListener(port: 7790)
            }
            return
        }

        newListener.service = isDiscoverable ? makeBonjourService(port: port) : nil

        newListener.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            switch state {
            case .ready:
                let actualPort = Int(newListener.port?.rawValue ?? port)
                DispatchQueue.main.async {
                    self.listenPort = actualPort
                    self.isRunning = true
                    self.localIP = Self.detectLocalIP()
                }
                if self.isDiscoverable {
                    self.queue.async { self.broadcastUDPBeacon(offline: false) }
                }
            case .failed:
                DispatchQueue.main.async {
                    self.isRunning = false
                }
                if port == 7789 {
                    self.queue.asyncAfter(deadline: .now() + 0.5) {
                        self.startListener(port: 7790)
                    }
                }
            default:
                break
            }
        }

        newListener.newConnectionHandler = { [weak self] conn in
            self?.handleIncomingConnection(conn)
        }

        self.listener = newListener
        newListener.start(queue: queue)
    }

    // MARK: - 2. 局域网双通道极速设备发现（Bonjour + UDP 47789 广播心跳）
    private func startUDPDiscovery() {
        queue.async { [weak self] in
            guard let self = self else { return }
            self.udpReadSource?.cancel()
            if self.udpRecvSock >= 0 { close(self.udpRecvSock); self.udpRecvSock = -1 }

            let fd = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
            guard fd >= 0 else { return }
            var yes: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, socklen_t(MemoryLayout<Int32>.size))
            setsockopt(fd, SOL_SOCKET, SO_REUSEPORT, &yes, socklen_t(MemoryLayout<Int32>.size))
            setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = Self.discoveryUDPPort.bigEndian
            addr.sin_addr = in_addr(s_addr: INADDR_ANY)

            let bound = withUnsafePointer(to: &addr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    Darwin.bind(fd, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            guard bound == 0 else {
                close(fd)
                return
            }

            let flags = fcntl(fd, F_GETFL, 0)
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
            self.udpRecvSock = fd

            let src = DispatchSource.makeReadSource(fileDescriptor: fd, queue: self.queue)
            src.setEventHandler { [weak self] in
                self?.drainUDPPackets()
            }
            src.setCancelHandler {
                if fd >= 0 { close(fd) }
            }
            self.udpReadSource = src
            src.resume()

            // 每 1.5 秒广播一次心跳并清理超 7 秒未活跃的 UDP 节点（实现 5 秒内互发现 & 3 秒内昵称同步）
            self.heartbeatTimer?.cancel()
            let timer = DispatchSource.makeTimerSource(queue: self.queue)
            timer.schedule(deadline: .now() + 0.3, repeating: 1.5)
            timer.setEventHandler { [weak self] in
                guard let self = self else { return }
                if self.isDiscoverable {
                    self.broadcastUDPBeacon(offline: false)
                }
                self.pruneStalePeers()
            }
            self.heartbeatTimer = timer
            timer.resume()
        }
    }

    private func drainUDPPackets() {
        guard udpRecvSock >= 0 else { return }
        var buf = [UInt8](repeating: 0, count: 2048)
        var senderAddr = sockaddr_in()
        var addrLen = socklen_t(MemoryLayout<sockaddr_in>.size)

        while true {
            let n = withUnsafeMutablePointer(to: &senderAddr) { ptr in
                ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                    recvfrom(udpRecvSock, &buf, buf.count, 0, sa, &addrLen)
                }
            }
            if n <= 0 { break }
            let data = Data(buf[0..<n])
            guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (obj["app"] as? String) == "vaultbar",
                  let pid = obj["id"] as? String, !pid.isEmpty, pid != deviceId else {
                continue
            }

            if (obj["offline"] as? Bool) == true {
                udpPeers.removeValue(forKey: pid)
                bonjourPeers = bonjourPeers.filter { $0.value.id != pid }
                manualPeers.removeAll { $0.id == pid }
                publishMergedPeers()
                continue
            }

            var hostStr = (obj["ip"] as? String) ?? ""
            if hostStr.isEmpty || hostStr == "未连接" || hostStr == "127.0.0.1" {
                var ipBuf = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
                var sinAddr = senderAddr.sin_addr
                if inet_ntop(AF_INET, &sinAddr, &ipBuf, socklen_t(INET_ADDRSTRLEN)) != nil {
                    hostStr = String(cString: ipBuf)
                }
            }
            guard !hostStr.isEmpty, hostStr != "127.0.0.1" else { continue }

            let name = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? hostStr
            let port = (obj["port"] as? Int) ?? 7789
            let peer = LANPeer(id: pid, name: name.isEmpty ? hostStr : name, host: hostStr, port: port, isManual: false, lastSeen: Date())
            udpPeers[pid] = peer
            // 同步更新 Bonjour / 手动记录中的昵称
            for (k, bp) in bonjourPeers where bp.id == pid {
                bonjourPeers[k] = peer
            }
            for i in manualPeers.indices where manualPeers[i].id == pid {
                manualPeers[i] = LANPeer(id: pid, name: peer.name, host: manualPeers[i].host, port: manualPeers[i].port, isManual: true, lastSeen: Date())
            }
            publishMergedPeers()
        }
    }

    private func broadcastUDPBeacon(offline: Bool) {
        let ip = Self.detectLocalIP()
        guard ip != "未连接", !ip.isEmpty else { return }
        let payloadObj: [String: Any] = [
            "app": "vaultbar",
            "id": deviceId,
            "name": nickname,
            "ip": ip,
            "port": listenPort,
            "offline": offline
        ]
        guard let payload = try? JSONSerialization.data(withJSONObject: payloadObj) else { return }

        let sendSock = socket(AF_INET, SOCK_DGRAM, IPPROTO_UDP)
        guard sendSock >= 0 else { return }
        defer { close(sendSock) }
        var yes: Int32 = 1
        setsockopt(sendSock, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))

        var targets = Self.detectBroadcastAddresses()
        if !targets.contains("255.255.255.255") {
            targets.append("255.255.255.255")
        }

        for bcast in targets {
            var dst = sockaddr_in()
            dst.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            dst.sin_family = sa_family_t(AF_INET)
            dst.sin_port = Self.discoveryUDPPort.bigEndian
            if inet_pton(AF_INET, bcast, &dst.sin_addr) == 1 {
                payload.withUnsafeBytes { raw in
                    guard let base = raw.baseAddress else { return }
                    _ = withUnsafePointer(to: &dst) { ptr in
                        ptr.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                            sendto(sendSock, base, payload.count, 0, sa, socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
            }
        }
    }

    private func pruneStalePeers() {
        let cutoff = Date().addingTimeInterval(-7.0)
        let webCutoff = Date().addingTimeInterval(-9.0)
        let before = udpPeers.count + webPeers.count
        udpPeers = udpPeers.filter { $0.value.lastSeen > cutoff }
        webPeers = webPeers.filter { $0.value.lastSeen > webCutoff }
        if (udpPeers.count + webPeers.count) != before {
            publishMergedPeers()
        }
    }

    private func startPeerDiscovery() {
        browser?.cancel()
        let desc = NWBrowser.Descriptor.bonjourWithTXTRecord(type: "_vaultbar._tcp", domain: "local.")
        let params = NWParameters()
        params.includePeerToPeer = true
        let newBrowser = NWBrowser(for: desc, using: params)

        newBrowser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self = self else { return }
            var activeKeys = Set<String>()

            for res in results {
                let key = "\(res.endpoint)"
                var peerId = ""
                var peerName = ""
                var peerPort = 7789
                var peerIP = ""

                if case let .bonjour(txt) = res.metadata {
                    peerId = txt["id"] ?? ""
                    peerName = txt["name"] ?? ""
                    if let pStr = txt["port"], let p = Int(pStr) { peerPort = p }
                    peerIP = txt["ip"] ?? ""
                }

                if !peerId.isEmpty && peerId == self.deviceId { continue }
                if case let .service(svcName, _, _, _) = res.endpoint {
                    if peerName.isEmpty { peerName = svcName }
                }

                activeKeys.insert(key)
                if !peerIP.isEmpty && peerIP != "未连接" && peerIP != self.localIP {
                    let peer = LANPeer(
                        id: peerId.isEmpty ? "\(peerIP):\(peerPort)" : peerId,
                        name: peerName.isEmpty ? peerIP : peerName,
                        host: peerIP,
                        port: peerPort,
                        isManual: false,
                        lastSeen: Date()
                    )
                    self.bonjourPeers[key] = peer
                } else {
                    self.resolveBonjourEndpoint(res.endpoint, key: key, fallbackId: peerId, fallbackName: peerName, fallbackPort: peerPort)
                }
            }

            self.bonjourPeers = self.bonjourPeers.filter { activeKeys.contains($0.key) }
            self.publishMergedPeers()
        }

        self.browser = newBrowser
        newBrowser.start(queue: queue)
    }

    private func resolveBonjourEndpoint(_ endpoint: NWEndpoint, key: String, fallbackId: String, fallbackName: String, fallbackPort: Int) {
        let conn = NWConnection(to: endpoint, using: .tcp)
        conn.stateUpdateHandler = { [weak self] state in
            guard let self = self else { return }
            if case .ready = state {
                if let remote = conn.currentPath?.remoteEndpoint,
                   case let .hostPort(host, port) = remote {
                    let hostStr = Self.cleanHostString("\(host)")
                    if !hostStr.isEmpty && hostStr != "127.0.0.1" && hostStr != "::1" && hostStr != self.localIP {
                        let p = Int(port.rawValue)
                        let peer = LANPeer(
                            id: fallbackId.isEmpty ? "\(hostStr):\(p)" : fallbackId,
                            name: fallbackName.isEmpty ? hostStr : fallbackName,
                            host: hostStr,
                            port: p > 0 ? p : fallbackPort,
                            isManual: false,
                            lastSeen: Date()
                        )
                        self.bonjourPeers[key] = peer
                        self.publishMergedPeers()
                    }
                }
                conn.cancel()
            } else if case .failed = state {
                conn.cancel()
            }
        }
        conn.start(queue: queue)
    }

    func addManualPeer(input: String, completion: @escaping (Bool, String) -> Void) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "http://", with: "")
            .replacingOccurrences(of: "https://", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard !trimmed.isEmpty else {
            completion(false, "请输入对方局域网 IP（如 192.168.1.25）")
            return
        }
        let parts = trimmed.split(separator: ":")
        let host = String(parts[0])
        let port = parts.count > 1 ? (Int(parts[1]) ?? 7789) : 7789

        guard let url = URL(string: "http://\(host):\(port)/api/peer-info") else {
            completion(false, "IP 地址格式不正确")
            return
        }
        var req = URLRequest(url: url, timeoutInterval: 3.0)
        req.httpMethod = "GET"
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if code == 403 {
                DispatchQueue.main.async { completion(false, "对方已开启隐藏设备模式，无法发现或连接") }
                return
            }
            if err == nil, code == 200,
               let d = data,
               let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
               let name = obj["name"] as? String {
                let id = (obj["id"] as? String) ?? "\(host):\(port)"
                if id == self.deviceId {
                    DispatchQueue.main.async { completion(false, "这是本机地址，无需添加") }
                    return
                }
                let peer = LANPeer(id: id, name: name, host: host, port: port, isManual: true, lastSeen: Date())
                self.queue.async {
                    self.manualPeers.removeAll { $0.id == peer.id || ($0.host == host && $0.port == port) }
                    self.manualPeers.append(peer)
                    self.publishMergedPeers()
                }
                DispatchQueue.main.async { completion(true, "已连接用户：\(name)") }
            } else {
                DispatchQueue.main.async { completion(false, "连接失败，请确认对方已打开 Vault Bar 且在同一局域网") }
            }
        }.resume()
    }

    private func probePeer(host: String, port: Int) {
        guard let url = URL(string: "http://\(host):\(port)/api/peer-info") else { return }
        let req = URLRequest(url: url, timeoutInterval: 2.0)
        URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            guard let self = self else { return }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if err != nil || code != 200 {
                self.queue.async {
                    self.manualPeers.removeAll { $0.host == host && $0.port == port }
                    self.publishMergedPeers()
                }
            } else if let d = data,
                      let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                      let name = obj["name"] as? String {
                self.queue.async {
                    if let idx = self.manualPeers.firstIndex(where: { $0.host == host && $0.port == port }) {
                        self.manualPeers[idx] = LANPeer(id: self.manualPeers[idx].id, name: name, host: host, port: port, isManual: true, lastSeen: Date())
                        self.publishMergedPeers()
                    }
                }
            }
        }.resume()
    }

    private func publishMergedPeers() {
        var map: [String: LANPeer] = [:]
        let selfIP = self.localIP
        func isSelfPeer(_ p: LANPeer) -> Bool {
            if p.id == self.deviceId { return true }
            if p.host == "127.0.0.1" || p.host == "::1" || (!selfIP.isEmpty && selfIP != "未连接" && p.host == selfIP) {
                return true
            }
            return false
        }
        for p in manualPeers where !isSelfPeer(p) { map[p.id] = p }
        for (_, p) in bonjourPeers where !isSelfPeer(p) { map[p.id] = p }
        for (_, p) in udpPeers where !isSelfPeer(p) {
            if let existing = map[p.id] {
                map[p.id] = p.lastSeen >= existing.lastSeen ? p : existing
            } else {
                map[p.id] = p
            }
        }
        for (_, wp) in webPeers where !isSelfPeer(wp) {
            map[wp.id] = wp
        }
        let list = map.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        DispatchQueue.main.async {
            if self.peers != list {
                self.peers = list
            }
        }
    }

    // MARK: - 3. 接收方审批确认（支持悬浮确认卡片接受/拒绝 + 接收时强制顶置弹出系统保存目录选择窗）
    func pickSaveDirectoryForPendingOffer() {
        DispatchQueue.main.async {
            self.stateLock.lock()
            self.isPickingSaveDirectory = true
            self.stateLock.unlock()

            let prevLevel = self.offerPanel?.level
            self.offerPanel?.level = .normal

            let panel = NSOpenPanel()
            panel.title = "选择文件保存位置"
            panel.message = "请选择接收文件要保存到的文件夹"
            panel.prompt = "保存到此处"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.canCreateDirectories = true
            panel.allowsMultipleSelection = false
            panel.directoryURL = self.offerSaveDirectory
            // 提升窗口层级高于 .floating 浮窗与 Popover，确保在菜单栏模式下 100% 置顶弹出
            panel.level = NSWindow.Level(rawValue: NSWindow.Level.floating.rawValue + 3)

            NSApp.activate(ignoringOtherApps: true)
            panel.orderFrontRegardless()
            let resp = panel.runModal()

            self.stateLock.lock()
            self.isPickingSaveDirectory = false
            self.stateLock.unlock()

            if let pl = prevLevel {
                self.offerPanel?.level = pl
            }
            if resp == .OK, let dir = panel.url {
                self.offerSaveDirectory = dir
                self.onToast?("已选择保存位置：\(dir.lastPathComponent)")
            }
            if let win = self.offerPanel {
                NSApp.activate(ignoringOtherApps: true)
                win.makeKeyAndOrderFront(nil)
            }
        }
    }

    func setOfferSaveDirectoryToApplications() {
        DispatchQueue.main.async {
            self.offerSaveDirectory = URL(fileURLWithPath: "/Applications", isDirectory: true)
        }
    }

    func respondToPendingOffer(accept: Bool, customDirectory: URL? = nil) {
        guard let offer = pendingOffer else { return }
        let chosenDir = customDirectory ?? offerSaveDirectory
        stateLock.lock()
        offerDecisions[offer.id] = accept
        let sem = offerSemaphores.removeValue(forKey: offer.id)
        if accept {
            approvedTransferTokens[offer.id] = Date().addingTimeInterval(600)
            approvedTransferSaveDirs[offer.id] = chosenDir
            approvedTransferIsApp[offer.id] = offer.isAppBundle
        }
        stateLock.unlock()

        DispatchQueue.main.async {
            self.pendingOffer = nil
            self.dismissOfferPanel()
        }
        sem?.signal()
    }

    private func waitForUserOfferApproval(offer: IncomingTransferOffer) -> Bool {
        if autoAcceptIncoming {
            stateLock.lock()
            approvedTransferTokens[offer.id] = Date().addingTimeInterval(600)
            approvedTransferSaveDirs[offer.id] = receiveDirectory
            approvedTransferIsApp[offer.id] = offer.isAppBundle
            stateLock.unlock()
            return true
        }
        let sem = DispatchSemaphore(value: 0)
        stateLock.lock()
        offerSemaphores[offer.id] = sem
        offerDecisions.removeValue(forKey: offer.id)
        stateLock.unlock()

        DispatchQueue.main.async {
            self.offerSaveDirectory = self.receiveDirectory
            self.pendingOffer = offer
            self.showOfferPanel(for: offer)
        }

        // 等待用户响应（60 秒，若用户正在系统目录选择弹窗中浏览文件夹则自动暂停超时）
        var waited: TimeInterval = 0
        var waitRes: DispatchTimeoutResult = .timedOut
        while waited < 60 {
            if sem.wait(timeout: .now() + 1.0) == .success {
                waitRes = .success
                break
            }
            stateLock.lock()
            let picking = isPickingSaveDirectory
            stateLock.unlock()
            if !picking {
                waited += 1.0
            }
        }
        stateLock.lock()
        let decision = offerDecisions.removeValue(forKey: offer.id) ?? false
        offerSemaphores.removeValue(forKey: offer.id)
        stateLock.unlock()

        if waitRes == .timedOut {
            DispatchQueue.main.async {
                if self.pendingOffer?.id == offer.id {
                    self.pendingOffer = nil
                    self.dismissOfferPanel()
                }
            }
            return false
        }
        return decision
    }

    private func showOfferPanel(for offer: IncomingTransferOffer) {
        dismissOfferPanel()
        let view = IncomingTransferOfferView(manager: self, offer: offer)
        let hc = NSHostingController(rootView: view)
        let screen = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let w: CGFloat = 372
        let h: CGFloat = 196
        let origin = NSPoint(x: screen.maxX - w - 18, y: screen.maxY - h - 18)
        let panel = StickyNotePanel(
            contentRect: NSRect(origin: origin, size: NSSize(width: w, height: h)),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false
        )
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.contentViewController = hc
        panel.setContentSize(NSSize(width: w, height: h))
        panel.setFrameOrigin(origin)
        self.offerPanel = panel
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        NSSound(named: "Glass")?.play()
    }

    private func dismissOfferPanel() {
        offerPanel?.orderOut(nil)
        offerPanel = nil
    }

    // MARK: - 4. 分享给手机 & 发送文件给局域网用户（含 2GB 校验 / SHA-256 / 拒绝提示 / 随时取消）
    func pickAndShareFilesForMobile() {
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            panel.title = "选择要分享给手机下载的文件（不限格式，单个 ≤ 2GB）"
            panel.canChooseFiles = true
            panel.canChooseDirectories = false
            panel.allowsMultipleSelection = true
            NSApp.activate(ignoringOtherApps: true)
            if panel.runModal() == .OK {
                self.addSharedFiles(panel.urls)
            }
        }
    }

    func addSharedFiles(_ urls: [URL]) {
        var added = 0
        var oversized = 0
        for u in urls where u.isFileURL {
            let clean = u.standardizedFileURL
            var isDir: ObjCBool = false
            guard FileManager.default.fileExists(atPath: clean.path, isDirectory: &isDir), !isDir.boolValue else { continue }
            let sz = (try? FileManager.default.attributesOfItem(atPath: clean.path)[.size] as? Int64) ?? 0
            if sz > Self.maxFileSizeBytes {
                oversized += 1
                continue
            }
            if sharedFiles.contains(where: { $0.path == clean.path }) { continue }
            let item = LANSharedFile(id: String(UUID().uuidString.prefix(10)), name: clean.lastPathComponent, path: clean.path, size: sz, addedAt: Date())
            sharedFiles.insert(item, at: 0)
            added += 1
        }
        if added > 0 && oversized == 0 {
            onToast?("已共享 \(added) 个文件，手机扫码即可下载")
        } else if added > 0 && oversized > 0 {
            onToast?("已共享 \(added) 个，\(oversized) 个超 2GB 已跳过")
        } else if oversized > 0 {
            onToast?("文件超出 2 GB 限制，无法共享")
        }
    }

    func removeSharedFile(id: String) {
        sharedFiles.removeAll { $0.id == id }
    }

    func pickAndSendFiles(to peer: LANPeer) {
        DispatchQueue.main.async {
            let panel = NSOpenPanel()
            panel.title = "选择要发送给「\(peer.name)」的文件或应用（不限格式，单个 ≤ 2GB）"
            panel.canChooseFiles = true
            panel.canChooseDirectories = true
            panel.treatsFilePackagesAsDirectories = false
            panel.allowsMultipleSelection = true
            NSApp.activate(ignoringOtherApps: true)
            if panel.runModal() == .OK, !panel.urls.isEmpty {
                self.sendFiles(panel.urls, to: peer)
            }
        }
    }

    func cancelCurrentTransfer() {
        stateLock.lock()
        sendCancelled = true
        let task = activeUploadTask
        let peer = activeTransferPeer
        let tid = activeTransferId
        stateLock.unlock()

        task?.cancel()
        if let peer = peer, let tid = tid, let url = URL(string: "http://\(peer.host):\(peer.port)/api/cancel?id=\(tid)") {
            var req = URLRequest(url: url, timeoutInterval: 3)
            req.httpMethod = "POST"
            URLSession.shared.dataTask(with: req).resume()
        }
        DispatchQueue.main.async {
            self.isSending = false
            self.sendProgress = 0
            self.sendSpeedText = ""
            self.transferStatus = ""
            self.onToast?("已取消传输，对端临时文件已自动清理")
        }
    }

    private static func isAppOrPackageBundle(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        if ext == "app" || ext == "pkg" || ext == "bundle" || ext == "framework" || ext == "plugin" || ext == "kext" || ext == "xcodeproj" || ext == "xcworkspace" {
            return true
        }
        if let vals = try? url.resourceValues(forKeys: [.isPackageKey]), vals.isPackage == true {
            return true
        }
        return false
    }

    /// 使用 macOS 原生 ditto 将 .app / 软件包完整无损打包为单个 .zip（保留符号链接、可执行权限与签名）
    private static func archiveAppBundleWithDitto(_ appURL: URL) -> (zipURL: URL, size: Int64)? {
        let stageDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("vaultbar_app_\(UUID().uuidString.prefix(8))", isDirectory: true)
        try? FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)
        let zipName = "\(appURL.lastPathComponent).zip"
        let zipURL = stageDir.appendingPathComponent(zipName)
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        proc.arguments = ["-c", "-k", "--sequesterRsrc", "--keepParent", appURL.path, zipURL.path]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0,
                  FileManager.default.fileExists(atPath: zipURL.path),
                  let sz = (try? FileManager.default.attributesOfItem(atPath: zipURL.path)[.size] as? Int64),
                  sz > 0 else {
                try? FileManager.default.removeItem(at: stageDir)
                return nil
            }
            return (zipURL, sz)
        } catch {
            try? FileManager.default.removeItem(at: stageDir)
            return nil
        }
    }

    /// 接收端使用 ditto 将 .app.zip 原样解包为完整可运行的 .app 软件并移动到目标保存目录
    private static func unpackAppBundleWithDitto(zipURL: URL, preferredAppName: String, destinationDir: URL) -> URL? {
        let stageDir = URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)
            .appendingPathComponent("vaultbar_unpack_\(UUID().uuidString.prefix(8))", isDirectory: true)
        try? FileManager.default.createDirectory(at: stageDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: stageDir) }

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        proc.arguments = ["-x", "-k", zipURL.path, stageDir.path]
        proc.standardOutput = Pipe()
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return nil }
            let contents = (try? FileManager.default.contentsOfDirectory(at: stageDir, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])) ?? []
            let extracted = contents.first(where: { $0.pathExtension.lowercased() == "app" }) ?? contents.first
            guard let src = extracted else { return nil }
            let cleanAppName: String = {
                if src.pathExtension.lowercased() == "app" { return src.lastPathComponent }
                let stripped = preferredAppName.hasSuffix(".zip") ? String(preferredAppName.dropLast(4)) : preferredAppName
                return stripped.isEmpty ? src.lastPathComponent : stripped
            }()
            let dest = uniqueDestinationURLStatic(fileName: cleanAppName, in: destinationDir)
            try FileManager.default.moveItem(at: src, to: dest)
            return dest
        } catch {
            return nil
        }
    }

    func sendFiles(_ urls: [URL], to peer: LANPeer) {
        let rawList = urls.filter { $0.isFileURL }.map { $0.standardizedFileURL }
        guard !rawList.isEmpty else { return }

        let senderNick = self.nickname
        DispatchQueue.main.async {
            self.isSending = true
            self.sendProgress = 0
            self.sendSpeedText = ""
            self.transferStatus = "正在准备文件…"
        }

        ioQueue.async { [weak self] in
            guard let self = self else { return }
            struct QueuedSendItem {
                let url: URL
                let displayName: String
                let size: Int64
                let isAppBundle: Bool
                let cleanupTempDir: URL?
            }

            var queueFiles: [QueuedSendItem] = []
            var oversizedNames: [String] = []

            func enqueueSingle(_ u: URL) {
                var isDir: ObjCBool = false
                guard FileManager.default.fileExists(atPath: u.path, isDirectory: &isDir) else { return }
                if isDir.boolValue {
                    if Self.isAppOrPackageBundle(u) {
                        DispatchQueue.main.async {
                            self.transferStatus = "正在整包打包应用：\(u.lastPathComponent)…"
                        }
                        if let archived = Self.archiveAppBundleWithDitto(u) {
                            if archived.size > Self.maxFileSizeBytes {
                                oversizedNames.append(u.lastPathComponent)
                                try? FileManager.default.removeItem(at: archived.zipURL.deletingLastPathComponent())
                            } else {
                                queueFiles.append(QueuedSendItem(
                                    url: archived.zipURL,
                                    displayName: u.lastPathComponent,
                                    size: archived.size,
                                    isAppBundle: true,
                                    cleanupTempDir: archived.zipURL.deletingLastPathComponent()
                                ))
                            }
                        }
                        return
                    }
                    // 普通文件夹：枚举其内普通文件与嵌套的 .app 包（绝不展开 .app 内部代码文件！）
                    if let enumerator = FileManager.default.enumerator(
                        at: u,
                        includingPropertiesForKeys: [.isRegularFileKey, .isPackageKey],
                        options: [.skipsHiddenFiles, .skipsPackageDescendants]
                    ) {
                        for case let child as URL in enumerator {
                            var cDir: ObjCBool = false
                            guard FileManager.default.fileExists(atPath: child.path, isDirectory: &cDir) else { continue }
                            if cDir.boolValue {
                                if Self.isAppOrPackageBundle(child) {
                                    enumerator.skipDescendants()
                                    enqueueSingle(child)
                                }
                                continue
                            }
                            let sz = (try? FileManager.default.attributesOfItem(atPath: child.path)[.size] as? Int64) ?? 0
                            if sz > Self.maxFileSizeBytes {
                                oversizedNames.append(child.lastPathComponent)
                            } else {
                                queueFiles.append(QueuedSendItem(
                                    url: child,
                                    displayName: child.lastPathComponent,
                                    size: sz,
                                    isAppBundle: false,
                                    cleanupTempDir: nil
                                ))
                            }
                        }
                    }
                } else {
                    let sz = (try? FileManager.default.attributesOfItem(atPath: u.path)[.size] as? Int64) ?? 0
                    if sz > Self.maxFileSizeBytes {
                        oversizedNames.append(u.lastPathComponent)
                    } else {
                        queueFiles.append(QueuedSendItem(
                            url: u,
                            displayName: u.lastPathComponent,
                            size: sz,
                            isAppBundle: false,
                            cleanupTempDir: nil
                        ))
                    }
                }
            }

            for u in rawList {
                enqueueSingle(u)
            }

            if queueFiles.isEmpty {
                DispatchQueue.main.async {
                    self.isSending = false
                    self.transferStatus = ""
                    if let firstOver = oversizedNames.first {
                        self.onToast?("「\(firstOver)」超过 2 GB 限制，发送已拒绝")
                    } else {
                        self.onToast?("未找到可发送的文件")
                    }
                }
                return
            }

            // 若目标为网页端在线用户，推送「待确认接收」请求到对方浏览器收件箱（对方可点拒绝或自选位置接收）
            if peer.isWebPeer {
                self.queue.async { [weak self] in
                    guard let self = self else { return }
                    var inbox = self.webPeerInbox[peer.id] ?? []
                    for entry in queueFiles {
                        let webName = entry.isAppBundle ? "\(entry.displayName).zip" : entry.displayName
                        let item = LANSharedFile(
                            id: "wp_" + String(UUID().uuidString.prefix(10)).lowercased(),
                            name: webName,
                            path: entry.url.path,
                            size: entry.size,
                            senderName: senderNick,
                            isAppBundle: entry.isAppBundle,
                            status: "pending",
                            isTempArchive: entry.cleanupTempDir != nil,
                            addedAt: Date()
                        )
                        inbox.insert(item, at: 0)
                    }
                    if inbox.count > 30 { inbox = Array(inbox.prefix(30)) }
                    self.webPeerInbox[peer.id] = inbox
                    DispatchQueue.main.async {
                        self.isSending = false
                        self.sendProgress = 0
                        self.sendSpeedText = ""
                        self.transferStatus = ""
                        let overTip = oversizedNames.isEmpty ? "" : "（\(oversizedNames.count) 个超 2GB 已跳过）"
                        self.onToast?("已向「\(peer.name)」发送接收请求，等待对方在网页端确认\(overTip)")
                    }
                }
                return
            }

            self.stateLock.lock()
            self.sendCancelled = false
            self.activeTransferPeer = peer
            self.stateLock.unlock()

            DispatchQueue.main.async {
                self.transferStatus = "等待「\(peer.name)」确认接收…"
            }

            var okCount = 0
            var rejectedByPeer = false
            var failReason = ""

            for (idx, entry) in queueFiles.enumerated() {
                defer {
                    if let tmpDir = entry.cleanupTempDir {
                        try? FileManager.default.removeItem(at: tmpDir)
                    }
                }
                self.stateLock.lock()
                let cancelledNow = self.sendCancelled
                self.stateLock.unlock()
                if cancelledNow { break }

                let tid = String(UUID().uuidString.prefix(12)).lowercased()
                self.stateLock.lock()
                self.activeTransferId = tid
                self.stateLock.unlock()

                // 阶段 1：请求接收方确认（支持对方选择保存目录或拒绝并明确返回原因）
                DispatchQueue.main.async {
                    self.transferStatus = "等待「\(peer.name)」确认 (\(idx + 1)/\(queueFiles.count))：\(entry.displayName)"
                    self.sendProgress = 0
                    self.sendSpeedText = ""
                }

                let offerRes = self.requestPeerOffer(
                    peer: peer,
                    transferId: tid,
                    senderName: senderNick,
                    fileName: entry.displayName,
                    fileSize: entry.size,
                    isAppBundle: entry.isAppBundle
                )
                switch offerRes {
                case .rejected(let reason):
                    rejectedByPeer = true
                    failReason = reason
                    break
                case .failed(let reason):
                    failReason = reason
                    continue
                case .accepted:
                    break
                }
                if rejectedByPeer { break }

                // 阶段 2：流式计算 SHA-256（1MB 分块低内存）
                DispatchQueue.main.async {
                    self.transferStatus = "校验摘要 (\(idx + 1)/\(queueFiles.count))：\(entry.displayName)"
                }
                guard let digestHex = Self.computeFileSHA256(url: entry.url) else {
                    failReason = "读取本地文件失败"
                    continue
                }

                // 阶段 3：流式上传并核验接收方 SHA-256
                DispatchQueue.main.async {
                    self.transferStatus = "发送中 (\(idx + 1)/\(queueFiles.count))：\(entry.displayName)"
                    self.uploadStartTime = CFAbsoluteTimeGetCurrent()
                    self.lastProgressEmitTime = 0
                }

                let sendRes = self.uploadSingleFile(
                    entry.url,
                    displayName: entry.displayName,
                    isAppBundle: entry.isAppBundle,
                    to: peer,
                    transferId: tid,
                    senderNickname: senderNick,
                    sha256Hex: digestHex
                )
                switch sendRes {
                case .success:
                    okCount += 1
                case .cancelled:
                    break
                case .rejected(let reason):
                    rejectedByPeer = true
                    failReason = reason
                case .failed(let reason):
                    failReason = reason
                }
                if rejectedByPeer { break }
            }

            self.stateLock.lock()
            let wasCancelled = self.sendCancelled
            self.activeUploadTask = nil
            self.activeTransferPeer = nil
            self.activeTransferId = nil
            self.stateLock.unlock()

            DispatchQueue.main.async {
                self.isSending = false
                self.sendProgress = 0
                self.sendSpeedText = ""
                self.transferStatus = ""
                if wasCancelled { return }

                let overTip = oversizedNames.isEmpty ? "" : "（\(oversizedNames.count) 个超 2GB 已跳过）"
                if rejectedByPeer {
                    self.onToast?("「\(peer.name)」拒绝接收：\(failReason)")
                } else if okCount == queueFiles.count {
                    self.onToast?("已发送 \(okCount) 个项目给「\(peer.name)」· SHA-256 一致\(overTip)")
                } else if okCount > 0 {
                    self.onToast?("已发送 \(okCount)/\(queueFiles.count) 个，部分失败：\(failReason)")
                } else {
                    self.onToast?("发送失败：\(failReason.isEmpty ? "请确认对方在线且在同一局域网" : failReason)")
                }
            }
        }
    }

    private enum OfferResult {
        case accepted
        case rejected(String)
        case failed(String)
    }

    private enum UploadResult {
        case success
        case cancelled
        case rejected(String)
        case failed(String)
    }

    private func requestPeerOffer(peer: LANPeer, transferId: String, senderName: String, fileName: String, fileSize: Int64, isAppBundle: Bool = false) -> OfferResult {
        guard let url = URL(string: "http://\(peer.host):\(peer.port)/api/offer"),
              let body = try? JSONSerialization.data(withJSONObject: [
                "id": transferId,
                "senderName": senderName,
                "fileName": fileName,
                "fileSize": fileSize,
                "isAppBundle": isAppBundle
              ]) else {
            return .failed("构造请求失败")
        }
        var req = URLRequest(url: url, timeoutInterval: 65)
        req.httpMethod = "POST"
        req.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        req.httpBody = body

        let sem = DispatchSemaphore(value: 0)
        var result: OfferResult = .failed("连接超时")
        URLSession.shared.dataTask(with: req) { data, resp, err in
            defer { sem.signal() }
            if let err = err {
                result = .failed(err.localizedDescription)
                return
            }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let msg: String = {
                if let d = data, let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                   let m = obj["error"] as? String, !m.isEmpty {
                    return m
                }
                return "对方拒绝接收文件"
            }()
            if code == 200 {
                result = .accepted
            } else if code == 403 {
                result = .rejected(msg)
            } else if code == 413 {
                result = .rejected("文件超出 2 GB 限制")
            } else {
                result = .failed(msg)
            }
        }.resume()
        _ = sem.wait(timeout: .now() + 67)
        return result
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData bytesSent: Int64, totalBytesSent: Int64, totalBytesExpectedToSend: Int64) {
        guard totalBytesExpectedToSend > 0 else { return }
        let now = CFAbsoluteTimeGetCurrent()
        // 节流到 100ms (10fps) 刷新 UI，保障千兆高吞吐下界面绝对丝滑不卡顿
        if now - lastProgressEmitTime < 0.10 && totalBytesSent < totalBytesExpectedToSend {
            return
        }
        lastProgressEmitTime = now
        let ratio = min(1.0, max(0.0, Double(totalBytesSent) / Double(totalBytesExpectedToSend)))
        let elapsed = max(0.05, now - uploadStartTime)
        let mbps = Double(totalBytesSent) / 1_048_576.0 / elapsed
        let speedStr = mbps >= 1.0 ? String(format: "%.1f MB/s", mbps) : String(format: "%.0f KB/s", mbps * 1024.0)
        DispatchQueue.main.async {
            self.sendProgress = ratio
            self.sendSpeedText = speedStr
        }
    }

    private func uploadSingleFile(_ fileURL: URL, displayName: String, isAppBundle: Bool, to peer: LANPeer, transferId: String, senderNickname: String, sha256Hex: String) -> UploadResult {
        guard let url = URL(string: "http://\(peer.host):\(peer.port)/api/upload") else { return .failed("地址无效") }
        var req = URLRequest(url: url, timeoutInterval: 300)
        req.httpMethod = "POST"
        let encName = displayName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? displayName
        let encSender = senderNickname.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "VaultBar"
        req.setValue(encName, forHTTPHeaderField: "X-File-Name")
        req.setValue(encSender, forHTTPHeaderField: "X-Sender-Name")
        req.setValue(transferId, forHTTPHeaderField: "X-Transfer-Id")
        req.setValue(sha256Hex, forHTTPHeaderField: "X-File-SHA256")
        if isAppBundle {
            req.setValue("1", forHTTPHeaderField: "X-Is-App-Bundle")
        }
        req.setValue("application/octet-stream", forHTTPHeaderField: "Content-Type")

        let sem = DispatchSemaphore(value: 0)
        var outcome: UploadResult = .failed("传输超时")
        let task = uploadSession.uploadTask(with: req, fromFile: fileURL) { data, resp, err in
            defer { sem.signal() }
            if let nsErr = err as NSError?, nsErr.code == NSURLErrorCancelled {
                outcome = .cancelled
                return
            }
            if let err = err {
                outcome = .failed(err.localizedDescription)
                return
            }
            let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
            if (200...299).contains(code) {
                if let d = data, let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
                   let remoteHash = obj["sha256"] as? String, !remoteHash.isEmpty, remoteHash != sha256Hex {
                    outcome = .failed("SHA-256 校验不一致")
                } else {
                    outcome = .success
                }
            } else if code == 403 {
                outcome = .rejected("对方拒绝接收")
            } else if code == 413 {
                outcome = .rejected("文件超过 2 GB 限制")
            } else if code == 422 {
                outcome = .failed("SHA-256 完整性校验失败")
            } else {
                outcome = .failed("HTTP \(code)")
            }
        }
        stateLock.lock()
        activeUploadTask = task
        stateLock.unlock()
        task.resume()
        _ = sem.wait(timeout: .now() + 3600)
        return outcome
    }

    // MARK: - 5. 纯 Swift 流式高速 HTTP 服务（512KB 分块 + SHA-256 + 2GB 防伪 + 取消自动清临时文件）
    private func handleIncomingConnection(_ conn: NWConnection) {
        conn.start(queue: queue)
        readHTTPHeader(conn: conn, buffer: Data())
    }

    private func readHTTPHeader(conn: NWConnection, buffer: Data) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, error in
            guard let self = self else { conn.cancel(); return }
            if error != nil { conn.cancel(); return }
            var buf = buffer
            if let d = data { buf.append(d) }

            let sep = Data([13, 10, 13, 10])
            if let range = buf.range(of: sep) {
                let headerData = buf.subdata(in: 0..<range.lowerBound)
                let bodyRemainder = buf.subdata(in: range.upperBound..<buf.count)
                self.dispatchHTTPRequest(conn: conn, headerData: headerData, initialBody: bodyRemainder)
                return
            }
            if buf.count > 65536 || isComplete {
                self.sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "text/plain; charset=utf-8", body: Data("Bad Request".utf8))
                return
            }
            self.readHTTPHeader(conn: conn, buffer: buf)
        }
    }

    private func dispatchHTTPRequest(conn: NWConnection, headerData: Data, initialBody: Data) {
        guard let headerStr = String(data: headerData, encoding: .utf8),
              let reqLine = headerStr.components(separatedBy: "\r\n").first else {
            sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "text/plain", body: Data())
            return
        }
        let lines = headerStr.components(separatedBy: "\r\n")
        let parts = reqLine.split(separator: " ")
        guard parts.count >= 2 else {
            sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "text/plain", body: Data())
            return
        }
        let method = String(parts[0]).uppercased()
        let rawTarget = String(parts[1])
        let targetParts = rawTarget.split(separator: "?", maxSplits: 1)
        let pathOnly = String(targetParts[0])
        let queryString = targetParts.count > 1 ? String(targetParts[1]) : ""

        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            if let idx = line.firstIndex(of: ":") {
                let k = line[..<idx].trimmingCharacters(in: .whitespaces).lowercased()
                let v = line[line.index(after: idx)...].trimmingCharacters(in: .whitespaces)
                headers[k] = v
            }
        }
        let contentLength = Int64(headers["content-length"] ?? "0") ?? 0

        if method == "OPTIONS" {
            sendHTTPResponse(conn: conn, status: "204 No Content", contentType: "text/plain", body: Data())
            return
        }

        // Route 1: GET / -> 手机扫码快传网页
        if method == "GET" && (pathOnly == "/" || pathOnly == "/index.html") {
            let html = buildMobileTransferHTML()
            sendHTTPResponse(conn: conn, status: "200 OK", contentType: "text/html; charset=utf-8", body: Data(html.utf8))
            return
        }

        // Route 2: GET /api/peer-info -> 设备身份（隐身模式下返回 403 不暴露设备）
        if method == "GET" && pathOnly == "/api/peer-info" {
            var currentNick = ""
            var visible = true
            DispatchQueue.main.sync {
                currentNick = self.nickname
                visible = self.isDiscoverable
            }
            if !visible {
                sendHTTPResponse(conn: conn, status: "403 Forbidden", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"hidden\":true}".utf8))
                return
            }
            let obj: [String: Any] = [
                "ok": true,
                "id": deviceId,
                "name": currentNick,
                "ip": localIP,
                "port": listenPort,
                "maxBytes": Self.maxFileSizeBytes,
                "version": "2.0.0"
            ]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
            sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: data)
            return
        }

        // Route 3: POST /api/offer -> 传输前两阶段确认握手（检查 2GB + 询问接收方接受/拒绝 + 可选保存目录）
        if method == "POST" && pathOnly == "/api/offer" {
            readSmallBody(conn: conn, expected: min(contentLength, 64 * 1024), buffer: initialBody) { [weak self] body in
                guard let self = self else { return }
                guard let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                      let tid = obj["id"] as? String, !tid.isEmpty,
                      let senderName = obj["senderName"] as? String,
                      let fileName = obj["fileName"] as? String else {
                    self.sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"error\":\"请求参数无效\"}".utf8))
                    return
                }
                let fileSize = (obj["fileSize"] as? NSNumber)?.int64Value ?? 0
                if fileSize > Self.maxFileSizeBytes {
                    self.sendHTTPResponse(conn: conn, status: "413 Payload Too Large", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"error\":\"文件超过 2 GB 限制\"}".utf8))
                    return
                }
                let isAppBundle = (obj["isAppBundle"] as? Bool) ?? false
                let targetPeerId = (obj["targetPeerId"] as? String) ?? ""
                // 若中继目标是另一位在线网页用户或其它客户端，放行上传由目标端确认
                if !targetPeerId.isEmpty && targetPeerId != self.deviceId {
                    self.stateLock.lock()
                    self.approvedTransferTokens[tid] = Date().addingTimeInterval(600)
                    self.stateLock.unlock()
                    self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true,\"accepted\":true}".utf8))
                    return
                }

                let offer = IncomingTransferOffer(
                    id: tid,
                    senderName: senderName,
                    fileName: Self.sanitizeFileName(fileName),
                    fileSize: fileSize,
                    isAppBundle: isAppBundle,
                    createdAt: Date()
                )
                DispatchQueue.global(qos: .userInitiated).async {
                    let approved = self.waitForUserOfferApproval(offer: offer)
                    if approved {
                        self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true,\"accepted\":true}".utf8))
                    } else {
                        self.sendHTTPResponse(conn: conn, status: "403 Forbidden", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"rejected\":true,\"error\":\"对方拒绝接收文件\"}".utf8))
                    }
                }
            }
            return
        }

        // Route 4: POST /api/cancel -> 发送方取消传输，立即中止连接并清理临时 .part 文件
        if method == "POST" && pathOnly == "/api/cancel" {
            let tid = Self.queryParam("id", from: queryString) ?? headers["x-transfer-id"] ?? ""
            if !tid.isEmpty {
                stateLock.lock()
                cancelledTransferIds.insert(tid)
                let tmp = activeIncomingTempPaths.removeValue(forKey: tid)
                let activeConn = activeIncomingConnections.removeValue(forKey: tid)
                stateLock.unlock()
                activeConn?.cancel()
                if let tmpURL = tmp {
                    try? FileManager.default.removeItem(at: tmpURL)
                }
            }
            sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true}".utf8))
            return
        }

        // Route 5: GET /api/state -> 手机端同步共享文件与剪贴板
        if method == "GET" && pathOnly == "/api/state" {
            var filesArr: [[String: Any]] = []
            var clipText = ""
            var currentNick = ""
            DispatchQueue.main.sync {
                currentNick = self.nickname
                filesArr = self.sharedFiles.map { f in
                    ["id": f.id, "name": f.name, "size": f.size, "sizeText": ByteCountFormatter.string(fromByteCount: f.size, countStyle: .file)]
                }
                clipText = String((NSPasteboard.general.string(forType: .string) ?? "").prefix(2000))
            }
            let obj: [String: Any] = [
                "ok": true,
                "deviceName": currentNick,
                "sharedFiles": filesArr,
                "clipboard": clipText
            ]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{}".utf8)
            sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: data)
            return
        }

        // Route 5.1: POST /api/web-presence -> Windows / 跨平台浏览器在线心跳注册（2 秒内出现在 Mac 局域网用户列表）
        if method == "POST" && pathOnly == "/api/web-presence" {
            readSmallBody(conn: conn, expected: min(contentLength, 16 * 1024), buffer: initialBody) { [weak self] body in
                guard let self = self else { return }
                guard let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                      let pid = obj["id"] as? String, !pid.isEmpty else {
                    self.sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "application/json", body: Data("{\"ok\":false}".utf8))
                    return
                }
                let offline = (obj["offline"] as? Bool) == true
                if offline {
                    self.webPeers.removeValue(forKey: pid)
                    self.publishMergedPeers()
                    self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json", body: Data("{\"ok\":true}".utf8))
                    return
                }
                let rawName = (obj["name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let plat = (obj["platform"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "网页端"
                var remoteIP = "局域网网页"
                if let remote = conn.currentPath?.remoteEndpoint, case let .hostPort(h, _) = remote {
                    let cleaned = Self.cleanHostString("\(h)")
                    if !cleaned.isEmpty { remoteIP = cleaned }
                }
                let peer = LANPeer(
                    id: pid,
                    name: rawName.isEmpty ? "\(plat) 用户" : String(rawName.prefix(24)),
                    host: remoteIP,
                    port: self.listenPort,
                    isManual: false,
                    isWebPeer: true,
                    platformLabel: plat.isEmpty ? "网页端" : plat,
                    lastSeen: Date()
                )
                self.webPeers[pid] = peer
                self.publishMergedPeers()
                self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true}".utf8))
            }
            return
        }

        // Route 5.2: GET /api/web-inbox?peerId=... -> 网页端轮询收到的 Mac/其他用户推送文件（含待确认状态）
        if method == "GET" && pathOnly == "/api/web-inbox" {
            let pid = Self.queryParam("peerId", from: queryString) ?? ""
            let items = (webPeerInbox[pid] ?? []).map { f -> [String: Any] in
                [
                    "id": f.id,
                    "name": f.name,
                    "size": f.size,
                    "sizeText": ByteCountFormatter.string(fromByteCount: f.size, countStyle: .file),
                    "senderName": f.senderName,
                    "isAppBundle": f.isAppBundle,
                    "status": f.status
                ]
            }
            let obj: [String: Any] = ["ok": true, "inbox": items]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{\"ok\":true,\"inbox\":[]}".utf8)
            sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: data)
            return
        }

        // Route 5.25: POST /api/web-offer-respond -> 网页端手动同意/拒绝接收文件（拒绝后清理临时归档并通知发送方）
        if method == "POST" && pathOnly == "/api/web-offer-respond" {
            readSmallBody(conn: conn, expected: min(contentLength, 16 * 1024), buffer: initialBody) { [weak self] body in
                guard let self = self else { return }
                guard let obj = try? JSONSerialization.jsonObject(with: body) as? [String: Any],
                      let fid = obj["id"] as? String, !fid.isEmpty,
                      let pid = obj["peerId"] as? String, !pid.isEmpty else {
                    self.sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false}".utf8))
                    return
                }
                let accept = (obj["accept"] as? Bool) ?? false
                let peerName = self.webPeers[pid]?.name ?? "网页端用户"
                var inbox = self.webPeerInbox[pid] ?? []
                if let idx = inbox.firstIndex(where: { $0.id == fid }) {
                    let item = inbox[idx]
                    if accept {
                        inbox[idx].status = "accepted"
                        self.webPeerInbox[pid] = inbox
                        DispatchQueue.main.async {
                            self.onToast?("「\(peerName)」已同意接收：\(item.name)")
                        }
                    } else {
                        inbox.remove(at: idx)
                        self.webPeerInbox[pid] = inbox
                        if item.isTempArchive {
                            let fileURL = URL(fileURLWithPath: item.path)
                            try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent())
                        }
                        DispatchQueue.main.async {
                            self.onToast?("「\(peerName)」拒绝接收：\(item.name)")
                        }
                    }
                }
                self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true}".utf8))
            }
            return
        }

        // Route 5.3: GET /api/peers?selfId=... -> 网页端实时获取同一局域网在线用户（自动排除当前访问者自身，含本机浏览器访问时排除本机客户端）
        if method == "GET" && pathOnly == "/api/peers" {
            let selfId = Self.queryParam("selfId", from: queryString) ?? ""
            var requesterIP = ""
            if let remote = conn.currentPath?.remoteEndpoint, case let .hostPort(h, _) = remote {
                requesterIP = Self.cleanHostString("\(h)")
            }
            var hostNick = ""
            var hostVisible = true
            var hostIP = ""
            var hostPort = 7789
            var snapshotPeers: [LANPeer] = []
            DispatchQueue.main.sync {
                hostNick = self.nickname
                hostVisible = self.isDiscoverable
                hostIP = self.localIP
                hostPort = self.listenPort
                snapshotPeers = self.peers
            }
            let isRequesterOnHostMac = (requesterIP == "127.0.0.1" || requesterIP == "::1" || (!hostIP.isEmpty && requesterIP == hostIP))

            var list: [[String: Any]] = []
            if hostVisible && !isRequesterOnHostMac {
                list.append([
                    "id": deviceId,
                    "name": hostNick,
                    "host": hostIP,
                    "port": hostPort,
                    "isWebPeer": false,
                    "isHost": true,
                    "clientType": "客户端",
                    "platform": "Mac"
                ])
            }
            for p in snapshotPeers where p.id != selfId && p.id != deviceId {
                // 排除与请求者同 IP 且同为网页端或本机的重复自身项
                if !requesterIP.isEmpty && p.host == requesterIP && p.id == selfId { continue }
                list.append([
                    "id": p.id,
                    "name": p.name,
                    "host": p.host,
                    "port": p.port,
                    "isWebPeer": p.isWebPeer,
                    "isHost": false,
                    "clientType": p.isWebPeer ? "网页端" : "客户端",
                    "platform": p.platformLabel
                ])
            }
            let obj: [String: Any] = ["ok": true, "peers": list]
            let data = (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{\"ok\":true,\"peers\":[]}".utf8)
            sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: data)
            return
        }

        // Route 6: GET /api/download/<id> -> 高速流式下载（同时支持共享列表与 Windows 网页收件箱文件）
        if method == "GET" && pathOnly.hasPrefix("/api/download/") {
            let id = String(pathOnly.dropFirst("/api/download/".count))
            var target: LANSharedFile?
            DispatchQueue.main.sync {
                target = self.sharedFiles.first { $0.id == id }
            }
            if target == nil {
                for (_, list) in webPeerInbox {
                    if let found = list.first(where: { $0.id == id }) {
                        target = found
                        break
                    }
                }
            }
            guard let file = target, FileManager.default.fileExists(atPath: file.path) else {
                sendHTTPResponse(conn: conn, status: "404 Not Found", contentType: "text/plain; charset=utf-8", body: Data("File not found".utf8))
                return
            }
            streamFileResponse(conn: conn, fileURL: URL(fileURLWithPath: file.path), fileName: file.name)
            return
        }

        // Route 7: POST /api/upload -> 流式接收任意格式文件与 .app 软件（强制接收确认 + 自选保存目录 + 2GB 防伪 + SHA-256）
        if method == "POST" && pathOnly == "/api/upload" {
            if contentLength > Self.maxFileSizeBytes {
                let errJson = Data("{\"ok\":false,\"error\":\"文件超出 2 GB 限制\"}".utf8)
                sendHTTPResponse(conn: conn, status: "413 Payload Too Large", contentType: "application/json; charset=utf-8", body: errJson)
                return
            }
            let transferId = headers["x-transfer-id"] ?? ""
            let rawName = (headers["x-file-name"] ?? "未命名文件").removingPercentEncoding ?? "未命名文件"
            let safeName = Self.sanitizeFileName(rawName)
            let senderName = (headers["x-sender-name"] ?? "局域网用户").removingPercentEncoding ?? "局域网用户"
            let expectedSHA256 = (headers["x-file-sha256"] ?? "").lowercased()
            let targetPeerId = headers["x-target-peer-id"] ?? ""
            let headerIsApp = (headers["x-is-app-bundle"] == "1")
            let isForThisMac = targetPeerId.isEmpty || targetPeerId == deviceId

            let startReceive: (String, URL, Bool) -> Void = { tid, saveDir, isApp in
                self.receiveStreamedUpload(
                    conn: conn,
                    transferId: tid,
                    fileName: safeName,
                    senderName: senderName,
                    expectedSHA256: expectedSHA256,
                    targetPeerId: targetPeerId,
                    saveDirectory: saveDir,
                    isAppBundle: isApp,
                    contentLength: contentLength,
                    initialBody: initialBody
                )
            }

            if !transferId.isEmpty {
                // 校验是否通过两阶段 Offer 审批（防绕过拒绝直接硬传）
                stateLock.lock()
                let expiry = approvedTransferTokens.removeValue(forKey: transferId)
                let customDir = approvedTransferSaveDirs.removeValue(forKey: transferId)
                let approvedApp = approvedTransferIsApp.removeValue(forKey: transferId)
                stateLock.unlock()
                if expiry == nil || expiry! < Date() {
                    let errJson = Data("{\"ok\":false,\"error\":\"未经对方同意或传输已过期\"}".utf8)
                    sendHTTPResponse(conn: conn, status: "403 Forbidden", contentType: "application/json; charset=utf-8", body: errJson)
                    return
                }
                startReceive(transferId, customDir ?? receiveDirectory, approvedApp ?? headerIsApp)
                return
            }

            // 未携带 X-Transfer-Id 且目标为本机：若开启了「接收需确认」，强制弹窗等待手动同意，严禁绕过！
            if isForThisMac {
                var autoAcc = false
                DispatchQueue.main.sync { autoAcc = self.autoAcceptIncoming }
                if !autoAcc {
                    let genId = "up_" + String(UUID().uuidString.prefix(10)).lowercased()
                    let offer = IncomingTransferOffer(
                        id: genId,
                        senderName: senderName,
                        fileName: safeName,
                        fileSize: contentLength,
                        isAppBundle: headerIsApp,
                        createdAt: Date()
                    )
                    DispatchQueue.global(qos: .userInitiated).async {
                        let approved = self.waitForUserOfferApproval(offer: offer)
                        guard approved else {
                            let errJson = Data("{\"ok\":false,\"rejected\":true,\"error\":\"对方拒绝接收文件\"}".utf8)
                            self.sendHTTPResponse(conn: conn, status: "403 Forbidden", contentType: "application/json; charset=utf-8", body: errJson)
                            return
                        }
                        self.stateLock.lock()
                        let chosenDir = self.approvedTransferSaveDirs.removeValue(forKey: genId) ?? self.receiveDirectory
                        self.approvedTransferTokens.removeValue(forKey: genId)
                        let isApp = self.approvedTransferIsApp.removeValue(forKey: genId) ?? headerIsApp
                        self.stateLock.unlock()
                        self.queue.async {
                            startReceive(genId, chosenDir, isApp)
                        }
                    }
                    return
                }
            }

            startReceive(UUID().uuidString, receiveDirectory, headerIsApp)
            return
        }

        // Route 8: POST /api/text -> 手机发文字/链接到 Mac 剪贴板
        if method == "POST" && pathOnly == "/api/text" {
            readSmallBody(conn: conn, expected: min(contentLength, 256 * 1024), buffer: initialBody) { [weak self] body in
                guard let self = self else { return }
                let senderName = (headers["x-sender-name"] ?? "手机扫码").removingPercentEncoding ?? "手机扫码"
                let text = String(data: body, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !text.isEmpty else {
                    self.sendHTTPResponse(conn: conn, status: "400 Bad Request", contentType: "application/json", body: Data("{\"ok\":false}".utf8))
                    return
                }
                DispatchQueue.main.async {
                    let rec = LANReceivedItem(
                        id: UUID().uuidString,
                        kind: "text",
                        title: String(text.prefix(48)),
                        sender: senderName,
                        filePath: nil,
                        textContent: text,
                        size: Int64(body.count),
                        sha256: nil,
                        receivedAt: Date()
                    )
                    self.receivedItems.insert(rec, at: 0)
                    if self.receivedItems.count > 20 { self.receivedItems = Array(self.receivedItems.prefix(20)) }
                    self.onTextReceived?(text, senderName)
                }
                self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":true}".utf8))
            }
            return
        }

        sendHTTPResponse(conn: conn, status: "404 Not Found", contentType: "text/plain; charset=utf-8", body: Data("Not Found".utf8))
    }

    private func readSmallBody(conn: NWConnection, expected: Int64, buffer: Data, completion: @escaping (Data) -> Void) {
        if Int64(buffer.count) >= expected {
            completion(buffer.prefix(Int(expected)))
            return
        }
        conn.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, isComplete, err in
            guard let self = self else { conn.cancel(); return }
            if err != nil { conn.cancel(); return }
            var buf = buffer
            if let d = data { buf.append(d) }
            if Int64(buf.count) >= expected || isComplete {
                completion(buf)
            } else {
                self.readSmallBody(conn: conn, expected: expected, buffer: buf, completion: completion)
            }
        }
    }

    private func receiveStreamedUpload(
        conn: NWConnection,
        transferId: String,
        fileName: String,
        senderName: String,
        expectedSHA256: String,
        targetPeerId: String,
        saveDirectory: URL,
        isAppBundle: Bool,
        contentLength: Int64,
        initialBody: Data
    ) {
        try? FileManager.default.createDirectory(at: saveDirectory, withIntermediateDirectories: true)
        // 先写入接收目录隐藏临时 .part 文件；只有完整接收且 SHA-256 一致后才原子移动/解包到目标保存目录
        let tempURL = receiveDirectory.appendingPathComponent(".vaultbar_tmp_\(transferId).part")
        FileManager.default.createFile(atPath: tempURL.path, contents: nil, attributes: nil)
        guard let handle = try? FileHandle(forWritingTo: tempURL) else {
            try? FileManager.default.removeItem(at: tempURL)
            sendHTTPResponse(conn: conn, status: "500 Internal Server Error", contentType: "application/json", body: Data("{\"ok\":false}".utf8))
            return
        }

        stateLock.lock()
        activeIncomingTempPaths[transferId] = tempURL
        activeIncomingConnections[transferId] = conn
        stateLock.unlock()

        var hasher = SHA256()
        var written: Int64 = 0
        var finished = false

        func cleanupTemp() {
            stateLock.lock()
            activeIncomingTempPaths.removeValue(forKey: transferId)
            activeIncomingConnections.removeValue(forKey: transferId)
            cancelledTransferIds.remove(transferId)
            stateLock.unlock()
            try? handle.close()
            try? FileManager.default.removeItem(at: tempURL)
        }

        func isCancelled() -> Bool {
            stateLock.lock()
            let c = cancelledTransferIds.contains(transferId)
            stateLock.unlock()
            return c
        }

        func abortWith(status: String, json: String) {
            guard !finished else { return }
            finished = true
            cleanupTemp()
            self.sendHTTPResponse(conn: conn, status: status, contentType: "application/json; charset=utf-8", body: Data(json.utf8))
        }

        func finishUpload() {
            guard !finished else { return }
            finished = true

            // 若连接异常提前断开（已写入字节少于声明 Content-Length），视为传输取消并彻底清理临时文件
            if isCancelled() || (contentLength > 0 && written < contentLength) {
                cleanupTemp()
                conn.cancel()
                return
            }

            let actualSHA256 = hasher.finalize().map { String(format: "%02x", $0) }.joined()
            if !expectedSHA256.isEmpty && actualSHA256 != expectedSHA256 {
                cleanupTemp()
                self.sendHTTPResponse(conn: conn, status: "422 Unprocessable Entity", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"error\":\"SHA-256 校验不一致\"}".utf8))
                return
            }

            stateLock.lock()
            activeIncomingTempPaths.removeValue(forKey: transferId)
            activeIncomingConnections.removeValue(forKey: transferId)
            stateLock.unlock()
            try? handle.close()

            let isForThisMac = targetPeerId.isEmpty || targetPeerId == self.deviceId
            let finalURL: URL
            if isForThisMac && isAppBundle {
                if let unpackedApp = Self.unpackAppBundleWithDitto(zipURL: tempURL, preferredAppName: fileName, destinationDir: saveDirectory) {
                    try? FileManager.default.removeItem(at: tempURL)
                    finalURL = unpackedApp
                } else {
                    // 兜底保留 zip 归档不丢文件
                    let fallbackName = fileName.lowercased().hasSuffix(".zip") ? fileName : "\(fileName).zip"
                    let dest = uniqueDestinationURL(fileName: fallbackName, in: saveDirectory)
                    do {
                        try FileManager.default.moveItem(at: tempURL, to: dest)
                        finalURL = dest
                    } catch {
                        try? FileManager.default.removeItem(at: tempURL)
                        self.sendHTTPResponse(conn: conn, status: "500 Internal Server Error", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"error\":\"保存应用包失败\"}".utf8))
                        return
                    }
                }
            } else {
                let targetDir = isForThisMac ? saveDirectory : receiveDirectory
                let dest = uniqueDestinationURL(fileName: fileName, in: targetDir)
                do {
                    try FileManager.default.moveItem(at: tempURL, to: dest)
                    finalURL = dest
                } catch {
                    try? FileManager.default.removeItem(at: tempURL)
                    self.sendHTTPResponse(conn: conn, status: "500 Internal Server Error", contentType: "application/json; charset=utf-8", body: Data("{\"ok\":false,\"error\":\"保存文件失败\"}".utf8))
                    return
                }
            }

            let finalSize = written
            let respObj: [String: Any] = ["ok": true, "name": finalURL.lastPathComponent, "size": finalSize, "sha256": actualSHA256, "savedTo": finalURL.deletingLastPathComponent().lastPathComponent]
            let respData = (try? JSONSerialization.data(withJSONObject: respObj)) ?? Data("{\"ok\":true}".utf8)
            self.sendHTTPResponse(conn: conn, status: "200 OK", contentType: "application/json; charset=utf-8", body: respData)

            // 若网页端指定发送给另一位在线网页用户或另一台局域网客户端，自动转发投递（带待确认状态）
            if !targetPeerId.isEmpty && targetPeerId != self.deviceId {
                if let webTarget = self.webPeers[targetPeerId] {
                    var inbox = self.webPeerInbox[webTarget.id] ?? []
                    inbox.insert(LANSharedFile(
                        id: "wp_" + String(UUID().uuidString.prefix(10)).lowercased(),
                        name: finalURL.lastPathComponent,
                        path: finalURL.path,
                        size: finalSize,
                        senderName: senderName,
                        isAppBundle: isAppBundle,
                        status: "pending",
                        isTempArchive: false,
                        addedAt: Date()
                    ), at: 0)
                    if inbox.count > 30 { inbox = Array(inbox.prefix(30)) }
                    self.webPeerInbox[webTarget.id] = inbox
                    return
                }
                var remoteClient: LANPeer?
                DispatchQueue.main.sync {
                    remoteClient = self.peers.first(where: { $0.id == targetPeerId && !$0.isWebPeer })
                }
                if let clientPeer = remoteClient {
                    self.sendFiles([finalURL], to: clientPeer)
                    return
                }
            }

            DispatchQueue.main.async {
                let rec = LANReceivedItem(
                    id: UUID().uuidString,
                    kind: "file",
                    title: finalURL.lastPathComponent,
                    sender: senderName,
                    filePath: finalURL.path,
                    textContent: nil,
                    size: finalSize,
                    sha256: actualSHA256,
                    receivedAt: Date()
                )
                self.receivedItems.insert(rec, at: 0)
                if self.receivedItems.count > 20 { self.receivedItems = Array(self.receivedItems.prefix(20)) }
                let folderLabel = finalURL.deletingLastPathComponent().lastPathComponent
                let kindTip = isAppBundle ? "应用软件" : "文件"
                self.onToast?("已收到「\(senderName)」发来的\(kindTip)：\(finalURL.lastPathComponent)（已存至 \(folderLabel)）")
                if self.autoSaveToVault && !isAppBundle {
                    self.onFileReceivedForVault?(finalURL)
                }
            }
        }

        if !initialBody.isEmpty {
            let chunk = contentLength > 0 ? initialBody.prefix(Int(min(Int64(initialBody.count), contentLength))) : initialBody
            if Int64(chunk.count) > Self.maxFileSizeBytes {
                abortWith(status: "413 Payload Too Large", json: "{\"ok\":false,\"error\":\"文件超出 2 GB 限制\"}")
                return
            }
            handle.write(chunk)
            hasher.update(data: chunk)
            written += Int64(chunk.count)
        }

        if contentLength > 0 && written >= contentLength {
            finishUpload()
            return
        }

        func pumpNext() {
            if isCancelled() {
                cleanupTemp()
                conn.cancel()
                return
            }
            // 512KB 高速流式分块接收，轻松跑满千兆局域网 >= 30~100 MB/s
            conn.receive(minimumIncompleteLength: 1, maximumLength: 524288) { data, _, isComplete, err in
                if err != nil || isCancelled() {
                    if !finished {
                        finished = true
                        cleanupTemp()
                    }
                    conn.cancel()
                    return
                }
                if let d = data, !d.isEmpty {
                    let remaining = contentLength > 0 ? max(0, contentLength - written) : Int64(d.count)
                    let slice = remaining < Int64(d.count) ? d.prefix(Int(remaining)) : d
                    if written + Int64(slice.count) > Self.maxFileSizeBytes {
                        abortWith(status: "413 Payload Too Large", json: "{\"ok\":false,\"error\":\"文件超出 2 GB 限制\"}")
                        return
                    }
                    handle.write(slice)
                    hasher.update(data: slice)
                    written += Int64(slice.count)
                }
                if (contentLength > 0 && written >= contentLength) || isComplete {
                    finishUpload()
                } else {
                    pumpNext()
                }
            }
        }
        pumpNext()
    }

    private func streamFileResponse(conn: NWConnection, fileURL: URL, fileName: String) {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else {
            sendHTTPResponse(conn: conn, status: "500 Internal Server Error", contentType: "text/plain", body: Data())
            return
        }
        let fileSize = (try? FileManager.default.attributesOfItem(atPath: fileURL.path)[.size] as? Int64) ?? 0
        let encName = fileName.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "download"
        let header = "HTTP/1.1 200 OK\r\nContent-Type: application/octet-stream\r\nContent-Disposition: attachment; filename*=UTF-8''\(encName)\r\nContent-Length: \(fileSize)\r\nAccess-Control-Allow-Origin: *\r\nConnection: close\r\n\r\n"

        conn.send(content: Data(header.utf8), completion: .contentProcessed { err in
            if err != nil {
                try? handle.close()
                conn.cancel()
                return
            }
            func sendNextChunk() {
                let chunk = handle.readData(ofLength: 524288)
                if chunk.isEmpty {
                    try? handle.close()
                    conn.send(content: nil, isComplete: true, completion: .contentProcessed { _ in conn.cancel() })
                    return
                }
                conn.send(content: chunk, completion: .contentProcessed { sendErr in
                    if sendErr != nil {
                        try? handle.close()
                        conn.cancel()
                    } else {
                        sendNextChunk()
                    }
                })
            }
            sendNextChunk()
        })
    }

    private func sendHTTPResponse(conn: NWConnection, status: String, contentType: String, body: Data) {
        let header = "HTTP/1.1 \(status)\r\nContent-Type: \(contentType)\r\nContent-Length: \(body.count)\r\nAccess-Control-Allow-Origin: *\r\nAccess-Control-Allow-Headers: Content-Type, X-File-Name, X-Sender-Name, X-Transfer-Id, X-File-SHA256, X-Target-Peer-Id, X-Is-App-Bundle\r\nAccess-Control-Allow-Methods: GET, POST, OPTIONS\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n"
        var payload = Data(header.utf8)
        payload.append(body)
        conn.send(content: payload, isComplete: true, completion: .contentProcessed { _ in
            conn.cancel()
        })
    }

    // MARK: - Helpers
    static func computeFileSHA256(url: URL) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk = autoreleasepool { handle.readData(ofLength: 1_048_576) }
            if chunk.isEmpty { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func uniqueDestinationURL(fileName: String, in directory: URL? = nil) -> URL {
        Self.uniqueDestinationURLStatic(fileName: fileName, in: directory ?? receiveDirectory)
    }

    private static func uniqueDestinationURLStatic(fileName: String, in dir: URL) -> URL {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var candidate = dir.appendingPathComponent(fileName)
        if !FileManager.default.fileExists(atPath: candidate.path) {
            return candidate
        }
        let stem = (fileName as NSString).deletingPathExtension
        let ext = (fileName as NSString).pathExtension
        for idx in 1...9999 {
            let name = ext.isEmpty ? "\(stem) (\(idx))" : "\(stem) (\(idx)).\(ext)"
            candidate = dir.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return dir.appendingPathComponent("\(Int(Date().timeIntervalSince1970))_\(fileName)")
    }

    private static func queryParam(_ key: String, from query: String) -> String? {
        for pair in query.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1)
            if kv.count == 2 && String(kv[0]) == key {
                return String(kv[1]).removingPercentEncoding ?? String(kv[1])
            }
        }
        return nil
    }

    private static func sanitizeFileName(_ raw: String) -> String {
        let base = URL(fileURLWithPath: raw).lastPathComponent
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: ":", with: "_")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return base.isEmpty ? "file_\(Int(Date().timeIntervalSince1970))" : base
    }

    private static func cleanHostString(_ raw: String) -> String {
        var s = raw
        if let pct = s.firstIndex(of: "%") { s = String(s[..<pct]) }
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func detectLocalIP() -> String {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return "未连接" }
        defer { freeifaddrs(ifaddr) }
        var fallback = "未连接"
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            if let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: current.pointee.ifa_name)
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST)
                let ip = String(cString: host)
                if name == "en0" && ip != "127.0.0.1" { return ip }
                if name.hasPrefix("en") && ip != "127.0.0.1" { fallback = ip }
            }
            ptr = current.pointee.ifa_next
        }
        return fallback
    }

    private static func detectBroadcastAddresses() -> [String] {
        var results: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return results }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            if (flags & IFF_UP) != 0, (flags & IFF_BROADCAST) != 0, (flags & IFF_LOOPBACK) == 0,
               let dst = current.pointee.ifa_dstaddr, dst.pointee.sa_family == UInt8(AF_INET) {
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(dst, socklen_t(dst.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if !ip.isEmpty && !results.contains(ip) {
                        results.append(ip)
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return results
    }

    // MARK: - 跨平台 Windows / 手机浏览器局域网互传网页（双向发现、拖拽上传 ≤2GB、实时接收 Mac 推送文件与文字）
    private func buildMobileTransferHTML() -> String {
        var currentNick = ""
        DispatchQueue.main.sync { currentNick = self.nickname }
        let safeDevice = currentNick
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
        return """
        <!DOCTYPE html>
        <html lang="zh-CN">
        <head>
        <meta charset="utf-8" />
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no" />
        <title>Vault Bar 跨平台局域网互传 · \(safeDevice)</title>
        <style>
          :root { color-scheme: dark; }
          * { box-sizing: border-box; -webkit-tap-highlight-color: transparent; }
          body {
            margin: 0; min-height: 100vh; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "Segoe UI", "Microsoft YaHei", "PingFang SC", sans-serif;
            background: radial-gradient(circle at 18% 10%, #1d2842 0%, #0b0e16 55%, #07090f 100%);
            color: #f5f7ff; padding: 20px 16px 40px;
          }
          .wrap { max-width: 640px; margin: 0 auto; display: flex; flex-direction: column; gap: 14px; }
          .hero {
            display: flex; align-items: center; gap: 12px; padding: 14px 16px; border-radius: 20px;
            background: rgba(255,255,255,0.08); border: 1px solid rgba(255,255,255,0.16);
            backdrop-filter: blur(22px); -webkit-backdrop-filter: blur(22px);
          }
          .badge {
            width: 42px; height: 42px; border-radius: 12px; display: grid; place-items: center;
            background: linear-gradient(135deg, #2d3548, #0e1118); border: 1px solid rgba(255,255,255,0.28);
            font-weight: 800; font-size: 20px; letter-spacing: -1px; box-shadow: 0 8px 20px rgba(0,0,0,0.4);
          }
          .hero h1 { margin: 0; font-size: 16px; font-weight: 700; }
          .hero p { margin: 3px 0 0; font-size: 12px; color: rgba(235,240,255,0.68); }
          .card {
            padding: 16px; border-radius: 20px; background: rgba(255,255,255,0.065);
            border: 1px solid rgba(255,255,255,0.13); backdrop-filter: blur(20px); -webkit-backdrop-filter: blur(20px);
          }
          .card h2 { margin: 0 0 12px; font-size: 14px; font-weight: 600; color: rgba(255,255,255,0.92); display: flex; align-items: center; justify-content: space-between; gap: 8px; }
          .nick-row { display: flex; gap: 8px; align-items: center; }
          .nick-row input {
            flex: 1; border-radius: 11px; border: 1px solid rgba(255,255,255,0.16);
            background: rgba(0,0,0,0.28); color: #fff; padding: 9px 12px; font-size: 13px; outline: none;
          }
          .pill-ok { font-size: 11px; padding: 4px 10px; border-radius: 999px; background: rgba(52,211,153,0.18); color: #6ee7b7; border: 1px solid rgba(110,231,183,0.3); white-space: nowrap; }
          .drop {
            display: block; text-align: center; padding: 28px 16px; border-radius: 16px;
            border: 1.5px dashed rgba(94,164,255,0.55); background: rgba(66,138,255,0.10);
            cursor: pointer; transition: transform .15s ease, background .15s ease, border-color .15s ease;
          }
          .drop.over { background: rgba(66,138,255,0.24); border-color: #7cc4ff; transform: scale(1.01); }
          .drop strong { display: block; font-size: 15px; margin-bottom: 5px; }
          .drop span { font-size: 12px; color: rgba(235,240,255,0.68); }
          input[type=file] { display: none; }
          .bar { height: 6px; border-radius: 99px; background: rgba(255,255,255,0.10); overflow: hidden; margin-top: 12px; display: none; }
          .bar > div { height: 100%; width: 0%; background: linear-gradient(90deg, #4b8dff, #35d6b5); transition: width .10s linear; }
          .status { margin-top: 8px; font-size: 12px; color: #7cd8ff; min-height: 16px; display: flex; align-items: center; justify-content: space-between; }
          textarea {
            width: 100%; min-height: 76px; border-radius: 13px; border: 1px solid rgba(255,255,255,0.14);
            background: rgba(0,0,0,0.26); color: #fff; padding: 10px 12px; font-size: 14px; resize: vertical; outline: none;
          }
          .row { display: flex; gap: 8px; margin-top: 10px; }
          .btn {
            flex: 1; border: none; border-radius: 999px; padding: 10px 14px; font-size: 13px; font-weight: 600;
            color: #fff; background: linear-gradient(135deg, #3b82f6, #6366f1); cursor: pointer;
            white-space: nowrap; flex-shrink: 0;
          }
          .btn.sec { background: rgba(255,255,255,0.12); color: #e8eeff; }
          .btn.danger { background: rgba(239,68,68,0.28); color: #fca5a5; flex: 0; padding: 4px 10px; font-size: 11px; }
          .list { display: flex; flex-direction: column; gap: 8px; }
          .item {
            display: flex; align-items: center; justify-content: space-between; gap: 10px;
            padding: 10px 12px; border-radius: 13px; background: rgba(0,0,0,0.24); border: 1px solid rgba(255,255,255,0.08);
          }
          .item .meta { min-width: 0; flex: 1; }
          .item .name { font-size: 13px; font-weight: 600; white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
          .item .sub { font-size: 11px; color: rgba(235,240,255,0.58); margin-top: 2px; }
          .dl {
            text-decoration: none; padding: 7px 14px; border-radius: 999px; font-size: 12px; font-weight: 600;
            background: rgba(56,189,248,0.22); color: #7dd3fc; border: 1px solid rgba(125,211,252,0.35); white-space: nowrap;
          }
          .clip {
            padding: 10px 12px; border-radius: 12px; background: rgba(0,0,0,0.24); font-size: 12.5px;
            color: rgba(240,245,255,0.88); word-break: break-all; max-height: 110px; overflow: auto;
          }
        </style>
        </head>
        <body>
          <div class="wrap">
            <div class="hero">
              <div class="badge">V</div>
              <div>
                <h1>Vault Bar 跨平台局域网互传</h1>
                <p>已连接到「\(safeDevice)」· 支持 Windows / Mac / 手机免安装双向高速互传（≤ 2GB）</p>
              </div>
            </div>

            <div class="card">
              <h2>👤 我的局域网昵称 <span class="pill-ok" id="onlineBadge">● 网页端已上线</span></h2>
              <div class="nick-row">
                <input id="nickInput" type="text" maxlength="24" placeholder="输入你的昵称（如：张三-Windows）…" />
                <button class="btn" style="flex:0;padding:9px 16px" id="saveNickBtn">保存昵称</button>
              </div>
            </div>

            <div class="card" id="inboxCard" style="display:none;border-color:rgba(96,165,250,0.45);background:rgba(59,130,246,0.12)">
              <h2>📩 收到发给我的文件</h2>
              <div class="list" id="inboxList"></div>
            </div>

            <div class="card">
              <h2>🔍 局域网在线用户 <button class="btn sec" style="flex:0;padding:5px 11px;font-size:11.5px" onclick="pollPeers()">刷新</button></h2>
              <div class="nick-row" style="margin-bottom:10px">
                <input id="peerSearchInput" type="text" placeholder="搜索昵称 / 客户端 / 网页端 / IP…" />
              </div>
              <div class="row" style="margin-top:0;margin-bottom:10px">
                <button class="btn" id="filterAllBtn" style="padding:7px 10px;font-size:12px" onclick="setPeerFilter('all')">全部</button>
                <button class="btn sec" id="filterClientBtn" style="padding:7px 10px;font-size:12px" onclick="setPeerFilter('client')">客户端</button>
                <button class="btn sec" id="filterWebBtn" style="padding:7px 10px;font-size:12px" onclick="setPeerFilter('web')">网页端</button>
              </div>
              <div class="list" id="peerList"><div style="font-size:12px;color:rgba(235,240,255,0.55)">正在搜索同一局域网在线用户…</div></div>
              <input id="peerFileInput" type="file" multiple />
              <div class="bar" id="progBar"><div id="progFill"></div></div>
              <div class="status"><span id="upStatus"></span><button class="btn danger" id="cancelUpBtn" style="display:none">取消</button></div>
            </div>

            <div class="card">
              <h2>💬 发送文字 / 链接到「\(safeDevice)」剪贴板</h2>
              <textarea id="txtInput" placeholder="输入或粘贴文字、网址，发送后对方直接粘贴…"></textarea>
              <div class="row">
                <button class="btn" id="sendTxtBtn">发送到对方剪贴板</button>
              </div>
              <div class="status"><span id="txtStatus"></span></div>
            </div>

            <div class="card">
              <h2>📥 公开共享下载列表 <button class="btn sec" style="flex:0;padding:5px 11px;font-size:11.5px" onclick="loadState()">刷新</button></h2>
              <div class="list" id="sharedList"><div style="font-size:12px;color:rgba(235,240,255,0.55)">正在同步共享列表…</div></div>
            </div>

            <div class="card" id="clipCard" style="display:none">
              <h2>📋 「\(safeDevice)」当前剪贴板 <button class="btn sec" style="flex:0;padding:5px 11px;font-size:11.5px" onclick="copyMacClip()">复制</button></h2>
              <div class="clip" id="macClip"></div>
            </div>
          </div>

          <script>
            const MAX_BYTES = 2 * 1024 * 1024 * 1024;
            const ua = navigator.userAgent || '';
            const platformLabel = /Windows/i.test(ua) ? 'Windows' : (/iPhone|iPad/i.test(ua) ? 'iOS' : (/Android/i.test(ua) ? 'Android' : '网页'));
            const peerId = localStorage.getItem('vb_web_peer_id') || ('web_' + Math.random().toString(36).slice(2, 10));
            localStorage.setItem('vb_web_peer_id', peerId);

            const nickInput = document.getElementById('nickInput');
            let myNick = localStorage.getItem('vb_web_nick') || (platformLabel + ' 电脑');
            nickInput.value = myNick;

            async function sendPresence(offline = false) {
              try {
                await fetch('/api/web-presence', {
                  method: 'POST',
                  headers: { 'Content-Type': 'application/json' },
                  body: JSON.stringify({ id: peerId, name: myNick, platform: platformLabel, offline })
                });
              } catch (_) {}
            }

            document.getElementById('saveNickBtn').addEventListener('click', () => {
              const v = nickInput.value.trim();
              if (!v) return;
              myNick = v;
              localStorage.setItem('vb_web_nick', myNick);
              sendPresence(false);
              document.getElementById('onlineBadge').textContent = '● 网页端 · ' + myNick;
            });

            sendPresence(false);
            setInterval(() => sendPresence(false), 2500);
            window.addEventListener('beforeunload', () => {
              if (navigator.sendBeacon) {
                navigator.sendBeacon('/api/web-presence', JSON.stringify({ id: peerId, name: myNick, platform: platformLabel, offline: true }));
              }
            });

            // 在线用户搜索、客户端/网页端筛选、点击或拖拽向任意用户发送文件
            let allPeers = [];
            let peerFilter = 'all';
            let activeTargetPeer = null;
            const peerSearchInput = document.getElementById('peerSearchInput');
            const peerFileInput = document.getElementById('peerFileInput');
            const progBar = document.getElementById('progBar');
            const progFill = document.getElementById('progFill');
            const upStatus = document.getElementById('upStatus');
            const cancelBtn = document.getElementById('cancelUpBtn');
            let currentXHR = null;
            let uploadCancelled = false;

            function setPeerFilter(mode) {
              peerFilter = mode;
              document.getElementById('filterAllBtn').className = mode === 'all' ? 'btn' : 'btn sec';
              document.getElementById('filterClientBtn').className = mode === 'client' ? 'btn' : 'btn sec';
              document.getElementById('filterWebBtn').className = mode === 'web' ? 'btn' : 'btn sec';
              renderPeers();
            }

            peerSearchInput.addEventListener('input', renderPeers);

            async function pollPeers() {
              try {
                const r = await fetch('/api/peers?selfId=' + encodeURIComponent(peerId));
                const d = await r.json();
                allPeers = d.peers || [];
                renderPeers();
              } catch (_) {}
            }

            function renderPeers() {
              const list = document.getElementById('peerList');
              const q = (peerSearchInput.value || '').trim().toLowerCase();
              const filtered = allPeers.filter(p => {
                if (peerFilter === 'client' && p.isWebPeer) return false;
                if (peerFilter === 'web' && !p.isWebPeer) return false;
                if (!q) return true;
                const hay = `${p.name} ${p.host} ${p.clientType} ${p.platform}`.toLowerCase();
                return hay.includes(q);
              });
              if (!filtered.length) {
                list.innerHTML = '<div style="font-size:12px;color:rgba(235,240,255,0.55);padding:8px 0;text-align:center">暂无匹配的在线用户（确认对方未开启隐藏设备）</div>';
                return;
              }
              list.innerHTML = filtered.map(p => {
                const badgeBg = p.isWebPeer ? 'rgba(56,189,248,0.22)' : 'rgba(52,211,153,0.22)';
                const badgeColor = p.isWebPeer ? '#7dd3fc' : '#6ee7b7';
                const badgeText = `${p.platform} · ${p.clientType}`;
                return `
                  <div class="item peer-card" data-pid="${escapeHtml(p.id)}" data-pname="${escapeHtml(p.name)}" style="transition:background .15s,border-color .15s">
                    <div class="meta">
                      <div class="name" style="display:flex;align-items:center;gap:6px">
                        <span style="display:inline-block;width:7px;height:7px;border-radius:99px;background:#34d399;flex-shrink:0"></span>
                        <span>${escapeHtml(p.name)}</span>
                        <span style="font-size:10px;padding:2px 7px;border-radius:999px;background:${badgeBg};color:${badgeColor};font-weight:600">${escapeHtml(badgeText)}</span>
                      </div>
                      <div class="sub">${escapeHtml(p.host)} · 点击发文件或直接拖拽文件到此卡片（≤ 2GB）</div>
                    </div>
                    <button class="btn" style="flex:0;padding:7px 13px;font-size:12px" onclick="pickFileForPeer('${escapeHtml(p.id)}','${escapeHtml(p.name)}')">发文件</button>
                  </div>`;
              }).join('');

              list.querySelectorAll('.peer-card').forEach(card => {
                const pid = card.getAttribute('data-pid');
                const pname = card.getAttribute('data-pname');
                ['dragenter', 'dragover'].forEach(ev => card.addEventListener(ev, (e) => {
                  e.preventDefault(); e.stopPropagation();
                  card.style.background = 'rgba(59,130,246,0.25)';
                  card.style.borderColor = '#60a5fa';
                }));
                ['dragleave', 'drop'].forEach(ev => card.addEventListener(ev, (e) => {
                  e.preventDefault(); e.stopPropagation();
                  card.style.background = 'rgba(0,0,0,0.24)';
                  card.style.borderColor = 'rgba(255,255,255,0.08)';
                }));
                card.addEventListener('drop', (e) => {
                  const files = Array.from((e.dataTransfer && e.dataTransfer.files) || []);
                  if (files.length) uploadFilesToPeer(files, { id: pid, name: pname });
                });
              });
            }

            function pickFileForPeer(pid, pname) {
              activeTargetPeer = { id: pid, name: pname };
              peerFileInput.click();
            }

            peerFileInput.addEventListener('change', () => {
              const files = Array.from(peerFileInput.files || []);
              if (files.length && activeTargetPeer) {
                uploadFilesToPeer(files, activeTargetPeer);
              }
              peerFileInput.value = '';
            });

            cancelBtn.addEventListener('click', () => {
              uploadCancelled = true;
              if (currentXHR) currentXHR.abort();
              upStatus.textContent = '已取消发送';
              cancelBtn.style.display = 'none';
            });

            async function uploadFilesToPeer(files, target) {
              uploadCancelled = false;
              progBar.style.display = 'block';
              cancelBtn.style.display = 'inline-block';
              let ok = 0, over = 0, rejected = false, rejectMsg = '';
              for (let i = 0; i < files.length; i++) {
                if (uploadCancelled) break;
                const f = files[i];
                if (f.size > MAX_BYTES) { over++; continue; }

                // 阶段 1：先发送接收确认请求（触发客户端手动确认弹窗 & 选择保存目录）
                const tid = 'web_' + Math.random().toString(36).slice(2, 12);
                progFill.style.width = '0%';
                upStatus.textContent = `等待「${target.name}」手动确认接收 (${i + 1}/${files.length})：${f.name}`;
                try {
                  const offerRes = await fetch('/api/offer', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({
                      id: tid,
                      senderName: myNick,
                      fileName: f.name,
                      fileSize: f.size,
                      targetPeerId: target.id
                    })
                  });
                  if (offerRes.status === 403) {
                    const errObj = await offerRes.json().catch(() => ({}));
                    rejected = true;
                    rejectMsg = errObj.error || '对方拒绝接收文件';
                    break;
                  }
                  if (!offerRes.ok) {
                    const errObj = await offerRes.json().catch(() => ({}));
                    upStatus.textContent = `发送失败：${errObj.error || ('HTTP ' + offerRes.status)}`;
                    continue;
                  }
                } catch (_) {
                  upStatus.textContent = '请求对方确认超时或网络断开';
                  continue;
                }
                if (uploadCancelled) break;

                // 阶段 2：对方确认后携带 X-Transfer-Id 高速流式上传
                const t0 = performance.now();
                upStatus.textContent = `发送给「${target.name}」(${i + 1}/${files.length})：${f.name}`;
                const statusCode = await new Promise((resolve) => {
                  const xhr = new XMLHttpRequest();
                  currentXHR = xhr;
                  xhr.open('POST', '/api/upload');
                  xhr.setRequestHeader('X-File-Name', encodeURIComponent(f.name));
                  xhr.setRequestHeader('X-Sender-Name', encodeURIComponent(myNick));
                  xhr.setRequestHeader('X-Target-Peer-Id', target.id);
                  xhr.setRequestHeader('X-Transfer-Id', tid);
                  xhr.upload.onprogress = (e) => {
                    if (e.lengthComputable) {
                      const pct = Math.round(((i + e.loaded / e.total) / files.length) * 100);
                      const sec = Math.max(0.05, (performance.now() - t0) / 1000);
                      const mbps = (e.loaded / 1048576 / sec).toFixed(1);
                      progFill.style.width = pct + '%';
                      upStatus.textContent = `发送给「${target.name}」${pct}% · ${mbps} MB/s`;
                    }
                  };
                  xhr.onload = () => { currentXHR = null; resolve(xhr.status); };
                  xhr.onerror = () => { currentXHR = null; resolve(0); };
                  xhr.onabort = () => { currentXHR = null; resolve(-1); };
                  xhr.send(f);
                });
                if (statusCode >= 200 && statusCode < 300) {
                  ok++;
                } else if (statusCode === 403) {
                  rejected = true;
                  rejectMsg = '对方拒绝接收文件';
                  break;
                }
              }
              cancelBtn.style.display = 'none';
              if (!uploadCancelled) {
                if (rejected) {
                  progFill.style.width = '0%';
                  upStatus.textContent = `✕ 「${target.name}」拒绝接收：${rejectMsg}`;
                } else {
                  progFill.style.width = '100%';
                  upStatus.textContent = `✓ 已成功发送 ${ok}/${files.length} 个文件给「${target.name}」` + (over ? `（${over} 个超 2GB 已跳过）` : '');
                }
              }
            }

            // 网页端手动确认接收：优先直接同步呼出系统保存位置选择窗；若局域网 HTTP 环境受浏览器限制，则弹出确认保存位置与文件名弹窗，绝不静默直接下载
            let pendingSaveModal = null;
            function openWebSaveConfirmModal(fid, fname, fsizeText, senderName) {
              closeWebSaveConfirmModal();
              const overlay = document.createElement('div');
              overlay.id = 'vbSaveModal';
              overlay.style.cssText = 'position:fixed;inset:0;z-index:9999;background:rgba(4,6,12,0.72);backdrop-filter:blur(10px);display:flex;align-items:center;justify-content:center;padding:18px';
              overlay.innerHTML = `
                <div style="width:100%;max-width:410px;background:rgba(22,25,34,0.96);border:1px solid rgba(255,255,255,0.16);border-radius:18px;padding:18px;box-shadow:0 24px 60px rgba(0,0,0,0.55);color:#f3f6ff">
                  <div style="font-size:15px;font-weight:700;margin-bottom:4px">选择保存位置并接收</div>
                  <div style="font-size:12px;color:rgba(235,240,255,0.68);margin-bottom:12px">来自「${escapeHtml(senderName || '局域网用户')}」· ${escapeHtml(fsizeText || '')}</div>
                  <label style="display:block;font-size:11px;color:rgba(235,240,255,0.65);margin-bottom:5px">保存文件名</label>
                  <input id="vbSaveNameInput" type="text" value="${escapeHtml(fname)}" style="width:100%;box-sizing:border-box;padding:9px 11px;border-radius:10px;border:1px solid rgba(255,255,255,0.16);background:rgba(8,10,16,0.75);color:#fff;font-size:13px;outline:none;margin-bottom:11px" />
                  <div style="font-size:11.5px;line-height:1.5;color:rgba(235,240,255,0.72);background:rgba(59,130,246,0.12);border:1px solid rgba(96,165,250,0.28);border-radius:11px;padding:9px 11px;margin-bottom:14px">
                    提示：局域网 HTTP 网页受浏览器安全策略限制无法由网页直接弹出系统目录窗。若需每次自由选择文件夹，请在浏览器开启 <b>「设置 → 下载内容 → 下载前询问每个文件的保存位置」</b>，开启后点击下方确认下载将自动弹出系统位置选择窗口。
                  </div>
                  <div style="display:flex;gap:8px;justify-content:flex-end">
                    <button class="btn sec" style="padding:8px 14px;font-size:12.5px" onclick="closeWebSaveConfirmModal()">取消</button>
                    <button class="btn" style="padding:8px 16px;font-size:12.5px" onclick="confirmWebSaveModal('${escapeHtml(fid)}')">确认下载保存</button>
                  </div>
                </div>`;
              document.body.appendChild(overlay);
              pendingSaveModal = overlay;
            }
            function closeWebSaveConfirmModal() {
              if (pendingSaveModal) { pendingSaveModal.remove(); pendingSaveModal = null; }
            }
            async function confirmWebSaveModal(fid) {
              const inp = document.getElementById('vbSaveNameInput');
              const finalName = (inp && inp.value.trim()) ? inp.value.trim() : 'download';
              closeWebSaveConfirmModal();
              try {
                await fetch('/api/web-offer-respond', {
                  method: 'POST',
                  headers: { 'Content-Type': 'application/json' },
                  body: JSON.stringify({ id: fid, peerId: peerId, accept: true })
                });
              } catch (_) {}
              triggerDirectDownload(fid, finalName);
              pollInbox();
            }
            function triggerDirectDownload(fid, fname) {
              const dlUrl = '/api/download/' + encodeURIComponent(fid);
              const a = document.createElement('a');
              a.href = dlUrl;
              a.download = fname;
              document.body.appendChild(a);
              a.click();
              a.remove();
            }

            async function respondWebInbox(fid, fname, accept, fsizeText, senderName) {
              if (!accept) {
                try {
                  await fetch('/api/web-offer-respond', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ id: fid, peerId: peerId, accept: false })
                  });
                } catch (_) {}
                pollInbox();
                return;
              }
              // 若浏览器支持原生保存位置选择窗（HTTPS / localhost），必须在点击手势内第一时间同步调用 showSaveFilePicker！
              if (typeof window.showSaveFilePicker === 'function') {
                try {
                  const handle = await window.showSaveFilePicker({ suggestedName: fname });
                  await fetch('/api/web-offer-respond', {
                    method: 'POST',
                    headers: { 'Content-Type': 'application/json' },
                    body: JSON.stringify({ id: fid, peerId: peerId, accept: true })
                  }).catch(() => {});
                  const resp = await fetch('/api/download/' + encodeURIComponent(fid));
                  if (!resp.ok) throw new Error('HTTP ' + resp.status);
                  const writable = await handle.createWritable();
                  if (resp.body && resp.body.pipeTo) {
                    await resp.body.pipeTo(writable);
                  } else {
                    const blob = await resp.blob();
                    await writable.write(blob);
                    await writable.close();
                  }
                  pollInbox();
                  return;
                } catch (e) {
                  if (e && e.name === 'AbortError') return; // 用户取消了保存位置选择窗，绝不自动保存！
                }
              }
              // 非 HTTPS 局域网环境：弹出清晰的「确认保存位置与文件名」弹窗，绝不静默直接保存
              openWebSaveConfirmModal(fid, fname, fsizeText || '', senderName || '');
            }

            async function downloadWithSavePicker(fid, fname) {
              if (typeof window.showSaveFilePicker === 'function') {
                try {
                  const handle = await window.showSaveFilePicker({ suggestedName: fname });
                  const resp = await fetch('/api/download/' + encodeURIComponent(fid));
                  if (!resp.ok) throw new Error('HTTP ' + resp.status);
                  const writable = await handle.createWritable();
                  if (resp.body && resp.body.pipeTo) {
                    await resp.body.pipeTo(writable);
                  } else {
                    const blob = await resp.blob();
                    await writable.write(blob);
                    await writable.close();
                  }
                  return;
                } catch (e) {
                  if (e && e.name === 'AbortError') return;
                }
              }
              openWebSaveConfirmModal(fid, fname, '', '');
            }

            // 轮询收到的文件（支持待确认接收卡片：拒绝 / 选择保存位置并接收）
            async function pollInbox() {
              try {
                const r = await fetch('/api/web-inbox?peerId=' + encodeURIComponent(peerId));
                const d = await r.json();
                const card = document.getElementById('inboxCard');
                const list = document.getElementById('inboxList');
                if (d.inbox && d.inbox.length) {
                  card.style.display = 'block';
                  list.innerHTML = d.inbox.map(f => {
                    const isPending = f.status !== 'accepted';
                    const appTag = f.isAppBundle ? '<span style="font-size:10px;padding:1.5px 6px;border-radius:999px;background:rgba(168,85,247,0.28);color:#d8b4fe;margin-left:5px">应用软件</span>' : '';
                    const sender = escapeHtml(f.senderName || '局域网用户');
                    const safeName = escapeHtml(f.name);
                    const safeJsName = JSON.stringify(f.name).replace(/"/g, '&quot;');
                    const safeJsSize = JSON.stringify(f.sizeText || '').replace(/"/g, '&quot;');
                    const safeJsSender = JSON.stringify(f.senderName || '局域网用户').replace(/"/g, '&quot;');
                    if (isPending) {
                      return `<div class="item" style="flex-direction:column;align-items:stretch;gap:9px;border-color:rgba(96,165,250,0.42);background:rgba(37,99,235,0.16)">
                        <div class="meta">
                          <div class="name">🔔 ${sender} 请求发送：${safeName}${appTag}</div>
                          <div class="sub">${escapeHtml(f.sizeText)} · 请手动确认是否接收（支持选择保存文件夹）</div>
                        </div>
                        <div style="display:flex;gap:8px">
                          <button class="btn sec" style="padding:7px 12px;font-size:12px" onclick="respondWebInbox('${escapeHtml(f.id)}', ${safeJsName}, false, ${safeJsSize}, ${safeJsSender})">拒绝</button>
                          <button class="btn" style="padding:7px 12px;font-size:12px" onclick="respondWebInbox('${escapeHtml(f.id)}', ${safeJsName}, true, ${safeJsSize}, ${safeJsSender})">选择保存位置并接收</button>
                        </div>
                      </div>`;
                    }
                    return `<div class="item"><div class="meta"><div class="name">✓ ${safeName}${appTag}</div><div class="sub">来自 ${sender} · ${escapeHtml(f.sizeText)} · 已同意接收</div></div><button class="dl" style="cursor:pointer" onclick="downloadWithSavePicker('${escapeHtml(f.id)}', ${safeJsName})">另存为</button></div>`;
                  }).join('');
                } else {
                  card.style.display = 'none';
                }
              } catch (_) {}
            }
            pollPeers();
            pollInbox();
            setInterval(pollPeers, 2500);
            setInterval(pollInbox, 1500);

            let currentMacClip = '';
            document.getElementById('sendTxtBtn').addEventListener('click', async () => {
              const el = document.getElementById('txtInput');
              const st = document.getElementById('txtStatus');
              const val = el.value.trim();
              if (!val) { st.textContent = '请先输入内容'; return; }
              try {
                const r = await fetch('/api/text', {
                  method: 'POST',
                  headers: { 'Content-Type': 'text/plain; charset=utf-8', 'X-Sender-Name': encodeURIComponent(myNick) },
                  body: val
                });
                if (r.ok) { st.textContent = '✓ 已发送到对方剪贴板'; el.value = ''; }
                else { st.textContent = '发送失败'; }
              } catch (_) { st.textContent = '网络连接失败'; }
            });

            async function loadState() {
              try {
                const r = await fetch('/api/state');
                const d = await r.json();
                const list = document.getElementById('sharedList');
                if (!d.sharedFiles || !d.sharedFiles.length) {
                  list.innerHTML = '<div style="font-size:12px;color:rgba(235,240,255,0.55)">暂无公开共享文件；对方可直接点击你的昵称私发文件</div>';
                } else {
                  list.innerHTML = d.sharedFiles.map(f =>
                    `<div class="item"><div class="meta"><div class="name">${escapeHtml(f.name)}</div><div class="sub">${escapeHtml(f.sizeText)}</div></div><a class="dl" href="/api/download/${encodeURIComponent(f.id)}" download="${escapeHtml(f.name)}">下载</a></div>`
                  ).join('');
                }
                const clipCard = document.getElementById('clipCard');
                if (d.clipboard && d.clipboard.trim()) {
                  currentMacClip = d.clipboard;
                  clipCard.style.display = 'block';
                  document.getElementById('macClip').textContent = d.clipboard;
                } else {
                  clipCard.style.display = 'none';
                }
              } catch (_) {}
            }

            function copyMacClip() {
              if (!currentMacClip) return;
              if (navigator.clipboard) navigator.clipboard.writeText(currentMacClip).then(() => alert('已复制到剪贴板'));
            }

            function escapeHtml(s) {
              return String(s).replace(/[&<>"']/g, c => ({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
            }

            loadState();
          </script>
        </body>
        </html>
        """
    }
}

// MARK: - AirDrop 风格局域网来件确认浮窗（支持一键接受 / 拒绝 / 接收时自选保存文件夹）
struct IncomingTransferOfferView: View {
    @Environment(\.colorScheme) private var colorScheme
    @ObservedObject var manager: LANShareManager
    let offer: IncomingTransferOffer

    private var isDark: Bool { colorScheme == .dark }
    private var ctaFg: Color { isDark ? Color(red: 0.06, green: 0.07, blue: 0.10) : .white }
    private var ctaFill: LinearGradient {
        isDark
            ? LinearGradient(colors: [Color.white, Color(white: 0.91)], startPoint: .top, endPoint: .bottom)
            : LinearGradient(colors: [Color(red: 0.15, green: 0.16, blue: 0.21), Color(red: 0.075, green: 0.085, blue: 0.115)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let accent = offer.isAppBundle ? Color(red: 0.64, green: 0.48, blue: 1.0) : Color(red: 0.22, green: 0.84, blue: 0.58)
        ZStack {
            VisualEffectBackdrop(isDark: isDark)
            (isDark
             ? LinearGradient(colors: [Color(red: 0.115, green: 0.125, blue: 0.158).opacity(0.92), Color(red: 0.078, green: 0.086, blue: 0.112).opacity(0.92)], startPoint: .top, endPoint: .bottom)
             : LinearGradient(colors: [Color.white.opacity(0.96), Color(red: 0.980, green: 0.984, blue: 0.995).opacity(0.96)], startPoint: .top, endPoint: .bottom))
            RadialGradient(
                colors: [accent.opacity(isDark ? 0.18 : 0.10), Color.clear],
                center: UnitPoint(x: 0.18, y: 0.0),
                startRadius: 6,
                endRadius: 200
            )
            .allowsHitTesting(false)

            VStack(alignment: .leading, spacing: 9.5) {
                HStack(spacing: 9.5) {
                    ZStack {
                        Circle()
                            .fill(accent.opacity(isDark ? 0.18 : 0.12))
                            .overlay(Circle().stroke(accent.opacity(0.42), lineWidth: 0.6))
                        Image(systemName: offer.isAppBundle ? "app.badge.fill" : "arrow.down.doc.fill")
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundColor(accent)
                    }
                    .frame(width: 32, height: 32)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5.5) {
                            Text(offer.isAppBundle ? "应用软件接收请求" : "局域网文件接收请求")
                                .font(.system(size: 13, weight: .bold))
                                .foregroundColor(.primary)
                            if offer.isAppBundle {
                                Text("应用包")
                                    .font(.system(size: 9, weight: .semibold))
                                    .padding(.horizontal, 5.5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(accent.opacity(0.20)))
                                    .foregroundColor(accent)
                            }
                        }
                        Text("来自「\(offer.senderName)」")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                }

                HStack(spacing: 6) {
                    Text(offer.fileName)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(ByteCountFormatter.string(fromByteCount: offer.fileSize, countStyle: .file))
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10.5)
                .padding(.vertical, 6.5)
                .background(
                    RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                        .fill(isDark ? Color(red: 0.056, green: 0.062, blue: 0.082).opacity(0.90) : Color(red: 0.952, green: 0.958, blue: 0.974))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10.5, style: .continuous)
                        .stroke(isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.05), lineWidth: 0.55)
                )

                // 保存位置选择条（支持每次接收自选文件夹，应用包额外提供一键「应用程序」）
                HStack(spacing: 6) {
                    Image(systemName: "folder.fill")
                        .font(.system(size: 10))
                        .foregroundColor(accent)
                    Text("保存到：\(manager.offerSaveDirectory.lastPathComponent)")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    if offer.isAppBundle {
                        Button("应用程序") {
                            manager.setOfferSaveDirectoryToApplications()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(accent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(accent.opacity(0.16)))
                    }
                    Button("选择位置…") {
                        manager.pickSaveDirectoryForPendingOffer()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.primary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06)))
                }

                HStack(spacing: 8.5) {
                    Button {
                        manager.respondToPendingOffer(accept: false)
                    } label: {
                        Text("拒绝")
                            .font(.system(size: 11.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7.5)
                            .foregroundColor(.primary)
                            .background(Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.065)))
                            .overlay(Capsule().stroke(isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.06), lineWidth: 0.55))
                    }
                    .buttonStyle(.plain)

                    Button {
                        manager.respondToPendingOffer(accept: true)
                    } label: {
                        Text(offer.isAppBundle ? "接收应用" : "接收文件")
                            .font(.system(size: 11.5, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7.5)
                            .foregroundColor(ctaFg)
                            .background(Capsule().fill(ctaFill))
                            .shadow(color: .black.opacity(isDark ? 0.28 : 0.16), radius: 7, y: 2.5)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(15)
        }
        .frame(width: 372, height: 196)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: isDark ? [Color.white.opacity(0.22), Color.white.opacity(0.06)] : [Color.white, Color.black.opacity(0.08)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.8
                )
                .allowsHitTesting(false)
        )
    }
}
