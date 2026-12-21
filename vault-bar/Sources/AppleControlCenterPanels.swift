import SwiftUI
import AppKit

/// 苹果原生控制中心风格弹窗的共享轻状态对象（避免独立 swiftc 编译下使用 @State）
final class AppleFlyoutUIState: ObservableObject {
    @Published var showOtherNetworks: Bool = false
    @Published var hoveredRowID: String? = nil
    @Published var passwordTargetSSID: String? = nil
    @Published var passwordInput: String = ""
    @Published var connectError: String = ""

    func reset() {
        showOtherNetworks = false
        hoveredRowID = nil
        passwordTargetSSID = nil
        passwordInput = ""
        connectError = ""
    }
}

enum AppleConnectivityKind: String, Equatable {
    case wifi
    case bluetooth
    case airDrop
}

// MARK: - 苹果原生控制中心风格统一浮层容器（桌面小组件浮窗 & 主面板弹窗 100% 同源复用）
struct AppleConnectivityPanelView: View {
    let kind: AppleConnectivityKind
    @ObservedObject var actions: SystemActions
    @ObservedObject var audioBT: AudioBluetoothManager
    @ObservedObject var uiState: AppleFlyoutUIState
    @ObservedObject private var prefs = AppPreferencesManager.shared
    var showBackdropShell: Bool = true
    var onRequestKeyFocus: () -> Void = {}
    var onDismiss: () -> Void = {}

    private var isPureGlass: Bool { prefs.uiTheme == .liquidGlass }
    private var isDark: Bool { isPureGlass ? true : actions.isDarkAppearance }
    private var systemIsDark: Bool { actions.isDarkAppearance }
    private let appleBlue = Color(red: 0.04, green: 0.52, blue: 1.0) // #0A84FF

    private var hairlineColor: Color {
        isDark ? Color.white.opacity(isPureGlass ? 0.18 : 0.13) : Color.black.opacity(0.09)
    }

    private var inactiveCircleFill: Color {
        isDark ? Color.white.opacity(isPureGlass ? 0.18 : 0.14) : Color.black.opacity(0.085)
    }

    private var hoverRowFill: Color {
        isDark ? Color.white.opacity(isPureGlass ? 0.15 : 0.10) : Color.black.opacity(0.065)
    }

    var body: some View {
        let cornerR: CGFloat = isPureGlass ? 22 : 18
        VStack(alignment: .leading, spacing: 0) {
            switch kind {
            case .wifi:
                wifiContent
            case .bluetooth:
                bluetoothContent
            case .airDrop:
                airDropContent
            }
        }
        .frame(width: 292)
        .padding(.vertical, 8)
        .environment(\.colorScheme, isPureGlass ? .dark : (systemIsDark ? .dark : .light))
        .background(
            Group {
                if showBackdropShell {
                    if isPureGlass {
                        // macOS 27 原生控制中心同源真·液态玻璃弹窗（isFlyout 强化底层磨砂防透字）
                        ObsidianCrystalWidgetBackdrop(
                            isDark: systemIsDark,
                            opacityFactor: prefs.panelOpacity,
                            interactive: false,
                            bezelThickness: 0.0,
                            cornerRadius: cornerR,
                            isFlyout: true
                        )
                    } else {
                        ZStack {
                            VisualEffectBackdrop(isDark: systemIsDark, cornerRadius: cornerR)
                            (systemIsDark
                             ? Color(red: 0.135, green: 0.142, blue: 0.165).opacity(0.68)
                             : Color.white.opacity(0.76))
                        }
                    }
                }
            }
        )
        .clipShape(RoundedRectangle(cornerRadius: cornerR, style: .continuous))
        .overlay(
            Group {
                if showBackdropShell && !isPureGlass {
                    RoundedRectangle(cornerRadius: cornerR, style: .continuous)
                        .stroke(
                            LinearGradient(
                                colors: systemIsDark
                                    ? [Color.white.opacity(0.24), Color.white.opacity(0.07)]
                                    : [Color.white.opacity(0.95), Color.black.opacity(0.10)],
                                startPoint: .top,
                                endPoint: .bottom
                            ),
                            lineWidth: 0.65
                        )
                        .allowsHitTesting(false)
                }
            }
        )
    }

