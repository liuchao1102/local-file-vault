import Cocoa
import Carbon.HIToolbox
import SwiftUI

/// 屏幕效率工具全局快捷键动作
enum ShortcutAction: String, CaseIterable, Identifiable, Codable {
    case ocr              = "ocr"
    case quickTranslate   = "quickTranslate"
    case screenTranslate  = "screenTranslate"
    case scrollingCapture = "scrollingCapture"
    case videoRecord      = "videoRecord"
    case pinCapture       = "pinCapture"
    case arrangeWidgets   = "arrangeWidgets"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .ocr:              return "截图识字 OCR"
        case .quickTranslate:   return "快捷翻译弹窗"
        case .screenTranslate:  return "截屏翻译"
        case .scrollingCapture: return "滚动长截图"
        case .videoRecord:      return "区域 / 全屏录屏"
        case .pinCapture:       return "贴图与标注"
        case .arrangeWidgets:   return "整齐排列小组件"
        }
    }

    var subtitle: String {
        switch self {
        case .ocr:              return "全屏变暗框选文字，极速离线识别并自动复制"
        case .quickTranslate:   return "直接弹出独立悬浮翻译窗，不展开菜单栏"
        case .screenTranslate:  return "全屏变暗框选屏幕文字，自动识字并译文弹窗"
        case .scrollingCapture: return "全屏变暗框选长页面，自动无缝拼接长图"
        case .videoRecord:      return "全屏变暗框选或一键全屏硬件录制 MP4 视频"
        case .pinCapture:       return "全屏变暗框选后立即进入 120fps 悬浮贴图标注"
        case .arrangeWidgets:   return "一键将全部桌面小组件无遮挡整齐排布到当前鼠标所在屏幕"
        }
    }

    var icon: String {
        switch self {
        case .ocr:              return "text.viewfinder"
        case .quickTranslate:   return "character.bubble.fill"
        case .screenTranslate:  return "viewfinder"
        case .scrollingCapture: return "rectangle.expand.vertical"
        case .videoRecord:      return "record.circle.fill"
        case .pinCapture:       return "pin.fill"
        case .arrangeWidgets:   return "rectangle.3.group.fill"
        }
    }

    var tintColor: Color {
        switch self {
        case .ocr:              return Color(red: 0.16, green: 0.56, blue: 1.0)
        case .quickTranslate:   return Color(red: 0.42, green: 0.44, blue: 1.0)
        case .screenTranslate:  return Color(red: 0.62, green: 0.36, blue: 0.98)
        case .scrollingCapture: return Color(red: 0.08, green: 0.72, blue: 0.86)
        case .videoRecord:      return Color(red: 0.96, green: 0.28, blue: 0.34)
        case .pinCapture:       return Color(red: 0.14, green: 0.78, blue: 0.56)
        case .arrangeWidgets:   return Color(red: 1.0, green: 0.68, blue: 0.20)
        }
    }

    /// 推荐默认快捷键（⌃⌥ + 字母：与 macOS 系统快捷键 0 冲突，且记忆直观）
    var defaultShortcut: KeyShortcut {
        let ctrlOpt = NSEvent.ModifierFlags([.control, .option]).rawValue
        switch self {
        case .ocr:              return KeyShortcut(keyCode: UInt16(kVK_ANSI_O), modifiers: ctrlOpt, enabled: true)
        case .quickTranslate:   return KeyShortcut(keyCode: UInt16(kVK_ANSI_T), modifiers: ctrlOpt, enabled: true)
        case .screenTranslate:  return KeyShortcut(keyCode: UInt16(kVK_ANSI_E), modifiers: ctrlOpt, enabled: true)
        case .scrollingCapture: return KeyShortcut(keyCode: UInt16(kVK_ANSI_S), modifiers: ctrlOpt, enabled: true)
        case .videoRecord:      return KeyShortcut(keyCode: UInt16(kVK_ANSI_R), modifiers: ctrlOpt, enabled: true)
        case .pinCapture:       return KeyShortcut(keyCode: UInt16(kVK_ANSI_A), modifiers: ctrlOpt, enabled: true)
        case .arrangeWidgets:   return KeyShortcut(keyCode: UInt16(kVK_ANSI_W), modifiers: ctrlOpt, enabled: true)
        }
    }

    var carbonHotKeyID: UInt32 {
        switch self {
        case .ocr:              return 1001
        case .quickTranslate:   return 1002
        case .screenTranslate:  return 1003
        case .scrollingCapture: return 1004
        case .videoRecord:      return 1005
        case .pinCapture:       return 1006
        case .arrangeWidgets:   return 1007
        }
    }
}

