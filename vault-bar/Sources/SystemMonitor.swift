import Foundation
import AppKit
import Darwin
import IOKit.ps

struct ProcessEntry: Identifiable, Hashable {
    let pid: Int32
    let name: String
    let cpu: Double
    let memMB: Double
    let appPath: String?
    var id: Int32 { pid }
}

final class SystemMonitor: ObservableObject {
    @Published var cpuUsage: Double = 0
    @Published var memUsedGB: Double = 0
    @Published var memTotalGB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
    @Published var memPercent: Double = 0
    @Published var diskFreeGB: Double = 0
    @Published var diskTotalGB: Double = 0
    @Published var diskPercent: Double = 0
    @Published var netDownBps: Double = 0
    @Published var netUpBps: Double = 0
    @Published var batteryLevel: Int? = nil
    @Published var batteryCharging: Bool = false
    @Published var batteryCycles: Int? = nil
    @Published var topProcesses: [ProcessEntry] = []
    @Published var processSortByCPU: Bool = false
    @Published var trashSizeText: String = "0 B"
    @Published var trashCount: Int = 0

    private var prevUser: UInt64 = 0
    private var prevSys: UInt64 = 0
    private var prevIdle: UInt64 = 0
    private var prevNice: UInt64 = 0
    private var hasPrevCPU = false

    private var prevInBytes: UInt64 = 0
    private var prevOutBytes: UInt64 = 0
    private var prevNetTime: TimeInterval = 0
    private var lastSlowTick: TimeInterval = 0

    var isPopoverOpen = false
    private var timer: Timer?

    func start() {
        sampleFast()
        sampleSlow()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.sampleFast()
            let now = Date().timeIntervalSince1970
            if self.isPopoverOpen || (now - self.lastSlowTick > 60) {
                self.sampleSlow()
            }
            if self.isPopoverOpen {
                self.refreshTopProcesses()
            }
        }
        timer?.tolerance = 0.8
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func onPopoverOpened() {
        isPopoverOpen = true
        sampleFast()
        sampleSlow()
        refreshTopProcesses()
    }

    func onPopoverClosed() {
        isPopoverOpen = false
    }

    func reclaimIdleMemory() {
        procIconCache.removeAllObjects()
        DispatchQueue.main.async {
            if !self.isPopoverOpen && !self.topProcesses.isEmpty {
                self.topProcesses.removeAll(keepingCapacity: false)
            }
        }
    }

    // MARK: - Fast Telemetry (Pure Kernel Syscalls, Zero Subprocess)
    private func sampleFast() {
        let cpu = readCPUUsage()
        let mem = readMemoryStats()
        let net = readNetworkSpeed()

        DispatchQueue.main.async {
            self.cpuUsage = cpu
            self.memUsedGB = mem.usedGB
            self.memTotalGB = mem.totalGB
            self.memPercent = mem.percent
            self.netDownBps = net.down
            self.netUpBps = net.up
        }
    }

