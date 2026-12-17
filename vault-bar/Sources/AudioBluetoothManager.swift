import Foundation
import AppKit
import CoreAudio

struct AudioOutputDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    let uid: String
    let name: String
    let transportType: UInt32
    let isDefault: Bool

    var symbol: String {
        let lower = name.lowercased()
        if lower.contains("airpods max") { return "headphones" }
        if lower.contains("airpods") { return "airpodspro" }
        if lower.contains("headphone") || lower.contains("耳机") || lower.contains("beats") || lower.contains("sony") || lower.contains("bose") {
            return "headphones"
        }
        if lower.contains("hdmi") || lower.contains("display") || lower.contains("显示器") || lower.contains("dell") || lower.contains("lg") || lower.contains("studio display") {
            return "display"
        }
        if transportType == kAudioDeviceTransportTypeBluetooth || transportType == kAudioDeviceTransportTypeBluetoothLE {
            return "airpodspro"
        }
        return "speaker.wave.2.fill"
    }

    var shortName: String {
        if name.contains("MacBook") && (name.contains("扬声器") || name.contains("Speakers")) {
            return "本机扬声器"
        }
        if name.count > 12 {
            return String(name.prefix(11)) + "…"
        }
        return name
    }
}

struct BluetoothBatteryDevice: Identifiable, Hashable {
    let id: String
    let name: String
    let icon: String
    let summary: String      // e.g. "92%" or "左95% 右92% 盒80%"
    let primaryPercent: Int  // lowest/main battery percent for quick badge
}

/// 原生 CoreAudio 音频输出一键切换 + 蓝牙设备（AirPods / 键盘 / 鼠标 / 触控板 / 耳机）实时电量监控
final class AudioBluetoothManager: ObservableObject {
    @Published var outputDevices: [AudioOutputDevice] = []
    @Published var bluetoothDevices: [BluetoothBatteryDevice] = []
    @Published var currentOutputName: String = "本机扬声器"
    @Published var currentOutputSymbol: String = "speaker.wave.2.fill"

    private let workQueue = DispatchQueue(label: "com.vault.bar.audio.bt", qos: .utility)
    private var lastBTScanAt: Date = .distantPast

    var activeBluetoothBatteryBadge: String? {
        // 若当前输出设备是蓝牙耳机，优先展示其电量；否则展示第一个有电量的蓝牙设备
        let curLower = currentOutputName.lowercased()
        if let matched = bluetoothDevices.first(where: { curLower.contains($0.name.lowercased()) || $0.name.lowercased().contains(curLower) }) {
            return "\(matched.primaryPercent)%"
        }
        if let first = bluetoothDevices.first {
            return "\(first.primaryPercent)%"
        }
        return nil
    }

    init() {
        refreshAudioOutputs()
        refreshBluetoothBatteries(force: true)
    }

    func refreshAll(forceBT: Bool = false) {
        refreshAudioOutputs()
        refreshBluetoothBatteries(force: forceBT)
    }

    // MARK: - CoreAudio 输出设备枚举与零延迟一键切换
    func refreshAudioOutputs() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let defaultID = Self.getDefaultOutputDeviceID()
            let allIDs = Self.getAllAudioDeviceIDs()
            var list: [AudioOutputDevice] = []

            for devID in allIDs {
                guard Self.hasOutputStreams(deviceID: devID) else { continue }
                let name = Self.getDeviceName(deviceID: devID) ?? "音频设备"
                let uid = Self.getDeviceUID(deviceID: devID) ?? "\(devID)"
                let transport = Self.getTransportType(deviceID: devID)
                // 跳过虚拟聚合设备空白名
                if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                list.append(AudioOutputDevice(
                    id: devID,
                    uid: uid,
                    name: name,
                    transportType: transport,
                    isDefault: devID == defaultID
                ))
            }