struct KeyShortcut: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt
    var enabled: Bool = true

    static let relevantModifierMask: NSEvent.ModifierFlags = [.control, .option, .shift, .command]

    var modifierFlags: NSEvent.ModifierFlags {
        NSEvent.ModifierFlags(rawValue: modifiers).intersection(Self.relevantModifierMask)
    }

    var carbonModifiers: UInt32 {
        var c: UInt32 = 0
        let f = modifierFlags
        if f.contains(.command) { c |= UInt32(cmdKey) }
        if f.contains(.option)  { c |= UInt32(optionKey) }
        if f.contains(.control) { c |= UInt32(controlKey) }
        if f.contains(.shift)   { c |= UInt32(shiftKey) }
        return c
    }

    var cgEventFlags: CGEventFlags {
        var flags: CGEventFlags = []
        let f = modifierFlags
        if f.contains(.command) { flags.insert(.maskCommand) }
        if f.contains(.option)  { flags.insert(.maskAlternate) }
        if f.contains(.control) { flags.insert(.maskControl) }
        if f.contains(.shift)   { flags.insert(.maskShift) }
        return flags
    }

    var displayTokens: [String] {
        var tokens: [String] = []
        let f = modifierFlags
        if f.contains(.control) { tokens.append("⌃") }
        if f.contains(.option)  { tokens.append("⌥") }
        if f.contains(.shift)   { tokens.append("⇧") }
        if f.contains(.command) { tokens.append("⌘") }
        tokens.append(Self.keyName(for: keyCode))
        return tokens
    }

    var displayString: String {
        displayTokens.joined(separator: "")
    }

    static func normalizedModifiers(from flags: NSEvent.ModifierFlags) -> UInt {
        flags.intersection(relevantModifierMask).rawValue
    }

    static func normalizedModifiers(from cgFlags: CGEventFlags) -> UInt {
        var f: NSEvent.ModifierFlags = []
        if cgFlags.contains(.maskControl)   { f.insert(.control) }
        if cgFlags.contains(.maskAlternate) { f.insert(.option) }
        if cgFlags.contains(.maskShift)     { f.insert(.shift) }
        if cgFlags.contains(.maskCommand)   { f.insert(.command) }
        return f.rawValue
    }

    static func keyName(for keyCode: UInt16) -> String {
        switch Int(keyCode) {
        case kVK_ANSI_A: return "A"
        case kVK_ANSI_B: return "B"
        case kVK_ANSI_C: return "C"
        case kVK_ANSI_D: return "D"
        case kVK_ANSI_E: return "E"
        case kVK_ANSI_F: return "F"
        case kVK_ANSI_G: return "G"
        case kVK_ANSI_H: return "H"
        case kVK_ANSI_I: return "I"
        case kVK_ANSI_J: return "J"
        case kVK_ANSI_K: return "K"
        case kVK_ANSI_L: return "L"
        case kVK_ANSI_M: return "M"
        case kVK_ANSI_N: return "N"
        case kVK_ANSI_O: return "O"
        case kVK_ANSI_P: return "P"
        case kVK_ANSI_Q: return "Q"
        case kVK_ANSI_R: return "R"
        case kVK_ANSI_S: return "S"
        case kVK_ANSI_T: return "T"
        case kVK_ANSI_U: return "U"
        case kVK_ANSI_V: return "V"
        case kVK_ANSI_W: return "W"
        case kVK_ANSI_X: return "X"
        case kVK_ANSI_Y: return "Y"
        case kVK_ANSI_Z: return "Z"
        case kVK_ANSI_0: return "0"
        case kVK_ANSI_1: return "1"
        case kVK_ANSI_2: return "2"
        case kVK_ANSI_3: return "3"
        case kVK_ANSI_4: return "4"
        case kVK_ANSI_5: return "5"
        case kVK_ANSI_6: return "6"
        case kVK_ANSI_7: return "7"
        case kVK_ANSI_8: return "8"
        case kVK_ANSI_9: return "9"
        case kVK_ANSI_Minus:        return "-"
        case kVK_ANSI_Equal:        return "="
        case kVK_ANSI_LeftBracket:  return "["
        case kVK_ANSI_RightBracket: return "]"
        case kVK_ANSI_Backslash:    return "\\"
        case kVK_ANSI_Semicolon:    return ";"
        case kVK_ANSI_Quote:        return "'"
        case kVK_ANSI_Comma:        return ","
        case kVK_ANSI_Period:       return "."
        case kVK_ANSI_Slash:        return "/"
        case kVK_ANSI_Grave:        return "`"
        case kVK_Space:             return "Space"
        case kVK_Tab:               return "Tab"
        case kVK_Return:            return "↩"
        case kVK_Delete:            return "⌫"
        case kVK_ForwardDelete:     return "⌦"
        case kVK_LeftArrow:         return "←"
        case kVK_RightArrow:        return "→"
        case kVK_UpArrow:           return "↑"
        case kVK_DownArrow:         return "↓"
        case kVK_F1:  return "F1"
        case kVK_F2:  return "F2"
        case kVK_F3:  return "F3"
        case kVK_F4:  return "F4"
        case kVK_F5:  return "F5"
        case kVK_F6:  return "F6"
        case kVK_F7:  return "F7"
        case kVK_F8:  return "F8"
        case kVK_F9:  return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default:      return "Key\(keyCode)"
        }
    }

    static func isModifierOnlyKeyCode(_ keyCode: UInt16) -> Bool {
        switch Int(keyCode) {
        case kVK_Command, kVK_RightCommand,
             kVK_Shift, kVK_RightShift,
             kVK_Option, kVK_RightOption,
             kVK_Control, kVK_RightControl,
             kVK_CapsLock, kVK_Function:
            return true
        default:
            return false
        }
    }
}