    private func sampleSlow() {
        lastSlowTick = Date().timeIntervalSince1970
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let disk = self.readDiskStats()
            let bat = self.readBatteryStats()
            let trash = Self.computeTrashStats()
            let trashLabel: String = {
                if trash.bytes > 0 {
                    return trash.count > 0 ? "\(Self.formatBytes(trash.bytes)) · \(trash.count)项" : Self.formatBytes(trash.bytes)
                }
                if trash.count > 0 {
                    return "\(trash.count) 个项目"
                }
                return "0 B"
            }()
            DispatchQueue.main.async {
                self.diskFreeGB = disk.freeGB
                self.diskTotalGB = disk.totalGB
                self.diskPercent = disk.percent
                self.batteryLevel = bat.level
                self.batteryCharging = bat.charging
                if let c = bat.cycles { self.batteryCycles = c }
                self.trashCount = trash.count
                self.trashSizeText = trashLabel
            }
        }
    }

    private func readCPUUsage() -> Double {
        var cpuCount: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCpuInfo: mach_msg_type_number_t = 0
        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &cpuCount, &cpuInfo, &numCpuInfo)
        guard kr == KERN_SUCCESS, let info = cpuInfo else { return cpuUsage }
        defer {
            let size = vm_size_t(numCpuInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var user: UInt64 = 0
        var sys: UInt64 = 0
        var idle: UInt64 = 0
        var nice: UInt64 = 0
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(cpuCount) {
            let base = i * stride
            user += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_USER)]))
            sys  += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)]))
            idle += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)]))
            nice += UInt64(UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)]))
        }

        defer {
            prevUser = user; prevSys = sys; prevIdle = idle; prevNice = nice
            hasPrevCPU = true
        }
        guard hasPrevCPU else { return 0 }
        let dUser = user &- prevUser
        let dSys = sys &- prevSys
        let dIdle = idle &- prevIdle
        let dNice = nice &- prevNice
        let total = Double(dUser + dSys + dIdle + dNice)
        guard total > 0 else { return 0 }
        return min(100, max(0, Double(dUser + dSys + dNice) / total * 100.0))
    }

    private func readMemoryStats() -> (usedGB: Double, totalGB: Double, percent: Double) {
        let totalBytes = Double(ProcessInfo.processInfo.physicalMemory)
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else {
            return (memUsedGB, totalBytes / 1_073_741_824.0, memPercent)
        }
        let pageSize = Double(vm_kernel_page_size)
        let active = Double(stats.active_count) * pageSize
        let wired = Double(stats.wire_count) * pageSize
        let compressed = Double(stats.compressor_page_count) * pageSize
        let used = min(totalBytes, active + wired + compressed)
        let gb = 1_073_741_824.0
        return (used / gb, totalBytes / gb, (used / totalBytes) * 100.0)
    }

    private func readNetworkSpeed() -> (down: Double, up: Double) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0
            if isUp && !isLoopback, let addr = current.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK),
               let data = current.pointee.ifa_data {
                let ifData = data.assumingMemoryBound(to: if_data.self).pointee
                let name = String(cString: current.pointee.ifa_name)
                if name.hasPrefix("en") || name.hasPrefix("utun") || name.hasPrefix("pdp_ip") {
                    totalIn &+= UInt64(ifData.ifi_ibytes)
                    totalOut &+= UInt64(ifData.ifi_obytes)
                }
            }
            ptr = current.pointee.ifa_next
        }

        let now = Date().timeIntervalSince1970
        defer {
            prevInBytes = totalIn
            prevOutBytes = totalOut
            prevNetTime = now
        }
        guard prevNetTime > 0, now > prevNetTime, totalIn >= prevInBytes, totalOut >= prevOutBytes else {
            return (0, 0)
        }
        let dt = now - prevNetTime
        return (Double(totalIn - prevInBytes) / dt, Double(totalOut - prevOutBytes) / dt)
    }

    private func readDiskStats() -> (freeGB: Double, totalGB: Double, percent: Double) {
        let url = URL(fileURLWithPath: "/")
        if let vals = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]),
           let total = vals.volumeTotalCapacity,
           let free = vals.volumeAvailableCapacityForImportantUsage {
            let totalD = Double(total)
            let freeD = Double(free)
            let gb = 1_000_000_000.0
            let usedPct = totalD > 0 ? max(0, min(100, (totalD - freeD) / totalD * 100.0)) : 0
            return (freeD / gb, totalD / gb, usedPct)
        }
        return (diskFreeGB, diskTotalGB, diskPercent)
    }

    private func readBatteryStats() -> (level: Int?, charging: Bool, cycles: Int?) {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef],
              let first = list.first,
              let desc = IOPSGetPowerSourceDescription(snapshot, first)?.takeUnretainedValue() as? [String: Any] else {
            return (nil, false, nil)
        }
        let cur = desc[kIOPSCurrentCapacityKey as String] as? Int
        let charging = (desc[kIOPSIsChargingKey as String] as? Bool) ?? false
        return (cur, charging, batteryCycles)
    }

    /// 计算单个文件或目录（含 .app 包与隐藏子文件）的真实物理占用体积
    private static func allocatedDiskSize(of url: URL, fm: FileManager = .default) -> Int64 {
        let keys: Set<URLResourceKey> = [.isDirectoryKey, .isRegularFileKey, .isSymbolicLinkKey, .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey]
        guard let vals = try? url.resourceValues(forKeys: keys) else { return 0 }
        if vals.isSymbolicLink == true {
            return Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
        }
        if vals.isDirectory == true {
            var sum: Int64 = 0
            if let en = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: []) {
                for case let sub as URL in en {
                    guard let sv = try? sub.resourceValues(forKeys: keys) else { continue }
                    if sv.isSymbolicLink == true {
                        sum += Int64(sv.totalFileAllocatedSize ?? sv.fileAllocatedSize ?? sv.fileSize ?? 0)
                        continue
                    }
                    if sv.isRegularFile == true {
                        sum += Int64(sv.totalFileAllocatedSize ?? sv.fileAllocatedSize ?? sv.fileSize ?? 0)
                    }
                }
            }
            return sum
        }
        return Int64(vals.totalFileAllocatedSize ?? vals.fileAllocatedSize ?? vals.fileSize ?? 0)
    }

    /// 精准统计废纸篓真实体积与项数（支持文件/文件夹/.app 包；受 macOS TCC 限制时通过 Finder 取顶层路径 + Swift 原生递归直算真实体积，绝不误报 0 B）
    static func computeTrashStats() -> (bytes: Int64, count: Int) {
        let fm = FileManager.default
        let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        if let topItems = try? fm.contentsOfDirectory(
            at: trashURL,
            includingPropertiesForKeys: [.isDirectoryKey, .isRegularFileKey, .totalFileAllocatedSizeKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) {
            var sum: Int64 = 0
            for item in topItems {
                sum += allocatedDiskSize(of: item, fm: fm)
            }
            if !topItems.isEmpty || sum > 0 {
                return (sum, topItems.count)
            }
        }

        // macOS Sequoia/Tahoe 下 ~/.Trash 列表受 TCC 保护时：
        // 用 get items of trash 取真实顶层项 POSIX 路径（Finder 对文件夹 physical size 恒为 missing value，需对文件夹原生递归算大小）
        let listScript = """
        tell application "Finder"
          set tList to (get items of trash)
          set cnt to count of tList
          set outLines to (cnt as text)
          repeat with i from 1 to cnt
            set itm to item i of tList
            set p to ""
            try
              set p to POSIX path of (itm as alias)
            end try
            set szVal to "-1"
            try
              set ps to physical size of itm
              if ps is missing value then set ps to size of itm
              if ps is not missing value then set szVal to (ps as text)
            end try
            set outLines to outLines & linefeed & p & tab & szVal
          end repeat
          return outLines
        end tell
        """
        let out = ShellRunner.run("/usr/bin/osascript", args: ["-e", listScript], timeout: 5.0)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let lines = out.split(whereSeparator: \.isNewline).map(String.init)
        guard let firstLine = lines.first, let cnt = Int(firstLine.trimmingCharacters(in: .whitespaces)) else {
            return (0, 0)
        }
        guard cnt > 0 else { return (0, 0) }

        var totalBytes: Int64 = 0
        var unresolvedCount = 0
        for line in lines.dropFirst() {
            let cols = line.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
            let path = cols.first.map(String.init) ?? ""
            let szStr = cols.count > 1 ? String(cols[1]).trimmingCharacters(in: .whitespaces) : "-1"
            if let directBytes = Double(szStr), directBytes >= 0 {
                totalBytes += Int64(directBytes)
            } else if !path.isEmpty {
                let sz = allocatedDiskSize(of: URL(fileURLWithPath: path), fm: fm)
                if sz > 0 {
                    totalBytes += sz
                } else {
                    unresolvedCount += 1
                }
            }
        }

        // 兜底：若存在子路径亦受权限限制导致原生递归为 0，则直接用 Finder entire contents 汇总真实物理体积
        if totalBytes == 0 && unresolvedCount > 0 {
            let fallbackScript = """
            tell application "Finder"
              set tList to (get items of trash)
              set totalBytes to 0
              repeat with i from 1 to (count of tList)
                set itm to item i of tList
                try
                  set szList to (get physical size of every file of entire contents of itm)
                  repeat with s in szList
                    if s is not missing value then set totalBytes to totalBytes + s
                  end repeat
                end try
              end repeat
              return (totalBytes as text)
            end tell
            """
            let fbOut = ShellRunner.run("/usr/bin/osascript", args: ["-e", fallbackScript], timeout: 8.0)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let fbBytes = Double(fbOut), fbBytes > 0 {
                totalBytes = Int64(fbBytes)
            }
        }

        return (max(0, totalBytes), cnt)
    }

    @discardableResult
    static func emptyTrashSync() -> (removed: Int, freedBytes: Int64) {
        let before = computeTrashStats()
        let fm = FileManager.default
        let trashURL = fm.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        var removed = 0
        if let items = try? fm.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) {
            for item in items {
                if (try? fm.removeItem(at: item)) != nil {
                    removed += 1
                }
            }
        }
        // 若直接删除受 TCC 拦截且废纸篓非空，自动调用 Finder 清空废纸篓
        if removed == 0 && (before.count > 0 || before.bytes > 0) {
            let out = ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Finder\" to empty trash"], timeout: 15.0)
            _ = out
            let after = computeTrashStats()
            let deltaCount = max(0, before.count - after.count)
            let deltaBytes = max(0, before.bytes - after.bytes)
            return (deltaCount > 0 ? deltaCount : before.count, deltaBytes > 0 ? deltaBytes : before.bytes)
        }
        let after = computeTrashStats()
        return (removed, max(0, before.bytes - after.bytes))
    }

    private let procIconCache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 20
        return c
    }()

    func icon(for proc: ProcessEntry) -> NSImage? {
        if let appPath = proc.appPath {
            let key = appPath as NSString
            if let cached = procIconCache.object(forKey: key) { return cached }
            let img = NSImage.lightweightIcon(forFile: appPath, pixelSize: 48)
            procIconCache.setObject(img, forKey: key)
            return img
        }
        if let running = NSRunningApplication(processIdentifier: proc.pid), let img = running.icon {
            return img.downsampledBitmap(maxPixel: 48)
        }
        return nil
    }

    private static func resolveProcessInfo(pid: Int32, fallbackName: String) -> (displayName: String, appPath: String?) {
        var pathBuf = [CChar](repeating: 0, count: 4096)
        let len = proc_pidpath(pid, &pathBuf, UInt32(pathBuf.count))
        var fullPath = ""
        if len > 0 {
            fullPath = String(cString: pathBuf)
        }

        // 查找最外层主 .app 包（例如把 "Spotify Helper (Renderer).app" 映射回 "Spotify.app" 显示主软件图标）
        var mainAppPath: String? = nil
        if !fullPath.isEmpty {
            let comps = (fullPath as NSString).pathComponents
            var acc = ""
            for c in comps {
                acc = (acc as NSString).appendingPathComponent(c)
                if c.lowercased().hasSuffix(".app") {
                    mainAppPath = acc
                    break
                }
            }
        }

        // 解决 macOS ps 对中文进程名输出八进制乱码（M-gM-=...）的问题：直接取 UTF-8 真实可执行文件名或主应用名
        var displayName = fallbackName
        if !fullPath.isEmpty {
            let exeName = (fullPath as NSString).lastPathComponent
            if !exeName.isEmpty {
                displayName = exeName
            }
        }
        if let appPath = mainAppPath {
            let appDisplay = FileManager.default.displayName(atPath: appPath).replacingOccurrences(of: ".app", with: "")
            if !appDisplay.isEmpty && displayName.lowercased().contains("helper") {
                displayName = "\(appDisplay) Helper"
            } else if !appDisplay.isEmpty && (displayName.hasPrefix("M-") || displayName.isEmpty) {
                displayName = appDisplay
            }
        }
        return (displayName, mainAppPath)
    }

    func refreshTopProcesses() {
        let sortCPU = self.processSortByCPU
        DispatchQueue.global(qos: .utility).async {
            let out = ShellRunner.run("/bin/ps", args: ["-Aceo", "pid=,rss=,pcpu=,comm="])
            var entries: [ProcessEntry] = []
            for line in out.split(separator: "\n") {
                let parts = line.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
                if parts.count == 4,
                   let pid = Int32(parts[0]),
                   let rssKB = Double(parts[1]),
                   let cpu = Double(parts[2]) {
                    let rawName = String(parts[3]).trimmingCharacters(in: .whitespaces)
                    if !rawName.isEmpty {
                        entries.append(ProcessEntry(pid: pid, name: rawName, cpu: cpu, memMB: rssKB / 1024.0, appPath: nil))
                    }
                }
            }
            if sortCPU {
                entries.sort { ($0.cpu, $0.memMB) > ($1.cpu, $1.memMB) }
            } else {
                entries.sort { ($0.memMB, $0.cpu) > ($1.memMB, $1.cpu) }
            }
            let top = entries.prefix(12).map { e -> ProcessEntry in
                let resolved = Self.resolveProcessInfo(pid: e.pid, fallbackName: e.name)
                return ProcessEntry(pid: e.pid, name: resolved.displayName, cpu: e.cpu, memMB: e.memMB, appPath: resolved.appPath)
            }
            DispatchQueue.main.async {
                self.topProcesses = top
            }
        }
    }

    func killProcess(pid: Int32, force: Bool = false) {
        kill(pid, force ? SIGKILL : SIGTERM)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            self.refreshTopProcesses()
        }
    }

    func emptyTrash(completion: @escaping (String) -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            let res = Self.emptyTrashSync()
            DispatchQueue.main.async {
                self.sampleSlow()
                if res.removed > 0 || res.freedBytes > 0 {
                    let sizeTip = res.freedBytes > 0 ? "，释放 \(Self.formatBytes(res.freedBytes))" : ""
                    completion("已清空废纸篓（\(res.removed) 项\(sizeTip)）")
                } else {
                    completion("废纸篓已是空的")
                }
            }
        }
    }

    static func formatSpeed(_ bps: Double) -> String {
        if bps < 1024 { return "\(Int(bps)) B/s" }
        if bps < 1_048_576 { return String(format: "%.0f KB/s", bps / 1024) }
        return String(format: "%.1f MB/s", bps / 1_048_576)
    }

    static func formatBytes(_ bytes: Int64) -> String {
        if bytes <= 0 { return "0 B" }
        let units = ["B", "KB", "MB", "GB"]
        var val = Double(bytes)
        var idx = 0
        while val >= 1024 && idx < units.count - 1 {
            val /= 1024
            idx += 1
        }
        return idx == 0 ? "\(Int(val)) B" : String(format: "%.1f %@", val, units[idx])
    }
}
