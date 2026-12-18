import Foundation
import AppKit
import SwiftUI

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
        case .netease:    return ["/Applications/NetEaseMusic.app"]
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

    init() {
        artworkCache.countLimit = 4
        lyricsCache.countLimit = 6
        detectInstalledPlayers()
        installPlaybackNotifications()
    }

    deinit {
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

    func onPopoverOpened() {
        popoverVisible = true
        refreshNowPlaying()
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.6, repeats: true) { [weak self] _ in
            self?.refreshNowPlaying()
        }
        pollTimer?.tolerance = 0.5
        tickTimer?.invalidate()
        tickTimer = Timer.scheduledTimer(withTimeInterval: 0.75, repeats: true) { [weak self] _ in
            guard let self = self, self.isPlaying else { return }
            if self.durationSec > 0 {
                self.elapsedSec = min(self.durationSec, self.elapsedSec + 0.75)
            } else {
                self.elapsedSec += 0.75
            }
        }
        tickTimer?.tolerance = 0.15
    }

    func onPopoverClosed() {
        popoverVisible = false
        pollTimer?.invalidate()
        pollTimer = nil
        tickTimer?.invalidate()
        tickTimer = nil
    }

    /// 灵动刘海屏模式专用超轻量后台音乐探测：先零开销检查进程列表，无音乐 App 运行时 0 子进程 0% CPU
    func setNotchBackgroundPolling(_ enabled: Bool) {
        notchPollingEnabled = enabled
        notchPollTimer?.invalidate()
        notchPollTimer = nil
        guard enabled else { return }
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
                self.refreshNowPlaying()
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
        let t = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { _ in check() }
        t.tolerance = 1.0
        t.tolerance = 0.6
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
        case .netease, .qqMusic:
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
        case .netease, .qqMusic:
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
        case .netease, .qqMusic:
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
    func refreshNowPlaying() {
        DispatchQueue.global(qos: .utility).async {
            let running = NSWorkspace.shared.runningApplications
            let bundleSet = Set(running.compactMap { $0.bundleIdentifier })

            var candidates: [(MusicPlayerSource, Bool, String, String, String, String, Double, Double)] = []

            if bundleSet.contains("com.apple.Music"), let r = self.queryAppleMusic() {
                candidates.append(r)
            }
            if bundleSet.contains("com.spotify.client"), let r = self.querySpotify() {
                candidates.append(r)
            }
            if bundleSet.contains("com.netease.163music"), let r = self.queryWindowPlayer(source: .netease, ownerHint: "NetEaseMusic", bundleId: "com.netease.163music") {
                candidates.append(r)
            }
            if bundleSet.contains("com.tencent.QQMusicMac"), let r = self.queryWindowPlayer(source: .qqMusic, ownerHint: "QQMusic", bundleId: "com.tencent.QQMusicMac") {
                candidates.append(r)
            }

            // 优先展示正在播放的播放器，其次展示暂停中的播放器
            let chosen = candidates.first(where: { $0.1 }) ?? candidates.first
            let queriedVol = chosen.flatMap { self.fetchCurrentPlayerVolume(for: $0.0) }

            DispatchQueue.main.async {
                guard let pick = chosen else {
                    self.source = .none
                    self.isPlaying = false
                    self.title = ""
                    self.artist = ""
                    self.album = ""
                    self.elapsedSec = 0
                    self.durationSec = 0
                    return
                }

                let (src, playing, t, ar, al, artURL, pos, dur) = pick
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
                    self.elapsedSec = pos
                } else if newKey != self.lastTrackKey {
                    self.durationSec = 0
                    self.elapsedSec = 0
                }

                if newKey != self.lastTrackKey {
                    self.lastTrackKey = newKey
                    self.lyrics = []
                    self.plainLyrics = ""
                    if al.isEmpty { self.album = "" }
                    self.artworkAccent = src.accentColor
                    self.loadArtworkAndMeta(source: src, title: t, artist: ar, directURL: artURL)
                    self.loadSyncedLyrics(title: t, artist: ar, album: al, duration: dur)
                } else if !artURL.isEmpty && artURL != self.lastArtworkURL {
                    self.loadArtworkAndMeta(source: src, title: t, artist: ar, directURL: artURL)
                }
            }
        }
    }

    private func queryAppleMusic() -> (MusicPlayerSource, Bool, String, String, String, String, Double, Double)? {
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
        return (.appleMusic, playing, parts[1], parts[2], parts[3], "", pos, dur)
    }

    private func querySpotify() -> (MusicPlayerSource, Bool, String, String, String, String, Double, Double)? {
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
        return (.spotify, playing, parts[1], parts[2], parts[3], parts[4], pos, dur)
    }

    /// 网易云音乐 / QQ 音乐：通过系统窗口标题零侵入提取「歌名 - 歌手」
    private func queryWindowPlayer(source: MusicPlayerSource, ownerHint: String, bundleId: String) -> (MusicPlayerSource, Bool, String, String, String, String, Double, Double)? {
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
                if !clean.isEmpty && clean != ownerHint && clean != "网易云音乐" && clean != "QQ音乐" && clean != "QQMusic" && clean != "桌面歌词" && clean != "Item-0" {
                    if clean.contains(" - ") || clean.contains("-") {
                        bestTitle = clean
                        break
                    } else if bestTitle.isEmpty {
                        bestTitle = clean
                    }
                }
            }
        }
        guard !bestTitle.isEmpty else { return nil }

        let titlePart: String
        let artistPart: String
        if let range = bestTitle.range(of: " - ") {
            titlePart = String(bestTitle[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            artistPart = String(bestTitle[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else if let range = bestTitle.range(of: "-") {
            titlePart = String(bestTitle[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            artistPart = String(bestTitle[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        } else {
            titlePart = bestTitle
            artistPart = source.rawValue
        }
        return (source, true, titlePart, artistPart, "", "", 0, 0)
    }

    // MARK: - 专辑封面获取与主色提取（直连 Spotify / Apple Music / iTunes 公共检索）
    private func loadArtworkAndMeta(source: MusicPlayerSource, title: String, artist: String, directURL: String) {
        if !directURL.isEmpty {
            lastArtworkURL = directURL
            if let cached = artworkCache.object(forKey: directURL as NSString) {
                self.artworkImage = cached
                self.artworkAccent = Self.dominantColor(of: cached) ?? source.accentColor
                return
            }
            if let url = URL(string: directURL) {
                URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
                    guard let self = self, let data = data,
                          let img = NSImage.downsampledImage(fromData: data, maxPixel: 220) else { return }
                    self.artworkCache.setObject(img, forKey: directURL as NSString)
                    let accent = Self.dominantColor(of: img) ?? source.accentColor
                    DispatchQueue.main.async {
                        self.artworkImage = img
                        self.artworkAccent = accent
                    }
                }.resume()
                return
            }
        }

        // Apple Music / 网易云 / QQ 音乐：通过 iTunes 公开元数据自动补全高清封面与专辑名（全球检索兼容华语与外文曲目）
        let term = "\(title) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard let encoded = term.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let url = URL(string: "https://itunes.apple.com/search?term=\(encoded)&entity=song&limit=1") else {
            return
        }

        if let cached = artworkCache.object(forKey: term as NSString) {
            self.artworkImage = cached
            self.artworkAccent = Self.dominantColor(of: cached) ?? source.accentColor
            return
        }

        URLSession.shared.dataTask(with: url) { [weak self] data, _, _ in
            guard let self = self, let data = data,
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let results = obj["results"] as? [[String: Any]],
                  let first = results.first else { return }
            let albumName = (first["collectionName"] as? String) ?? ""
            let artRaw = (first["artworkUrl100"] as? String) ?? ""
            let artHiRes = artRaw.replacingOccurrences(of: "100x100bb", with: "300x300bb")
            if !albumName.isEmpty {
                DispatchQueue.main.async {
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
                    self.artworkImage = img
                    self.artworkAccent = accent
                }
            }.resume()
        }.resume()
    }

    // MARK: - 同步 LRC 歌词加载与解析（LRCLIB 开源曲库）
    private func loadSyncedLyrics(title: String, artist: String, album: String, duration: Double) {
        let cacheKey = "\(title)|\(artist)" as NSString
        if let cached = lyricsCache.object(forKey: cacheKey) as? [LyricLine] {
            self.lyrics = cached
            self.isLoadingLyrics = false
            return
        }

        let cleanTitle = title.replacingOccurrences(of: #"[\(（].*?[\)）]"#, with: "", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let q = "\(cleanTitle.isEmpty ? title : cleanTitle) \(artist)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard let encodedQ = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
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