/// 最高优先级全局热键管理器：
/// 1. 优先通过 CGEventTap (.cgSessionEventTap + .headInsertEventTap) 在系统事件流最前端拦截并吞掉按键，优先级高于所有第三方软件（微信/钉钉/Raycast/浏览器等）
/// 2. 未授予辅助功能权限时自动无缝降级为 Carbon RegisterEventHotKey，权限授予后一键升至最高优先级拦截模式
/// 3. 内置完整 macOS 系统保留快捷键冲突检测，防止误绑导致系统功能失效
final class GlobalShortcutManager: ObservableObject {
    static let shared = GlobalShortcutManager()

    @Published var shortcuts: [ShortcutAction: KeyShortcut] = [:]
    @Published var recordingAction: ShortcutAction? = nil
    @Published var conflictWarning: String? = nil
    @Published private(set) var isHighPriorityTapActive: Bool = false

    private let defaultsKey = "VaultBarGlobalShortcutsV1"
    private var actionHandler: ((ShortcutAction) -> Void)?

    // 高优先级 CGEventTap
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    // 降级兜底 Carbon RegisterEventHotKey
    private var carbonHandlerRef: EventHandlerRef?
    private var carbonHotKeyRefs: [ShortcutAction: EventHotKeyRef] = [:]

    // 设置界面录制按键时的本地监听
    private var recorderKeyMonitor: Any?

    private init() {
        loadSavedShortcuts()
    }

    func configure(handler: @escaping (ShortcutAction) -> Void) {
        self.actionHandler = handler
        installShortcuts()
    }

    func shortcut(for action: ShortcutAction) -> KeyShortcut {
        shortcuts[action] ?? action.defaultShortcut
    }

    func setEnabled(_ enabled: Bool, for action: ShortcutAction) {
        var cur = shortcut(for: action)
        cur.enabled = enabled
        shortcuts[action] = cur
        saveShortcuts()
        installShortcuts()
    }

    func resetToDefaults() {
        stopRecording()
        conflictWarning = nil
        var map: [ShortcutAction: KeyShortcut] = [:]
        for act in ShortcutAction.allCases {
            map[act] = act.defaultShortcut
        }
        shortcuts = map
        saveShortcuts()
        installShortcuts()
    }