            // 当前默认排最前，其次蓝牙/外接/本机
            list.sort { a, b in
                if a.isDefault != b.isDefault { return a.isDefault && !b.isDefault }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }

            let active = list.first(where: { $0.isDefault }) ?? list.first
            DispatchQueue.main.async {
                self.outputDevices = list
                if let a = active {
                    self.currentOutputName = a.name
                    self.currentOutputSymbol = a.symbol
                }
            }
        }
    }

    func selectOutputDevice(_ device: AudioOutputDevice, completion: ((Bool) -> Void)? = nil) {
        workQueue.async { [weak self] in
            var devID = device.id
            var addr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            let status = AudioObjectSetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &addr,
                0,
                nil,
                UInt32(MemoryLayout<AudioDeviceID>.size),
                &devID
            )
            // 同时同步系统提示音输出设备，体验更统一
            var sysAddr = AudioObjectPropertyAddress(
                mSelector: kAudioHardwarePropertyDefaultSystemOutputDevice,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectSetPropertyData(
                AudioObjectID(kAudioObjectSystemObject),
                &sysAddr,
                0,
                nil,
                UInt32(MemoryLayout<AudioDeviceID>.size),
                &devID
            )
            let ok = (status == noErr)
            self?.refreshAudioOutputs()
            DispatchQueue.main.async {
                completion?(ok)
            }
        }
    }

    // MARK: - 蓝牙设备电量读取（AirPods 左/右/充电盒 + 蓝牙键鼠/触控板/耳机）
    func refreshBluetoothBatteries(force: Bool = false) {
        let now = Date()
        if !force && now.timeIntervalSince(lastBTScanAt) < 18 { return }
        lastBTScanAt = now

        workQueue.async { [weak self] in
            guard let self = self else { return }
            var found: [String: BluetoothBatteryDevice] = [:]

            // 1. 通过 system_profiler SPBluetoothDataType -json 精准读取 AirPods（左/右/盒）及所有已连接蓝牙设备电量
            let jsonOut = ShellRunner.run("/usr/sbin/system_profiler", args: ["SPBluetoothDataType", "-json"], timeout: 6.0)
            if let data = jsonOut.data(using: .utf8),
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let btArr = root["SPBluetoothDataType"] as? [[String: Any]] {
                for entry in btArr {
                    if let connected = entry["device_connected"] as? [[String: Any]] {
                        for devDict in connected {
                            for (devName, rawProps) in devDict {
                                guard let props = rawProps as? [String: Any] else { continue }
                                if let item = Self.parseBTDevice(name: devName, props: props) {
                                    found[devName.lowercased()] = item
                                }
                            }
                        }
                    }
                }
            }

            // 2. 补充读取 IORegistry HID 蓝牙键鼠/触控板电量（极速且覆盖罗技/苹果妙控外设）
            let ioregOut = ShellRunner.run("/usr/sbin/ioreg", args: ["-r", "-l", "-c", "AppleDeviceManagementHIDEventService"], timeout: 3.0)
            for item in Self.parseIORegBatteries(ioregOut) {
                if found[item.name.lowercased()] == nil {
                    found[item.name.lowercased()] = item
                }
            }

            let sorted = found.values.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            DispatchQueue.main.async {
                self.bluetoothDevices = sorted
            }
        }
    }

    private static func parseBTDevice(name: String, props: [String: Any]) -> BluetoothBatteryDevice? {
        func parsePct(_ key: String) -> Int? {
            if let v = props[key] as? Int { return v }
            if let s = props[key] as? String {
                let digits = s.filter { $0.isNumber }
                return Int(digits)
            }
            return nil
        }

        let left = parsePct("device_batteryLevelLeft")
        let right = parsePct("device_batteryLevelRight")
        let box = parsePct("device_batteryLevelCase")
        let main = parsePct("device_batteryLevelMain") ?? parsePct("device_batteryLevel")

        var parts: [String] = []
        var nums: [Int] = []
        if let l = left { parts.append("左\(l)%"); nums.append(l) }
        if let r = right { parts.append("右\(r)%"); nums.append(r) }
        if let c = box { parts.append("盒\(c)%") }
        if parts.isEmpty, let m = main {
            parts.append("\(m)%")
            nums.append(m)
        }
        guard !parts.isEmpty else { return nil }
        let primary = nums.min() ?? box ?? 100
        return BluetoothBatteryDevice(
            id: "bt-\(name)",
            name: name,
            icon: Self.inferBTIcon(name: name, minorType: (props["device_minorType"] as? String) ?? ""),
            summary: parts.joined(separator: " "),
            primaryPercent: primary
        )
    }

    private static func parseIORegBatteries(_ raw: String) -> [BluetoothBatteryDevice] {
        var result: [BluetoothBatteryDevice] = []
        let blocks = raw.components(separatedBy: "+-o ")
        for block in blocks {
            guard block.contains("\"BatteryPercent\"") else { continue }
            var product = ""
            var pct: Int?
            for line in block.split(separator: "\n") {
                let s = String(line)
                if s.contains("\"Product\" = \"") {
                    if let r1 = s.range(of: "\"Product\" = \""), let r2 = s[r1.upperBound...].firstIndex(of: "\"") {
                        product = String(s[r1.upperBound..<r2])
                    }
                } else if s.contains("\"BatteryPercent\" = ") {
                    if let r1 = s.range(of: "\"BatteryPercent\" = ") {
                        let tail = s[r1.upperBound...].trimmingCharacters(in: .whitespaces)
                        pct = Int(tail.prefix(while: { $0.isNumber }))
                    }
                }
            }
            if !product.isEmpty, let p = pct {
                result.append(BluetoothBatteryDevice(
                    id: "hid-\(product)",
                    name: product,
                    icon: Self.inferBTIcon(name: product, minorType: ""),
                    summary: "\(p)%",
                    primaryPercent: p
                ))
            }
        }
        return result
    }

    private static func inferBTIcon(name: String, minorType: String) -> String {
        let s = (name + " " + minorType).lowercased()
        if s.contains("airpods max") { return "headphones" }
        if s.contains("airpods") { return "airpodspro" }
        if s.contains("headphone") || s.contains("beats") || s.contains("ear") || s.contains("audio") || s.contains("耳机") { return "headphones" }
        if s.contains("keyboard") || s.contains("键盘") { return "keyboard" }
        if s.contains("mouse") || s.contains("鼠标") { return "computermouse.fill" }
        if s.contains("trackpad") || s.contains("触控板") { return "rectangle.and.hand.point.up.left.filled" }
        return "bolt.horizontal.circle.fill"
    }

    // MARK: - CoreAudio Low-Level Wrappers
    private static func getDefaultOutputDeviceID() -> AudioDeviceID {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &size, &deviceID)
        return deviceID
    }

    private static func getAllAudioDeviceIDs() -> [AudioDeviceID] {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return []
        }
        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }
        return ids
    }

    private static func hasOutputStreams(deviceID: AudioDeviceID) -> Bool {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        let st = AudioObjectGetPropertyDataSize(deviceID, &addr, 0, nil, &dataSize)
        return st == noErr && dataSize > 0
    }

    private static func getDeviceName(deviceID: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let st = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &cfStr)
        guard st == noErr, let str = cfStr?.takeRetainedValue() else { return nil }
        return str as String
    }

    private static func getDeviceUID(deviceID: AudioDeviceID) -> String? {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceUID,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfStr: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let st = AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &cfStr)
        guard st == noErr, let str = cfStr?.takeRetainedValue() else { return nil }
        return str as String
    }

    private static func getTransportType(deviceID: AudioDeviceID) -> UInt32 {
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyTransportType,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var val: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        AudioObjectGetPropertyData(deviceID, &addr, 0, nil, &size, &val)
        return val
    }
}