    // MARK: - 1. Apple Control Center Wi-Fi 列表
    private var wifiContent: some View {
        let knownNets = actions.scannedWiFiNetworks.filter { $0.isKnown }
        let otherNets = actions.scannedWiFiNetworks.filter { !$0.isKnown }

        return VStack(alignment: .leading, spacing: 0) {
            // 顶部标题 + 苹果原生蓝色开关
            HStack(spacing: 8) {
                Text("Wi-Fi")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                appleToggleSwitch(isOn: actions.wifiEnabled) {
                    actions.toggleWiFi()
                    if !actions.wifiEnabled {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                            actions.scanWiFiNetworks()
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 9)

            dividerLine

            if actions.wifiEnabled {
                // 需要密码时的内嵌原生密码输入卡片
                if let targetSSID = uiState.passwordTargetSSID {
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(appleBlue)
                            Text("加入「\(targetSSID)」")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundColor(.primary)
                                .lineLimit(1)
                        }
                        SecureField("输入 Wi-Fi 密码", text: $uiState.passwordInput)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 11.5))
                        if !uiState.connectError.isEmpty {
                            Text(uiState.connectError)
                                .font(.system(size: 10))
                                .foregroundColor(.orange)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 7) {
                            Spacer()
                            Button("取消") {
                                uiState.passwordTargetSSID = nil
                                uiState.passwordInput = ""
                                uiState.connectError = ""
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(inactiveCircleFill))

                            Button("加入") {
                                let pwd = uiState.passwordInput
                                actions.connectWiFi(ssid: targetSSID, password: pwd) { ok, msg in
                                    if ok {
                                        uiState.passwordTargetSSID = nil
                                        uiState.passwordInput = ""
                                        uiState.connectError = ""
                                    } else {
                                        uiState.connectError = msg
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 4.5)
                            .background(Capsule().fill(appleBlue))
                        }
                    }
                    .padding(10)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.045))
                    )
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)