    /// 刷新权限并尝试升级到最高优先级 CGEventTap
    func refreshEnginePriority() {
        installShortcuts()
    }

    func requestAccessibilityForHighPriority() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
            self?.installShortcuts()
        }
    }

    // MARK: - 快捷键录制（带系统快捷键冲突校验 & 内部防重）
    func startRecording(for action: ShortcutAction) {
        stopRecording()
        conflictWarning = nil
        recordingAction = action

        recorderKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, let target = self.recordingAction else { return event }
            let code = event.keyCode
            // Esc 取消录制
            if code == UInt16(kVK_Escape) {
                self.stopRecording()
                return nil
            }
            // 单独按 Delete/Backspace 禁用该快捷键
            let mods = KeyShortcut.normalizedModifiers(from: event.modifierFlags)
            if (code == UInt16(kVK_Delete) || code == UInt16(kVK_ForwardDelete)) && mods == 0 {
                self.setEnabled(false, for: target)
                self.stopRecording()
                return nil
            }
            // 忽略纯修饰键
            if KeyShortcut.isModifierOnlyKeyCode(code) {
                return nil
            }

            if let err = self.validateShortcut(keyCode: code, modifiers: mods, for: target) {
                self.conflictWarning = err
                NSSound.beep()
                return nil
            }

            self.shortcuts[target] = KeyShortcut(keyCode: code, modifiers: mods, enabled: true)
            self.saveShortcuts()
            self.conflictWarning = nil
            self.stopRecording()
            self.installShortcuts()
            return nil
        }
    }

    func stopRecording() {
        recordingAction = nil
        if let mon = recorderKeyMonitor {
            NSEvent.removeMonitor(mon)
            recorderKeyMonitor = nil
        }
    }

    /// 校验是否与 macOS 系统保留快捷键或本软件其他功能快捷键冲突
    func validateShortcut(keyCode: UInt16, modifiers: UInt, for action: ShortcutAction) -> String? {
        let f = NSEvent.ModifierFlags(rawValue: modifiers).intersection(KeyShortcut.relevantModifierMask)
        let hasMainMod = f.contains(.command) || f.contains(.control) || f.contains(.option)
        let isFunctionKey = (Int(keyCode) >= kVK_F1 && Int(keyCode) <= kVK_F12)
        if !hasMainMod && !isFunctionKey {
            return "请至少组合 ⌃ / ⌥ / ⌘ 中的一个修饰键（或使用 F1-F12），避免干扰正常打字"
        }

        if let sysName = Self.systemReservedConflict(keyCode: keyCode, flags: f) {
            let candidate = KeyShortcut(keyCode: keyCode, modifiers: modifiers).displayString
            return "「\(candidate)」与 macOS 系统「\(sysName)」冲突，请换用其他组合（推荐 ⌃⌥ + 字母）"
        }

        // 检查本软件内部重复
        for other in ShortcutAction.allCases where other != action {
            let s = shortcut(for: other)
            if s.enabled && s.keyCode == keyCode && s.modifiers == modifiers {
                return "该快捷键已被「\(other.title)」占用，请选择其他按键组合"
            }
        }
        return nil
    }

    private static func systemReservedConflict(keyCode: UInt16, flags: NSEvent.ModifierFlags) -> String? {
        let k = Int(keyCode)
        // 1. 仅 Command 修饰的系统/通用全局快捷键
        if flags == .command {
            switch k {
            case kVK_Space:     return "聚焦搜索 Spotlight (⌘Space)"
            case kVK_Tab:       return "切换应用程序 (⌘Tab)"
            case kVK_ANSI_Grave:return "同应用切换窗口 (⌘`)"
            case kVK_ANSI_Q:    return "退出应用 (⌘Q)"
            case kVK_ANSI_W:    return "关闭窗口 (⌘W)"
            case kVK_ANSI_H:    return "隐藏应用 (⌘H)"
            case kVK_ANSI_M:    return "最小化窗口 (⌘M)"
            case kVK_ANSI_N:    return "新建窗口 (⌘N)"
            case kVK_ANSI_T:    return "新建标签页 (⌘T)"
            case kVK_ANSI_C:    return "复制 (⌘C)"
            case kVK_ANSI_V:    return "粘贴 (⌘V)"
            case kVK_ANSI_X:    return "剪切 (⌘X)"
            case kVK_ANSI_A:    return "全选 (⌘A)"
            case kVK_ANSI_Z:    return "撤销 (⌘Z)"
            case kVK_ANSI_S:    return "保存 (⌘S)"
            case kVK_ANSI_P:    return "打印 (⌘P)"
            case kVK_ANSI_F:    return "查找 (⌘F)"
            case kVK_ANSI_R:    return "刷新 (⌘R)"
            case kVK_ANSI_Comma:return "应用设置 (⌘,)"
            default: break
            }
        }
        // 2. Shift + Command 系统截图 / 注销 / 重做
        if flags == [.shift, .command] {
            switch k {
            case kVK_ANSI_3: return "系统全屏截屏 (⇧⌘3)"
            case kVK_ANSI_4: return "系统区域截屏 (⇧⌘4)"
            case kVK_ANSI_5: return "系统截屏与录屏 (⇧⌘5)"
            case kVK_ANSI_6: return "系统触控栏截屏 (⇧⌘6)"
            case kVK_ANSI_Q: return "退出登录 macOS (⇧⌘Q)"
            case kVK_ANSI_Z: return "重做 (⇧⌘Z)"
            case kVK_ANSI_Period: return "访达显示隐藏文件 (⇧⌘.)"
            default: break
            }
        }
        // 3. Control + Shift + Command 系统截图到剪贴板
        if flags == [.control, .shift, .command] {
            if k == kVK_ANSI_3 || k == kVK_ANSI_4 {
                return "系统截屏到剪贴板 (⌃⇧⌘3/4)"
            }
        }
        // 4. Control + Command 锁屏 / 表情 / 全屏
        if flags == [.control, .command] {
            switch k {
            case kVK_ANSI_Q: return "锁定屏幕 (⌃⌘Q)"
            case kVK_Space:  return "表情与符号面板 (⌃⌘Space)"
            case kVK_ANSI_F: return "窗口全屏切换 (⌃⌘F)"
            default: break
            }
        }
        // 5. Option + Command 强制退出 / 访达搜索 / 程序坞 / 隐藏其他
        if flags == [.option, .command] {
            switch k {
            case kVK_Escape: return "强制退出应用 (⌥⌘Esc)"
            case kVK_Space:  return "访达搜索窗口 (⌥⌘Space)"
            case kVK_ANSI_D: return "显示或隐藏程序坞 (⌥⌘D)"
            case kVK_ANSI_H: return "隐藏其他应用 (⌥⌘H)"
            case kVK_ANSI_M: return "最小化全部窗口 (⌥⌘M)"
            case kVK_ANSI_W: return "关闭全部窗口 (⌥⌘W)"
            default: break
            }
        }
        // 6. Control 单键：输入法切换 / 调度中心 / 桌面空间
        if flags == .control {
            switch k {
            case kVK_Space:      return "切换输入法 (⌃Space)"
            case kVK_UpArrow:    return "调度中心 Mission Control (⌃↑)"
            case kVK_DownArrow:  return "应用窗口一览 (⌃↓)"
            case kVK_LeftArrow:  return "切换左侧桌面空间 (⌃←)"
            case kVK_RightArrow: return "切换右侧桌面空间 (⌃→)"
            default: break
            }
        }
        // 7. Control + Option + Space 切换下一个输入法
        if flags == [.control, .option] && k == kVK_Space {
            return "切换下一个输入法 (⌃⌥Space)"
        }
        return nil
    }

    // MARK: - 双引擎安装：优先 CGEventTap (.headInsertEventTap 最高优先级)，无辅助功能权限时降级 Carbon
    private func installShortcuts() {
        teardownEventTap()
        teardownCarbonHotKeys()

        let hasAnyEnabled = ShortcutAction.allCases.contains { shortcut(for: $0).enabled }
        guard hasAnyEnabled else {
            DispatchQueue.main.async { self.isHighPriorityTapActive = false }
            return
        }

        if setupHeadInsertEventTap() {
            DispatchQueue.main.async { self.isHighPriorityTapActive = true }
            return
        }

        // 未获得辅助功能权限时降级使用 Carbon RegisterEventHotKey（仍可在所有 App 中触发）
        DispatchQueue.main.async { self.isHighPriorityTapActive = false }
        setupCarbonFallbackHotKeys()
    }

    private func setupHeadInsertEventTap() -> Bool {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()

        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let ptr = userInfo else { return Unmanaged.passUnretained(event) }
            let mgr = Unmanaged<GlobalShortcutManager>.fromOpaque(ptr).takeUnretainedValue()

            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = mgr.eventTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }
            guard type == .keyDown else { return Unmanaged.passUnretained(event) }
            // 正在设置页录制新快捷键时不拦截，让录制器接收按键
            if mgr.recordingAction != nil { return Unmanaged.passUnretained(event) }
            // 忽略长按自动重复事件
            if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 {
                return Unmanaged.passUnretained(event)
            }

            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            let mods = KeyShortcut.normalizedModifiers(from: event.flags)

            for act in ShortcutAction.allCases {
                let s = mgr.shortcut(for: act)
                if s.enabled && s.keyCode == keyCode && s.modifiers == mods {
                    DispatchQueue.main.async {
                        mgr.actionHandler?(act)
                    }
                    // 关键：返回 nil 直接吞掉事件，截断其他任何软件对该快捷键的响应（最高优先级！）
                    return nil
                }
            }
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: refcon
        ) else {
            return false
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.eventTap = tap
        self.runLoopSource = source
        return true
    }

    private func teardownEventTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            eventTap = nil
        }
        if let src = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            runLoopSource = nil
        }
    }

    private func setupCarbonFallbackHotKeys() {
        var eventSpec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData -> OSStatus in
                guard let ptr = userData, let ev = eventRef else { return noErr }
                let mgr = Unmanaged<GlobalShortcutManager>.fromOpaque(ptr).takeUnretainedValue()
                if mgr.recordingAction != nil { return noErr }
                var hotKeyID = EventHotKeyID()
                let status = GetEventParameter(
                    ev,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )
                if status == noErr,
                   let matched = ShortcutAction.allCases.first(where: { $0.carbonHotKeyID == hotKeyID.id }) {
                    DispatchQueue.main.async {
                        mgr.actionHandler?(matched)
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            refcon,
            &carbonHandlerRef
        )

        let sig: OSType = 0x56424B59 // 'VBKY'
        for act in ShortcutAction.allCases {
            let s = shortcut(for: act)
            guard s.enabled else { continue }
            var hkRef: EventHotKeyRef?
            let hkID = EventHotKeyID(signature: sig, id: act.carbonHotKeyID)
            let status = RegisterEventHotKey(
                UInt32(s.keyCode),
                s.carbonModifiers,
                hkID,
                GetApplicationEventTarget(),
                0,
                &hkRef
            )
            if status == noErr, let r = hkRef {
                carbonHotKeyRefs[act] = r
            }
        }
    }

    private func teardownCarbonHotKeys() {
        for (_, ref) in carbonHotKeyRefs {
            UnregisterEventHotKey(ref)
        }
        carbonHotKeyRefs.removeAll()
        if let h = carbonHandlerRef {
            RemoveEventHandler(h)
            carbonHandlerRef = nil
        }
    }

    // MARK: - 持久化
    private func saveShortcuts() {
        var dict: [String: KeyShortcut] = [:]
        for act in ShortcutAction.allCases {
            dict[act.rawValue] = shortcut(for: act)
        }
        if let data = try? JSONEncoder().encode(dict) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }

    private func loadSavedShortcuts() {
        var map: [ShortcutAction: KeyShortcut] = [:]
        for act in ShortcutAction.allCases {
            map[act] = act.defaultShortcut
        }
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode([String: KeyShortcut].self, from: data) {
            for (k, v) in decoded {
                if let act = ShortcutAction(rawValue: k) {
                    map[act] = v
                }
            }
        }
        shortcuts = map
    }

    deinit {
        stopRecording()
        teardownEventTap()
        teardownCarbonHotKeys()
    }
}
