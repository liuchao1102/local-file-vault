import Foundation
import SwiftUI
import CoreLocation
import MapKit
import EventKit

struct HourlyWeatherSlot: Identifiable, Codable {
    let id: String
    let label: String
    let tempC: Int
    let symbol: String
}

struct WeatherSnapshot: Codable {
    let city: String
    let tempC: Int
    let feelsLikeC: Int
    let highC: Int
    let lowC: Int
    let humidity: Int
    let conditionText: String
    let sfSymbol: String
    let hourly: [HourlyWeatherSlot]
    let updatedAt: Date
}

struct CalendarAgendaItem: Identifiable {
    let id: String
    let title: String
    let timeText: String
    let accentHex: String
}

/// 极低内存生活小组件数据引擎（macOS 原生 CoreLocation 真实定位 + 直连防代理漂移兜底 + Open-Meteo 精准实时天气 + 农历/系统日历）
/// 按需激活：未放置对应小组件时 0 定位、0 定时器、0 网络请求
final class WidgetLifestyleManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    static let shared = WidgetLifestyleManager()

    static let presetCities: [(label: String, query: String)] = [
        ("自动定位", ""),
        ("深圳", "Shenzhen"),
        ("北京", "Beijing"),
        ("上海", "Shanghai"),
        ("广州", "Guangzhou"),
        ("杭州", "Hangzhou"),
        ("成都", "Chengdu"),
        ("香港", "Hong+Kong"),
        ("东京", "Tokyo")
    ]

    private static let presetCoords: [String: (lat: Double, lon: Double, label: String)] = [
        "Shenzhen":  (22.5431, 114.0579, "深圳"),
        "Beijing":   (39.9042, 116.4074, "北京"),
        "Shanghai":  (31.2304, 121.4737, "上海"),
        "Guangzhou": (23.1291, 113.2644, "广州"),
        "Hangzhou":  (30.2741, 120.1551, "杭州"),
        "Chengdu":   (30.5728, 104.0668, "成都"),
        "Hong+Kong": (22.3193, 114.1694, "香港"),
        "Tokyo":     (35.6762, 139.6503, "东京")
    ]

    @Published var weatherCityQuery: String = ""
    @Published var weatherCityLabel: String = "自动定位"
    @Published var weather: WeatherSnapshot
    @Published var isLoadingWeather: Bool = false
    @Published var todayEvents: [CalendarAgendaItem] = []

    private let cityQueryKey = "VaultBarWeatherCityQueryV1"
    private let cityLabelKey = "VaultBarWeatherCityLabelV1"
    private let weatherCacheKey = "VaultBarWeatherCacheV2"
    private let cachedLatKey = "VaultBarWeatherCachedLatV1"
    private let cachedLonKey = "VaultBarWeatherCachedLonV1"
    private let cachedGeoCityKey = "VaultBarWeatherCachedGeoCityV1"

    private var weatherTimer: Timer?
    private var weatherActive: Bool = false
    private var calendarActive: Bool = false
    private let eventStore = EKEventStore()

    private lazy var locationManager: CLLocationManager = {
        let m = CLLocationManager()
        m.delegate = self
        m.desiredAccuracy = kCLLocationAccuracyKilometer
        return m
    }()
    private var legacyGeocoderBox: AnyObject?
    private var activeReverseGeocodeRequest: AnyObject?
    private var pendingLocationTimeout: DispatchWorkItem?
    private var awaitingLocationFix: Bool = false

    /// 绕过系统 HTTP/SOCKS 代理的直连 Session（防止开代理/VPN 时 IP 定位飘到海外如 Phoenix）
    private lazy var directSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 7
        cfg.timeoutIntervalForResource = 10
        cfg.connectionProxyDictionary = [:]
        return URLSession(configuration: cfg)
    }()

    private static let chineseCal = Calendar(identifier: .chinese)
    private static let lunarMonths = ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
    private static let lunarDays = [
        "初一","初二","初三","初四","初五","初六","初七","初八","初九","初十",
        "十一","十二","十三","十四","十五","十六","十七","十八","十九","二十",
        "廿一","廿二","廿三","廿四","廿五","廿六","廿七","廿八","廿九","三十"
    ]

    private override init() {
        let q = UserDefaults.standard.string(forKey: cityQueryKey) ?? ""
        let l = UserDefaults.standard.string(forKey: cityLabelKey) ?? "自动定位"
        self.weatherCityQuery = q
        self.weatherCityLabel = l
        if let data = UserDefaults.standard.data(forKey: weatherCacheKey),
           let cached = try? JSONDecoder().decode(WeatherSnapshot.self, from: data) {
            self.weather = cached
        } else {
            self.weather = WeatherSnapshot(
                city: l == "自动定位" ? "定位中" : l,
                tempC: 22,
                feelsLikeC: 22,
                highC: 25,
                lowC: 17,
                humidity: 55,
                conditionText: "多云",
                sfSymbol: "cloud.sun.fill",
                hourly: [
                    HourlyWeatherSlot(id: "h0", label: "现在", tempC: 22, symbol: "cloud.sun.fill"),
                    HourlyWeatherSlot(id: "h1", label: "+3h", tempC: 21, symbol: "sun.max.fill"),
                    HourlyWeatherSlot(id: "h2", label: "+6h", tempC: 19, symbol: "moon.stars.fill"),
                    HourlyWeatherSlot(id: "h3", label: "明天", tempC: 24, symbol: "cloud.sun.fill")
                ],
                updatedAt: .distantPast
            )
        }
        super.init()
    }

    func updateActiveWidgets(_ kinds: Set<DesktopWidgetKind>) {
        let wantWeather = kinds.contains(.weather)
        let wantCalendar = kinds.contains(.calendar)

        if wantWeather && !weatherActive {
            weatherActive = true
            if Date().timeIntervalSince(weather.updatedAt) > 600 {
                refreshWeather()
            }
            weatherTimer?.invalidate()
            let t = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
                self?.refreshWeather()
            }
            t.tolerance = 120
            weatherTimer = t
        } else if !wantWeather && weatherActive {
            weatherActive = false
            weatherTimer?.invalidate()
            weatherTimer = nil
            pendingLocationTimeout?.cancel()
            pendingLocationTimeout = nil
            awaitingLocationFix = false
        }

        if wantCalendar && !calendarActive {
            calendarActive = true
            refreshCalendarEvents()
        } else if !wantCalendar {
            calendarActive = false
        }
    }

    func setWeatherCity(label: String, query: String) {
        weatherCityLabel = label
        weatherCityQuery = query
        UserDefaults.standard.set(label, forKey: cityLabelKey)
        UserDefaults.standard.set(query, forKey: cityQueryKey)
        refreshWeather()
    }

    func refreshWeather() {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, !self.isLoadingWeather else { return }
            self.isLoadingWeather = true

            // 1. 用户指定了预设城市：直接用精准经纬度查 Open-Meteo，秒级返回
            if !self.weatherCityQuery.isEmpty,
               let preset = Self.presetCoords[self.weatherCityQuery] {
                self.fetchOpenMeteo(lat: preset.lat, lon: preset.lon, cityName: preset.label)
                return
            }

            // 2. 自动定位模式：优先调用 macOS 原生 CoreLocation（Wi-Fi/系统定位服务，完全不受 VPN/代理出口 IP 影响！）
            let status = self.locationManager.authorizationStatus
            if status == .denied || status == .restricted {
                self.resolveLocationWithoutCoreLocation()
                return
            }

            self.awaitingLocationFix = true
            if status == .notDetermined {
                self.locationManager.requestWhenInUseAuthorization()
            }
            self.locationManager.requestLocation()

            // 5 秒内若 CoreLocation 未返回（如未开启系统定位或首次等待授权），平滑回退到无代理直连本地定位
            self.pendingLocationTimeout?.cancel()
            let timeout = DispatchWorkItem { [weak self] in
                guard let self = self, self.awaitingLocationFix else { return }
                self.awaitingLocationFix = false
                self.resolveLocationWithoutCoreLocation()
            }
            self.pendingLocationTimeout = timeout
            DispatchQueue.main.asyncAfter(deadline: .now() + 5.0, execute: timeout)
        }
    }

    // MARK: - CLLocationManagerDelegate

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard awaitingLocationFix else { return }
        let st = manager.authorizationStatus
        if st == .authorizedAlways {
            manager.requestLocation()
        } else if st == .denied || st == .restricted {
            awaitingLocationFix = false
            pendingLocationTimeout?.cancel()
            pendingLocationTimeout = nil
            resolveLocationWithoutCoreLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard awaitingLocationFix, let loc = locations.last else { return }
        awaitingLocationFix = false
        pendingLocationTimeout?.cancel()
        pendingLocationTimeout = nil

        let lat = loc.coordinate.latitude
        let lon = loc.coordinate.longitude
        UserDefaults.standard.set(lat, forKey: cachedLatKey)
        UserDefaults.standard.set(lon, forKey: cachedLonKey)

        // 用中文 locale 反向地理编码出精准城市名（如「深圳市」→「深圳」）
        reverseGeocodeCity(for: loc) { [weak self] rawCity in
            guard let self = self else { return }
            let cleanCity = Self.cleanChineseCityName(rawCity)
            let finalName = cleanCity.isEmpty ? (UserDefaults.standard.string(forKey: self.cachedGeoCityKey) ?? "本地") : cleanCity
            if !cleanCity.isEmpty {
                UserDefaults.standard.set(cleanCity, forKey: self.cachedGeoCityKey)
            }
            self.fetchOpenMeteo(lat: lat, lon: lon, cityName: finalName)
        }
    }

    private func reverseGeocodeCity(for loc: CLLocation, completion: @escaping (String) -> Void) {
        if #available(macOS 26.0, *) {
            (activeReverseGeocodeRequest as? MKReverseGeocodingRequest)?.cancel()
            guard let req = MKReverseGeocodingRequest(location: loc) else {
                completion("")
                return
            }
            req.preferredLocale = Locale(identifier: "zh_Hans_CN")
            activeReverseGeocodeRequest = req
            req.getMapItems { items, _ in
                let item = items?.first
                let rawCity = item?.addressRepresentations?.cityName
                    ?? item?.addressRepresentations?.cityWithContext
                    ?? item?.name
                    ?? ""
                completion(rawCity)
            }
        } else {
            reverseGeocodeCityLegacy(for: loc, completion: completion)
        }
    }

    @available(macOS, introduced: 13.0, deprecated: 26.0)
    private func reverseGeocodeCityLegacy(for loc: CLLocation, completion: @escaping (String) -> Void) {
        let g = (legacyGeocoderBox as? CLGeocoder) ?? CLGeocoder()
        legacyGeocoderBox = g
        g.cancelGeocode()
        g.reverseGeocodeLocation(loc, preferredLocale: Locale(identifier: "zh_Hans_CN")) { placemarks, _ in
            let pm = placemarks?.first
            let rawCity = pm?.locality ?? pm?.subAdministrativeArea ?? pm?.administrativeArea ?? ""
            completion(rawCity)
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        guard awaitingLocationFix else { return }
        awaitingLocationFix = false
        pendingLocationTimeout?.cancel()
        pendingLocationTimeout = nil
        resolveLocationWithoutCoreLocation()
    }

    // MARK: - 无代理直连本地定位兜底（防止 VPN/代理把 IP 定位到 Phoenix 等海外节点）

    private func resolveLocationWithoutCoreLocation() {
        // 先检查是否已有 CoreLocation 缓存的真实物理坐标
        let savedLat = UserDefaults.standard.double(forKey: cachedLatKey)
        let savedLon = UserDefaults.standard.double(forKey: cachedLonKey)
        let savedCity = UserDefaults.standard.string(forKey: cachedGeoCityKey) ?? ""
        if savedLat != 0 && savedLon != 0 && !savedCity.isEmpty {
            fetchOpenMeteo(lat: savedLat, lon: savedLon, cityName: savedCity)
            return
        }

        // 方案 A：绕过系统代理直连国内运营商 IP 归属接口（pconline）获取真实物理城市
        if let url = URL(string: "https://whois.pconline.com.cn/ipJson.jsp?json=true") {
            var req = URLRequest(url: url, timeoutInterval: 6)
            req.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)", forHTTPHeaderField: "User-Agent")
            directSession.dataTask(with: req) { [weak self] data, _, _ in
                guard let self = self else { return }
                if let data = data {
                    // pconline 返回 GBK 编码 JSON
                    let cfEnc = CFStringEncodings.GB_18030_2000
                    let nsEnc = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(cfEnc.rawValue))
                    let text = String(data: data, encoding: String.Encoding(rawValue: nsEnc)) ?? String(data: data, encoding: .utf8) ?? ""
                    if let jsonData = text.data(using: .utf8),
                       let obj = try? JSONSerialization.jsonObject(with: jsonData) as? [String: Any] {
                        let cityRaw = (obj["city"] as? String) ?? (obj["pro"] as? String) ?? ""
                        let clean = Self.cleanChineseCityName(cityRaw)
                        if !clean.isEmpty {
                            self.geocodeCityAndFetchWeather(cityName: clean)
                            return
                        }
                    }
                }
                self.resolveViaDirectIpWhois()
            }.resume()
            return
        }
        resolveViaDirectIpWhois()
    }

    private func resolveViaDirectIpWhois() {
        guard let url = URL(string: "https://ipwho.is/") else {
            DispatchQueue.main.async { self.isLoadingWeather = false }
            return
        }
        let req = URLRequest(url: url, timeoutInterval: 6)
        directSession.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self else { return }
            if let data = data,
               let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let lat = obj["latitude"] as? Double,
               let lon = obj["longitude"] as? Double {
                let rawCity = (obj["city"] as? String) ?? ""
                let city = Self.cleanChineseCityName(Self.localizeCityName(rawCity))
                self.fetchOpenMeteo(lat: lat, lon: lon, cityName: city.isEmpty ? "本地" : city)
            } else {
                // 最终兜底：中国时区默认取北京/上海或提示刷新
                self.fetchOpenMeteo(lat: 39.9042, lon: 116.4074, cityName: "北京")
            }
        }.resume()
    }

    private func geocodeCityAndFetchWeather(cityName: String) {
        // 先查内置主要城市坐标（零延迟）
        for (_, item) in Self.presetCoords where item.label == cityName {
            fetchOpenMeteo(lat: item.lat, lon: item.lon, cityName: cityName)
            return
        }
        // 使用 Open-Meteo 官方中文地理编码查询任意中国/全球地级市经纬度
        let q = cityName.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cityName
        guard let url = URL(string: "https://geocoding-api.open-meteo.com/v1/search?name=\(q)&count=1&language=zh&format=json") else {
            resolveViaDirectIpWhois()
            return
        }
        URLSession.shared.dataTask(with: URLRequest(url: url, timeoutInterval: 7)) { [weak self] data, _, _ in
            guard let self = self else { return }
            if let data = data,
               let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let results = root["results"] as? [[String: Any]],
               let first = results.first,
               let lat = first["latitude"] as? Double,
               let lon = first["longitude"] as? Double {
                UserDefaults.standard.set(lat, forKey: self.cachedLatKey)
                UserDefaults.standard.set(lon, forKey: self.cachedLonKey)
                UserDefaults.standard.set(cityName, forKey: self.cachedGeoCityKey)
                self.fetchOpenMeteo(lat: lat, lon: lon, cityName: cityName)
            } else {
                self.resolveViaDirectIpWhois()
            }
        }.resume()
    }

    // MARK: - Open-Meteo 精准实时 + 逐小时 + 明日天气引擎（免费免 Key，按真实坐标返回）

    private func fetchOpenMeteo(lat: Double, lon: Double, cityName: String) {
        let urlStr = String(
            format: "https://api.open-meteo.com/v1/forecast?latitude=%.4f&longitude=%.4f&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,weather_code&hourly=temperature_2m,weather_code,is_day&daily=weather_code,temperature_2m_max,temperature_2m_min&timezone=auto&forecast_days=2",
            lat, lon
        )
        guard let url = URL(string: urlStr) else {
            DispatchQueue.main.async { self.isLoadingWeather = false }
            return
        }
        let req = URLRequest(url: url, timeoutInterval: 10)
        URLSession.shared.dataTask(with: req) { [weak self] data, _, _ in
            guard let self = self else { return }
            defer { DispatchQueue.main.async { self.isLoadingWeather = false } }

            guard let data = data,
                  let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let cur = root["current"] as? [String: Any] else { return }

            let tempC = Int(round((cur["temperature_2m"] as? Double) ?? 20))
            let feelsC = Int(round((cur["apparent_temperature"] as? Double) ?? Double(tempC)))
            let humidity = Int(round((cur["relative_humidity_2m"] as? Double) ?? 55))
            let isDay = ((cur["is_day"] as? Int) ?? 1) == 1
            let wmoCode = (cur["weather_code"] as? Int) ?? 1
            let (zhCond, curSymbol) = Self.mapWMOCode(wmoCode, isNight: !isDay)

            var highC = tempC + 3
            var lowC = tempC - 4
            var tomorrowMax = tempC + 2
            var tomorrowSym = "cloud.sun.fill"

            if let daily = root["daily"] as? [String: Any] {
                if let maxArr = daily["temperature_2m_max"] as? [Double], let tMax = maxArr.first {
                    highC = Int(round(tMax))
                    if maxArr.count > 1 { tomorrowMax = Int(round(maxArr[1])) }
                }
                if let minArr = daily["temperature_2m_min"] as? [Double], let tMin = minArr.first {
                    lowC = Int(round(tMin))
                }
                if let codeArr = daily["weather_code"] as? [Int], codeArr.count > 1 {
                    tomorrowSym = Self.mapWMOCode(codeArr[1], isNight: false).1
                }
            }

            // 精准构造 4 张预报卡片：[现在, +3小时, +6小时, 明天]（永不乱序）
            var slots: [HourlyWeatherSlot] = [
                HourlyWeatherSlot(id: "h0", label: "现在", tempC: tempC, symbol: curSymbol)
            ]

            if let hourly = root["hourly"] as? [String: Any],
               let times = hourly["time"] as? [String],
               let temps = hourly["temperature_2m"] as? [Double],
               let codes = hourly["weather_code"] as? [Int] {
                let isDays = hourly["is_day"] as? [Int]
                let curTimeStr = (cur["time"] as? String) ?? ""
                // 找到当前小时在 hourly 数组中的索引
                let curHourPrefix = String(curTimeStr.prefix(13)) // "2026-12-18T20"
                let baseIdx = times.firstIndex(where: { $0.hasPrefix(curHourPrefix) }) ?? 0

                for (slotNum, step) in [3, 6].enumerated() {
                    let targetIdx = baseIdx + step
                    if targetIdx < times.count && targetIdx < temps.count && targetIdx < codes.count {
                        let tStr = times[targetIdx] // "2026-12-18T23:00"
                        let hourPart: String = {
                            if let tRange = tStr.range(of: "T") {
                                let afterT = tStr[tRange.upperBound...]
                                return String(afterT.prefix(2)) + "时"
                            }
                            return "+\(step)h"
                        }()
                        let hTemp = Int(round(temps[targetIdx]))
                        let hIsNight: Bool = {
                            if let arr = isDays, targetIdx < arr.count { return arr[targetIdx] == 0 }
                            return false
                        }()
                        let (_, hSym) = Self.mapWMOCode(codes[targetIdx], isNight: hIsNight)
                        slots.append(HourlyWeatherSlot(id: "h\(slotNum + 1)", label: hourPart, tempC: hTemp, symbol: hSym))
                    }
                }
            }

            while slots.count < 3 {
                let idx = slots.count
                slots.append(HourlyWeatherSlot(id: "pad\(idx)", label: "+\(idx * 3)h", tempC: max(lowC, tempC - idx), symbol: curSymbol))
            }
            slots.append(HourlyWeatherSlot(id: "hTom", label: "明天", tempC: tomorrowMax, symbol: tomorrowSym))

            let snap = WeatherSnapshot(
                city: cityName,
                tempC: tempC,
                feelsLikeC: feelsC,
                highC: highC,
                lowC: lowC,
                humidity: humidity,
                conditionText: zhCond,
                sfSymbol: curSymbol,
                hourly: Array(slots.prefix(4)),
                updatedAt: Date()
            )
            if let encoded = try? JSONEncoder().encode(snap) {
                UserDefaults.standard.set(encoded, forKey: self.weatherCacheKey)
            }
            DispatchQueue.main.async {
                self.weather = snap
            }
        }.resume()
    }

    /// 无感读取系统日历今日日程（仅在已授权时读取，绝不主动弹权限打扰用户）
    func refreshCalendarEvents() {
        let status = EKEventStore.authorizationStatus(for: .event)
        let allowed: Bool
        if #available(macOS 14.0, *) {
            allowed = (status == .fullAccess)
        } else {
            allowed = (status == .authorized)
        }
        guard allowed else {
            DispatchQueue.main.async { self.todayEvents = [] }
            return
        }
        let cal = Calendar.current
        let start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: 1, to: start) ?? Date().addingTimeInterval(86400)
        let pred = eventStore.predicateForEvents(withStart: start, end: end, calendars: nil)
        let raw = eventStore.events(matching: pred).sorted { $0.startDate < $1.startDate }
        let mapped: [CalendarAgendaItem] = raw.prefix(4).map { ev in
            let timeStr = ev.isAllDay ? "全天" : SharedFormatters.hm(ev.startDate)
            return CalendarAgendaItem(
                id: ev.eventIdentifier ?? UUID().uuidString,
                title: ev.title ?? "日程",
                timeText: timeStr,
                accentHex: "#38BDF8"
            )
        }
        DispatchQueue.main.async {
            self.todayEvents = mapped
        }
    }

    /// 计算真实中文农历（如「十一月初十」）
    static func lunarDateString(for date: Date = Date()) -> String {
        let comps = chineseCal.dateComponents([.month, .day], from: date)
        let mIdx = max(1, min(12, comps.month ?? 1)) - 1
        let dIdx = max(1, min(30, comps.day ?? 1)) - 1
        let isLeap = comps.isLeapMonth == true
        return "\(isLeap ? "闰" : "")\(lunarMonths[mIdx])月\(lunarDays[dIdx])"
    }

    static func weekdayShortCN(for date: Date = Date()) -> String {
        let w = Calendar.current.component(.weekday, from: date) // 1=Sun ... 7=Sat
        let names = ["周日", "周一", "周二", "周三", "周四", "周五", "周六"]
        return names[max(0, min(6, w - 1))]
    }

    private static func cleanChineseCityName(_ raw: String) -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["市", "特别行政区", "地区", "自治州"] {
            if s.count > suffix.count && s.hasSuffix(suffix) {
                s = String(s.dropLast(suffix.count))
                break
            }
        }
        return s
    }

    private static func localizeCityName(_ raw: String) -> String {
        let map: [String: String] = [
            "Shenzhen": "深圳", "Beijing": "北京", "Shanghai": "上海",
            "Guangzhou": "广州", "Hangzhou": "杭州", "Chengdu": "成都",
            "Hong Kong": "香港", "Tokyo": "东京", "Nanjing": "南京",
            "Wuhan": "武汉", "Xian": "西安", "Chongqing": "重庆",
            "Suzhou": "苏州", "Tianjin": "天津", "Changsha": "长沙",
            "Xiamen": "厦门", "Qingdao": "青岛", "Ningbo": "宁波",
            "Zhengzhou": "郑州", "Hefei": "合肥", "Fuzhou": "福州",
            "Jinan": "济南", "Kunming": "昆明", "Dalian": "大连",
            "Shenyang": "沈阳", "Harbin": "哈尔滨", "Zhuhai": "珠海",
            "Dongguan": "东莞", "Foshan": "佛山", "Wuxi": "无锡"
        ]
        return map[raw] ?? raw
    }

    /// WMO 标准国际气象码 → 中文天气 + 日/夜 SF Symbol
    private static func mapWMOCode(_ code: Int, isNight: Bool = false) -> (String, String) {
        switch code {
        case 0:
            return ("晴朗", isNight ? "moon.stars.fill" : "sun.max.fill")
        case 1:
            return ("晴间多云", isNight ? "cloud.moon.fill" : "sun.max.fill")
        case 2:
            return ("多云", isNight ? "cloud.moon.fill" : "cloud.sun.fill")
        case 3:
            return ("阴天", "cloud.fill")
        case 45, 48:
            return ("有雾", "cloud.fog.fill")
        case 51, 53, 55, 56, 57:
            return ("毛毛雨", "cloud.drizzle.fill")
        case 61, 80:
            return ("小雨", "cloud.rain.fill")
        case 63, 81:
            return ("中雨", "cloud.rain.fill")
        case 65, 66, 67, 82:
            return ("大雨", "cloud.heavyrain.fill")
        case 71, 73, 75, 77, 85, 86:
            return ("降雪", "cloud.snow.fill")
        case 95, 96, 99:
            return ("雷阵雨", "cloud.bolt.rain.fill")
        default:
            return ("多云", isNight ? "cloud.moon.fill" : "cloud.sun.fill")
        }
    }
}