                    dividerLine
                }

                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2) {
                        // 已知网络区块（与苹果控制中心 1:1 保持一致）
                        HStack {
                            Text("已知网络")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.secondary)
                            Spacer()
                            if actions.isScanningWiFi {
                                ProgressView().scaleEffect(0.45).frame(width: 12, height: 12)
                            } else {
                                Button {
                                    actions.scanWiFiNetworks()
                                } label: {
                                    Image(systemName: "arrow.clockwise")
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(.secondary.opacity(0.85))
                                }
                                .buttonStyle(.plain)
                                .help("刷新 Wi-Fi 列表")
                            }
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 3)

                        if knownNets.isEmpty && actions.isScanningWiFi {
                            HStack(spacing: 7) {
                                ProgressView().scaleEffect(0.55)
                                Text("正在查找网络…")
                                    .font(.system(size: 11.5))
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                        } else if knownNets.isEmpty {
                            Text("暂无已保存网络")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                        } else {
                            ForEach(knownNets.prefix(6)) { net in
                                appleWiFiRow(net)
                            }
                        }

                        // 其他网络可展开折叠区（苹果原生控制中心交互）
                        dividerLine
                            .padding(.vertical, 6)

                        Button {
                            withAnimation(.easeInOut(duration: 0.16)) {
                                uiState.showOtherNetworks.toggle()
                            }
                            if uiState.showOtherNetworks && otherNets.isEmpty && !actions.isScanningWiFi {
                                actions.scanWiFiNetworks()
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text("其他网络")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundColor(.secondary)
                                if !otherNets.isEmpty {
                                    Text("\(otherNets.count)")
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundColor(.secondary.opacity(0.75))
                                }
                                Spacer()
                                Image(systemName: uiState.showOtherNetworks ? "chevron.down" : "chevron.right")
                                    .font(.system(size: 10, weight: .semibold))
                                    .foregroundColor(.secondary.opacity(0.8))
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(uiState.hoveredRowID == "other_nets_hdr" ? hoverRowFill : Color.clear)
                            )
                            .padding(.horizontal, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { h in
                            uiState.hoveredRowID = h ? "other_nets_hdr" : (uiState.hoveredRowID == "other_nets_hdr" ? nil : uiState.hoveredRowID)
                        }

                        if uiState.showOtherNetworks {
                            if otherNets.isEmpty {
                                Text(actions.isScanningWiFi ? "正在扫描附近网络…" : "附近暂无其他可用网络")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                            } else {
                                ForEach(otherNets.prefix(12)) { net in
                                    appleWiFiRow(net)
                                }
                            }
                        }
                    }
                    .padding(.bottom, 6)
                }
                .frame(maxHeight: 285)
            } else {
                Text("Wi-Fi 已关闭")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
            }

            dividerLine

            appleFooterActionRow(id: "wifi_settings", title: "Wi-Fi 设置…") {
                onDismiss()
                actions.openWiFiSettings()
            }
            .padding(.top, 4)
        }
    }

    private func appleWiFiRow(_ net: WiFiNetworkItem) -> some View {
        let rowID = "wifi_\(net.ssid)"
        let connecting = actions.connectingWiFiSSID == net.ssid
        let hovered = uiState.hoveredRowID == rowID

        return Button {
            guard !net.isCurrent && !connecting else { return }
            actions.connectWiFi(ssid: net.ssid, password: nil) { ok, msg in
                if !ok {
                    uiState.passwordTargetSSID = net.ssid
                    uiState.passwordInput = ""
                    uiState.connectError = msg
                    onRequestKeyFocus()
                }
            }
        } label: {
            HStack(spacing: 10) {
                // 苹果原生圆形状态图标：当前连接为系统蓝底白标，未连接为浅灰圆底
                ZStack {
                    Circle()
                        .fill(net.isCurrent ? appleBlue : inactiveCircleFill)
                        .frame(width: 26, height: 26)
                    Image(systemName: "wifi")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(net.isCurrent ? .white : .primary.opacity(0.88))
                }

                Text(net.ssid)
                    .font(.system(size: 12.5, weight: net.isCurrent ? .semibold : .regular))
                    .foregroundColor(.primary)
                    .lineLimit(1)

                Spacer(minLength: 6)

                if connecting {
                    ProgressView().scaleEffect(0.5).frame(width: 14, height: 14)
                } else {
                    HStack(spacing: 5) {
                        if net.isSecured {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9.5, weight: .medium))
                                .foregroundColor(.secondary.opacity(0.80))
                        }
                        wifiStrengthGlyph(rssi: net.rssi, highlighted: net.isCurrent)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(hovered ? hoverRowFill : Color.clear)
            )
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            uiState.hoveredRowID = h ? rowID : (uiState.hoveredRowID == rowID ? nil : uiState.hoveredRowID)
        }
    }

    /// 苹果原生 3 档 Wi-Fi 信号强度图标（替代原粗糙的 dBm 数字）
    private func wifiStrengthGlyph(rssi: Int, highlighted: Bool) -> some View {
        let level: Double = rssi >= -58 ? 1.0 : (rssi >= -72 ? 0.66 : 0.34)
        return Image(systemName: "wifi", variableValue: level)
            .font(.system(size: 11.5, weight: .medium))
            .foregroundColor(highlighted ? .primary : .secondary.opacity(0.88))
            .frame(width: 16, alignment: .center)
    }

    // MARK: - 2. Apple Control Center 蓝牙设备列表
    private var bluetoothContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("蓝牙")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                appleToggleSwitch(isOn: actions.bluetoothEnabled) {
                    actions.toggleBluetooth()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
                        audioBT.refreshAll()
                        actions.refreshPairedBluetoothDevices(
                            batteryDevices: audioBT.bluetoothDevices,
                            connectedAudioNames: audioBT.connectedBluetoothAudioNames
                        )
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 9)

            dividerLine

            if actions.bluetoothEnabled {
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text("设备")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.secondary)
                            Spacer()
                            Button {
                                audioBT.refreshAll()
                                actions.refreshPairedBluetoothDevices(
                                    batteryDevices: audioBT.bluetoothDevices,
                                    connectedAudioNames: audioBT.connectedBluetoothAudioNames
                                )
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.secondary.opacity(0.85))
                            }
                            .buttonStyle(.plain)
                            .help("刷新蓝牙设备")
                        }
                        .padding(.horizontal, 14)
                        .padding(.top, 8)
                        .padding(.bottom, 3)

                        if actions.pairedBluetoothDevices.isEmpty {
                            Text("未发现已配对蓝牙设备")
                                .font(.system(size: 11.5))
                                .foregroundColor(.secondary)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 12)
                        } else {
                            ForEach(actions.pairedBluetoothDevices) { dev in
                                appleBluetoothRow(dev)
                            }
                        }
                    }
                    .padding(.bottom, 6)
                }
                .frame(maxHeight: 285)
            } else {
                Text("蓝牙已关闭")
                    .font(.system(size: 11.5))
                    .foregroundColor(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
            }

            dividerLine

            appleFooterActionRow(id: "bt_settings", title: "蓝牙设置…") {
                onDismiss()
                actions.openBluetoothSettings()
            }
            .padding(.top, 4)
        }
        .onAppear {
            audioBT.refreshAll()
            actions.refreshPairedBluetoothDevices(
                batteryDevices: audioBT.bluetoothDevices,
                connectedAudioNames: audioBT.connectedBluetoothAudioNames
            )
        }
    }

    private func appleBluetoothRow(_ dev: PairedBluetoothItem) -> some View {
        let rowID = "bt_\(dev.address)"
        let busy = actions.togglingBTAddress == dev.address
        let hovered = uiState.hoveredRowID == rowID

        return Button {
            guard !busy else { return }
            actions.toggleBluetoothDeviceConnection(address: dev.address, batteryDevices: audioBT.bluetoothDevices)
        } label: {
            HStack(spacing: 10) {
                // 苹果原生圆形设备徽章：已连接为系统蓝底白图标，未连接为浅灰圆底
                ZStack {
                    Circle()
                        .fill(dev.isConnected ? appleBlue : inactiveCircleFill)
                        .frame(width: 26, height: 26)
                    Image(systemName: dev.icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(dev.isConnected ? .white : .primary.opacity(0.86))
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(dev.name)
                        .font(.system(size: 12.5, weight: dev.isConnected ? .semibold : .regular))
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    if dev.isConnected {
                        Text(dev.batteryPercent.map { "已连接 · 电量 \($0)%" } ?? "已连接")
                            .font(.system(size: 10.2))
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: 6)

                if busy {
                    ProgressView().scaleEffect(0.5).frame(width: 14, height: 14)
                } else if let pct = dev.batteryPercent, dev.isConnected {
                    HStack(spacing: 3) {
                        Text("\(pct)%")
                            .font(.system(size: 10.5, weight: .medium, design: .rounded))
                            .foregroundColor(.secondary)
                        Image(systemName: pct > 75 ? "battery.100" : (pct > 45 ? "battery.75" : (pct > 20 ? "battery.25" : "battery.0")))
                            .font(.system(size: 11.5))
                            .foregroundColor(pct <= 20 ? .red : .secondary)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(hovered ? hoverRowFill : Color.clear)
            )
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            uiState.hoveredRowID = h ? rowID : (uiState.hoveredRowID == rowID ? nil : uiState.hoveredRowID)
        }
    }

    // MARK: - 3. Apple Control Center 隔空投送开关与范围选择（接收关闭 / 仅限联系人 / 所有人）
    private var airDropContent: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("隔空投送")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundColor(.primary)
                Spacer()
                appleToggleSwitch(isOn: actions.airDropEnabled) {
                    actions.toggleAirDrop()
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 4)
            .padding(.bottom, 9)

            dividerLine

            VStack(alignment: .leading, spacing: 2) {
                appleAirDropOptionRow(
                    mode: .contactsOnly,
                    icon: "person.2.fill",
                    title: "仅限联系人"
                )
                appleAirDropOptionRow(
                    mode: .everyone,
                    icon: "globe",
                    title: "所有人"
                )

                Text(actions.airDropMode.subtitle)
                    .font(.system(size: 10.5))
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
                    .padding(.top, 6)
                    .padding(.bottom, 8)
            }
            .padding(.top, 6)

            dividerLine

            VStack(spacing: 1) {
                appleFooterActionRow(id: "airdrop_finder", title: "在访达中打开隔空投送…") {
                    onDismiss()
                    actions.openAirDropFinder()
                }
                appleFooterActionRow(id: "airdrop_settings", title: "隔空投送设置…") {
                    onDismiss()
                    actions.openAirDropSettings()
                }
            }
            .padding(.top, 4)
        }
    }

    private func appleAirDropOptionRow(mode: AirDropMode, icon: String, title: String) -> some View {
        let selected = actions.airDropMode == mode
        let rowID = "airdrop_\(mode.rawValue)"
        let hovered = uiState.hoveredRowID == rowID

        return Button {
            actions.setAirDropMode(mode)
        } label: {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(selected ? appleBlue : inactiveCircleFill)
                        .frame(width: 26, height: 26)
                    Image(systemName: icon)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(selected ? .white : .primary.opacity(0.86))
                }

                Text(title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .regular))
                    .foregroundColor(.primary)

                Spacer()

                if selected {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11.5, weight: .bold))
                        .foregroundColor(appleBlue)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8.5, style: .continuous)
                    .fill(hovered ? hoverRowFill : Color.clear)
            )
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            uiState.hoveredRowID = h ? rowID : (uiState.hoveredRowID == rowID ? nil : uiState.hoveredRowID)
        }
    }

    // MARK: - Apple Control Center 原生组件原语
    /// 苹果原生控制中心蓝色滑块开关（在 non-activating 桌面浮窗中永不灰化失色）
    private func appleToggleSwitch(isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule()
                    .fill(isOn ? appleBlue : (isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.16)))
                    .frame(width: 36, height: 20)
                Circle()
                    .fill(Color.white)
                    .frame(width: 16, height: 16)
                    .shadow(color: Color.black.opacity(0.24), radius: 1.5, y: 0.6)
                    .padding(2)
            }
            .animation(.spring(response: 0.22, dampingFraction: 0.82), value: isOn)
        }
        .buttonStyle(.plain)
    }

    private var dividerLine: some View {
        Rectangle()
            .fill(hairlineColor)
            .frame(height: 0.5)
            .padding(.horizontal, 12)
    }

    private func appleFooterActionRow(id: String, title: String, action: @escaping () -> Void) -> some View {
        let hovered = uiState.hoveredRowID == id
        return Button(action: action) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .regular))
                    .foregroundColor(.primary.opacity(0.92))
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(hovered ? hoverRowFill : Color.clear)
            )
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in
            uiState.hoveredRowID = h ? id : (uiState.hoveredRowID == id ? nil : uiState.hoveredRowID)
        }
    }
}
