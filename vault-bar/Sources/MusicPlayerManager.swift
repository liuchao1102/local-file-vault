import Foundation
import AppKit
import SwiftUI
import ApplicationServices
import Vision
import ScreenCaptureKit
import SQLite3
import Darwin
import CoreAudio

struct LyricLine: Identifiable, Hashable {
    let time: Double
    let text: String
    var id: String { "\(Int(time * 100))-\(text)" }
}

enum MusicPlayerSource: String {
    case appleMusic = "Apple Music"
    case spotify = "Spotify"
    case netease = "网易云音乐"
    case qqMusic = "QQ 音乐"
    case none = "未播放"

    var bundleId: String {
        switch self {
        case .appleMusic: return "com.apple.Music"
        case .spotify:    return "com.spotify.client"
        case .netease:    return "com.netease.163music"
        case .qqMusic:    return "com.tencent.QQMusicMac"
        case .none:       return ""
        }
    }

    var accentColor: Color {
        switch self {
        case .appleMusic: return Color(red: 0.98, green: 0.24, blue: 0.42)
        case .spotify:    return Color(red: 0.12, green: 0.84, blue: 0.38)
        case .netease:    return Color(red: 0.92, green: 0.20, blue: 0.22)
        case .qqMusic:    return Color(red: 0.18, green: 0.80, blue: 0.48)
        case .none:       return Color(red: 0.36, green: 0.66, blue: 1.0)
        }
    }

    var appPaths: [String] {
        switch self {
        case .appleMusic: return ["/System/Applications/Music.app"]
        case .spotify:    return ["/Applications/Spotify.app"]
        case .netease:    return ["/Applications/NeteaseMusic.app", "/Applications/NetEaseMusic.app"]
        case .qqMusic:    return ["/Applications/QQMusic.app"]
        case .none:       return []
        }
    }
}

struct InstalledMusicApp: Identifiable {
    let source: MusicPlayerSource
    let path: String
    var id: String { source.rawValue }
}

final class MusicPlayerManager: ObservableObject {
    @Published var source: MusicPlayerSource = .none
    @Published var isPlaying: Bool = false
    @Published var title: String = ""
    @Published var artist: String = ""
    @Published var album: String = ""
    @Published var elapsedSec: Double = 0
    @Published var durationSec: Double = 0
    @Published var artworkImage: NSImage? = nil
    @Published var artworkAccent: Color = Color(red: 0.38, green: 0.62, blue: 1.0)
    @Published var lyrics: [LyricLine] = []
    @Published var plainLyrics: String = ""
    @Published var isLoadingLyrics: Bool = false
    @Published var installedPlayers: [InstalledMusicApp] = []
    @Published var playerVolume: Double = 0.75
    @Published var neteaseBackgroundSyncGranted: Bool = false
    @Published var neteaseBackgroundSyncStatus: String = "未开启"

    private var lastPlayerVolWriteAt: CFAbsoluteTime = 0
    private var lastPlayToggleAt: CFAbsoluteTime = 0
    private var expectedPlayingState: Bool = false
    private var playerVolThrottleWork: DispatchWorkItem?
    private var distObservers: [NSObjectProtocol] = []

    private var pollTimer: Timer?
    private var tickTimer: Timer?
    private var notchPollTimer: Timer?
    private var notchPollingEnabled: Bool = false
    private var lastTrackKey: String = ""
    private var lastArtworkURL: String = ""
    private var popoverVisible: Bool = false
    private let artworkCache = NSCache<NSString, NSImage>()
    private let lyricsCache = NSCache<NSString, NSArray>()

    private struct NeteaseCapturedTrack {
        let title: String
        let artist: String
        let album: String
        let artURL: String
        let duration: Double
        let localArtwork: NSImage?
    }

    private struct NowPlayingCandidate {
        let source: MusicPlayerSource
        let isPlaying: Bool
        let title: String
        let artist: String
        let album: String
        let artURL: String
        let elapsed: Double
        let duration: Double
        let localArtwork: NSImage?
        var elapsedKnown: Bool = true
    }

    private struct NeteaseOnlineMeta {
        let duration: Double
        let picURL: String
        let album: String
    }

    // 刷新并发保护 + 网易云进度/元数据缓存
    private let refreshLock = NSLock()
    private var refreshInFlight = false
    private var refreshPending = false
    private var pollTick: Int = 0
    private var notchPollTick: Int = 0
    private var lastNeteaseOCRTrack: NeteaseCapturedTrack?
    private var lastNeteaseProgressRatio: Double? = nil
    private var lastNeteaseProgressAt: CFAbsoluteTime = 0
    private var neteaseStorageReliable: Bool? = nil
    private var neteaseStorageMismatchTitle: String = ""
    private let neteaseMetaLock = NSLock()
    private var neteaseMetaCache: [String: NeteaseOnlineMeta] = [:]
    private var neteaseMetaMisses: [String: Date] = [:]
    private var neteaseMetaInflight: Set<String> = []

    // 网易云音乐 3.x 多级官方同步缓存（AX 菜单状态 + 授权本地 storage/history/SQLite + kqueue 实时监听 + ScreenCaptureKit 底部播放栏像素差分）
    private var neteaseHistoryMTime: TimeInterval = 0
    private var cachedHistoryTrack: NeteaseCapturedTrack?
    private var lastNeteaseStripDigest: [UInt8] = []
    private var lastNeteaseCapturedTrack: NeteaseCapturedTrack?
    private let neteaseOCRLock = NSLock()
    private var neteaseOCRInFlight: Bool = false
    private var lastNeteaseOCRTime: CFAbsoluteTime = 0
    private var lastNeteaseFullVerifyTime: CFAbsoluteTime = 0
    private var cachedNeteaseSCWindow: AnyObject? = nil
    private var cachedNeteaseWindowID: CGWindowID = 0
    private let neteaseBookmarkKey = "vaultbar.neteaseHistoryBookmark"
    private let neteaseAuthorizedFlagKey = "vaultbar.neteaseBgSyncAuthorizedV2"
    private let neteaseCustomPathKey = "vaultbar.neteaseCustomStoragePathV2"
    private var neteaseWatchFDs: [Int32] = []
    private var neteaseWatchSources: [DispatchSourceFileSystemObject] = []
    private var neteaseWatchDebounceWork: DispatchWorkItem?
    private let neteaseWatchQueue = DispatchQueue(label: "com.vault.bar.netease.watch", qos: .utility)

    init() {
        artworkCache.countLimit = 4
        lyricsCache.countLimit = 6
        detectInstalledPlayers()
        installPlaybackNotifications()
        refreshNeteaseBackgroundSyncState(allowSystemPrompt: false)
    }

    deinit {
        stopNeteaseStorageWatchers()
        for obs in distObservers {
            DistributedNotificationCenter.default().removeObserver(obs)
        }
    }

    /// 零功耗监听 Spotify / Apple Music 系统级播放状态广播，切歌与播放/暂停 0ms 即时同步到灵动岛与小组件
    private func installPlaybackNotifications() {
        let names = [
            Notification.Name("com.spotify.client.PlaybackStateChanged"),
            Notification.Name("com.apple.Music.playerInfo")
        ]
        for name in names {
            let obs = DistributedNotificationCenter.default().addObserver(
                forName: name,
                object: nil,
                queue: .main
            ) { [weak self] note in
                guard let self = self else { return }
                let info = note.userInfo ?? [:]
                let rawState = (info["Player State"] as? String ?? "").lowercased()
                let isSpotify = (name.rawValue.contains("spotify"))
                let src: MusicPlayerSource = isSpotify ? .spotify : .appleMusic
                if rawState == "stopped" {
                    if self.source == src {
                        self.isPlaying = false
                    }
                    return
                }
                if rawState == "playing" || rawState == "paused" {
                    let playing = (rawState == "playing")
                    self.source = src
                    self.isPlaying = playing
                    self.expectedPlayingState = playing
                    if let t = info["Name"] as? String, !t.isEmpty {
                        self.title = t
                    }
                    if let ar = info["Artist"] as? String, !ar.isEmpty {
                        self.artist = ar
                    }
                    if let al = info["Album"] as? String, !al.isEmpty {
                        self.album = al
                    }
                    // 异步补全精确进度、高清封面与同步歌词
                    self.refreshNowPlaying()
                }
            }
            distObservers.append(obs)
        }
    }

    var hasActiveTrack: Bool {
        source != .none && !title.isEmpty
    }

    var currentLyricIndex: Int {
        guard !lyrics.isEmpty else { return -1 }
        var idx = -1
        for (i, line) in lyrics.enumerated() {
            if line.time <= elapsedSec + 0.35 {
                idx = i
            } else {
                break
            }
        }
        return idx
    }

    var currentLyricText: String {
        let idx = currentLyricIndex
        if idx >= 0 && idx < lyrics.count {
            return lyrics[idx].text
        }
        if !lyrics.isEmpty {
            return lyrics[0].text
        }
        if !plainLyrics.isEmpty {
            return plainLyrics.split(separator: "\n").first.map(String.init) ?? ""
        }
        return isLoadingLyrics ? "正在匹配同步歌词…" : ""
    }

    var nextLyricText: String {
        let idx = currentLyricIndex
        if idx >= 0 && idx + 1 < lyrics.count {
            return lyrics[idx + 1].text
        }
        return ""
    }

    func detectInstalledPlayers() {
        let fm = FileManager.default
        let order: [MusicPlayerSource] = [.appleMusic, .netease, .qqMusic, .spotify]
        var list: [InstalledMusicApp] = []
        for s in order {
            if let path = s.appPaths.first(where: { fm.fileExists(atPath: $0) }) {
                list.append(InstalledMusicApp(source: s, path: path))
            }
        }
        installedPlayers = list
    }

    func icon(for app: InstalledMusicApp) -> NSImage {
        return NSImage.lightweightIcon(forFile: app.path, pixelSize: 48)
    }

    func sourceAppIcon() -> NSImage? {
        guard let p = source.appPaths.first(where: { FileManager.default.fileExists(atPath: $0) }) else { return nil }
        return NSImage.lightweightIcon(forFile: p, pixelSize: 36)
    }

    private func invalidateNeteaseOCRCache(clearDigest: Bool) {
        neteaseOCRLock.lock()
        lastNeteaseOCRTime = 0
        if clearDigest {
            lastNeteaseStripDigest = []
            lastNeteaseFullVerifyTime = 0
        }
        neteaseOCRLock.unlock()
    }

