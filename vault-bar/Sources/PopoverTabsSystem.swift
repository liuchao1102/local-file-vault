import SwiftUI
import AppKit
import UniformTypeIdentifiers

extension PopoverView {
    // MARK: - Tab 5: 进程与系统维护（v5 一体化 3 格维护底座 + 8 格竖条刻度进程榜）
    var processesTab: some View {
        VStack(spacing: 10) {
            // 一体化 3 格系统急救维护底座（与总览页 4 格底座同源材质）
            HStack(spacing: 0) {
                compactMaintainTile(icon: "trash.fill", title: "清空废纸篓", sub: monitor.trashSizeText, tint: Color(red: 1.0, green: 0.62, blue: 0.24)) {
                    requestConfirm(
                        title: "确认永久清空废纸篓？",
                        message: "当前废纸篓共 \(monitor.trashSizeText)，清空后其中的文件将无法恢复。",
                        confirmLabel: "清空废纸篓",
                        isDestructive: true
                    ) {
                        monitor.emptyTrash { msg in
                            actions.showToast(msg)
                            cleaner.scanCaches()
                        }
                    }
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 34)
                compactMaintainTile(icon: "sparkles", title: "清Vault缓存", sub: "缩略图预览", tint: Color(red: 0.28, green: 0.66, blue: 1.0)) {
                    vault.cleanVaultThumbs { msg in actions.showToast(msg) }
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 34)
                compactMaintainTile(icon: "arrow.triangle.2.circlepath", title: "重启访达", sub: "卡死急救", tint: Color(red: 0.18, green: 0.84, blue: 0.72)) {
                    actions.restartFinder()
                }
            }
            .padding(.vertical, 2)
            .liquidGlassCard(cornerRadius: 20, isDark: isDark)

            sectionCard(title: "高占用进程（Top 12）", icon: "waveform.path.ecg", trailing: {
                HStack(spacing: 6) {
                    Button {
                        monitor.processSortByCPU.toggle()
                        monitor.refreshTopProcesses()
                    } label: {
                        Text(monitor.processSortByCPU ? "按 CPU" : "按内存")
                            .font(.system(size: 9.8, weight: .bold))
                            .padding(.horizontal, 8.5)
                            .padding(.vertical, 3.5)
                            .foregroundColor(primaryCtaFg)
                            .background(Capsule().fill(primaryCtaFill))
                    }
                    .buttonStyle(TactilePressStyle())

                    Button {
                        monitor.refreshTopProcesses()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.secondary)
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }) {
                let maxMem = max(256.0, monitor.topProcesses.map(\.memMB).max() ?? 1024.0)
                VStack(spacing: 5.5) {
                    ForEach(monitor.topProcesses) { proc in
                        let loadRatio = monitor.processSortByCPU
                            ? min(1.0, max(0.06, proc.cpu / 100.0))
                            : min(1.0, max(0.06, proc.memMB / maxMem))
                        let meterColor: Color = (monitor.processSortByCPU ? proc.cpu > 45 : proc.memMB > 800)
                            ? Color(red: 1.0, green: 0.56, blue: 0.24)
                            : Color(red: 0.24, green: 0.64, blue: 1.0)

                        HStack(spacing: 9) {
                            if let icon = monitor.icon(for: proc) {
                                Image(nsImage: icon)
                                    .resizable()
                                    .interpolation(.high)
                                    .frame(width: 24, height: 24)
                            } else {
                                ZStack {
                                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                                        .fill(isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                    Image(systemName: "terminal.fill")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary)
                                }
                                .frame(width: 24, height: 24)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(proc.name)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .lineLimit(1)
                                Text("PID \(proc.pid) · CPU \(String(format: "%.1f%%", proc.cpu))")
                                    .font(.system(size: 9.6, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            Spacer(minLength: 4)

                            // 8 格迷你精密竖条负载刻度
                            HStack(spacing: 1.8) {
                                ForEach(0..<8, id: \.self) { i in
                                    let lit = Double(i) / 8.0 < loadRatio
                                    Capsule()
                                        .fill(lit ? meterColor : (isDark ? Color.white.opacity(0.12) : Color.black.opacity(0.08)))
                                        .frame(width: 1.8, height: i % 2 == 0 ? 7.2 : 4.4)
                                }
                            }

                            Text(String(format: "%.0f MB", proc.memMB))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background((proc.memMB > 500 ? Color.orange : Color.primary).opacity(isDark ? 0.14 : 0.08), in: Capsule())
                                .foregroundColor(proc.memMB > 500 ? Color(red: 1.0, green: 0.64, blue: 0.24) : .primary)

                            Button {
                                monitor.killProcess(pid: proc.pid)
                                actions.showToast("已发送退出信号：\(proc.name)")
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundColor(Color(red: 1.0, green: 0.38, blue: 0.42).opacity(0.82))
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("结束进程 \(proc.name)")
                        }
                        .padding(.horizontal, 9.5)
                        .padding(.vertical, 7)
                        .liquidGlassWell(cornerRadius: 12, isDark: isDark)
                    }
                }
            }
        }
    }

    // MARK: - Tab 6: 工具（v5 一体化分屏底座 + 网络端口 + 局域网高速互传 + 随机密码）
    var toolsTab: some View {
        VStack(spacing: 10) {
            // 1. 一体化 4 格窗口快速分屏底座（与总览页 4 格底座同源视觉语言）
            HStack(spacing: 0) {
                snapTile(icon: "rectangle.lefthalf.filled", title: "左半屏") {
                    actions.snapFrontWindow(.leftHalf, onClosePopover: onClosePopover)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)
                snapTile(icon: "rectangle.righthalf.filled", title: "右半屏") {
                    actions.snapFrontWindow(.rightHalf, onClosePopover: onClosePopover)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)
                snapTile(icon: "rectangle.center.inset.filled", title: "居中大窗") {
                    actions.snapFrontWindow(.centerLarge, onClosePopover: onClosePopover)
                }
                Rectangle().fill(hairline).frame(width: 0.6, height: 28)
                snapTile(icon: "arrow.up.left.and.arrow.down.right", title: "铺满屏幕") {
                    actions.snapFrontWindow(.maximize, onClosePopover: onClosePopover)
                }
            }
            .padding(.vertical, 2)
            .liquidGlassCard(cornerRadius: 20, isDark: isDark)

            // 2. 网络与端口监听
            sectionCard(title: "网络与本机监听端口（\(actions.listeningPorts.count)）", icon: "wifi", trailing: {
                Button {
                    actions.refreshStates()
                    actions.refreshListeningPorts()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(TactilePressStyle())
            }) {
                HStack(spacing: 8) {
                    Button {
                        clipboard.copyPlain(actions.localIP)
                        actions.showToast("已复制局域网 IP：\(actions.localIP)")
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("局域网 IP · 点击复制")
                                .font(.system(size: 9.5))
                                .foregroundColor(.secondary)
                            Text(actions.localIP)
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(TactilePressStyle())

                    VStack(alignment: .leading, spacing: 2) {
                        Text("系统代理")
                            .font(.system(size: 9.5))
                            .foregroundColor(.secondary)
                        Text(actions.proxyStatus)
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }

                if actions.listeningPorts.isEmpty {
                    Text("未检测到活跃 TCP 监听端口")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 4) {
                        ForEach(actions.listeningPorts.prefix(8)) { p in
                            HStack(spacing: 8) {
                                Text(":\(p.port)")
                                    .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                    .foregroundColor(Color(red: 0.38, green: 0.7, blue: 1.0))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Color.blue.opacity(0.14), in: Capsule())
                                Text(p.process)
                                    .font(.system(size: 11, weight: .medium))
                                    .lineLimit(1)
                                Text("PID \(p.pid)")
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundColor(.secondary)
                                Spacer()
                                Button {
                                    let url = "http://127.0.0.1:\(p.port)"
                                    clipboard.copyPlain(url)
                                    actions.showToast("已复制 \(url)")
                                } label: {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 10.5))
                                        .foregroundColor(.secondary)
                                        .padding(3)
                                }
                                .buttonStyle(TactilePressStyle())

                                Button {
                                    actions.killPort(pid: p.pid)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 13))
                                        .foregroundColor(.red.opacity(0.78))
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        }
                    }
                }
            }

            // 3. 局域网高速互传（按需启停，默认关闭零端口占用与零冷启动本地网络弹窗）
            sectionCard(title: "局域网互传 · 用户直传 & 手机扫码", icon: "dot.radiowaves.left.and.right", trailing: {
                HStack(spacing: 6) {
                    if lanShare.isEnabled {
                        Circle()
                            .fill(lanShare.isRunning ? Color(red: 0.22, green: 0.85, blue: 0.56) : Color.orange)
                            .frame(width: 6, height: 6)
                        Text(lanShare.isRunning ? ":\(String(lanShare.listenPort))" : "启动中")
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundColor(.secondary)

                        Button {
                            lanShare.refreshPeers()
                            actions.showToast("正在扫描同局域网 Vault Bar 用户…")
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundColor(.secondary)
                        }
                        .buttonStyle(TactilePressStyle())
                        .help("重新扫描局域网在线设备")
                    }

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            lanShare.setServiceEnabled(!lanShare.isEnabled)
                        }
                    } label: {
                        Text(lanShare.isEnabled ? "关闭" : "开启")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundColor(lanShare.isEnabled ? .secondary : primaryCtaFg)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Group {
                                    if lanShare.isEnabled {
                                        Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.06))
                                    } else {
                                        Capsule().fill(primaryCtaFill)
                                    }
                                }
                            )
                    }
                    .buttonStyle(TactilePressStyle())
                }
            }) {
                VStack(spacing: 8.5) {
                if !lanShare.isEnabled {
                    VStack(spacing: 8) {
                        Text("局域网互传默认关闭，零后台端口监听与零本地网络权限打扰")
                            .font(.system(size: 10.5))
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                lanShare.setServiceEnabled(true)
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "dot.radiowaves.left.and.right")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("一键开启局域网直传与手机扫码")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(primaryCtaFg)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(primaryCtaFill))
                        }
                        .buttonStyle(TactilePressStyle())
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                } else {
                    // 顶部 2 项切换：局域网用户互传 / 手机扫码快传
                    HStack(spacing: 4) {
                        ForEach([
                            ("peers", "局域网用户 (\(lanShare.peers.count))", "person.2.wave.2.fill"),
                            ("mobile", "手机扫码快传", "qrcode")
                        ], id: \.0) { key, title, sym in
                            let active = ui.lanSubTab == key
                            Button {
                                withAnimation(.easeOut(duration: 0.16)) {
                                    ui.lanSubTab = key
                                    if key == "mobile" && ui.qrInput.isEmpty && !lanShare.shareURLString.isEmpty {
                                        ui.qrInput = lanShare.shareURLString
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: sym)
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(title)
                                        .font(.system(size: 10.8, weight: active ? .bold : .medium))
                                }
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 5.8)
                                .liquidGlassMorphThumb(active: active, id: "lanSubThumb", in: glassMorphNS, isDark: isDark)
                                .foregroundColor(active ? primaryCtaFg : .secondary)
                                .contentShape(Capsule())
                            }
                            .buttonStyle(TactilePressStyle())
                        }
                    }
                    .padding(3)
                    .background(Capsule().fill(isDark ? Color.black.opacity(0.28) : Color.black.opacity(0.055)))
                    .clipShape(Capsule())

                    // 来件确认横幅（如果此时弹窗正好打开，弹窗内也可直接选择保存位置并接收/拒绝）
                    if let offer = lanShare.pendingOffer {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: offer.isAppBundle ? "app.badge.fill" : "arrow.down.doc.fill")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(offer.isAppBundle ? Color(red: 0.72, green: 0.56, blue: 1.0) : Color(red: 0.34, green: 0.74, blue: 1.0))
                                Text("「\(offer.senderName)」请求发送：\(offer.fileName)")
                                    .font(.system(size: 10.8, weight: .semibold))
                                    .lineLimit(1)
                                Spacer()
                                Text(ByteCountFormatter.string(fromByteCount: offer.fileSize, countStyle: .file))
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundColor(.secondary)
                            }
                            HStack(spacing: 5) {
                                Image(systemName: "folder.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(Color(red: 0.34, green: 0.74, blue: 1.0))
                                Text("保存到：\(lanShare.offerSaveDirectory.lastPathComponent)")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                                Spacer()
                                if offer.isAppBundle {
                                    Button("应用程序") {
                                        lanShare.setOfferSaveDirectoryToApplications()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                Button("选择位置…") {
                                    lanShare.pickSaveDirectoryForPendingOffer()
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }
                            HStack(spacing: 6) {
                                Button("拒绝") {
                                    lanShare.respondToPendingOffer(accept: false)
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                                Button(offer.isAppBundle ? "接收应用" : "接收文件") {
                                    lanShare.respondToPendingOffer(accept: true)
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.blue.opacity(isDark ? 0.16 : 0.10)))
                        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Color.blue.opacity(0.40), lineWidth: 0.7))
                    }

                    if ui.lanSubTab == "peers" {
                        // 本机昵称设置 + 隐身（隐藏设备）/ 钉住 / 自动接收 控制条
                        VStack(spacing: 6) {
                            HStack(spacing: 6) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.system(size: 13))
                                    .foregroundColor(lanShare.isDiscoverable ? Color(red: 0.24, green: 0.84, blue: 0.62) : .secondary)

                                if ui.lanEditingNickname {
                                    TextField("输入我的局域网昵称…", text: $ui.lanNicknameDraft)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 11))
                                        .onSubmit {
                                            lanShare.updateNickname(ui.lanNicknameDraft)
                                            ui.lanEditingNickname = false
                                        }
                                    Button("保存") {
                                        lanShare.updateNickname(ui.lanNicknameDraft)
                                        ui.lanEditingNickname = false
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .controlSize(.small)
                                } else {
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text("我的昵称：\(lanShare.nickname)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .lineLimit(1)
                                        Text(lanShare.isDiscoverable ? "本机地址 \(lanShare.localIP):\(String(lanShare.listenPort)) · 不限格式 ≤2GB" : "已隐藏本机 · 其他设备无法搜索到你")
                                            .font(.system(size: 9.2, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .lineLimit(1)
                                    }
                                    Spacer(minLength: 4)
                                    Button("改昵称") {
                                        ui.lanNicknameDraft = lanShare.nickname
                                        ui.lanEditingNickname = true
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))

                            // 快捷状态开关：隐藏设备 / 免确认自动接收 / 钉住防拖放收起
                            HStack(spacing: 5) {
                                Button {
                                    lanShare.setDiscoverable(!lanShare.isDiscoverable)
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: lanShare.isDiscoverable ? "eye.fill" : "eye.slash.fill")
                                            .font(.system(size: 9.5))
                                        Text(lanShare.isDiscoverable ? "本机可见" : "已隐藏设备")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(lanShare.isDiscoverable ? Color(red: 0.24, green: 0.86, blue: 0.62) : .orange)
                                    .liquidGlassCapsule(tint: lanShare.isDiscoverable ? Color.green.opacity(0.18) : Color.orange.opacity(0.22), interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("切换隐藏后，同局域网其他设备将无法发现本机")

                                Button {
                                    lanShare.setAutoAccept(!lanShare.autoAcceptIncoming)
                                    actions.showToast(lanShare.autoAcceptIncoming ? "已开启自动接收来件" : "已切换为接收前弹窗确认")
                                } label: {
                                    HStack(spacing: 3.5) {
                                        Image(systemName: lanShare.autoAcceptIncoming ? "checkmark.seal.fill" : "hand.raised.fill")
                                            .font(.system(size: 9.5))
                                        Text(lanShare.autoAcceptIncoming ? "自动接收" : "接收需确认")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(lanShare.autoAcceptIncoming ? Color(red: 0.36, green: 0.74, blue: 1.0) : .secondary)
                                    .liquidGlassCapsule(tint: lanShare.autoAcceptIncoming ? Color.blue.opacity(0.22) : nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())

                                Button {
                                    if !lanShare.shareURLString.isEmpty {
                                        clipboard.copyPlain(lanShare.shareURLString)
                                        actions.showToast("已复制网页互传链接：\(lanShare.shareURLString)")
                                    }
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: "globe")
                                            .font(.system(size: 9.2))
                                        Text("网页链接")
                                            .font(.system(size: 9.8, weight: .medium))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(.primary)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                                .help("复制链接发给同事或手机，浏览器直接打开即可双向互发现与互传文件")

                                Button {
                                    ui.isPopoverPinned.toggle()
                                    actions.showToast(ui.isPopoverPinned ? "已钉住窗口，方便拖拽多个文件发送" : "已取消钉住")
                                } label: {
                                    HStack(spacing: 3) {
                                        Image(systemName: ui.isPopoverPinned ? "pin.fill" : "pin")
                                            .font(.system(size: 9))
                                        Text(ui.isPopoverPinned ? "已钉住" : "钉住")
                                            .font(.system(size: 10, weight: .medium))
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .foregroundColor(ui.isPopoverPinned ? .white : .secondary)
                                    .liquidGlassCapsule(tint: ui.isPopoverPinned ? Color.blue.opacity(0.82) : nil, interactive: true, isDark: isDark)
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }

                        // 搜索同局域网用户 / 输入对方 IP 回车直连
                        HStack(spacing: 6) {
                            HStack(spacing: 5) {
                                Image(systemName: "magnifyingglass")
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                TextField("搜索昵称 / 客户端 / 网页端，或输入 IP 直连…", text: $ui.lanSearchQuery)
                                    .textFieldStyle(.plain)
                                    .font(.system(size: 10.8))
                                    .onSubmit {
                                        let q = ui.lanSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if q.contains(".") {
                                            lanShare.addManualPeer(input: q) { ok, msg in
                                                actions.showToast(msg)
                                                if ok { ui.lanSearchQuery = "" }
                                            }
                                        }
                                    }
                                if !ui.lanSearchQuery.isEmpty {
                                    Button {
                                        ui.lanSearchQuery = ""
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5.5)
                            .liquidGlassCapsule(tint: nil, interactive: false, isDark: isDark)

                            if ui.lanSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).contains(".") {
                                Button("连接 IP") {
                                    let q = ui.lanSearchQuery
                                    lanShare.addManualPeer(input: q) { ok, msg in
                                        actions.showToast(msg)
                                        if ok { ui.lanSearchQuery = "" }
                                    }
                                }
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                            }
                        }

                        // 实时传输进度条 + 速率 + 一键取消（取消自动清理对端 .part 临时文件）
                        if lanShare.isSending {
                            VStack(spacing: 5) {
                                HStack(spacing: 6) {
                                    Text(lanShare.transferStatus)
                                        .font(.system(size: 10.2, weight: .medium))
                                        .lineLimit(1)
                                    Spacer()
                                    if !lanShare.sendSpeedText.isEmpty {
                                        Text(lanShare.sendSpeedText)
                                            .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                                            .foregroundColor(Color(red: 0.34, green: 0.78, blue: 1.0))
                                    }
                                    Text("\(Int(lanShare.sendProgress * 100))%")
                                        .font(.system(size: 9.8, weight: .semibold, design: .monospaced))
                                        .foregroundColor(.secondary)
                                    Button("取消") {
                                        lanShare.cancelCurrentTransfer()
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.mini)
                                }
                                GeometryReader { geo in
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(isDark ? Color.white.opacity(0.10) : Color.black.opacity(0.08))
                                        Capsule()
                                            .fill(LinearGradient(colors: [Color(red: 0.24, green: 0.62, blue: 1.0), Color(red: 0.20, green: 0.86, blue: 0.68)], startPoint: .leading, endPoint: .trailing))
                                            .frame(width: max(4, geo.size.width * lanShare.sendProgress))
                                    }
                                }
                                .frame(height: 5)
                            }
                            .padding(8)
                            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.blue.opacity(isDark ? 0.14 : 0.08)))
                        }

                        // 端类型快捷筛选（全部 / 客户端 / 网页端）
                        let clientCount = lanShare.peers.filter { !$0.isWebPeer }.count
                        let webCount = lanShare.peers.filter { $0.isWebPeer }.count
                        HStack(spacing: 5) {
                            ForEach([
                                ("all", "全部 \(lanShare.peers.count)"),
                                ("client", "客户端 \(clientCount)"),
                                ("web", "网页端 \(webCount)")
                            ], id: \.0) { key, label in
                                let active = ui.lanPeerTypeFilter == key
                                Button {
                                    withAnimation(.easeOut(duration: 0.14)) { ui.lanPeerTypeFilter = key }
                                } label: {
                                    Text(label)
                                        .font(.system(size: 10, weight: active ? .bold : .medium))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 4.5)
                                        .foregroundColor(active ? primaryCtaFg : .secondary)
                                        .background(
                                            Group {
                                                if active {
                                                    Capsule().fill(primaryCtaFill)
                                                } else {
                                                    Capsule().fill(isDark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                                                }
                                            }
                                        )
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }

                        // 发现的局域网用户列表（每个用户卡片支持「点击发文件」或「直接拖放文件到此卡片发送」）
                        let filteredPeers = lanShare.peers.filter { p in
                            if ui.lanPeerTypeFilter == "client" && p.isWebPeer { return false }
                            if ui.lanPeerTypeFilter == "web" && !p.isWebPeer { return false }
                            let q = ui.lanSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
                            if q.isEmpty { return true }
                            let typeTag = p.isWebPeer ? "网页端 web" : "客户端 client"
                            return p.name.localizedCaseInsensitiveContains(q)
                                || p.host.contains(q)
                                || p.platformLabel.localizedCaseInsensitiveContains(q)
                                || typeTag.localizedCaseInsensitiveContains(q)
                        }

                        if filteredPeers.isEmpty {
                            VStack(spacing: 5) {
                                Image(systemName: "wifi.exclamationmark")
                                    .font(.system(size: 16))
                                    .foregroundColor(.secondary.opacity(0.7))
                                Text(lanShare.peers.isEmpty ? "正在发现同一 Wi-Fi / 局域网下的 Vault Bar 用户…" : "没有匹配的在线用户")
                                    .font(.system(size: 10.8, weight: .medium))
                                    .foregroundColor(.secondary)
                                Text("对方打开 Vault Bar 后 5 秒内自动出现，或在上方直接输入对方 IP 连接")
                                    .font(.system(size: 9.5))
                                    .foregroundColor(.secondary.opacity(0.75))
                                    .multilineTextAlignment(.center)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                            .background(subCardBg, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        } else {
                            VStack(spacing: 6) {
                                ForEach(filteredPeers) { peer in
                                    LANPeerDropCard(
                                        peer: peer,
                                        isDark: isDark,
                                        dragTargetPeerId: $ui.lanDragTargetPeerId,
                                        onPickFiles: { lanShare.pickAndSendFiles(to: peer) },
                                        onDropFiles: { urls in lanShare.sendFiles(urls, to: peer) }
                                    )
                                }
                            }
                        }

                        // 最近收到记录 + 打开接收目录
                        if !lanShare.receivedItems.isEmpty {
                            VStack(alignment: .leading, spacing: 5) {
                                HStack {
                                    Text("最近收到（\(lanShare.receivedItems.count)）")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundColor(.secondary)
                                    Spacer()
                                    Button("打开接收目录") {
                                        NSWorkspace.shared.open(lanShare.receiveDirectory)
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(Color(red: 0.36, green: 0.72, blue: 1.0))
                                }

                                ForEach(lanShare.receivedItems.prefix(4)) { rec in
                                    HStack(spacing: 7) {
                                        Image(systemName: rec.kind == "file" ? "doc.fill" : "text.bubble.fill")
                                            .font(.system(size: 10.5))
                                            .foregroundColor(Color(red: 0.24, green: 0.84, blue: 0.62))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(rec.title)
                                                .font(.system(size: 10.8, weight: .medium))
                                                .lineLimit(1)
                                            Text("来自 \(rec.sender) · \(ByteCountFormatter.string(fromByteCount: rec.size, countStyle: .file))\(rec.sha256 != nil ? " · SHA256✓" : "")")
                                                .font(.system(size: 9.2))
                                                .foregroundColor(.secondary)
                                        }
                                        Spacer()
                                        if let path = rec.filePath {
                                            Button("访达") {
                                                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        } else if let txt = rec.textContent {
                                            Button("复制") {
                                                clipboard.copyPlain(txt)
                                                actions.showToast("已复制收到的文本")
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.mini)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }
                    } else {
                        // 手机扫码快传模式（真正可连接的 0.0.0.0:7789 局域网服务）
                        HStack(spacing: 6) {
                            TextField("输入链接或文字生成二维码…", text: $ui.qrInput)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 11))
                            Button("快传页") {
                                if !lanShare.shareURLString.isEmpty {
                                    ui.qrInput = lanShare.shareURLString
                                    actions.showToast("已切换为手机扫码快传地址")
                                }
                            }
                            .controlSize(.small)
                            Button("粘贴") {
                                let clip = NSPasteboard.general.string(forType: .string) ?? ""
                                if !clip.isEmpty {
                                    ui.qrInput = String(clip.prefix(320))
                                    actions.showToast("已读取剪贴板生成二维码")
                                } else {
                                    actions.showToast("剪贴板暂无文本")
                                }
                            }
                            .controlSize(.small)
                        }

                        let activeQRText = ui.qrInput.isEmpty ? lanShare.shareURLString : ui.qrInput
                        if let qrImg = actions.makeQRCodeImage(from: activeQRText) {
                            ZStack {
                                NativeFileDropOverlay(isTargeted: $ui.lanMobileDropTargeted) { urls in
                                    lanShare.addSharedFiles(urls)
                                }
                                HStack(spacing: 11) {
                                    Image(nsImage: qrImg)
                                        .interpolation(.none)
                                        .resizable()
                                        .frame(width: 84, height: 84)
                                        .padding(6)
                                        .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .shadow(color: .black.opacity(0.18), radius: 6, y: 2)
                                        .allowsHitTesting(false)

                                    VStack(alignment: .leading, spacing: 5) {
                                        Text(ui.lanMobileDropTargeted ? "松开添加到手机下载列表" : "手机相机 / 微信扫码互传")
                                            .font(.system(size: 11.5, weight: .semibold))
                                        Text(activeQRText)
                                            .font(.system(size: 10, design: .monospaced))
                                            .foregroundColor(.secondary)
                                            .lineLimit(2)
                                        HStack(spacing: 5) {
                                            Button("分享给手机") {
                                                lanShare.pickAndShareFilesForMobile()
                                            }
                                            .buttonStyle(.borderedProminent)
                                            .controlSize(.small)
                                            Button("复制二维码") {
                                                actions.copyImageToPasteboard(qrImg)
                                            }
                                            .buttonStyle(.bordered)
                                            .controlSize(.small)
                                        }
                                    }
                                    Spacer(minLength: 0)
                                }
                                .padding(8)
                            }
                            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(ui.lanMobileDropTargeted ? Color.blue.opacity(0.22) : subCardBg))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(ui.lanMobileDropTargeted ? Color.blue.opacity(0.75) : Color.clear, lineWidth: 1))
                        }

                        if !lanShare.sharedFiles.isEmpty {
                            VStack(spacing: 4) {
                                ForEach(lanShare.sharedFiles) { f in
                                    HStack(spacing: 6) {
                                        Image(systemName: "arrow.up.doc.fill")
                                            .font(.system(size: 10))
                                            .foregroundColor(Color(red: 0.34, green: 0.72, blue: 1.0))
                                        Text(f.name)
                                            .font(.system(size: 10.5, weight: .medium))
                                            .lineLimit(1)
                                        Spacer()
                                        Text(ByteCountFormatter.string(fromByteCount: f.size, countStyle: .file))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundColor(.secondary)
                                        Button {
                                            lanShare.removeSharedFile(id: f.id)
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 9))
                                                .foregroundColor(.secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(subCardBg, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                                }
                            }
                        }
                    }
                }

                    Rectangle().fill(hairline).frame(height: 0.5)

                    // 随机密码生成器（可自由勾选 大写/小写/数字/特殊字符 + 密码长度）
                    VStack(spacing: 7) {
                        HStack(spacing: 6) {
                            Image(systemName: "key.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundColor(Color(red: 0.34, green: 0.72, blue: 1.0))
                            Text("随机密码生成器")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.primary)

                            let strength = passwordStrengthInfo
                            Text(strength.label)
                                .font(.system(size: 9, weight: .semibold))
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1.5)
                                .background(Capsule().fill(strength.color.opacity(isDark ? 0.22 : 0.14)))
                                .foregroundColor(strength.color)

                            Spacer()

                            Text("\(ui.pwdLength) 位")
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundColor(.secondary)
                        }

                        // 密码展示框 + 刷新 + 复制
                        HStack(spacing: 6) {
                            Button {
                                clipboard.copyPlain(ui.generatedPassword)
                                actions.showToast("已复制随机密码")
                            } label: {
                                Text(ui.generatedPassword)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundColor(.primary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6.5)
                                    .liquidGlassWell(cornerRadius: 8, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("点击直接复制随机密码")

                            Button {
                                regeneratePassword()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.primary)
                                    .frame(width: 28, height: 28)
                                    .liquidGlassCapsule(tint: nil, interactive: true, isDark: isDark)
                            }
                            .buttonStyle(TactilePressStyle())
                            .help("重新生成随机密码")

                            Button {
                                clipboard.copyPlain(ui.generatedPassword)
                                actions.showToast("已复制随机密码")
                            } label: {
                                Text("复制")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundColor(primaryCtaFg)
                                    .padding(.horizontal, 11)
                                    .frame(height: 28)
                                    .background(Capsule().fill(primaryCtaFill))
                                    .shadow(color: .black.opacity(isDark ? 0.22 : 0.12), radius: 4, y: 1.5)
                            }
                            .buttonStyle(TactilePressStyle())
                        }

                        // 字符类型组合开关（至少保留 1 项）
                        HStack(spacing: 5) {
                            passwordOptionToggle(title: "大写 A-Z", active: ui.pwdUseUpper) {
                                togglePwdOption(\.pwdUseUpper)
                            }
                            passwordOptionToggle(title: "小写 a-z", active: ui.pwdUseLower) {
                                togglePwdOption(\.pwdUseLower)
                            }
                            passwordOptionToggle(title: "数字 0-9", active: ui.pwdUseDigits) {
                                togglePwdOption(\.pwdUseDigits)
                            }
                            passwordOptionToggle(title: "字符 !@#", active: ui.pwdUseSymbols) {
                                togglePwdOption(\.pwdUseSymbols)
                            }
                        }

                        // 密码位数快捷档位（8位 / 12位 / 16位）
                        HStack(spacing: 6) {
                            Text("位数")
                                .font(.system(size: 10.5))
                                .foregroundColor(.secondary)
                            ForEach([8, 12, 16], id: \.self) { len in
                                let active = ui.pwdLength == len
                                Button {
                                    ui.pwdLength = len
                                    regeneratePassword()
                                } label: {
                                    Text("\(len) 位")
                                        .font(.system(size: 10.5, weight: active ? .bold : .medium, design: .monospaced))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 5)
                                        .foregroundColor(active ? primaryCtaFg : .secondary)
                                        .background(
                                            Group {
                                                if active {
                                                    Capsule().fill(primaryCtaFill)
                                                } else {
                                                    Capsule().fill(isDark ? Color.white.opacity(0.075) : Color.black.opacity(0.05))
                                                }
                                            }
                                        )
                                }
                                .buttonStyle(TactilePressStyle())
                            }
                        }
                    }
                }
            }
        }
    }

    func regeneratePassword() {
        ui.generatedPassword = actions.generateStrongPassword(
            length: ui.pwdLength,
            includeUpper: ui.pwdUseUpper,
            includeLower: ui.pwdUseLower,
            includeDigits: ui.pwdUseDigits,
            includeSymbols: ui.pwdUseSymbols
        )
    }

    func togglePwdOption(_ keyPath: ReferenceWritableKeyPath<PopoverUIState, Bool>) {
        let enabledCount = [ui.pwdUseUpper, ui.pwdUseLower, ui.pwdUseDigits, ui.pwdUseSymbols].filter { $0 }.count
        if ui[keyPath: keyPath] && enabledCount <= 1 {
            actions.showToast("至少保留一种字符类型")
            return
        }
        ui[keyPath: keyPath].toggle()
        regeneratePassword()
    }

    var passwordStrengthInfo: (label: String, color: Color) {
        let kinds = [ui.pwdUseUpper, ui.pwdUseLower, ui.pwdUseDigits, ui.pwdUseSymbols].filter { $0 }.count
        let score = ui.pwdLength + kinds * 4
        if score >= 28 && kinds >= 3 {
            return ("极强", Color(red: 0.22, green: 0.85, blue: 0.56))
        } else if score >= 20 && kinds >= 2 {
            return ("强", Color(red: 0.32, green: 0.70, blue: 1.0))
        } else if score >= 14 {
            return ("中", Color(red: 1.0, green: 0.72, blue: 0.24))
        } else {
            return ("基础", Color(red: 0.98, green: 0.44, blue: 0.42))
        }
    }

    func passwordOptionToggle(title: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: active ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(active ? (isDark ? Color.white : Color(red: 0.08, green: 0.09, blue: 0.12)) : .secondary.opacity(0.55))
                Text(title)
                    .font(.system(size: 9.8, weight: active ? .semibold : .medium))
                    .foregroundColor(active ? .primary : .secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5.2)
            .padding(.horizontal, 4)
            .liquidGlassCapsule(
                tint: active ? (isDark ? Color.white.opacity(0.14) : Color.black.opacity(0.085)) : nil,
                interactive: true,
                isDark: isDark
            )
        }
        .buttonStyle(TactilePressStyle())
    }

}
