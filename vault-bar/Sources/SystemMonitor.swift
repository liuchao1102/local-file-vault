import Foundation
import Darwin
import IOKit.ps

struct ProcessEntry: Identifiable, Hashable {
    let pid: Int32
    let name: String
    let cpu: Double
    let memMB: Double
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
    @Published var trashSizeText: String = "0 B"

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
            if self.isPopoverOpen || (now - self.lastSlowTick > 30) {
                self.sampleSlow()
            }
            if self.isPopoverOpen {
                self.refreshTopProcesses()
            }
        }
        timer?.tolerance = 0.4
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
        let disk = readDiskStats()
        let bat = readBatteryStats()
        let trashSize = computeTrashSize()
        DispatchQueue.main.async {
            self.diskFreeGB = disk.freeGB
            self.diskTotalGB = disk.totalGB
            self.diskPercent = disk.percent
            self.batteryLevel = bat.level
            self.batteryCharging = bat.charging
            if let c = bat.cycles { self.batteryCycles = c }
            self.trashSizeText = Self.formatBytes(trashSize)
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

    private func computeTrashSize() -> Int64 {
        let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
        guard let items = try? FileManager.default.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: [.fileSizeKey], options: [.skipsSubdirectoryDescendants]) else {
            return 0
        }
        var sum: Int64 = 0
        for item in items.prefix(80) {
            if let sz = try? item.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                sum += Int64(sz)
            }
        }
        return sum
    }

    func refreshTopProcesses() {
        DispatchQueue.global(qos: .utility).async {
            let out = ShellRunner.run("/bin/ps", args: ["-Aceo", "pid=,rss=,pcpu=,comm="])
            var entries: [ProcessEntry] = []
            for line in out.split(separator: "\n") {
                let parts = line.split(maxSplits: 3, omittingEmptySubsequences: true, whereSeparator: { $0 == " " || $0 == "\t" })
                if parts.count == 4,
                   let pid = Int32(parts[0]),
                   let rssKB = Double(parts[1]),
                   let cpu = Double(parts[2]) {
                    let name = String(parts[3]).trimmingCharacters(in: .whitespaces)
                    if !name.isEmpty {
                        entries.append(ProcessEntry(pid: pid, name: name, cpu: cpu, memMB: rssKB / 1024.0))
                    }
                }
            }
            entries.sort { ($0.memMB + $0.cpu * 8) > ($1.memMB + $1.cpu * 8) }
            let top = Array(entries.prefix(10))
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
            let trashURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".Trash")
            var removed = 0
            if let items = try? FileManager.default.contentsOfDirectory(at: trashURL, includingPropertiesForKeys: nil) {
                for item in items {
                    if (try? FileManager.default.removeItem(at: item)) != nil {
                        removed += 1
                    }
                }
            }
            DispatchQueue.main.async {
                self.sampleSlow()
                completion(removed > 0 ? "已清空废纸篓（\(removed) 项）" : "废纸篓已是空的")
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
