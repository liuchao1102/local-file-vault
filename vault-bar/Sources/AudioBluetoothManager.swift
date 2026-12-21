import Foundation
import AppKit
import CoreAudio
import CoreGraphics
import Darwin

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

    // 系统音量 & 屏幕亮度（0.0...1.0，纯 CoreAudio + DisplayServices/Gamma 0ms 零延迟调节）
    @Published var systemVolume: Double = 0.5
    @Published var systemMuted: Bool = false
    @Published var screenBrightness: Double = 0.85
    @Published var isSoftwareBrightness: Bool = false

    private let workQueue = DispatchQueue(label: "com.vault.bar.audio.bt", qos: .utility)
    private var lastBTScanAt: Date = .distantPast
    private var lastVolumeWriteAt: CFAbsoluteTime = 0
    private var lastBrightnessWriteAt: CFAbsoluteTime = 0
    private var pendingVolumeScalar: Float32? = nil
    private var volumeFlushInFlight: Bool = false
    private var pendingBrightnessScalar: Float? = nil
    private var brightnessFlushInFlight: Bool = false

    // DisplayServices 动态符号（支持 Apple Silicon 内置屏与 Apple Studio Display 硬件背光）
    private typealias DSGetBrightnessFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias DSSetBrightnessFn = @convention(c) (UInt32, Float) -> Int32
    private static let dsHandle: UnsafeMutableRawPointer? = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)
    private static let dsGetBrightness: DSGetBrightnessFn? = {
        guard let h = dsHandle, let sym = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(sym, to: DSGetBrightnessFn.self)
    }()
    private static let dsSetBrightness: DSSetBrightnessFn? = {
        guard let h = dsHandle, let sym = dlsym(h, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(sym, to: DSSetBrightnessFn.self)
    }()

    var connectedBluetoothAudioNames: [String] {
        outputDevices
            .filter { $0.transportType == kAudioDeviceTransportTypeBluetooth || $0.transportType == kAudioDeviceTransportTypeBluetoothLE }
            .map { $0.name }
    }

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
        refreshSystemVolumeAndBrightness()
        refreshBluetoothBatteries(force: true)
    }

    func refreshAll(forceBT: Bool = false) {
        refreshAudioOutputs()
        refreshSystemVolumeAndBrightness()
        refreshBluetoothBatteries(force: forceBT)
    }

    // MARK: - 系统音量（纯 CoreAudio 实时读写 + AppleScript 兜底）& 屏幕亮度（硬件背光 + 外接屏 Gamma 丝滑调光）
    func refreshSystemVolumeAndBrightness() {
        workQueue.async { [weak self] in
            guard let self = self else { return }
            let (vol, muted) = Self.readSystemVolume()
            let (bright, isSoft) = Self.readScreenBrightness(currentSoftware: self.screenBrightness)
            DispatchQueue.main.async {
                if CFAbsoluteTimeGetCurrent() - self.lastVolumeWriteAt > 0.4 {
                    self.systemVolume = vol
                    self.systemMuted = muted
                }
                if CFAbsoluteTimeGetCurrent() - self.lastBrightnessWriteAt > 0.4 {
                    self.screenBrightness = bright
                    self.isSoftwareBrightness = isSoft
                }
            }
        }
    }

    func setSystemVolume(_ value: Double) {
        let clamped = max(0.0, min(1.0, value))
        lastVolumeWriteAt = CFAbsoluteTimeGetCurrent()
        systemVolume = clamped
        systemMuted = (clamped <= 0.005)
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingVolumeScalar = Float32(clamped)
            guard !self.volumeFlushInFlight else { return }
            self.volumeFlushInFlight = true
            while let next = self.pendingVolumeScalar {
                self.pendingVolumeScalar = nil
                Self.writeSystemVolume(next)
            }
            self.volumeFlushInFlight = false
        }
    }

    func toggleSystemMute() {
        let nextMute = !systemMuted
        lastVolumeWriteAt = CFAbsoluteTimeGetCurrent()
        systemMuted = nextMute
        workQueue.async {
            let devID = Self.getDefaultOutputDeviceID()
            if devID != 0 {
                var muteVal: UInt32 = nextMute ? 1 : 0
                var addr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: kAudioObjectPropertyElementMain
                )
                if AudioObjectSetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muteVal) == noErr {
                    return
                }
            }
            ShellRunner.run("/usr/bin/osascript", args: ["-e", "set volume output muted \(nextMute ? "true" : "false")"], timeout: 1.5)
        }
    }

    func setScreenBrightness(_ value: Double) {
        let clamped = max(0.10, min(1.0, value))
        lastBrightnessWriteAt = CFAbsoluteTimeGetCurrent()
        screenBrightness = clamped
        workQueue.async { [weak self] in
            guard let self = self else { return }
            self.pendingBrightnessScalar = Float(clamped)
            guard !self.brightnessFlushInFlight else { return }
            self.brightnessFlushInFlight = true
            var lastSoft = false
            while let next = self.pendingBrightnessScalar {
                self.pendingBrightnessScalar = nil
                lastSoft = Self.writeScreenBrightness(next)
            }
            self.brightnessFlushInFlight = false
            DispatchQueue.main.async {
                if self.isSoftwareBrightness != lastSoft {
                    self.isSoftwareBrightness = lastSoft
                }
            }
        }
    }

    static func readSystemVolume() -> (Double, Bool) {
        let devID = getDefaultOutputDeviceID()
        if devID != 0 {
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            var found = false
            // 尝试主声道 (0) 与左声道 (1)
            for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
                var addr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: element
                )
                if AudioObjectHasProperty(devID, &addr),
                   AudioObjectGetPropertyData(devID, &addr, 0, nil, &size, &vol) == noErr {
                    found = true
                    break
                }
            }
            if found {
                var muted: UInt32 = 0
                var mSize = UInt32(MemoryLayout<UInt32>.size)
                var mAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyMute,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: kAudioObjectPropertyElementMain
                )
                _ = AudioObjectGetPropertyData(devID, &mAddr, 0, nil, &mSize, &muted)
                return (Double(max(0, min(1, vol))), muted != 0)
            }
        }
        // 兜底（如 HDMI/虚拟音频设备不支持 CoreAudio 标量读取时）
        let out = ShellRunner.run("/usr/bin/osascript", args: ["-e", "get {output volume, output muted} of (get volume settings)"], timeout: 1.5)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = out.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        if parts.count >= 2, let v = Double(parts[0]) {
            return (max(0, min(1, v / 100.0)), parts[1].lowercased() == "true")
        }
        return (0.5, false)
    }

    static func writeSystemVolume(_ scalar: Float32) {
        let devID = getDefaultOutputDeviceID()
        var v = max(0.0, min(1.0, scalar))
        if devID != 0 {
            var wrote = false
            for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
                var addr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyVolumeScalar,
                    mScope: kAudioDevicePropertyScopeOutput,
                    mElement: element
                )
                var settable: DarwinBoolean = false
                if AudioObjectHasProperty(devID, &addr),
                   AudioObjectIsPropertySettable(devID, &addr, &settable) == noErr,
                   settable.boolValue {
                    if AudioObjectSetPropertyData(devID, &addr, 0, nil, UInt32(MemoryLayout<Float32>.size), &v) == noErr {
                        wrote = true
                    }
                }
            }
            // 同步取消/开启静音
            var muteVal: UInt32 = v <= 0.005 ? 1 : 0
            var mAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: kAudioObjectPropertyElementMain
            )
            _ = AudioObjectSetPropertyData(devID, &mAddr, 0, nil, UInt32(MemoryLayout<UInt32>.size), &muteVal)
            if wrote { return }
        }
        let pct = Int(round(v * 100))
        ShellRunner.run("/usr/bin/osascript", args: ["-e", "set volume output volume \(pct)"], timeout: 1.5)
    }

    private static func onlineDisplayIDs() -> [CGDirectDisplayID] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 8)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(8, &ids, &count) == .success, count > 0 else {
            return [CGMainDisplayID()]
        }
        return Array(ids.prefix(Int(count)))
    }

    private static func readScreenBrightness(currentSoftware: Double) -> (Double, Bool) {
        let displays = onlineDisplayIDs()
        if let getFn = dsGetBrightness {
            // 优先读取内置屏或支持硬件背光的显示器
            for did in displays {
                var val: Float = -1
                if getFn(did, &val) == 0 && val >= 0 && val <= 1 {
                    return (Double(val), false)
                }
            }
        }
        // 外接 HDMI/DP 显示器使用软件 Gamma 调光，返回当前值（首次默认 1.0）
        return (currentSoftware > 0 ? currentSoftware : 1.0, true)
    }

    private static func writeScreenBrightness(_ level: Float) -> Bool {
        let displays = onlineDisplayIDs()
        var hardwareApplied = false
        if let setFn = dsSetBrightness, let getFn = dsGetBrightness {
            for did in displays {
                var probe: Float = -1
                if getFn(did, &probe) == 0 {
                    if setFn(did, level) == 0 {
                        hardwareApplied = true
                    }
                }
            }
        }
        if hardwareApplied { return false }

        // 无硬件背光通道（如外接显示器）时，用 CoreGraphics Gamma 线性调光（15%~100% 瞬时丝滑，100% 恢复原生色表）
        let gMax = max(0.18, min(1.0, level))
        if gMax >= 0.995 {
            CGDisplayRestoreColorSyncSettings()
        } else {
            for did in displays {
                CGSetDisplayTransferByFormula(did, 0, gMax, 1.0, 0, gMax, 1.0, 0, gMax, 1.0)
            }
        }
        return true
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
