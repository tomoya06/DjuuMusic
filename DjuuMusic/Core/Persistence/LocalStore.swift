import Foundation

/// 播放模式 / 播放历史 / 最近队列 / 登录资料的本地持久化（UserDefaults）。
enum LocalStore {

    private static let defaults = UserDefaults.standard

    private enum Keys {
        static let mode = "djuu.playmode"
        static let history = "djuu.history"
        static let lastQueue = "djuu.lastqueue"
        static let lastTrackID = "djuu.lasttrack"
        static let profile = "djuu.profile"
        static let volume = "djuu.volume"
    }

    private static let encoder = JSONEncoder()
    private static let decoder = JSONDecoder()

    // MARK: - Play mode

    static var mode: PlayMode {
        get { PlayMode(rawValue: defaults.integer(forKey: Keys.mode)) ?? .loopAll }
        set { defaults.set(newValue.rawValue, forKey: Keys.mode) }
    }

    // MARK: - App volume（仅 app 内增益，与系统音量无关）

    static var volume: Double {
        get {
            guard defaults.object(forKey: Keys.volume) != nil else { return 1.0 }
            return min(max(defaults.double(forKey: Keys.volume), 0), 1)
        }
        set { defaults.set(newValue, forKey: Keys.volume) }
    }

    // MARK: - History（我的-播放历史）

    static var history: [Track] {
        load([Track].self, forKey: Keys.history) ?? []
    }

    static func appendHistory(_ track: Track) {
        var list = history.filter { $0.id != track.id }
        list.insert(track, at: 0)
        if list.count > 100 { list = Array(list.prefix(100)) }
        save(list, forKey: Keys.history)
    }

    static func removeHistory(id: Int) {
        save(history.filter { $0.id != id }, forKey: Keys.history)
    }

    static func clearHistory() {
        defaults.removeObject(forKey: Keys.history)
    }

    // MARK: - Last queue（冷启动恢复队列，不自动播放）

    static var lastQueue: [Track] {
        get { load([Track].self, forKey: Keys.lastQueue) ?? [] }
        set { save(newValue, forKey: Keys.lastQueue) }
    }

    static var lastTrackID: Int? {
        get {
            guard defaults.object(forKey: Keys.lastTrackID) != nil else { return nil }
            return defaults.integer(forKey: Keys.lastTrackID)
        }
        set {
            if let newValue { defaults.set(newValue, forKey: Keys.lastTrackID) }
            else { defaults.removeObject(forKey: Keys.lastTrackID) }
        }
    }

    // MARK: - Profile（登录态）

    static var profile: UserProfile? {
        get { load(UserProfile.self, forKey: Keys.profile) }
        set {
            if let newValue { save(newValue, forKey: Keys.profile) }
            else { defaults.removeObject(forKey: Keys.profile) }
        }
    }

    static var isLoggedIn: Bool { profile != nil }

    /// 复刻 H5 鉴权：登录响应的 token 要写成 host-only cookie（m.djuu.com，30 天），
    /// /user/collect 等接口校验的是它而非服务端 PHPSESSID。
    /// 登录后与每次启动时调用；HTTPCookieStorage 可能被系统清理，从 profile 恢复。
    static func syncAuthCookie() {
        guard let token = profile?.token, !token.isEmpty else { return }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.!~*'()")
        let value = token.addingPercentEncoding(withAllowedCharacters: allowed) ?? token
        let storage = HTTPCookieStorage.shared
        if let cookies = storage.cookies(for: DjuuClient.baseURL),
           cookies.contains(where: { $0.name == "token" && $0.value == value }) {
            return
        }
        storage.cookies(for: DjuuClient.baseURL)?
            .filter { $0.name == "token" }
            .forEach(storage.deleteCookie)
        guard let cookie = HTTPCookie(properties: [
            .domain: DjuuClient.baseURL.host ?? "m.djuu.com",
            .path: "/",
            .name: "token",
            .value: value,
            .expires: Date().addingTimeInterval(30 * 24 * 3600),
        ]) else { return }
        storage.setCookie(cookie)
    }

    static func logout() {
        profile = nil
        if let cookies = HTTPCookieStorage.shared.cookies(for: DjuuClient.baseURL) {
            for cookie in cookies {
                HTTPCookieStorage.shared.deleteCookie(cookie)
            }
        }
    }

    // MARK: - Helpers

    private static func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? decoder.decode(T.self, from: data)
    }

    private static func save<T: Encodable>(_ value: T, forKey key: String) {
        if let data = try? encoder.encode(value) {
            defaults.set(data, forKey: key)
        }
    }
}