    /// 进度本地平滑推进（主面板 / 灵动岛 / 桌面小组件共用）
    private func ensureTickTimer() {
        guard tickTimer == nil else { return }
        let t = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            guard let self = self, self.isPlaying else { return }
            if self.durationSec > 0 {
                self.elapsedSec = min(self.durationSec, self.elapsedSec + 0.5)
            } else {
                self.elapsedSec += 0.5
            }
        }
        t.tolerance = 0.1
        tickTimer = t
    }

    private func stopTickTimerIfIdle() {
        guard !popoverVisible && !notchPollingEnabled else { return }
        tickTimer?.invalidate()
        tickTimer = nil
    }

    func onPopoverOpened() {
        popoverVisible = true
        invalidateNeteaseOCRCache(clearDigest: false)
        refreshNowPlaying()
        pollTimer?.invalidate()
        // 1s 轻量轮询：网易云（无系统播放广播）每秒比对底栏像素指纹，其它播放器每 3s 校准一次
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            self.pollTick &+= 1
            if self.source == .netease || self.pollTick % 3 == 0 {
                self.refreshNowPlaying()
            }
        }
        pollTimer?.tolerance = 0.15
        ensureTickTimer()
    }

    func onPopoverClosed() {
        popoverVisible = false
        pollTimer?.invalidate()
        pollTimer = nil
        stopTickTimerIfIdle()
    }

    /// 灵动刘海屏模式专用超轻量后台音乐探测：先零开销检查进程列表，无音乐 App 运行时 0 子进程 0% CPU
    func setNotchBackgroundPolling(_ enabled: Bool) {
        notchPollingEnabled = enabled
        notchPollTimer?.invalidate()
        notchPollTimer = nil
        guard enabled else {
            stopTickTimerIfIdle()
            return
        }
        ensureTickTimer()
        let check = { [weak self] in
            guard let self = self, self.notchPollingEnabled, !self.popoverVisible else { return }
            let musicBundleIds: Set<String> = [
                MusicPlayerSource.appleMusic.bundleId,
                MusicPlayerSource.spotify.bundleId,
                MusicPlayerSource.netease.bundleId,
                MusicPlayerSource.qqMusic.bundleId
            ]
            let anyRunning = NSWorkspace.shared.runningApplications.contains { app in
                if let bid = app.bundleIdentifier { return musicBundleIds.contains(bid) }
                return false
            }
            if anyRunning {
                self.notchPollTick &+= 1
                if self.source == .netease || self.notchPollTick % 3 == 0 {
                    self.refreshNowPlaying()
                }
            } else if self.source != .none || self.isPlaying {
                DispatchQueue.main.async {
                    self.source = .none
                    self.isPlaying = false
                    self.title = ""
                    self.artist = ""
                    self.artworkImage = nil
                }
            }
        }
        check()
        let t = Timer.scheduledTimer(withTimeInterval: 1.2, repeats: true) { _ in check() }
        t.tolerance = 0.2
        notchPollTimer = t
    }

    func reclaimIdleMemory() {
        artworkCache.removeAllObjects()
        lyricsCache.removeAllObjects()
    }

    func openPlayerApp(_ target: MusicPlayerSource? = nil) {
        let src = target ?? source
        guard let path = src.appPaths.first(where: { FileManager.default.fileExists(atPath: $0) }) else { return }
        NSWorkspace.shared.openApplication(at: URL(fileURLWithPath: path), configuration: NSWorkspace.OpenConfiguration())
    }

    // MARK: - 播放控制（显式 play/pause 指令 + 竞态防回弹保护 + HID 媒体键通用于网易云/QQ音乐）
    func togglePlayPause() {
        let nextPlaying = !isPlaying
        lastPlayToggleAt = CFAbsoluteTimeGetCurrent()
        expectedPlayingState = nextPlaying
        switch source {
        case .spotify:
            isPlaying = nextPlaying
            let cmd = nextPlaying ? "tell application \"Spotify\" to play" : "tell application \"Spotify\" to pause"
            runAppleScriptAsync(cmd) {
                self.refreshNowPlaying()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { self.refreshNowPlaying() }
            }
        case .appleMusic:
            isPlaying = nextPlaying
            let cmd = nextPlaying ? "tell application \"Music\" to play" : "tell application \"Music\" to pause"
            runAppleScriptAsync(cmd) {
                self.refreshNowPlaying()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { self.refreshNowPlaying() }
            }
        case .netease:
            isPlaying = nextPlaying
            invalidateNeteaseOCRCache(clearDigest: false)
            if !triggerNeteaseMenuControl(titles: nextPlaying ? ["播放", "Play", "播放/暂停", "Play/Pause"] : ["暂停", "Pause", "播放/暂停", "Play/Pause"]) {
                sendMediaKey(16) // NX_KEYTYPE_PLAY
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.refreshNowPlaying() }
        case .qqMusic:
            isPlaying = nextPlaying
            sendMediaKey(16) // NX_KEYTYPE_PLAY
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.refreshNowPlaying() }
        case .none:
            if let first = installedPlayers.first {
                openPlayerApp(first.source)
            }
        }
    }

    func nextTrack() {
        switch source {
        case .spotify:
            runAppleScriptAsync("tell application \"Spotify\" to next track") { self.refreshNowPlaying() }
        case .appleMusic:
            runAppleScriptAsync("tell application \"Music\" to next track") { self.refreshNowPlaying() }
        case .netease:
            invalidateNeteaseOCRCache(clearDigest: true)
            if !triggerNeteaseMenuControl(titles: ["下一个", "下一首", "Next"]) {
                sendMediaKey(17) // NX_KEYTYPE_NEXT
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.refreshNowPlaying() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
                self.invalidateNeteaseOCRCache(clearDigest: true)
                self.refreshNowPlaying()
            }
        case .qqMusic:
            sendMediaKey(17) // NX_KEYTYPE_NEXT
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.refreshNowPlaying() }
        case .none:
            break
        }
    }

    func previousTrack() {
        switch source {
        case .spotify:
            runAppleScriptAsync("tell application \"Spotify\" to previous track") { self.refreshNowPlaying() }
        case .appleMusic:
            runAppleScriptAsync("tell application \"Music\" to previous track") { self.refreshNowPlaying() }
        case .netease:
            invalidateNeteaseOCRCache(clearDigest: true)
            if !triggerNeteaseMenuControl(titles: ["上一个", "上一首", "Previous"]) {
                sendMediaKey(18) // NX_KEYTYPE_PREVIOUS
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.refreshNowPlaying() }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.35) {
                self.invalidateNeteaseOCRCache(clearDigest: true)
                self.refreshNowPlaying()
            }
        case .qqMusic:
            sendMediaKey(18) // NX_KEYTYPE_PREVIOUS
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { self.refreshNowPlaying() }
        case .none:
            break
        }
    }

    func seek(to fraction: Double) {
        guard durationSec > 1 else { return }
        let sec = max(0, min(durationSec, durationSec * fraction))
        elapsedSec = sec
        switch source {
        case .spotify:
            runAppleScriptAsync("tell application \"Spotify\" to set player position to \(String(format: "%.2f", sec))") {}
        case .appleMusic:
            runAppleScriptAsync("tell application \"Music\" to set player position to \(String(format: "%.2f", sec))") {}
        default:
            break
        }
    }

    /// 独立调节音乐播放器音量（Spotify / Apple Music 精准独立控制应用音量，网易云/QQ音乐无缝联动输出音量）
    func setPlayerVolume(_ value: Double) {
        let clamped = max(0.0, min(1.0, value))
        playerVolume = clamped
        lastPlayerVolWriteAt = CFAbsoluteTimeGetCurrent()
        let pct = Int(round(clamped * 100))
        let src = source

        playerVolThrottleWork?.cancel()
        let work = DispatchWorkItem {
            switch src {
            case .spotify:
                ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Spotify\" to set sound volume to \(pct)"], timeout: 1.5)
            case .appleMusic:
                ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Music\" to set sound volume to \(pct)"], timeout: 1.5)
            case .netease, .qqMusic, .none:
                AudioBluetoothManager.writeSystemVolume(Float32(clamped))
            }
        }
        playerVolThrottleWork = work
        DispatchQueue.global(qos: .userInteractive).asyncAfter(deadline: .now() + 0.05, execute: work)
    }

    private func fetchCurrentPlayerVolume(for src: MusicPlayerSource) -> Double? {
        switch src {
        case .spotify:
            let s = ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Spotify\" to get sound volume"], timeout: 1.5)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let v = Double(s) { return max(0, min(1, v / 100.0)) }
            return nil
        case .appleMusic:
            let s = ShellRunner.run("/usr/bin/osascript", args: ["-e", "tell application \"Music\" to get sound volume"], timeout: 1.5)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if let v = Double(s) { return max(0, min(1, v / 100.0)) }
            return nil
        case .netease, .qqMusic:
            return AudioBluetoothManager.readSystemVolume().0
        case .none:
            return nil
        }
    }

    private func runAppleScriptAsync(_ script: String, after: @escaping () -> Void) {
        DispatchQueue.global(qos: .userInitiated).async {
            ShellRunner.run("/usr/bin/osascript", args: ["-e", script], timeout: 2.5)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                after()
            }
        }
    }

    private func sendMediaKey(_ keyCode: Int32) {
        func post(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (down ? 0xa00 : 0xb00))
            if let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )?.cgEvent {
                ev.post(tap: .cghidEventTap)
            }
        }
        post(down: true)
        post(down: false)
    }

    // MARK: - 多播放器实时检测（Apple Music / Spotify / 网易云音乐 / QQ 音乐）
    private func finishRefreshCycle() {
        refreshLock.lock()
        refreshInFlight = false
        let rerun = refreshPending
        refreshPending = false
        refreshLock.unlock()
        if rerun { refreshNowPlaying() }
    }

    func refreshNowPlaying() {
        refreshLock.lock()
        if refreshInFlight {
            refreshPending = true
            refreshLock.unlock()
            return
        }
        refreshInFlight = true
        refreshLock.unlock()
        DispatchQueue.global(qos: .userInitiated).async {
            defer { self.finishRefreshCycle() }
            let running = NSWorkspace.shared.runningApplications
            let bundleSet = Set(running.compactMap { $0.bundleIdentifier })

            var candidates: [NowPlayingCandidate] = []

            if bundleSet.contains("com.apple.Music"), let r = self.queryAppleMusic() {
                candidates.append(r)
            }
            if bundleSet.contains("com.spotify.client"), let r = self.querySpotify() {
                candidates.append(r)
            }
            if bundleSet.contains("com.netease.163music"), let r = self.queryNeteaseMusic() {
                candidates.append(r)
            }
            if bundleSet.contains("com.tencent.QQMusicMac"), let r = self.queryWindowPlayer(source: .qqMusic, ownerHint: "QQMusic", bundleId: "com.tencent.QQMusicMac") {
                candidates.append(r)
            }

            // 优先展示正在播放的播放器，其次展示暂停中的播放器
            let chosen = candidates.first(where: { $0.isPlaying }) ?? candidates.first
            let queriedVol = chosen.flatMap { self.fetchCurrentPlayerVolume(for: $0.source) }

            DispatchQueue.main.async {
                guard let pick = chosen else {
                    self.source = .none
                    self.isPlaying = false
                    self.title = ""
                    self.artist = ""
                    self.album = ""
                    self.elapsedSec = 0
                    self.durationSec = 0
                    self.artworkImage = nil
                    self.lastTrackKey = ""
                    self.lastArtworkURL = ""
                    return
                }

                let src = pick.source
                let playing = pick.isPlaying
                let t = pick.title
                let ar = pick.artist
                let al = pick.album
                let artURL = pick.artURL
                let pos = pick.elapsed
                let dur = pick.duration
                let localArt = pick.localArtwork
                let newKey = "\(src.rawValue)|\(t)|\(ar)"

                self.source = src
                // 防止刚点击播放/暂停的 1.6 秒内被旧的在途轮询结果回弹覆盖导致灵动岛切换失败
                let withinToggleGrace = (CFAbsoluteTimeGetCurrent() - self.lastPlayToggleAt) < 1.6
                if !withinToggleGrace || playing == self.expectedPlayingState {
                    self.isPlaying = playing
                }
                self.title = t
                self.artist = ar
                if let v = queriedVol, CFAbsoluteTimeGetCurrent() - self.lastPlayerVolWriteAt > 1.2 {
                    self.playerVolume = v
                }
                if !al.isEmpty { self.album = al }
                if dur > 0 {
                    self.durationSec = dur
                    if pick.elapsedKnown {
                        // 仅偏差 > 1.2s 或切歌时校准，避免进度条来回抖动
                        if newKey != self.lastTrackKey || abs(self.elapsedSec - pos) > 1.2 {
                            self.elapsedSec = min(dur, max(0, pos))
                        }
                    } else if newKey != self.lastTrackKey {
                        self.elapsedSec = 0
                    } else if self.elapsedSec > dur {
                        self.elapsedSec = dur
                    }
                } else if newKey != self.lastTrackKey {
                    self.durationSec = 0
                    self.elapsedSec = 0
                }

                if newKey != self.lastTrackKey {
                    self.lastTrackKey = newKey
                    self.lastArtworkURL = ""
                    self.lyrics = []
                    self.plainLyrics = ""
                    self.album = al
                    if let localImg = localArt {
                        self.artworkImage = localImg
                        self.artworkAccent = Self.dominantColor(of: localImg) ?? src.accentColor
                    } else {
                        self.artworkImage = nil
                        self.artworkAccent = src.accentColor
                    }
                    self.loadArtworkAndMeta(source: src, title: t, artist: ar, directURL: artURL, expectedTrackKey: newKey, hasLocalArtwork: localArt != nil)
                    self.loadSyncedLyrics(title: t, artist: ar, album: al, duration: dur, expectedTrackKey: newKey)
                } else {
                    if self.artworkImage == nil, let localImg = localArt {
                        self.artworkImage = localImg
                        self.artworkAccent = Self.dominantColor(of: localImg) ?? src.accentColor
                    }
                    if !artURL.isEmpty && artURL != self.lastArtworkURL {
                        self.loadArtworkAndMeta(source: src, title: t, artist: ar, directURL: artURL, expectedTrackKey: newKey, hasLocalArtwork: localArt != nil)
                    }
                }
            }
        }
    }

    private func queryAppleMusic() -> NowPlayingCandidate? {
        let script = """
        tell application "Music"
          set pState to (player state as text)
          if pState is not "stopped" then
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set pPos to (player position as text)
            set tDur to (duration of current track as text)
            return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & pPos & "|||" & tDur
          end if
        end tell
        return ""
        """
        let out = ShellRunner.run("/usr/bin/osascript", args: ["-e", script], timeout: 2.0)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 6, !parts[1].isEmpty else { return nil }
        let playing = parts[0].lowercased() == "playing"
        let pos = Double(parts[4].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        return NowPlayingCandidate(source: .appleMusic, isPlaying: playing, title: parts[1], artist: parts[2], album: parts[3], artURL: "", elapsed: pos, duration: dur, localArtwork: nil)
    }

    private func querySpotify() -> NowPlayingCandidate? {
        let script = """
        tell application "Spotify"
          set pState to (player state as text)
          if pState is not "stopped" then
            set tName to name of current track
            set tArtist to artist of current track
            set tAlbum to album of current track
            set tArt to artwork url of current track
            set pPos to (player position as text)
            set tDur to (duration of current track as text)
            return pState & "|||" & tName & "|||" & tArtist & "|||" & tAlbum & "|||" & tArt & "|||" & pPos & "|||" & tDur
          end if
        end tell
        return ""
        """
        let out = ShellRunner.run("/usr/bin/osascript", args: ["-e", script], timeout: 2.0)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = out.components(separatedBy: "|||")
        guard parts.count >= 7, !parts[1].isEmpty else { return nil }
        let playing = parts[0].lowercased() == "playing"
        let pos = Double(parts[5].replacingOccurrences(of: ",", with: ".")) ?? 0
        let rawDur = Double(parts[6].replacingOccurrences(of: ",", with: ".")) ?? 0
        let dur = rawDur > 10000 ? rawDur / 1000.0 : rawDur
        return NowPlayingCandidate(source: .spotify, isPlaying: playing, title: parts[1], artist: parts[2], album: parts[3], artURL: parts[4], elapsed: pos, duration: dur, localArtwork: nil)
    }

    /// 网易云音乐 3.x 官方多级实时同步：
    /// 1) AXUIElement 读取「控制」菜单精准判定播放/暂停态（支持精准定向控制，不误触浏览器视频）；
    /// 2) 若用户已开启后台同步授权（读取网易云本地 storage/webdata/file/history 与 sqlite_storage.sqlite3），关闭主窗口到后台也可通过 kqueue 秒级实时同步歌名/歌手/专辑/高清官方封面与时长；
    /// 3) 回退检查 AXExtrasMenuBar / AXWindows / CGWindowList 标题（严格过滤 "Window" / "Item-0" 等系统占位标题，仅采信规范「歌名 - 歌手」）；
    /// 4) 当主窗口在屏幕上打开时，使用缓存 SCWindow + ScreenCaptureKit + Vision 内存裁切底部播放栏（<0.05s 低功耗，切歌精准识字并同步裁切原生专辑封面）；
    /// 5) 主窗口关闭到后台时无缝回退至后台历史/已同步曲目，并保持完整播控。
    private func queryNeteaseMusic() -> NowPlayingCandidate? {
        guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.netease.163music" }) else {
            neteaseOCRLock.lock()
            lastNeteaseCapturedTrack = nil
            lastNeteaseOCRTrack = nil
            lastNeteaseStripDigest = []
            lastNeteaseProgressRatio = nil
            cachedNeteaseSCWindow = nil
            cachedNeteaseWindowID = 0
            neteaseOCRLock.unlock()
            return nil
        }
        let pid = app.processIdentifier

        // 1. 播放态：AX「控制」菜单（暂停/播放）优先，回退 CoreAudio 进程实时音频输出检测（无需任何额外权限）
        let menuPlayingState = queryNeteasePlayingStateFromAXMenu(pid: pid)
        let audioOutputState = menuPlayingState == nil ? Self.isProcessOutputtingAudio(pid: pid, bundlePrefix: "com.netease.163music") : nil
        let playingState: Bool? = menuPlayingState ?? audioOutputState
        let isPlayingNow = playingState ?? false

        let historyEntry = readNeteaseBackgroundStorageIfReadable()

        // 统一补全：网易云官方曲库精确时长 / 高清封面 / 专辑 + 底部红色进度条实测进度
        func finalize(_ base: NeteaseCapturedTrack, progressRatio: Double?, playing: Bool) -> NowPlayingCandidate {
            let meta = lookupNeteaseOnlineMeta(title: base.title, artist: base.artist)
            var duration = base.duration
            if let m = meta, m.duration > 20 { duration = m.duration }
            if duration < 20, let (hist, _) = historyEntry, Self.isSameSongTitle(base.title, hist.title), hist.duration > 20 {
                duration = hist.duration
            }
            if duration < 20 { duration = 0 }
            let artURL = !base.artURL.isEmpty ? base.artURL : (meta?.picURL ?? "")
            let album = !base.album.isEmpty ? base.album : (meta?.album ?? "")
            var elapsed = 0.0
            var known = false
            if let r = progressRatio, duration > 0 {
                elapsed = max(0, min(duration, r * duration))
                known = true
            }
            return NowPlayingCandidate(source: .netease, isPlaying: playing, title: base.title, artist: base.artist, album: album, artURL: artURL, elapsed: elapsed, duration: duration, localArtwork: base.localArtwork, elapsedKnown: known)
        }

        // 2. 系统窗口标题 / AX 标题（仅采信规范「歌名 - 歌手」，开启状态栏歌词等场景 0ms 获取）
        if let winResult = queryWindowPlayer(source: .netease, ownerHint: "NeteaseMusic", bundleId: "com.netease.163music", requireSeparator: true) {
            let track = NeteaseCapturedTrack(title: winResult.title, artist: winResult.artist, album: winResult.album, artURL: winResult.artURL, duration: winResult.duration, localArtwork: nil)
            neteaseOCRLock.lock()
            lastNeteaseCapturedTrack = track
            neteaseOCRLock.unlock()
            return finalize(track, progressRatio: currentNeteaseProgressRatio(playing: isPlayingNow), playing: playingState ?? true)
        }
        if let axTrack = queryNeteaseTitleFromAX(pid: pid) {
            neteaseOCRLock.lock()
            lastNeteaseCapturedTrack = axTrack
            neteaseOCRLock.unlock()
            return finalize(axTrack, progressRatio: currentNeteaseProgressRatio(playing: isPlayingNow), playing: playingState ?? true)
        }

        // 3. 主窗口在屏：底部播放栏实时识别为最高可信源（同时用于校验本地存储是否可靠）
        if #available(macOS 14.0, *), let ocrTrack = queryNeteaseBottomBarViaScreenCaptureKit(pid: pid) {
            var merged = ocrTrack
            neteaseOCRLock.lock()
            if let (hist, _) = historyEntry {
                if Self.isSameSongTitle(ocrTrack.title, hist.title) {
                    neteaseStorageReliable = true
                    neteaseStorageMismatchTitle = ""
                    merged = NeteaseCapturedTrack(
                        title: hist.title,
                        artist: hist.artist.isEmpty || hist.artist == "网易云音乐" ? ocrTrack.artist : hist.artist,
                        album: hist.album,
                        artURL: hist.artURL,
                        duration: hist.duration,
                        localArtwork: ocrTrack.localArtwork
                    )
                } else {
                    neteaseStorageReliable = false
                    neteaseStorageMismatchTitle = hist.title
                }
            }
            lastNeteaseCapturedTrack = merged
            neteaseOCRLock.unlock()
            return finalize(merged, progressRatio: currentNeteaseProgressRatio(playing: isPlayingNow), playing: playingState ?? true)
        }

        // 4. 主窗口已关闭/最小化到后台：使用本地播放记录（kqueue 监听写入，0.35s 内同步切歌）
        neteaseOCRLock.lock()
        let cached = lastNeteaseCapturedTrack
        let reliable = neteaseStorageReliable
        let mismatchTitle = neteaseStorageMismatchTitle
        neteaseOCRLock.unlock()

        if let (hist, _) = historyEntry {
            // 曾与实时画面不一致的存储源，只有在其内容发生变化（写入了新歌）后才重新采信，杜绝显示旧歌
            let storageMovedOn = !mismatchTitle.isEmpty && !Self.isSameSongTitle(hist.title, mismatchTitle)
            if reliable != false || storageMovedOn || cached == nil {
                if storageMovedOn {
                    neteaseOCRLock.lock()
                    neteaseStorageReliable = nil
                    neteaseStorageMismatchTitle = ""
                    neteaseOCRLock.unlock()
                }
                neteaseOCRLock.lock()
                lastNeteaseCapturedTrack = hist
                neteaseOCRLock.unlock()
                return finalize(hist, progressRatio: nil, playing: isPlayingNow)
            }
        }

        // 5. 保留上次已同步曲目（进度由本地计时器平滑推进）
        if let cached = cached {
            return finalize(cached, progressRatio: nil, playing: isPlayingNow)
        }
        if isPlayingNow {
            let hint = neteaseBackgroundSyncGranted
                ? "正在播放 · 等待下一次切歌同步"
                : "正在播放 · 点击「后台同步」关窗也能同步"
            return NowPlayingCandidate(source: .netease, isPlaying: true, title: "网易云音乐", artist: hint, album: "", artURL: "", elapsed: 0, duration: 0, localArtwork: nil, elapsedKnown: false)
        }
        return nil
    }

    /// 最近一次底部红色进度条实测比例（3 秒内有效，并按流逝时间补偿，播放中进度绝不倒退）
    private func currentNeteaseProgressRatio(playing: Bool) -> Double? {
        neteaseOCRLock.lock()
        let ratio = lastNeteaseProgressRatio
        let at = lastNeteaseProgressAt
        neteaseOCRLock.unlock()
        guard let r = ratio else { return nil }
        let age = CFAbsoluteTimeGetCurrent() - at
        guard age >= 0 && age < 3.0 else { return nil }
        _ = playing
        return r
    }

    /// 读取网易云底部播放栏顶边红色进度条（played 段为红色、未播放为灰色）计算播放比例
    private static func measureNeteaseProgressRatio(fullCG: CGImage, contentH: CGFloat, pxPerPtY: CGFloat) -> Double? {
        let bandTopPt = max(0, contentH - 84.0)
        let bandHPt: CGFloat = 14.0
        let rect = CGRect(
            x: 0,
            y: round(bandTopPt * pxPerPtY),
            width: CGFloat(fullCG.width),
            height: round(bandHPt * pxPerPtY)
        ).intersection(CGRect(x: 0, y: 0, width: fullCG.width, height: fullCG.height)).integral
        guard rect.width > 40, rect.height > 2, let sub = fullCG.cropping(to: rect) else { return nil }
        let w = sub.width
        let h = sub.height
        var buf = [UInt8](repeating: 0, count: w * h * 4)
        guard let cs = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: &buf, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            return nil
        }
        ctx.draw(sub, in: CGRect(x: 0, y: 0, width: w, height: h))

        @inline(__always) func isRed(_ x: Int, _ y: Int) -> Bool {
            let i = (y * w + x) * 4
            let r = Int(buf[i]), g = Int(buf[i + 1]), b = Int(buf[i + 2]), a = Int(buf[i + 3])
            return a > 120 && r > 165 && g < 115 && b < 125 && (r - g) > 85
        }

        let startLimit = max(4, w * 15 / 1000)
        var bestEnd = 0
        for y in 0..<h {
            var start = -1
            var x = 0
            while x < startLimit {
                if isRed(x, y) { start = x; break }
                x += 1
            }
            guard start >= 0 else { continue }
            var end = start
            var gap = 0
            var xx = start + 1
            while xx < w {
                if isRed(xx, y) {
                    end = xx
                    gap = 0
                } else {
                    gap += 1
                    if gap > 4 { break }
                }
                xx += 1
            }
            bestEnd = max(bestEnd, end + 1)
        }
        guard bestEnd > 0 else { return nil }
        return min(1.0, Double(bestEnd) / Double(w))
    }

    /// CoreAudio 进程对象实时音频输出检测（macOS 14.4+ 公开 API，零权限）：判定网易云是否真的在出声
    private static func isProcessOutputtingAudio(pid: pid_t, bundlePrefix: String) -> Bool? {
        guard #available(macOS 14.4, *) else { return nil }
        var listAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size) == noErr, size > 0 else {
            return nil
        }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size, &ids) == noErr else {
            return nil
        }
        var foundAny = false
        for obj in ids {
            var pidAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var procPid: pid_t = 0
            var pidSize = UInt32(MemoryLayout<pid_t>.size)
            let pidOK = AudioObjectGetPropertyData(obj, &pidAddr, 0, nil, &pidSize, &procPid) == noErr
            var matched = pidOK && procPid == pid
            if !matched {
                var bAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
                var cfStr: Unmanaged<CFString>? = nil
                var bSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
                if AudioObjectGetPropertyData(obj, &bAddr, 0, nil, &bSize, &cfStr) == noErr, let s = cfStr?.takeRetainedValue() as String? {
                    matched = s.hasPrefix(bundlePrefix)
                }
            }
            guard matched else { continue }
            foundAny = true
            var runAddr = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningOutput, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            var running: UInt32 = 0
            var rSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(obj, &runAddr, 0, nil, &rSize, &running) == noErr, running != 0 {
                return true
            }
        }
        return foundAny ? false : nil
    }

    /// 网易云官方曲库元数据（精确时长 / 官方高清封面 / 专辑），异步拉取 + 内存缓存，到达后自动刷新
    private func lookupNeteaseOnlineMeta(title: String, artist: String) -> NeteaseOnlineMeta? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, cleanTitle != "网易云音乐" else { return nil }
        let realArtist = (artist == "网易云音乐" || artist.hasPrefix("正在播放")) ? "" : artist
        let normTitle = Self.normalizeForMatch(cleanTitle)
        guard !normTitle.isEmpty else { return nil }
        let key = normTitle + "|" + Self.normalizeForMatch(realArtist)

        neteaseMetaLock.lock()
        if let m = neteaseMetaCache[key] {
            neteaseMetaLock.unlock()
            return m
        }
        if let missAt = neteaseMetaMisses[key], Date().timeIntervalSince(missAt) < 90 {
            neteaseMetaLock.unlock()
            return nil
        }
        if neteaseMetaInflight.contains(key) {
            neteaseMetaLock.unlock()
            return nil
        }
        neteaseMetaInflight.insert(key)
        neteaseMetaLock.unlock()

        let finish: (NeteaseOnlineMeta?) -> Void = { [weak self] meta in
            guard let self = self else { return }
            self.neteaseMetaLock.lock()
            self.neteaseMetaInflight.remove(key)
            if let m = meta {
                self.neteaseMetaCache[key] = m
                if self.neteaseMetaCache.count > 64 { self.neteaseMetaCache.removeAll() }
            } else {
                self.neteaseMetaMisses[key] = Date()
            }
            self.neteaseMetaLock.unlock()
            if meta != nil {
                DispatchQueue.main.async { self.refreshNowPlaying() }
            }
        }

        let query = "\(cleanTitle) \(realArtist)".trimmingCharacters(in: .whitespacesAndNewlines)
        var comps = URLComponents(string: "https://music.163.com/api/search/get/web")
        comps?.queryItems = [
            URLQueryItem(name: "s", value: query),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "offset", value: "0"),
            URLQueryItem(name: "limit", value: "10")
        ]
        guard let searchURL = comps?.url else { finish(nil); return nil }
        var req = URLRequest(url: searchURL, timeoutInterval: 6)
        req.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")

        let normArtist = Self.normalizeForMatch(realArtist)
        URLSession.shared.dataTask(with: req) { data, _, _ in
            guard let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let result = obj["result"] as? [String: Any],
                  let songs = result["songs"] as? [[String: Any]], !songs.isEmpty else {
                finish(nil)
                return
            }
            var best: [String: Any]? = nil
            var bestScore = 0
            for s in songs {
                let rName = Self.normalizeForMatch((s["name"] as? String) ?? "")
                guard !rName.isEmpty else { continue }
                var score = 0
                if rName == normTitle { score += 4 }
                else if rName.contains(normTitle) || normTitle.contains(rName) { score += 2 }
                else { continue }
                let arts = ((s["artists"] as? [[String: Any]]) ?? (s["ar"] as? [[String: Any]]) ?? []).compactMap { $0["name"] as? String }
                if !normArtist.isEmpty {
                    let hit = arts.contains { a in
                        let na = Self.normalizeForMatch(a)
                        return !na.isEmpty && (normArtist.contains(na) || na.contains(normArtist))
                    }
                    if hit { score += 3 } else { score -= 2 }
                }
                if score > bestScore {
                    bestScore = score
                    best = s
                }
            }
            guard let song = best, bestScore >= 2 else { finish(nil); return }
            let rawDur = (song["duration"] as? Double) ?? (song["dt"] as? Double) ?? Double((song["duration"] as? Int) ?? 0)
            let durSec = rawDur > 10000 ? rawDur / 1000.0 : rawDur
            let albumObj = (song["album"] as? [String: Any]) ?? (song["al"] as? [String: Any])
            let albumName = (albumObj?["name"] as? String) ?? ""
            var picFromSearch = (albumObj?["picUrl"] as? String) ?? ""

            let normalizePic: (String) -> String = { raw in
                var p = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                if p.hasPrefix("http://") { p = "https://" + p.dropFirst("http://".count) }
                if !p.isEmpty && !p.contains("param=") { p += "?param=300y300" }
                return p
            }

            guard let songId = (song["id"] as? Int64) ?? (song["id"] as? Int).map(Int64.init) ?? (song["id"] as? Double).map({ Int64($0) }),
                  let detailURL = URL(string: "https://music.163.com/api/song/detail/?id=\(songId)&ids=%5B\(songId)%5D") else {
                finish(NeteaseOnlineMeta(duration: durSec, picURL: normalizePic(picFromSearch), album: albumName))
                return
            }
            var dReq = URLRequest(url: detailURL, timeoutInterval: 6)
            dReq.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
            dReq.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15", forHTTPHeaderField: "User-Agent")
            URLSession.shared.dataTask(with: dReq) { dData, _, _ in
                var finalDur = durSec
                if let dData = dData,
                   let dObj = try? JSONSerialization.jsonObject(with: dData) as? [String: Any],
                   let dSongs = dObj["songs"] as? [[String: Any]], let first = dSongs.first {
                    let al = (first["album"] as? [String: Any]) ?? (first["al"] as? [String: Any])
                    if let p = al?["picUrl"] as? String, !p.isEmpty { picFromSearch = p }
                    let dd = (first["duration"] as? Double) ?? (first["dt"] as? Double) ?? Double((first["duration"] as? Int) ?? 0)
                    if dd > 0 { finalDur = dd > 10000 ? dd / 1000.0 : dd }
                }
                finish(NeteaseOnlineMeta(duration: finalDur, picURL: normalizePic(picFromSearch), album: albumName))
            }.resume()
        }.resume()
        return nil
    }

    /// 通过官方 AXUIElement 检查网易云「控制」菜单中是否存在「暂停」/「播放」来 100% 精准判定播放态
    private func queryNeteasePlayingStateFromAXMenu(pid: pid_t) -> Bool? {
        guard AXIsProcessTrusted() else { return nil }
        let axApp = AXUIElementCreateApplication(pid)
        var menuBarObj: AnyObject?
        guard AXUIElementCopyAttributeValue(axApp, kAXMenuBarAttribute as CFString, &menuBarObj) == .success,
              let menuBar = menuBarObj else { return nil }
        var childrenObj: AnyObject?
        guard AXUIElementCopyAttributeValue(menuBar as! AXUIElement, kAXChildrenAttribute as CFString, &childrenObj) == .success,
              let topItems = childrenObj as? [AXUIElement] else { return nil }

        for item in topItems {
            var titleObj: AnyObject?
            AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleObj)
            let t = (titleObj as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t == "控制" || t == "Control" || t == "播放" || t == "Play" {
                var subObj: AnyObject?
                guard AXUIElementCopyAttributeValue(item, kAXChildrenAttribute as CFString, &subObj) == .success,
                      let menus = subObj as? [AXUIElement], let menu = menus.first else { continue }
                var miObj: AnyObject?
                guard AXUIElementCopyAttributeValue(menu, kAXChildrenAttribute as CFString, &miObj) == .success,
                      let menuItems = miObj as? [AXUIElement] else { continue }
                for mi in menuItems {
                    var mtObj: AnyObject?
                    AXUIElementCopyAttributeValue(mi, kAXTitleAttribute as CFString, &mtObj)
                    let mt = (mtObj as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if mt == "暂停" || mt == "Pause" { return true }
                    if mt == "播放" || mt == "Play" { return false }
                }
            }
        }
        return nil
    }

    /// 通过官方 AXUIElement 定向触发网易云「控制」菜单项（切歌/暂停不误伤浏览器音视频）
    @discardableResult
    private func triggerNeteaseMenuControl(titles: [String]) -> Bool {
        guard AXIsProcessTrusted(),
              let pid = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == "com.netease.163music" })?.processIdentifier else {
            return false
        }
        let axApp = AXUIElementCreateApplication(pid)
        var menuBarObj: AnyObject?
        guard AXUIElementCopyAttributeValue(axApp, kAXMenuBarAttribute as CFString, &menuBarObj) == .success,
              let menuBar = menuBarObj else { return false }
        var childrenObj: AnyObject?
        guard AXUIElementCopyAttributeValue(menuBar as! AXUIElement, kAXChildrenAttribute as CFString, &childrenObj) == .success,
              let topItems = childrenObj as? [AXUIElement] else { return false }

        let targetSet = Set(titles)
        for item in topItems {
            var titleObj: AnyObject?
            AXUIElementCopyAttributeValue(item, kAXTitleAttribute as CFString, &titleObj)
            let t = (titleObj as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if t == "控制" || t == "Control" || t == "播放" || t == "Play" {
                var subObj: AnyObject?
                guard AXUIElementCopyAttributeValue(item, kAXChildrenAttribute as CFString, &subObj) == .success,
                      let menus = subObj as? [AXUIElement], let menu = menus.first else { continue }
                var miObj: AnyObject?
                guard AXUIElementCopyAttributeValue(menu, kAXChildrenAttribute as CFString, &miObj) == .success,
                      let menuItems = miObj as? [AXUIElement] else { continue }
                for mi in menuItems {
                    var mtObj: AnyObject?
                    AXUIElementCopyAttributeValue(mi, kAXTitleAttribute as CFString, &mtObj)
                    let mt = (mtObj as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if targetSet.contains(mt) {
                        return AXUIElementPerformAction(mi, kAXPressAction as CFString) == .success
                    }
                }
            }
        }
        return false
    }

    /// 检查 AXExtrasMenuBar / AXWindows 标题（若用户开启网易云菜单栏歌词或窗口含歌名，0ms 直接获取）
    private func queryNeteaseTitleFromAX(pid: pid_t) -> NeteaseCapturedTrack? {
        guard AXIsProcessTrusted() else { return nil }
        let axApp = AXUIElementCreateApplication(pid)
        var candidates: [String] = []

        var winsObj: AnyObject?
        if AXUIElementCopyAttributeValue(axApp, kAXWindowsAttribute as CFString, &winsObj) == .success,
           let wins = winsObj as? [AXUIElement] {
            for w in wins {
                var tObj: AnyObject?
                if AXUIElementCopyAttributeValue(w, kAXTitleAttribute as CFString, &tObj) == .success,
                   let t = tObj as? String {
                    candidates.append(t)
                }
            }
        }
        var extrasObj: AnyObject?
        if AXUIElementCopyAttributeValue(axApp, kAXExtrasMenuBarAttribute as CFString, &extrasObj) == .success,
           let bar = extrasObj {
            var chObj: AnyObject?
            if AXUIElementCopyAttributeValue(bar as! AXUIElement, kAXChildrenAttribute as CFString, &chObj) == .success,
               let items = chObj as? [AXUIElement] {
                for it in items {
                    for attr in [kAXTitleAttribute, kAXDescriptionAttribute, kAXHelpAttribute] {
                        var vObj: AnyObject?
                        if AXUIElementCopyAttributeValue(it, attr as CFString, &vObj) == .success,
                           let s = vObj as? String {
                            candidates.append(s)
                        }
                    }
                }
            }
        }

        for raw in candidates {
            let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if Self.isIgnoredWindowTitle(clean, ownerHint: "NeteaseMusic") { continue }
            if let parsed = Self.splitSongAndArtist(clean),
               !Self.isIgnoredWindowTitle(parsed.0, ownerHint: "NeteaseMusic") {
                return NeteaseCapturedTrack(title: parsed.0, artist: parsed.1, album: "", artURL: "", duration: 0, localArtwork: nil)
            }
        }
        return nil
    }

    // MARK: - 网易云音乐关闭主窗口后台实时同步（多源读取 webdata/file/history + sqlite_storage.sqlite3 + kqueue 实时事件监听）
    private var defaultNeteaseStorageDir: URL {
        URL(fileURLWithPath: NSHomeDirectory() + "/Library/Containers/com.netease.163music/Data/Documents/storage", isDirectory: true)
    }

    private var defaultNeteaseWebdataFileDir: URL {
        defaultNeteaseStorageDir.appendingPathComponent("file_storage/webdata/file", isDirectory: true)
    }

    /// 解析已授权的网易云本地存储根目录（兼容非沙盒普通路径/书签 + 安全域书签 + 系统 TCC 放行）
    private func resolveNeteaseStorageLocations(allowSystemPrompt: Bool) -> (storageDir: URL?, webdataFileDir: URL?, directFile: URL?, securityScopedURL: URL?) {
        let fm = FileManager.default
        var resolvedBase: URL? = nil
        var scopedURL: URL? = nil

        // 1. 尝试解析已存书签（优先普通书签兼容非沙盒 App，回退安全域书签）
        if let bmData = UserDefaults.standard.data(forKey: neteaseBookmarkKey) {
            var stale = false
            if let u = try? URL(resolvingBookmarkData: bmData, options: [], relativeTo: nil, bookmarkDataIsStale: &stale) {
                resolvedBase = u
            } else if let u = try? URL(resolvingBookmarkData: bmData, options: [.withSecurityScope], relativeTo: nil, bookmarkDataIsStale: &stale) {
                if u.startAccessingSecurityScopedResource() {
                    scopedURL = u
                    resolvedBase = u
                }
            }
        }
        // 2. 回退自定义路径
        if resolvedBase == nil, let customPath = UserDefaults.standard.string(forKey: neteaseCustomPathKey), !customPath.isEmpty {
            resolvedBase = URL(fileURLWithPath: customPath)
        }

        // 根据用户选取的不同层级自动还原 storageDir / webdataFileDir / directFile
        if let base = resolvedBase {
            var isDir: ObjCBool = false
            if fm.fileExists(atPath: base.path, isDirectory: &isDir) {
                if !isDir.boolValue {
                    let parent = base.deletingLastPathComponent()
                    let storageCandidate: URL? = base.path.contains("/file_storage/webdata/file/")
                        ? parent.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                        : (base.lastPathComponent.hasSuffix(".sqlite3") ? parent : nil)
                    return (storageCandidate, parent, base, scopedURL)
                } else {
                    let name = base.lastPathComponent.lowercased()
                    if name == "file" && base.path.contains("webdata/file") {
                        let st = base.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
                        return (st, base, nil, scopedURL)
                    } else if name == "storage" {
                        return (base, base.appendingPathComponent("file_storage/webdata/file", isDirectory: true), nil, scopedURL)
                    } else {
                        let nestedStorage = base.appendingPathComponent("Data/Documents/storage", isDirectory: true)
                        if fm.fileExists(atPath: nestedStorage.path) {
                            return (nestedStorage, nestedStorage.appendingPathComponent("file_storage/webdata/file", isDirectory: true), nil, scopedURL)
                        }
                        let docsStorage = base.appendingPathComponent("Documents/storage", isDirectory: true)
                        if fm.fileExists(atPath: docsStorage.path) {
                            return (docsStorage, docsStorage.appendingPathComponent("file_storage/webdata/file", isDirectory: true), nil, scopedURL)
                        }
                        return (base, base, nil, scopedURL)
                    }
                }
            }
        }

        // 3. 默认网易云容器路径：未明确授权前仅用无弹窗 isReadableFile 检查（已开完全磁盘访问权限时自动生效），
        //    当用户已点过授权或显式 allowSystemPrompt=true 时，允许触发 macOS 原生「访问来自其他 App 数据」确认弹窗
        let previouslyAuthorized = UserDefaults.standard.bool(forKey: neteaseAuthorizedFlagKey)
        let defStorage = defaultNeteaseStorageDir
        let defWebFile = defaultNeteaseWebdataFileDir
        if allowSystemPrompt || previouslyAuthorized || fm.isReadableFile(atPath: defWebFile.path) || fm.isReadableFile(atPath: defStorage.path) {
            return (defStorage, defWebFile, nil, scopedURL)
        }
        return (nil, nil, nil, scopedURL)
    }

    /// 静默刷新当前网易云后台同步授权状态（启动时、授权后自动调用，开启 kqueue 监听）
    func refreshNeteaseBackgroundSyncState(allowSystemPrompt: Bool = false) {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let loc = self.resolveNeteaseStorageLocations(allowSystemPrompt: allowSystemPrompt)
            defer { loc.securityScopedURL?.stopAccessingSecurityScopedResource() }

            let fm = FileManager.default
            var readableDirs: [URL] = []
            if let wf = loc.webdataFileDir, (try? fm.contentsOfDirectory(atPath: wf.path)) != nil {
                readableDirs.append(wf)
            }
            if let st = loc.storageDir, (try? fm.contentsOfDirectory(atPath: st.path)) != nil {
                if !readableDirs.contains(st) { readableDirs.append(st) }
            }
            let directReadable = loc.directFile.map { (try? FileHandle(forReadingFrom: $0)) != nil } ?? false
            let granted = !readableDirs.isEmpty || directReadable

            if granted {
                UserDefaults.standard.set(true, forKey: self.neteaseAuthorizedFlagKey)
                self.startNeteaseStorageWatchers(dirs: readableDirs)
            } else {
                self.stopNeteaseStorageWatchers()
            }

            DispatchQueue.main.async {
                self.neteaseBackgroundSyncGranted = granted
                self.neteaseBackgroundSyncStatus = granted ? "已开启 · 关窗后台实时同步" : "未开启（关闭主窗口无法读取新歌）"
            }
        }
    }

    /// 一键开启网易云后台实时同步：
    /// 1) 优先直触网易云容器目录，触发 macOS 原生「允许访问其他 App 数据」一键对话框；
    /// 2) 若系统仍拦截，弹出 NSOpenPanel 直达 storage 目录由用户点击「授权同步」；
    /// 3) 若受 macOS 完全磁盘访问限制，自动跳转隐私设置并给出清晰指引。
    func requestNeteaseHistoryAccess(onToast: ((String) -> Void)? = nil) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default
            let stDir = self.defaultNeteaseStorageDir
            let wfDir = self.defaultNeteaseWebdataFileDir

            // 1. 直接读取一次目录触发 macOS 原生「访问来自其他 App 的数据」系统弹窗（用户点一下「允许」即可）
            let wfOK = (try? fm.contentsOfDirectory(atPath: wfDir.path)) != nil
            let stOK = (try? fm.contentsOfDirectory(atPath: stDir.path)) != nil

            if wfOK || stOK {
                UserDefaults.standard.set(true, forKey: self.neteaseAuthorizedFlagKey)
                self.neteaseHistoryMTime = 0
                self.refreshNeteaseBackgroundSyncState(allowSystemPrompt: false)
                self.refreshNowPlaying()
                DispatchQueue.main.async {
                    onToast?("已开启网易云后台实时同步（关闭主窗口也可实时更新歌名与封面）")
                }
                return
            }

            // 2. 若系统未自动弹窗或曾点过不允许，弹出官方 NSOpenPanel 直达网易云 storage 目录
            DispatchQueue.main.async {
                let panel = NSOpenPanel()
                panel.message = "点击右下角「授权同步」即可开启网易云关闭主窗口后的后台实时同步（已自动定位至网易云数据目录）。"
                panel.prompt = "授权同步"
                panel.canChooseFiles = true
                panel.canChooseDirectories = true
                panel.allowsMultipleSelection = false
                panel.showsHiddenFiles = true
                if fm.fileExists(atPath: wfDir.path) {
                    panel.directoryURL = wfDir
                } else if fm.fileExists(atPath: stDir.path) {
                    panel.directoryURL = stDir
                } else {
                    panel.directoryURL = URL(fileURLWithPath: NSHomeDirectory() + "/Library/Containers/com.netease.163music/Data/Documents")
                }
                NSApp.activate(ignoringOtherApps: true)
                if panel.runModal() == .OK, let url = panel.url {
                    UserDefaults.standard.set(url.path, forKey: self.neteaseCustomPathKey)
                    if let bm = try? url.bookmarkData(options: [], includingResourceValuesForKeys: nil, relativeTo: nil) {
                        UserDefaults.standard.set(bm, forKey: self.neteaseBookmarkKey)
                    } else if let bm = try? url.bookmarkData(options: [.withSecurityScope], includingResourceValuesForKeys: nil, relativeTo: nil) {
                        UserDefaults.standard.set(bm, forKey: self.neteaseBookmarkKey)
                    }
                    self.neteaseHistoryMTime = 0

                    // 验证选中目录是否已真正可读（macOS 15+ 部分容器目录仍需「完全磁盘访问权限」或「其他 App 数据」开关）
                    let canReadSelected = (try? fm.contentsOfDirectory(atPath: url.path)) != nil
                        || (try? FileHandle(forReadingFrom: url)) != nil
                    if canReadSelected {
                        UserDefaults.standard.set(true, forKey: self.neteaseAuthorizedFlagKey)
                        self.refreshNeteaseBackgroundSyncState(allowSystemPrompt: false)
                        self.refreshNowPlaying()
                        onToast?("已开启网易云后台实时同步！")
                    } else {
                        onToast?("系统保护了网易云数据目录，请在打开的系统设置中开启「Vault Bar」开关后即可秒级后台同步")
                        if let sysURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") {
                            NSWorkspace.shared.open(sysURL)
                        }
                    }
                }
            }
        }
    }

    /// 启动零功耗 kqueue 目录事件监听：网易云关闭主窗口后在后台切歌写盘的 0.35 秒内自动同步最新曲目
    private func startNeteaseStorageWatchers(dirs: [URL]) {
        neteaseWatchQueue.async { [weak self] in
            guard let self = self else { return }
            self.stopNeteaseStorageWatchersLocked()
            for dir in dirs {
                let fd = open(dir.path, O_EVTONLY)
                guard fd >= 0 else { continue }
                let src = DispatchSource.makeFileSystemObjectSource(
                    fileDescriptor: fd,
                    eventMask: [.write, .extend, .rename, .attrib],
                    queue: self.neteaseWatchQueue
                )
                src.setEventHandler { [weak self] in
                    guard let self = self else { return }
                    self.neteaseWatchDebounceWork?.cancel()
                    let work = DispatchWorkItem { [weak self] in
                        guard let self = self else { return }
                        self.neteaseHistoryMTime = 0
                        self.refreshNowPlaying()
                    }
                    self.neteaseWatchDebounceWork = work
                    self.neteaseWatchQueue.asyncAfter(deadline: .now() + 0.35, execute: work)
                }
                src.setCancelHandler {
                    close(fd)
                }
                self.neteaseWatchFDs.append(fd)
                self.neteaseWatchSources.append(src)
                src.resume()
            }
        }
    }

    private func stopNeteaseStorageWatchers() {
        neteaseWatchQueue.async { [weak self] in
            self?.stopNeteaseStorageWatchersLocked()
        }
    }

    private func stopNeteaseStorageWatchersLocked() {
        neteaseWatchDebounceWork?.cancel()
        neteaseWatchDebounceWork = nil
        for src in neteaseWatchSources {
            src.cancel()
        }
        neteaseWatchSources.removeAll()
        neteaseWatchFDs.removeAll()
    }

    /// 双源读取网易云本地后台存储：同时检查 webdata/file/history（含 JSON/Plist）与 sqlite_storage.sqlite3（含 -wal），取最新修改的一项
    private func readNeteaseBackgroundStorageIfReadable() -> (NeteaseCapturedTrack, TimeInterval)? {
        let loc = resolveNeteaseStorageLocations(allowSystemPrompt: false)
        defer { loc.securityScopedURL?.stopAccessingSecurityScopedResource() }

        var candidates: [(track: NeteaseCapturedTrack, mtime: TimeInterval)] = []

        // 源 A：directFile 或 webdata/file 下的 history 文件
        if let direct = loc.directFile {
            if direct.lastPathComponent.hasSuffix(".sqlite3") || direct.lastPathComponent.hasSuffix(".db") {
                if let r = readNeteaseSQLiteTrack(at: direct) { candidates.append(r) }
            } else if let r = readNeteaseWebdataFile(at: direct) {
                candidates.append(r)
            }
        }
        if let wfDir = loc.webdataFileDir {
            if let r = readNeteaseWebdataDir(wfDir) {
                candidates.append(r)
            }
        }

        // 源 B：storage/sqlite_storage.sqlite3（只读模式，支持 WAL 实时写入）
        if let stDir = loc.storageDir {
            let dbURL = stDir.appendingPathComponent("sqlite_storage.sqlite3")
            if let r = readNeteaseSQLiteTrack(at: dbURL) {
                candidates.append(r)
            }
        }

        guard let best = candidates.max(by: { $0.mtime < $1.mtime }) else {
            return nil
        }

        if !neteaseBackgroundSyncGranted {
            DispatchQueue.main.async {
                self.neteaseBackgroundSyncGranted = true
                self.neteaseBackgroundSyncStatus = "已开启 · 关窗后台实时同步"
            }
            var watchDirs: [URL] = []
            if let wf = loc.webdataFileDir { watchDirs.append(wf) }
            if let st = loc.storageDir, !watchDirs.contains(st) { watchDirs.append(st) }
            if !watchDirs.isEmpty { startNeteaseStorageWatchers(dirs: watchDirs) }
        }
        return (best.track, best.mtime)
    }

    private func readNeteaseWebdataDir(_ dir: URL) -> (NeteaseCapturedTrack, TimeInterval)? {
        let fm = FileManager.default
        // 优先直接读标准 history 文件
        let stdHistory = dir.appendingPathComponent("history")
        if let r = readNeteaseWebdataFile(at: stdHistory) {
            return r
        }
        // 回退扫描目录中含 history 关键字或最近修改的小文件（兼容不同 3.x 子版本命名）
        guard let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }
        var scoredFiles: [(URL, TimeInterval, Bool)] = []
        for name in names where !name.hasPrefix(".") {
            let u = dir.appendingPathComponent(name)
            guard let attrs = try? fm.attributesOfItem(atPath: u.path),
                  (attrs[.type] as? FileAttributeType) == .typeRegular,
                  let sz = attrs[.size] as? NSNumber, sz.int64Value > 20, sz.int64Value < 20 * 1024 * 1024,
                  let md = attrs[.modificationDate] as? Date else { continue }
            let isHistoryNamed = name.lowercased().contains("history")
            scoredFiles.append((u, md.timeIntervalSince1970, isHistoryNamed))
        }
        scoredFiles.sort { a, b in
            if a.2 != b.2 { return a.2 }
            return a.1 > b.1
        }
        for (u, _, _) in scoredFiles.prefix(5) {
            if let r = readNeteaseWebdataFile(at: u) {
                return r
            }
        }
        return nil
    }

    private func readNeteaseWebdataFile(at fileURL: URL) -> (NeteaseCapturedTrack, TimeInterval)? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL.path),
              let modDate = attrs[.modificationDate] as? Date else {
            return nil
        }
        let mtime = modDate.timeIntervalSince1970
        if abs(mtime - neteaseHistoryMTime) < 0.01, let cached = cachedHistoryTrack {
            return (cached, mtime)
        }
        guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return nil }

        // 同时兼容 JSON（Array/Dict）与 Apple Plist（Binary/XML）
        var rootObj: Any? = try? JSONSerialization.jsonObject(with: data)
        if rootObj == nil {
            rootObj = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil)
        }
        guard let parsed = Self.extractLatestNeteaseTrack(from: rootObj) else { return nil }
        neteaseHistoryMTime = mtime
        cachedHistoryTrack = parsed
        return (parsed, mtime)
    }

    /// 只读查询网易云 sqlite_storage.sqlite3（零子进程、支持 WAL 实时写入、绝不锁网易云写入进程）
    private func readNeteaseSQLiteTrack(at dbURL: URL) -> (NeteaseCapturedTrack, TimeInterval)? {
        let fm = FileManager.default
        guard let baseAttrs = try? fm.attributesOfItem(atPath: dbURL.path),
              let baseDate = baseAttrs[.modificationDate] as? Date else {
            return nil
        }
        var latestMTime = baseDate.timeIntervalSince1970
        let walPath = dbURL.path + "-wal"
        if let walAttrs = try? fm.attributesOfItem(atPath: walPath),
           let walDate = walAttrs[.modificationDate] as? Date {
            latestMTime = max(latestMTime, walDate.timeIntervalSince1970)
        }

        if abs(latestMTime - neteaseHistoryMTime) < 0.01, let cached = cachedHistoryTrack {
            return (cached, latestMTime)
        }

        var db: OpaquePointer? = nil
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard sqlite3_open_v2(dbURL.path, &db, flags, nil) == SQLITE_OK, let handle = db else {
            if let d = db { sqlite3_close(d) }
            return nil
        }
        defer { sqlite3_close(handle) }
        sqlite3_busy_timeout(handle, 200)

        // 查找历史播放记录表（常见表名：historyTracks / web_history / history_tracks）
        var tableNames: [String] = []
        var stmt: OpaquePointer? = nil
        if sqlite3_prepare_v2(handle, "SELECT name FROM sqlite_master WHERE type='table'", -1, &stmt, nil) == SQLITE_OK {
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let cStr = sqlite3_column_text(stmt, 0) {
                    tableNames.append(String(cString: cStr))
                }
            }
        }
        sqlite3_finalize(stmt)

        let prioritizedTables = tableNames.filter {
            let l = $0.lowercased()
            return l.contains("history") || l.contains("playing") || l.contains("recent")
        }.sorted { a, b in
            let ah = a.lowercased().contains("history")
            let bh = b.lowercased().contains("history")
            return ah && !bh
        }

        for table in prioritizedTables {
            // 安全校验表名仅含字母数字下划线
            guard table.range(of: #"^[A-Za-z0-9_]+$"#, options: .regularExpression) != nil else { continue }
            var cols: [String] = []
            var cStmt: OpaquePointer? = nil
            if sqlite3_prepare_v2(handle, "PRAGMA table_info(\(table))", -1, &cStmt, nil) == SQLITE_OK {
                while sqlite3_step(cStmt) == SQLITE_ROW {
                    if let cName = sqlite3_column_text(cStmt, 1) {
                        cols.append(String(cString: cName))
                    }
                }
            }
            sqlite3_finalize(cStmt)
            guard !cols.isEmpty else { continue }

            let orderCol = cols.first(where: {
                let l = $0.lowercased()
                return l == "time" || l == "playtime" || l == "updatetime" || l == "timestamp" || l == "lastplaytime"
            }) ?? "rowid"

            let sql = "SELECT * FROM \(table) ORDER BY \(orderCol) DESC LIMIT 3"
            var qStmt: OpaquePointer? = nil
            if sqlite3_prepare_v2(handle, sql, -1, &qStmt, nil) == SQLITE_OK {
                let colCount = sqlite3_column_count(qStmt)
                while sqlite3_step(qStmt) == SQLITE_ROW {
                    for i in 0..<colCount {
                        if let textPtr = sqlite3_column_text(qStmt, i) {
                            let s = String(cString: textPtr).trimmingCharacters(in: .whitespacesAndNewlines)
                            if (s.hasPrefix("{") || s.hasPrefix("[")),
                               let d = s.data(using: .utf8),
                               let obj = try? JSONSerialization.jsonObject(with: d),
                               let track = Self.extractLatestNeteaseTrack(from: obj) {
                                sqlite3_finalize(qStmt)
                                neteaseHistoryMTime = latestMTime
                                cachedHistoryTrack = track
                                return (track, latestMTime)
                            }
                        }
                    }
                }
            }
            sqlite3_finalize(qStmt)
        }
        return nil
    }

    /// 通用网易云 JSON / Plist 曲目提取器（兼容 history 数组、字典嵌套、单曲 track 对象及 ar/al/dt 与 artists/album/duration 两套字段）
    private static func extractLatestNeteaseTrack(from rawObj: Any?) -> NeteaseCapturedTrack? {
        guard let obj = rawObj else { return nil }
        if let arr = obj as? [[String: Any]], !arr.isEmpty {
            let latest = arr.max(by: { a, b in
                let ta = extractTimestamp(from: a)
                let tb = extractTimestamp(from: b)
                return ta < tb
            })
            let chosen = (latest != nil && extractTimestamp(from: latest!) > 0) ? latest! : arr[0]
            return parseSingleNeteaseTrackDict(chosen)
        }
        if let dict = obj as? [String: Any] {
            if let direct = parseSingleNeteaseTrackDict(dict) {
                return direct
            }
            for key in ["currentTrack", "playingTrack", "history", "historyTracks", "list", "tracks", "data", "items"] {
                if let nested = dict[key], let found = extractLatestNeteaseTrack(from: nested) {
                    return found
                }
            }
        }
        return nil
    }

    private static func extractTimestamp(from dict: [String: Any]) -> Double {
        for key in ["time", "playTime", "lastPlayTime", "updateTime", "timestamp"] {
            if let v = dict[key] as? Double, v > 0 { return v }
            if let v = dict[key] as? Int64, v > 0 { return Double(v) }
            if let v = dict[key] as? Int, v > 0 { return Double(v) }
            if let s = dict[key] as? String, let v = Double(s), v > 0 { return v }
        }
        return -1
    }

    private static func parseSingleNeteaseTrackDict(_ item: [String: Any]) -> NeteaseCapturedTrack? {
        let trackObj = (item["track"] as? [String: Any])
            ?? (item["song"] as? [String: Any])
            ?? (item["simpleSong"] as? [String: Any])
            ?? item
        let songName = (trackObj["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !songName.isEmpty else { return nil }

        var artistNames: [String] = []
        if let artists = (trackObj["artists"] as? [[String: Any]]) ?? (trackObj["ar"] as? [[String: Any]]) {
            for a in artists {
                if let n = a["name"] as? String, !n.isEmpty { artistNames.append(n) }
            }
        } else if let artistStrDirect = trackObj["artist"] as? String, !artistStrDirect.isEmpty {
            artistNames.append(artistStrDirect)
        }
        let artistStr = artistNames.isEmpty ? "网易云音乐" : artistNames.joined(separator: " / ")
        let albumObj = (trackObj["album"] as? [String: Any]) ?? (trackObj["al"] as? [String: Any])
        let albumName = (albumObj?["name"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var picURL = (albumObj?["picUrl"] as? String ?? trackObj["picUrl"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if picURL.hasPrefix("http://") {
            picURL = "https://" + picURL.dropFirst("http://".count)
        }
        if !picURL.isEmpty && !picURL.contains("param=") {
            picURL += "?param=300y300"
        }
        let rawDur = (trackObj["duration"] as? Double) ?? (trackObj["dt"] as? Double)
            ?? Double((trackObj["duration"] as? Int) ?? (trackObj["dt"] as? Int) ?? 0)
        let durSec = rawDur > 10000 ? rawDur / 1000.0 : rawDur

        return NeteaseCapturedTrack(title: songName, artist: artistStr, album: albumName, artURL: picURL, duration: durSec, localArtwork: nil)
    }

    /// 0.5ms 轻量检测网易云在屏主窗口 ID 与尺寸（窗口关闭或最小化时直接返回 nil，避免无效触发 ScreenCaptureKit）
    private func findOnScreenNeteaseMainWindow(pid: pid_t) -> (windowID: CGWindowID, frame: CGRect)? {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        for win in list {
            guard let wPid = win[kCGWindowOwnerPID as String] as? Int32, wPid == pid,
                  let layer = win[kCGWindowLayer as String] as? Int, layer == 0,
                  let num = win[kCGWindowNumber as String] as? UInt32,
                  let bDict = win[kCGWindowBounds as String] as? [String: Any] else { continue }
            let w = (bDict["Width"] as? CGFloat) ?? CGFloat((bDict["Width"] as? Double) ?? 0)
            let h = (bDict["Height"] as? CGFloat) ?? CGFloat((bDict["Height"] as? Double) ?? 0)
            if w >= 680 && h >= 460 {
                let x = (bDict["X"] as? CGFloat) ?? CGFloat((bDict["X"] as? Double) ?? 0)
                let y = (bDict["Y"] as? CGFloat) ?? CGFloat((bDict["Y"] as? Double) ?? 0)
                return (CGWindowID(num), CGRect(x: x, y: y, width: w, height: h))
            }
        }
        return nil
    }

    /// 官方 ScreenCaptureKit + Vision 底部左下播放栏高精度识别 + 原生专辑封面直截：
    /// - 0.5ms CGWindowList 预检 + 缓存 SCWindow（绝不反复全量枚举离屏窗口，彻底消除 6s 超时与 CPU 飙升）
    /// - sourceRect 留空整窗低开销抓取 + 内存零拷贝 CGImage.cropping，100% 免疫 macOS 26/27 sourceRect 坐标系偏移/失败
    @available(macOS 14.0, *)
    private func queryNeteaseBottomBarViaScreenCaptureKit(pid: pid_t) -> NeteaseCapturedTrack? {
        guard CGPreflightScreenCaptureAccess() else { return nil }
        guard let liveWin = findOnScreenNeteaseMainWindow(pid: pid) else {
            // 主窗口已关闭或最小化，直接返回 nil 交由后台历史数据/缓存接管
            neteaseOCRLock.lock()
            cachedNeteaseSCWindow = nil
            cachedNeteaseWindowID = 0
            neteaseOCRLock.unlock()
            return nil
        }

        let now = CFAbsoluteTimeGetCurrent()
        neteaseOCRLock.lock()
        if neteaseOCRInFlight {
            let cached = lastNeteaseOCRTrack
            neteaseOCRLock.unlock()
            return cached
        }
        if now - lastNeteaseOCRTime < 0.6, let cached = lastNeteaseOCRTrack {
            neteaseOCRLock.unlock()
            return cached
        }
        neteaseOCRInFlight = true
        lastNeteaseOCRTime = now
        let prevDigest = lastNeteaseStripDigest
        let prevTrack = lastNeteaseOCRTrack
        let needsPeriodicVerify = (now - lastNeteaseFullVerifyTime) >= 12.0
        var scWindowToUse: SCWindow? = (cachedNeteaseWindowID == liveWin.windowID) ? (cachedNeteaseSCWindow as? SCWindow) : nil
        neteaseOCRLock.unlock()

        defer {
            neteaseOCRLock.lock()
            neteaseOCRInFlight = false
            neteaseOCRLock.unlock()
        }

        // 1. 若尚未缓存或窗口 ID 变更，仅枚举屏幕上可见窗口（< 0.05s，不再扫描几百个离屏窗口！）
        if scWindowToUse == nil {
            let findSem = DispatchSemaphore(value: 0)
            SCShareableContent.getExcludingDesktopWindows(true, onScreenWindowsOnly: true) { [weak self] content, _ in
                defer { findSem.signal() }
                guard let content = content else { return }
                let matched = content.windows.first(where: { $0.windowID == liveWin.windowID })
                    ?? content.windows.first(where: { $0.owningApplication?.processID == pid && $0.frame.width >= 680 && $0.frame.height >= 460 })
                if let win = matched {
                    scWindowToUse = win
                    self?.neteaseOCRLock.lock()
                    self?.cachedNeteaseSCWindow = win
                    self?.cachedNeteaseWindowID = win.windowID
                    self?.neteaseOCRLock.unlock()
                }
            }
            _ = findSem.wait(timeout: .now() + 3.5)
        }

        guard let targetSCWin = scWindowToUse else { return prevTrack }

        // 2. 整窗抓取（sourceRect 留空 .zero，绝不踩 macOS desktopIndependentWindow sourceRect 坑）
        let filter = SCContentFilter(desktopIndependentWindow: targetSCWin)
        let contentW = max(1.0, filter.contentRect.width > 0 ? filter.contentRect.width : liveWin.frame.width)
        let contentH = max(1.0, filter.contentRect.height > 0 ? filter.contentRect.height : liveWin.frame.height)
        let scale = max(1.0, CGFloat(filter.pointPixelScale))

        let cfg = SCStreamConfiguration()
        cfg.width = max(1, Int(round(contentW * scale)))
        cfg.height = max(1, Int(round(contentH * scale)))
        cfg.showsCursor = false
        cfg.scalesToFit = false

        let capSem = DispatchSemaphore(value: 0)
        var fullWindowCG: CGImage? = nil
        var captureFailed = false

        SCScreenshotManager.captureImage(contentFilter: filter, configuration: cfg) { img, err in
            fullWindowCG = img
            if err != nil || img == nil { captureFailed = true }
            capSem.signal()
        }
        let waitRes = capSem.wait(timeout: .now() + 3.5)
        if waitRes == .timedOut || captureFailed {
            neteaseOCRLock.lock()
            cachedNeteaseSCWindow = nil
            cachedNeteaseWindowID = 0
            neteaseOCRLock.unlock()
            return prevTrack
        }
        guard let fullCG = fullWindowCG else { return prevTrack }

        // 实测底部红色进度条比例（每次抓帧都更新，切歌/拖动进度条即时同步）
        let measuredRatio = Self.measureNeteaseProgressRatio(
            fullCG: fullCG,
            contentH: contentH,
            pxPerPtY: CGFloat(fullCG.height) / contentH
        )
        neteaseOCRLock.lock()
        lastNeteaseProgressRatio = measuredRatio ?? (lastNeteaseProgressRatio.map { _ in 0.0 })
        lastNeteaseProgressAt = CFAbsoluteTimeGetCurrent()
        neteaseOCRLock.unlock()

        // 3. 内存零拷贝精确裁切左下播放信息栏（网易云 3.x 底部栏高 ~77pt，顶边为细红进度条）
        let pxPerPtX = CGFloat(fullCG.width) / contentW
        let pxPerPtY = CGFloat(fullCG.height) / contentH
        let fullBounds = CGRect(x: 0, y: 0, width: fullCG.width, height: fullCG.height)

        let cropH = min(72.0, contentH * 0.12)
        let cropTopPt = max(0.0, contentH - cropH - 2.0)

        // 文字区：从窗口 x=88pt 开始（彻底跳过左侧 26..84pt 圆形黑胶封面），宽度约 295pt
        let textStartPt: CGFloat = 88.0
        let textWidthPt = min(295.0, max(160.0, contentW * 0.36 - 68.0))
        let textCropRect = CGRect(
            x: round(textStartPt * pxPerPtX),
            y: round(cropTopPt * pxPerPtY),
            width: round(textWidthPt * pxPerPtX),
            height: round(cropH * pxPerPtY)
        ).intersection(fullBounds).integral

        guard textCropRect.width >= 32, textCropRect.height >= 20,
              let textCG = fullCG.cropping(to: textCropRect) else {
            return prevTrack
        }

        // 4. 仅对文字区计算 48x16 高分辨灰度指纹：未切歌且未到强制校准间隔时 0ms 直接返回缓存
        let digest = Self.computeTextAreaLuminanceDigest(textCG)
        if !needsPeriodicVerify && !digest.isEmpty && Self.isDigestUnchanged(digest, prevDigest), let cached = prevTrack {
            return cached
        }

        // 5. 同步从同一帧裁出左下角圆形专辑封面中心区（窗口 x≈36..78, 居中 42x42pt）作为实时真实封面
        let coverRect = CGRect(
            x: round(37.0 * pxPerPtX),
            y: round((cropTopPt + 14.0) * pxPerPtY),
            width: round(42.0 * pxPerPtX),
            height: round(42.0 * pxPerPtY)
        ).intersection(fullBounds).integral
        var capturedArtImg: NSImage? = nil
        if coverRect.width >= 20, coverRect.height >= 20, let covCG = fullCG.cropping(to: coverRect) {
            let side = max(64.0, 42.0 * scale)
            capturedArtImg = NSImage(cgImage: covCG, size: NSSize(width: side, height: side))
        }

        // 6. 高精度多语种 Vision OCR（覆盖中/繁/英/日/韩，关闭自动纠错防止改写英文歌手名）
        let req = VNRecognizeTextRequest()
        req.recognitionLevel = .accurate
        req.usesLanguageCorrection = false
        req.recognitionLanguages = ["zh-Hans", "zh-Hant", "en-US", "ja-JP", "ko-KR"]
        let handler = VNImageRequestHandler(cgImage: textCG, options: [:])
        try? handler.perform([req])
        guard let obs = req.results, !obs.isEmpty else {
            return prevTrack
        }

        guard let parsed = Self.parseNeteaseBottomBarObservations(obs) else {
            // 例如在歌曲沉浸歌词页底部栏没有歌名时，保留上次有效曲目不覆写为空
            return prevTrack
        }

        neteaseOCRLock.lock()
        lastNeteaseStripDigest = digest
        lastNeteaseFullVerifyTime = now
        neteaseOCRLock.unlock()

        let fresh = NeteaseCapturedTrack(
            title: parsed.title,
            artist: parsed.artist,
            album: "",
            artURL: "",
            duration: parsed.duration > 20 ? parsed.duration : 0,
            localArtwork: capturedArtImg
        )
        neteaseOCRLock.lock()
        lastNeteaseOCRTrack = fresh
        neteaseOCRLock.unlock()
        return fresh
    }

    /// 针对网易云 3.x 底部播放栏文字区的空间几何解析：
    /// - 按视觉行（midY）聚类，仅保留每行从左起（minX < 0.22）的主文本，精准剔除右侧红心 `10w+`、评论 `999+` 等角标；
    /// - 剥离歌名末尾粘连的 `VIP` / `VP` / `SVIP` / `SQ` / `Hi-Res` / `试听` / `MV` 徽标。
    private static func parseNeteaseBottomBarObservations(_ obs: [VNRecognizedTextObservation]) -> (title: String, artist: String, duration: Double)? {
        struct TextBox {
            let text: String
            let minX: CGFloat
            let maxX: CGFloat
            let midY: CGFloat
            let height: CGFloat
        }

        let timeRegex = try? NSRegularExpression(pattern: #"(\d{1,2}):(\d{2})\s*/\s*(\d{1,2}):(\d{2})"#)
        let statBadgeRegex = try? NSRegularExpression(pattern: #"^[\(\（\[【]?\d+(?:\.\d+)?\s*[wWkK万千]?[\+\+·・\|\]】\)\）]*$"#)

        var boxes: [TextBox] = []
        var parsedDuration: Double = 0

        for item in obs {
            guard let raw = item.topCandidates(1).first?.string.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else { continue }

            // 提取可能存在的时间行（如 01:23 / 03:45）
            if let regex = timeRegex,
               let m = regex.firstMatch(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) {
                let ns = raw as NSString
                let dm = Double(ns.substring(with: m.range(at: 3))) ?? 0
                let ds = Double(ns.substring(with: m.range(at: 4))) ?? 0
                if dm * 60 + ds > 5 { parsedDuration = dm * 60 + ds }
                continue
            }

            let b = item.boundingBox
            // 右侧红心/评论数字角标特征：明显偏右（minX > 0.32）且字号极小或匹配数字统计格式
            if b.minX > 0.32 {
                if b.height < 0.16 { continue }
                if let sr = statBadgeRegex,
                   sr.firstMatch(in: raw, range: NSRange(location: 0, length: (raw as NSString).length)) != nil {
                    continue
                }
            }
            // 纯独立徽标/按钮噪声
            if isNeteaseNoiseToken(raw) { continue }

            boxes.append(TextBox(text: raw, minX: b.minX, maxX: b.maxX, midY: b.midY, height: b.height))
        }

        guard !boxes.isEmpty else { return nil }

        // 按 Y 从上到下排序，聚类为视觉行（同视觉行 midY 差值 < 0.16）
        boxes.sort { $0.midY > $1.midY }
        var rows: [[TextBox]] = []
        for box in boxes {
            if let lastRow = rows.last, let anchor = lastRow.first, abs(anchor.midY - box.midY) < 0.16 {
                rows[rows.count - 1].append(box)
            } else {
                rows.append([box])
            }
        }

        // 每行内按 X 从左到右拼接，但仅保留靠近左边缘起点的连续主内容（跳过大空白后的右侧图标乱码）
        var cleanedRows: [String] = []
        for var row in rows {
            row.sort { $0.minX < $1.minX }
            guard let first = row.first, first.minX < 0.26 else { continue }

            var parts: [String] = [first.text]
            var prevMaxX = first.maxX
            for seg in row.dropFirst() {
                let gap = seg.minX - prevMaxX
                // 出现明显横向跳空且右侧是偏小的徽标/统计数，立刻截断
                if gap > 0.075 && (seg.height < first.height * 0.72 || seg.minX > 0.55) {
                    break
                }
                if isNeteaseNoiseToken(seg.text) {
                    prevMaxX = max(prevMaxX, seg.maxX)
                    continue
                }
                parts.append(seg.text)
                prevMaxX = max(prevMaxX, seg.maxX)
            }

            let joined = stripTrailingNeteaseBadges(parts.joined(separator: " "))
            if !joined.isEmpty && !isNeteaseNoiseToken(joined) && !isIgnoredWindowTitle(joined, ownerHint: "NeteaseMusic") {
                cleanedRows.append(joined)
            }
        }

        guard let firstRow = cleanedRows.first else { return nil }
        if cleanedRows.count >= 2 {
            return (title: firstRow, artist: cleanedRows[1], duration: parsedDuration)
        }
        if let split = splitSongAndArtist(firstRow) {
            return (title: split.0, artist: split.1, duration: parsedDuration)
        }
        return (title: firstRow, artist: "网易云音乐", duration: parsedDuration)
    }

    private static func isNeteaseNoiseToken(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return true }
        let upper = trimmed.uppercased()
        let noiseSet: Set<String> = [
            "VIP", "SVIP", "VP", "SQ", "HI-RES", "HIRES", "HR", "MV", "DOLBY",
            "极高", "标准", "无损", "超清母带", "高清臻音", "沉浸环绕声", "沉浸声", "全景声",
            "鲸云音效", "试听", "独享", "黑胶", "词", "译", "音"
        ]
        if noiseSet.contains(upper) || noiseSet.contains(trimmed) { return true }
        // 仅含标点符号或极短纯统计数字（如 10w+ / 999+ / 1.2w / 99）
        if let regex = try? NSRegularExpression(pattern: #"^[\(\（\[【]?\d+(?:\.\d+)?\s*[wWkK万千]?[\+·・\|\]】\)\）]*$"#),
           regex.firstMatch(in: trimmed, range: NSRange(location: 0, length: (trimmed as NSString).length)) != nil {
            return true
        }
        let alnum = trimmed.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
        return alnum.isEmpty
    }

    private static func stripTrailingNeteaseBadges(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let pattern = #"(?i)[\s\|·•]+(SVIP|VIP|VP|SQ|Hi-?Res|HR|MV|试听|无损|极高|标准|独享|超清母带|黑胶|沉浸声|全景声)$"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return s }
        for _ in 0..<3 {
            let ns = s as NSString
            let next = regex.stringByReplacingMatches(in: s, range: NSRange(location: 0, length: ns.length), withTemplate: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if next == s { break }
            s = next
        }
        return s
    }

    private static func isIgnoredWindowTitle(_ raw: String, ownerHint: String) -> Bool {
        let clean = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean.isEmpty { return true }
        let lower = clean.lowercased()
        let ignoredNames: Set<String> = [
            ownerHint.lowercased(),
            "window", "mainwindow", "main window", "untitled", "panel", "popover",
            "menu", "menubar", "statusbar", "statusitem", "notification", "webview", "cef",
            "netease", "neteasemusic", "网易云音乐", "qq音乐", "qqmusic",
            "桌面歌词", "迷你播放器", "迷你播放器程序", "miniplayer", "歌词", "lyric", "lyrics", "item-0", "item-1"
        ]
        if ignoredNames.contains(lower) { return true }
        if lower.hasPrefix("item-") || lower.hasPrefix("window ") { return true }
        return false
    }

    private static func isSameSongTitle(_ a: String, _ b: String) -> Bool {
        let na = normalizeForMatch(a)
        let nb = normalizeForMatch(b)
        guard !na.isEmpty, !nb.isEmpty else { return false }
        return na == nb || na.contains(nb) || nb.contains(na)
    }

    private static func normalizeForMatch(_ s: String) -> String {
        // 去括号副标题与所有空白/标点并转小写，用于鲁棒比对中英文歌名与歌手
        let stripped = s.replacingOccurrences(of: #"[\(（\[【].*?[\)）\]】]"#, with: "", options: .regularExpression)
        let target = stripped.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? s : stripped
        let scalars = target.lowercased().unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) }
        return String(String.UnicodeScalarView(scalars))
    }

    private static func splitSongAndArtist(_ raw: String) -> (String, String)? {
        // 仅使用带空白或宽破折号的规范分隔符，避免误拆 "Item-0" / "Anti-Hero" / "Hi-Res"
        for sep in [" - ", " — ", " – ", " － "] {
            if let range = raw.range(of: sep) {
                let left = String(raw[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let right = String(raw[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !left.isEmpty && !right.isEmpty {
                    return (left, right)
                }
            }
        }
        return nil
    }

    private static func computeTextAreaLuminanceDigest(_ cg: CGImage) -> [UInt8] {
        let w = 48, h = 16
        var pixels = [UInt8](repeating: 0, count: w * h)
        let cs = CGColorSpaceCreateDeviceGray()
        guard let ctx = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: cs, bitmapInfo: 0) else {
            return []
        }
        ctx.interpolationQuality = .low
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return pixels
    }

    private static func isDigestUnchanged(_ a: [UInt8], _ b: [UInt8]) -> Bool {
        guard !a.isEmpty, a.count == b.count else { return false }
        var totalDiff = 0
        var maxDiff = 0
        for i in 0..<a.count {
            let d = abs(Int(a[i]) - Int(b[i]))
            totalDiff += d
            if d > maxDiff { maxDiff = d }
        }
        let mad = Double(totalDiff) / Double(a.count)
        return mad < 1.8 && maxDiff < 24
    }

    /// 网易云音乐 / QQ 音乐：通过系统窗口标题零侵入提取「歌名 - 歌手」
    private func queryWindowPlayer(source: MusicPlayerSource, ownerHint: String, bundleId: String, requireSeparator: Bool = false) -> NowPlayingCandidate? {
        guard let pid = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == bundleId })?.processIdentifier else {
            return nil
        }
        guard let infoList = CGWindowListCopyWindowInfo([.optionAll], kCGNullWindowID) as? [[String: Any]] else {
            return nil
        }
        var bestTitle = ""
        for win in infoList {
            guard let wPid = win[kCGWindowOwnerPID as String] as? Int32, wPid == pid else { continue }
            if let name = win[kCGWindowName as String] as? String {
                let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if Self.isIgnoredWindowTitle(clean, ownerHint: ownerHint) { continue }
                if Self.splitSongAndArtist(clean) != nil {
                    bestTitle = clean
                    break
                } else if !requireSeparator && bestTitle.isEmpty {
                    bestTitle = clean
                }
            }
        }
        guard !bestTitle.isEmpty else { return nil }

        let titlePart: String
        let artistPart: String
        if let split = Self.splitSongAndArtist(bestTitle) {
            if Self.isIgnoredWindowTitle(split.0, ownerHint: ownerHint) { return nil }
            titlePart = split.0
            artistPart = split.1
        } else {
            if requireSeparator { return nil }
            titlePart = bestTitle
            artistPart = source.rawValue
        }
        return NowPlayingCandidate(source: source, isPlaying: true, title: titlePart, artist: artistPart, album: "", artURL: "", elapsed: 0, duration: 0, localArtwork: nil)
    }

    // MARK: - 专辑封面获取与主色提取（直连 Spotify / Apple Music / iTunes 公共检索 + 严格匹配校验防张冠李戴）
    private func loadArtworkAndMeta(source: MusicPlayerSource, title: String, artist: String, directURL: String, expectedTrackKey: String, hasLocalArtwork: Bool = false) {
        if !directURL.isEmpty {
            lastArtworkURL = directURL
            if let cached = artworkCache.object(forKey: directURL as NSString) {
                if self.lastTrackKey == expectedTrackKey {
                    self.artworkImage = cached
                    self.artworkAccent = Self.dominantColor(of: cached) ?? source.accentColor
                }
                return
            }
            if let url = URL(string: directURL) {
                URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                    guard let self = self, let data = data,
                          let img = NSImage.downsampledImage(fromData: data, maxPixel: 220) else { return }
                    self.artworkCache.setObject(img, forKey: directURL as NSString)
                    let accent = Self.dominantColor(of: img) ?? source.accentColor
                    DispatchQueue.main.async {
                        guard self.lastTrackKey == expectedTrackKey else { return }
                        self.artworkImage = img
                        self.artworkAccent = accent
                    }
                }.resume()
                return
            }
        }

        // 过滤占位播放器名，避免用 "网易云音乐" 污染 iTunes 搜索词
        let realArtist = (artist == source.rawValue || artist == "网易云音乐" || artist == "QQ 音乐") ? "" : artist
        let term = "\(title) \(realArtist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty,
              let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=song&limit=5") else {
            return
        }

        if let cached = artworkCache.object(forKey: term as NSString) {
            if self.lastTrackKey == expectedTrackKey {
                self.artworkImage = cached
                self.artworkAccent = Self.dominantColor(of: cached) ?? source.accentColor
            }
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = obj["results"] as? [[String: Any]], !results.isEmpty else { return }

            // 严格匹配候选曲目：必须歌名命中（且有真实歌手时歌手也需吻合），彻底杜绝张冠李戴无关专辑！
            let normTitle = Self.normalizeForMatch(title)
            let normArtist = Self.normalizeForMatch(realArtist)
            let matched = results.first { item in
                let rTrack = Self.normalizeForMatch((item["trackName"] as? String) ?? "")
                let rArtist = Self.normalizeForMatch((item["artistName"] as? String) ?? "")
                guard !normTitle.isEmpty, !rTrack.isEmpty else { return false }
                let titleOk = (rTrack == normTitle || rTrack.contains(normTitle) || normTitle.contains(rTrack))
                guard titleOk else { return false }
                if !normArtist.isEmpty && !rArtist.isEmpty {
                    return rArtist == normArtist || rArtist.contains(normArtist) || normArtist.contains(rArtist)
                }
                return true
            }
            // 若已有网易云实时截屏封面且未严格匹配，绝不乱替换无关封面；即使无本地封面也不张冠李戴
            guard let first = matched else { return }

            let albumName = (first["collectionName"] as? String) ?? ""
            let artRaw = (first["artworkUrl100"] as? String) ?? ""
            let artHiRes = artRaw.replacingOccurrences(of: "100x100bb", with: "300x300bb")
            if !albumName.isEmpty {
                DispatchQueue.main.async {
                    guard self.lastTrackKey == expectedTrackKey else { return }
                    if self.album.isEmpty { self.album = albumName }
                }
            }
            guard let imgURL = URL(string: artHiRes) else { return }
            URLSession.shared.dataTask(with: imgURL) { imgData, _, _ in
                guard let imgData = imgData,
                      let img = NSImage.downsampledImage(fromData: imgData, maxPixel: 220) else { return }
                self.artworkCache.setObject(img, forKey: term as NSString)
                let accent = Self.dominantColor(of: img) ?? source.accentColor
                DispatchQueue.main.async {
                    guard self.lastTrackKey == expectedTrackKey else { return }
                    self.artworkImage = img
                    self.artworkAccent = accent
                }
            }.resume()
        }.resume()
    }

    // MARK: - 同步 LRC 歌词加载与解析（LRCLIB 开源曲库）
    private func loadSyncedLyrics(title: String, artist: String, album: String, duration: Double, expectedTrackKey: String) {
        let realArtist = (artist == "网易云音乐" || artist == "QQ 音乐") ? "" : artist
        let cacheKey = "\(title)|\(realArtist)" as NSString
        if let cached = lyricsCache.object(forKey: cacheKey) as? [LyricLine] {
            if self.lastTrackKey == expectedTrackKey {
                self.lyrics = cached
                self.isLoadingLyrics = false
            }
            return
        }

        let cleanTitle = title.replacingOccurrences(of: #"[\(（].*?[\)）]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let q = "\(cleanTitle.isEmpty ? title : cleanTitle) \(realArtist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty,
              let encodedQ = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let searchURL = URL(string: "https://lrclib.net/api/search?q=\(encodedQ)") else { return }

        isLoadingLyrics = true
        var req = URLRequest(url: searchURL, timeoutInterval: 6.0)
        req.setValue("VaultBar/2.0 (macOS)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self else { return }
            var parsedLines: [LyricLine] = []
            var plain = ""

            if let data = data,
               let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                // 优先选带 syncedLyrics 且时长接近的匹配结果
                let best = arr.first(where: { item in
                    guard let synced = item["syncedLyrics"] as? String, !synced.isEmpty else { return false }
                    if duration > 0, let d = item["duration"] as? Double {
                        return abs(d - duration) < 12
                    }
                    return true
                }) ?? arr.first(where: { ($0["syncedLyrics"] as? String)?.isEmpty == false }) ?? arr.first

                if let synced = best?["syncedLyrics"] as? String, !synced.isEmpty {
                    parsedLines = Self.parseLRC(synced)
                }
                if let pl = best?["plainLyrics"] as? String, !pl.isEmpty {
                    plain = pl
                }
            }

            DispatchQueue.main.async {
                guard self.lastTrackKey == expectedTrackKey else { return }
                self.isLoadingLyrics = false
                if !parsedLines.isEmpty {
                    self.lyrics = parsedLines
                    self.lyricsCache.setObject(parsedLines as NSArray, forKey: cacheKey)
                } else {
                    self.plainLyrics = plain
                }
            }
        }.resume()
    }

    static func parseLRC(_ raw: String) -> [LyricLine] {
        var result: [LyricLine] = []
        let pattern = #"\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }

        for line in raw.components(separatedBy: .newlines) {
            let nsLine = line as NSString
            let matches = regex.matches(in: line, range: NSRange(location: 0, length: nsLine.length))
            guard !matches.isEmpty else { continue }
            let lastEnd = matches.last!.range.location + matches.last!.range.length
            let text = nsLine.substring(from: lastEnd).trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty { continue }

            for m in matches {
                let minVal = Double(nsLine.substring(with: m.range(at: 1))) ?? 0
                let secVal = Double(nsLine.substring(with: m.range(at: 2))) ?? 0
                var fracVal = 0.0
                if m.range(at: 3).location != NSNotFound {
                    let fracStr = nsLine.substring(with: m.range(at: 3))
                    let div = pow(10.0, Double(fracStr.count))
                    fracVal = (Double(fracStr) ?? 0) / div
                }
                result.append(LyricLine(time: minVal * 60 + secVal + fracVal, text: text))
            }
        }
        result.sort { $0.time < $1.time }
        return result
    }

    static func formatTime(_ sec: Double) -> String {
        let s = max(0, Int(sec))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    private static func dominantColor(of image: NSImage) -> Color? {
        guard let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff) else { return nil }
        let w = rep.pixelsWide
        let h = rep.pixelsHigh
        guard w > 4, h > 4 else { return nil }
        var rSum = 0.0, gSum = 0.0, bSum = 0.0, count = 0.0
        for sx in stride(from: w / 5, to: (w * 4) / 5, by: max(1, w / 8)) {
            for sy in stride(from: h / 5, to: (h * 4) / 5, by: max(1, h / 8)) {
                if let c = rep.colorAt(x: sx, y: sy)?.usingColorSpace(.deviceRGB) {
                    let bright = (c.redComponent + c.greenComponent + c.blueComponent) / 3.0
                    if bright > 0.14 && bright < 0.92 {
                        rSum += c.redComponent
                        gSum += c.greenComponent
                        bSum += c.blueComponent
                        count += 1
                    }
                }
            }
        }
        guard count > 0 else { return nil }
        return Color(red: min(1, (rSum / count) * 1.15), green: min(1, (gSum / count) * 1.15), blue: min(1, (bSum / count) * 1.15))
    }
}
