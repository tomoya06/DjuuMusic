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
        static let lastKeepAlive = "djuu.lastkeepalive"
        static let autoLoginUsername = "djuu.autologin.username"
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

    // MARK: - Auth cookie（复刻 H5 鉴权）

    /// 复刻 H5 鉴权：登录响应的 token 写成 host-only cookie（m.djuu.com，30 天），
    /// /user/collect 等接口校验的是它而非服务端 PHPSESSID（实测 24h 过期）。
    /// 登录后与每次启动、每个 /user 响应后调用。双向同步：服务端滑动续期可能
    /// 轮换 token（Set-Cookie 新值），罐里的值比 profile 新，以罐为准回写 profile；
    /// 罐被系统清掉时才用 profile 恢复，绝不拿旧 profile 值覆盖罐里的新值。
    static func syncAuthCookie() {
        let storage = HTTPCookieStorage.shared
        if let jarValue = storage.cookies(for: DjuuClient.baseURL)?
            .first(where: { $0.name == "token" && !$0.value.isEmpty })?.value {
            if let raw = jarValue.removingPercentEncoding, !raw.isEmpty,
               let existing = profile, existing.token != raw {
                var updated = existing
                updated.token = raw
                profile = updated
            }
            return
        }
        guard let token = profile?.token, !token.isEmpty else { return }
        setTokenCookie(token)
    }

    /// 登录成功后调用：服务端刚发的 token 是最新凭证，强制覆盖罐里任何旧值。
    static func login(_ profile: UserProfile) {
        self.profile = profile
        let storage = HTTPCookieStorage.shared
        storage.cookies(for: DjuuClient.baseURL)?
            .filter { $0.name == "token" }
            .forEach(storage.deleteCookie)
        setTokenCookie(profile.token ?? "")
    }

    private static func setTokenCookie(_ token: String) {
        guard !token.isEmpty else { return }
        // H5 写 cookie 时 encodeURIComponent，PHP 读取时自动 urldecode，须保持一致。
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-_.!~*'()")
        let value = token.addingPercentEncoding(withAllowedCharacters: allowed) ?? token
        guard let cookie = HTTPCookie(properties: [
            .domain: DjuuClient.baseURL.host ?? "m.djuu.com",
            .path: "/",
            .name: "token",
            .value: value,
            .expires: Date().addingTimeInterval(30 * 24 * 3600),
        ]) else { return }
        HTTPCookieStorage.shared.setCookie(cookie)
    }

    // MARK: - Session keepalive（滑动续期）

    /// 上次保活时间：认证请求会触发服务端滑动续期，app 播放/浏览全程不碰 /user，
    /// 长时间不发认证请求 token 会服务端过期，须定期保活。
    static var lastKeepAlive: Date? {
        get { defaults.object(forKey: Keys.lastKeepAlive) as? Date }
        set {
            if let newValue { defaults.set(newValue, forKey: Keys.lastKeepAlive) }
            else { defaults.removeObject(forKey: Keys.lastKeepAlive) }
        }
    }

    // MARK: - 自动续登凭据（账密登录，用户主动记住才写入；密码仅存 Keychain）

    static var autoLoginCredentials: (username: String, password: String)? {
        guard let username = defaults.string(forKey: Keys.autoLoginUsername), !username.isEmpty,
              let password = Keychain.get() else { return nil }
        return (username, password)
    }

    static func saveAutoLogin(username: String, password: String) {
        defaults.set(username, forKey: Keys.autoLoginUsername)
        Keychain.set(password)
    }

    static func clearAutoLogin() {
        defaults.removeObject(forKey: Keys.autoLoginUsername)
        Keychain.remove()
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
