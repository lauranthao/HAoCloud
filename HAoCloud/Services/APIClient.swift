import Foundation
import UIKit

// 官方开放平台客户端。公共参数已核实：
// appId、sign、signType=RSA_SHA256、timestamp（毫秒）、
// accessToken（需用户态时）、bizContent（业务 JSON 字符串）、device（设备 JSON 字符串）。
@MainActor
final class APIClient: ObservableObject {
    let credentials: Credentials
    private var anonymousToken = ""
    private var anonymousTokenValidUntil: Date?
    private var cachedClientIP = ""
    private var clientIPValidUntil: Date?

    init(credentials: Credentials) {
        self.credentials = credentials
    }

    // device 取值隔离在一处：个人应用专属取值文档未写，先填 iOS 合理值，
    // 待实测；服务端若报 device 相关错误，只改这里。
    private func deviceJSON() async -> String {
        // 个人应用的 device 约定（官方 CLI 同款取值）：os/channel/brand 均为 ncmcli，
        // deviceType 为 openapi。填 iOS/Apple 等自创值服务端报 code 400 公共参数校验失败。
        let device: [String: Any] = [
            "deviceType": "openapi",
            "os": "ncmcli",
            "osVer": UIDevice.current.systemVersion,
            "appVer": "0.1.0",
            "model": "iOS_arm64_cli",
            "brand": "ncmcli",
            "channel": "ncmcli",
            "deviceId": "ncmcli_" + (UIDevice.current.identifierForVendor?.uuidString.replacingOccurrences(of: "-", with: "").lowercased() ?? "unknown"),
            "clientIp": await clientIP()
        ]
        let data = (try? JSONSerialization.data(withJSONObject: device, options: [.sortedKeys])) ?? Data("{}".utf8)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    // 服务端要求 device 带 clientIp（缺了报 code 2511），取公网 IP 并缓存 10 分钟。
    // 三个查询服务并行竞速，4 秒拿不到就用兜底值，不让测试连接长时间转圈。
    private func clientIP() async -> String {
        if !cachedClientIP.isEmpty, let until = clientIPValidUntil, until > Date() {
            return cachedClientIP
        }
        let urls = ["https://api.ipify.org?format=json", "https://api.ip.sb/jsonip", "https://ifconfig.me/ip"]
        let ip = await withTaskGroup(of: String?.self) { group -> String? in
            for urlString in urls {
                group.addTask {
                    guard let url = URL(string: urlString) else { return nil }
                    var req = URLRequest(url: url)
                    req.timeoutInterval = 4
                    guard let (data, _) = try? await URLSession.shared.data(for: req) else { return nil }
                    if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                       let value = json["ip"] as? String, !value.isEmpty {
                        return value
                    }
                    let text = (String(data: data, encoding: .utf8) ?? "")
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    return text.split(separator: ".").count == 4 ? text : nil
                }
            }
            for await result in group {
                if let result {
                    group.cancelAll()
                    return result
                }
            }
            return nil
        }
        if let ip {
            cachedClientIP = ip
            clientIPValidUntil = Date().addingTimeInterval(600)
            return ip
        }
        return cachedClientIP.isEmpty ? "127.0.0.1" : cachedClientIP
    }

    // MARK: - 基础请求

    // accessToken 传 nil 用实名登录 token（没登录就不带）；
    // 传空字符串明确不带；传非空值用它覆盖（如匿名 token）。
    func request(path: String, biz: [String: Any], accessToken: String? = nil, method: String = "POST") async throws -> Any {
        guard credentials.hasCredentials else {
            throw APIError(message: "还没有填写开放平台凭证，请先到设置里填写 AppID 和 PrivateKey。")
        }
        let bizData = try JSONSerialization.data(withJSONObject: biz, options: [.sortedKeys])
        var params: [String: String] = [
            "appId": credentials.appId,
            "signType": "RSA_SHA256",
            "timestamp": String(Int64(Date().timeIntervalSince1970 * 1000)),
            "device": await deviceJSON(),
            "bizContent": String(data: bizData, encoding: .utf8) ?? "{}"
        ]
        let token = accessToken ?? (credentials.isLoggedIn ? credentials.accessToken : "")
        if !token.isEmpty {
            params["accessToken"] = token
        }
        params["sign"] = try Signer.sign(params: params, privateKeyPEM: credentials.privateKey)

        var req: URLRequest
        if method == "GET" {
            // 歌曲详情等接口官方 CLI 用 GET，POST 会被服务端以 HTTP 400 拒绝。
            var components = URLComponents(string: APIEndpoints.baseURL + path)
            components?.percentEncodedQuery = params.keys.sorted().map { key in
                let value = params[key] ?? ""
                let encoded = value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? value
                return "\(key)=\(encoded)"
            }.joined(separator: "&")
            guard let url = components?.url else {
                throw APIError(message: "请求地址生成失败。")
            }
            req = URLRequest(url: url)
            req.httpMethod = "GET"
        } else {
            guard let url = URL(string: APIEndpoints.baseURL + path) else {
                throw APIError(message: "请求地址生成失败。")
            }
            req = URLRequest(url: url)
            req.httpMethod = "POST"
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: params, options: [.sortedKeys])
        }
        req.timeoutInterval = 20
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch let error as URLError {
            throw APIError(message: "网络连接失败（\(error.code.rawValue)），检查网络后重试。")
        }
        let http = response as? HTTPURLResponse
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError(message: "服务端返回了无法解析的内容（HTTP \(http?.statusCode ?? 0)）：\(String(body.prefix(200)))")
        }
        if let dict = json as? [String: Any] {
            let code = Self.int(dict["code"])
            if code != 0 && code != 200 {
                let msg = Self.string(dict["message"]) ?? Self.string(dict["msg"]) ?? "未知错误"
                if [-444, -445, -446].contains(code) {
                    throw APIError(message: "调用太频繁或今日额度已用完（个人应用约 5000 次/天），稍后再试。服务端信息（code \(code)）：\(msg)", code: code)
                }
                if code == 404 {
                    throw APIError(message: "官方个人应用暂未开放这个接口（code 404）：\(msg)", code: code)
                }
                if [401, 403].contains(code) {
                    throw APIError(message: "登录状态已失效，请重新扫码登录（code \(code)）：\(msg)", code: code)
                }
                throw APIError(message: "服务端返回错误（code \(code)）：\(msg)", code: code)
            }
            return dict["data"] ?? dict
        }
        return json
    }

    // MARK: - 匿名登录

    struct TokenInfo {
        let accessToken: String
        let refreshToken: String
        let expireTime: String
    }

    static func parseTokenInfo(_ data: Any) -> TokenInfo? {
        // 返回结构实测与文档示例不完全一致，递归找带 accessToken 字符串的对象。
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        for dict in dicts {
            if let token = string(dict["accessToken"]), !token.isEmpty {
                return TokenInfo(
                    accessToken: token,
                    refreshToken: string(dict["refreshToken"]) ?? "",
                    expireTime: string(dict["expireTime"]) ?? string(dict["expiresIn"]) ?? ""
                )
            }
        }
        return nil
    }

    // 解析失败时只报字段名结构（不含任何值），方便定位返回格式。
    static func structureKeys(_ data: Any) -> String {
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        let keys = Set(dicts.flatMap { $0.keys }).sorted()
        return keys.joined(separator: ",")
    }

    func anonymousLogin() async throws -> TokenInfo {
        let data = try await request(path: APIEndpoints.anonymousLogin, biz: ["clientId": credentials.appId], accessToken: "")
        guard let info = Self.parseTokenInfo(data) else {
            throw APIError(message: "匿名登录返回里没找到 accessToken。返回字段：\(Self.structureKeys(data))")
        }
        anonymousToken = info.accessToken
        if let value = Double(info.expireTime), value > 0 {
            let seconds = value > 1_000_000_000_000 ? value / 1000 : value
            if seconds > 1_577_836_800, seconds < 4_102_444_800 {
                anonymousTokenValidUntil = Date(timeIntervalSince1970: seconds - 60)
            } else {
                anonymousTokenValidUntil = Date().addingTimeInterval(30 * 60)
            }
        } else {
            anonymousTokenValidUntil = Date().addingTimeInterval(30 * 60)
        }
        return info
    }

    func ensureAnonymousToken(forceRefresh: Bool = false) async throws -> String {
        if !forceRefresh, !anonymousToken.isEmpty,
           let until = anonymousTokenValidUntil, until > Date() {
            return anonymousToken
        }
        return try await anonymousLogin().accessToken
    }

    // 未登录时先自动匿名登录再请求；已登录用实名 token。
    // 匿名 token 失效（400/401/403）时刷新一次重试。
    func requestAnonymousOrUser(path: String, biz: [String: Any], method: String = "POST") async throws -> Any {
        if credentials.isLoggedIn {
            return try await request(path: path, biz: biz, method: method)
        }
        let token = try await ensureAnonymousToken()
        do {
            return try await request(path: path, biz: biz, accessToken: token, method: method)
        } catch let error as APIError where [400, 401, 403].contains(error.code ?? 0) {
            let fresh = try await ensureAnonymousToken(forceRefresh: true)
            return try await request(path: path, biz: biz, accessToken: fresh, method: method)
        }
    }

    func requireLogin() throws {
        if credentials.hasExpiredSession {
            throw APIError(message: "登录已过期，请重新扫码登录。")
        }
        guard credentials.isLoggedIn else {
            throw APIError(message: "这个功能需要先扫码登录网易云账号。")
        }
    }

    // MARK: - 业务接口

    // 用匿名登录验证签名与凭证：成功说明服务端接受了这套凭证。
    func testConnection() async throws -> String {
        _ = try await anonymousLogin()
        return "连接成功：签名和凭证已被服务端接受（匿名登录成功）。搜索等功能可以直接用，每日推荐和我的歌单需要再扫码登录。"
    }

    func searchSongs(keyword: String) async throws -> [Song] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.searchSong, biz: [
            "keyword": keyword, "limit": 30, "offset": 0
        ])
        return try Self.requireSongs(data, what: "搜索歌曲")
    }

    func searchPlaylists(keyword: String) async throws -> [Playlist] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.searchPlaylist, biz: [
            "keyword": keyword, "limit": 30, "offset": 0
        ])
        return try Self.requirePlaylists(data, what: "搜索歌单")
    }

    func searchAlbums(keyword: String) async throws -> [Album] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.searchAlbum, biz: [
            "keyword": keyword, "limit": 30, "offset": 0
        ])
        let albums = Self.parseAlbums(data)
        if albums.isEmpty {
            throw APIError(message: "搜索专辑没有解析到结果。返回字段：\(Self.structureKeys(data))")
        }
        return albums
    }

    func dailyRecommend() async throws -> [Song] {
        try requireLogin()
        let data = try await request(path: APIEndpoints.dailyRecommend, biz: ["limit": 30])
        return try Self.requireSongs(data, what: "每日推荐")
    }

    func recommendPlaylists() async throws -> [Playlist] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.recommendPlaylist, biz: ["limit": 20])
        return try Self.requirePlaylists(data, what: "推荐歌单")
    }

    func playlistSongs(_ playlist: Playlist) async throws -> [Song] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.playlistSongs, biz: [
            "id": playlist.id, "limit": 100, "offset": 0
        ])
        return try Self.requireSongs(data, what: "歌单歌曲")
    }

    func albumSongs(_ album: Album) async throws -> [Song] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.albumSongs, biz: [
            "id": album.id, "limit": 100, "offset": 0
        ])
        return try Self.requireSongs(data, what: "专辑歌曲")
    }

    struct UserProfile {
        let nickname: String
        let avatarURL: String
    }

    func userProfile() async throws -> UserProfile {
        try requireLogin()
        let data = try await request(path: APIEndpoints.userProfile, biz: [:])
        var dicts: [[String: Any]] = []
        Self.collectDicts(data, into: &dicts)
        for dict in dicts {
            if let name = Self.string(dict["nickname"]) ?? Self.string(dict["nickName"]) ?? Self.string(dict["name"]),
               !name.isEmpty {
                let avatar = Self.string(dict["avatarUrl"]) ?? Self.string(dict["avatar"]) ?? Self.coverText(dict)
                return UserProfile(nickname: name, avatarURL: avatar)
            }
        }
        throw APIError(message: "用户信息没有解析到昵称。返回字段：\(Self.structureKeys(data))")
    }

    func myPlaylists() async throws -> [Playlist] {
        try requireLogin()
        async let created = request(path: APIEndpoints.myCreatedPlaylists, biz: ["limit": 100, "offset": 0])
        async let collected = request(path: APIEndpoints.myCollectedPlaylists, biz: ["limit": 100, "offset": 0])
        var result: [Playlist] = []
        var errors: [String] = []
        do { result += Self.parsePlaylists(try await created) } catch { errors.append(error.localizedDescription) }
        do { result += Self.parsePlaylists(try await collected) } catch { errors.append(error.localizedDescription) }
        if result.isEmpty, let first = errors.first {
            throw APIError(message: first)
        }
        var seen = Set<String>()
        return result.filter { seen.insert($0.id).inserted }
    }

    func playURL(song: Song) async throws -> URL {
        // 播放地址走歌曲详情接口带 withUrl，songId 传加密 id；
        // 码率从 320kbps 往下试，哪个档返回地址就播哪个，不虚标音质。
        var lastError: Error?
        var lastData: Any?
        for bitrate in [320, 192, 128] {
            do {
                let data = try await requestAnonymousOrUser(path: APIEndpoints.songDetail, biz: [
                    "songId": song.id, "withUrl": true, "bitrate": bitrate, "trialScene": "cli"
                ], method: "GET")
                lastData = data
                if let urlString = Self.findFirstString(data, keys: ["url", "playUrl", "audioUrl", "songUrl"]),
                   let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true {
                    return url
                }
            } catch {
                lastError = error
            }
        }
        if let lastError { throw lastError }
        let fields = lastData.map { Self.structureKeys($0) } ?? ""
        throw APIError(message: "官方接口没有返回这首歌的播放地址，可能受版权或账号权益限制。返回字段：\(fields)")
    }

    func lyric(song: Song) async throws -> [LyricLine] {
        let data = try await requestAnonymousOrUser(path: APIEndpoints.lyric, biz: ["id": song.id], method: "GET")
        // 优先原文歌词 lrc.lyric，翻译 tlyric 不当原文用。
        if let dict = data as? [String: Any],
           let lrc = dict["lrc"] as? [String: Any],
           let text = Self.string(lrc["lyric"]), !text.isEmpty {
            return Self.parseLRC(text)
        }
        guard let text = Self.findFirstString(data, keys: ["lyric", "lrc", "lyricText"]) else {
            return []
        }
        return Self.parseLRC(text)
    }

    // MARK: - 扫码登录
    // 流程：匿名登录拿 token → 带匿名 token 取二维码 → 带匿名 token 轮询
    // （实名 token 轮询会报 code 400）→ status 803 存实名 accessToken 与 refreshToken。
    // 二维码 5 分钟有效、只能扫一次。

    struct QRSession {
        let key: String
        let content: String
        let anonymousToken: String
    }

    func createQRCode() async throws -> QRSession {
        let token = try await ensureAnonymousToken()
        let data = try await request(
            path: APIEndpoints.qrCode,
            biz: ["type": 2, "expiredKey": "300"],
            accessToken: token
        )
        guard let dict = data as? [String: Any],
              let content = Self.string(dict["qrCodeUrl"]), !content.isEmpty,
              let key = Self.string(dict["uniKey"]) ?? Self.string(dict["key"]), !key.isEmpty else {
            throw APIError(message: "服务端没有返回二维码（qrCodeUrl/uniKey），请稍后重试。")
        }
        return QRSession(key: key, content: content, anonymousToken: token)
    }

    enum QRStatus {
        case waiting(String)
        case success(token: String, refreshToken: String, expireTime: String)
        case expired
    }

    func pollQRCode(session: QRSession) async throws -> QRStatus {
        let data = try await request(
            path: APIEndpoints.qrStatus,
            biz: ["key": session.key, "clientId": credentials.appId],
            accessToken: session.anonymousToken
        )
        guard let dict = data as? [String: Any] else {
            return .waiting("请用网易云音乐 App 扫码登录")
        }
        let status = Self.int(dict["status"])
        switch status {
        case 803:
            guard let info = Self.parseTokenInfo(data) else {
                throw APIError(message: "登录成功但服务端没有返回 accessToken，请重新扫码。")
            }
            return .success(token: info.accessToken, refreshToken: info.refreshToken, expireTime: info.expireTime)
        case 800:
            return .expired
        case 802:
            return .waiting("已扫码，请在网易云音乐 App 里确认登录")
        case 801:
            return .waiting("请用网易云音乐 App 扫码登录")
        default:
            let msg = Self.string(dict["msg"]) ?? Self.string(dict["message"]) ?? ""
            return .waiting(msg.isEmpty ? "请用网易云音乐 App 扫码登录" : msg)
        }
    }

    // MARK: - 解析（字段名按官方文档，结构细节待实测后收紧）

    static func string(_ value: Any?) -> String? {
        if let s = value as? String { return s }
        if let n = value as? NSNumber { return n.stringValue }
        return nil
    }

    static func int(_ value: Any?) -> Int {
        if let n = value as? NSNumber { return n.intValue }
        if let s = value as? String { return Int(s) ?? 0 }
        return 0
    }

    static func boolValue(_ value: Any?) -> Bool? {
        if let b = value as? Bool { return b }
        if let n = value as? NSNumber { return n.boolValue }
        if let s = value as? String {
            if s == "true" || s == "1" { return true }
            if s == "false" || s == "0" { return false }
        }
        return nil
    }

    // id 字段就是加密 id；如另有 encryptedId/originalId 单独字段则保留对应关系。
    static func encryptedAndOriginal(_ dict: [String: Any]) -> (String, String) {
        let id = string(dict["id"]) ?? ""
        if let encrypted = string(dict["encryptedId"]), !encrypted.isEmpty {
            return (encrypted, string(dict["originalId"]) ?? id)
        }
        return (id, string(dict["originalId"]) ?? "")
    }

    static func collectDicts(_ value: Any, into: inout [[String: Any]], depth: Int = 0) {
        guard depth < 6 else { return }
        if let dict = value as? [String: Any] {
            into.append(dict)
            for v in dict.values { collectDicts(v, into: &into, depth: depth + 1) }
        } else if let array = value as? [Any] {
            for v in array { collectDicts(v, into: &into, depth: depth + 1) }
        }
    }

    static func artistText(_ dict: [String: Any]) -> String {
        for key in ["artists", "ar", "artistList", "singers", "artistNames"] {
            if let array = dict[key] as? [Any] {
                let names = array.compactMap { item -> String? in
                    if let d = item as? [String: Any] { return string(d["name"]) }
                    return item as? String
                }
                if !names.isEmpty { return names.joined(separator: " / ") }
            }
        }
        if let artist = dict["artist"] as? [String: Any], let name = string(artist["name"]) {
            return name
        }
        return string(dict["artistName"]) ?? string(dict["singer"]) ?? string(dict["artists"]) ?? string(dict["artist"]) ?? ""
    }

    static func coverText(_ dict: [String: Any]) -> String {
        for key in ["picUrl", "coverImgUrl", "coverUrl", "albumPicUrl", "imageUrl", "cover", "pic", "albumCover"] {
            if let s = string(dict[key]), s.hasPrefix("http") { return s }
        }
        if let album = dict["album"] as? [String: Any] ?? dict["al"] as? [String: Any] {
            for key in ["picUrl", "coverUrl", "imageUrl"] {
                if let s = string(album[key]), s.hasPrefix("http") { return s }
            }
        }
        return ""
    }

    static func requireSongs(_ data: Any, what: String) throws -> [Song] {
        let songs = parseSongs(data)
        if songs.isEmpty {
            throw APIError(message: "\(what)没有解析到歌曲。返回字段：\(structureKeys(data))")
        }
        return songs
    }

    static func requirePlaylists(_ data: Any, what: String) throws -> [Playlist] {
        let playlists = parsePlaylists(data)
        if playlists.isEmpty {
            throw APIError(message: "\(what)没有解析到歌单。返回字段：\(structureKeys(data))")
        }
        return playlists
    }


    // 优先只解析顶层 records/list 数组，避免递归把嵌套的歌手/专辑对象也算成歌曲导致数量虚高。
    static func topLevelItems(_ data: Any) -> [[String: Any]]? {
        if let array = data as? [Any] {
            let items = array.compactMap { $0 as? [String: Any] }
            return items.isEmpty ? nil : items
        }
        if let dict = data as? [String: Any] {
            for key in ["records", "list", "songs", "playlists", "albums", "data", "items", "result"] {
                if let array = dict[key] as? [Any] {
                    let items = array.compactMap { $0 as? [String: Any] }
                    if !items.isEmpty { return items }
                }
                if let nested = dict[key] as? [String: Any], let items = topLevelItems(nested) {
                    return items
                }
            }
        }
        return nil
    }

    static func parseSongs(_ data: Any) -> [Song] {
        var dicts = topLevelItems(data) ?? []
        if dicts.isEmpty { collectDicts(data, into: &dicts) }
        var seen = Set<String>()
        var songs: [Song] = []
        for dict in dicts {
            guard let name = string(dict["name"]) ?? string(dict["songName"]) ?? string(dict["title"]),
                  !name.isEmpty else { continue }
            let (encrypted, original) = encryptedAndOriginal(dict)
            // 歌曲对象应带歌手或专辑或时长，避免把歌单/专辑对象误认成歌曲。
            let artists = artistText(dict)
            let albumDict = dict["album"] as? [String: Any] ?? dict["al"] as? [String: Any]
            let duration = int(dict["duration"] ?? dict["dt"] ?? dict["durationMs"] ?? dict["playTime"] ?? dict["length"])
            guard !encrypted.isEmpty || !original.isEmpty else { continue }
            let visible = boolValue(dict["visible"]) ?? true
            let song = Song(
                encryptedId: encrypted,
                originalId: original,
                name: name,
                artists: artists,
                albumName: albumDict.flatMap { string($0["name"]) } ?? string(dict["albumName"]) ?? "",
                coverURL: coverText(dict),
                durationMs: duration > 10000 ? duration : duration * 1000,
                visible: visible
            )
            if seen.insert(song.id).inserted { songs.append(song) }
        }
        return songs
    }

    static func parsePlaylists(_ data: Any) -> [Playlist] {
        var dicts = topLevelItems(data) ?? []
        if dicts.isEmpty { collectDicts(data, into: &dicts) }
        var seen = Set<String>()
        var result: [Playlist] = []
        for dict in dicts {
            guard let name = string(dict["name"]) ?? string(dict["playlistName"]) ?? string(dict["title"]),
                  !name.isEmpty else { continue }
            let (encrypted, original) = encryptedAndOriginal(dict)
            let count = int(dict["trackCount"] ?? dict["songCount"] ?? dict["count"] ?? dict["total"] ?? dict["musicCount"])
            let cover = coverText(dict)
            // 带时长的多半是歌曲，不是歌单。
            guard int(dict["duration"] ?? dict["dt"]) == 0 else { continue }
            let playlist = Playlist(
                encryptedId: encrypted,
                originalId: original,
                name: name,
                coverURL: cover,
                trackCount: count,
                creator: (dict["creator"] as? [String: Any]).flatMap { string($0["nickname"]) ?? string($0["name"]) } ?? string(dict["creatorName"]) ?? "",
                description: string(dict["description"]) ?? string(dict["desc"]) ?? ""
            )
            guard !playlist.id.isEmpty else { continue }
            if seen.insert(playlist.id).inserted { result.append(playlist) }
        }
        return result
    }

    static func parseAlbums(_ data: Any) -> [Album] {
        var dicts = topLevelItems(data) ?? []
        if dicts.isEmpty { collectDicts(data, into: &dicts) }
        var seen = Set<String>()
        var result: [Album] = []
        for dict in dicts {
            guard let name = string(dict["name"]) ?? string(dict["albumName"]) ?? string(dict["title"]),
                  !name.isEmpty else { continue }
            let (encrypted, original) = encryptedAndOriginal(dict)
            let artists = artistText(dict)
            let count = int(dict["size"] ?? dict["trackCount"] ?? dict["songCount"] ?? dict["total"] ?? dict["musicCount"])
            // 带时长的多半是歌曲。
            guard int(dict["duration"] ?? dict["dt"]) == 0 else { continue }
            let album = Album(
                encryptedId: encrypted,
                originalId: original,
                name: name,
                artists: artists,
                coverURL: coverText(dict),
                trackCount: count
            )
            guard !album.id.isEmpty else { continue }
            if seen.insert(album.id).inserted { result.append(album) }
        }
        return result
    }

    static func findFirstString(_ data: Any, keys: [String]) -> String? {
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        for dict in dicts {
            for key in keys {
                if let s = string(dict[key]), !s.isEmpty { return s }
            }
        }
        return nil
    }

    static func findFirstInt(_ data: Any, keys: [String]) -> Int? {
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        for dict in dicts {
            for key in keys where dict[key] != nil {
                return int(dict[key])
            }
        }
        return nil
    }

    static func parseLRC(_ text: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for raw in text.components(separatedBy: .newlines) {
            var rest = raw
            var times: [Double] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = String(rest[rest.index(after: rest.startIndex)..<close])
                let parts = tag.split(separator: ":")
                if parts.count == 2, let minute = Double(parts[0]), let second = Double(parts[1]) {
                    times.append(minute * 60 + second)
                }
                rest = String(rest[rest.index(after: close)...])
            }
            let content = rest.trimmingCharacters(in: .whitespaces)
            if times.isEmpty {
                if !content.isEmpty {
                    lines.append(LyricLine(time: Double(lines.count) * 4, text: content))
                }
            } else if !content.isEmpty {
                for t in times { lines.append(LyricLine(time: t, text: content)) }
            }
        }
        return lines.sorted { $0.time < $1.time }
    }
}

extension APIClient {
    // 一键诊断：逐个接口跑一遍，回报条数或服务端错误原文（不含凭证和 token 值）。
    func runDiagnostics() async -> [(String, String)] {
        var results: [(String, String)] = []
        func check(_ name: String, _ work: () async throws -> String) async {
            do { results.append((name, "✓ " + (try await work()))) }
            catch { results.append((name, "✗ " + error.localizedDescription)) }
        }
        await check("匿名登录") { _ = try await self.anonymousLogin(); return "成功" }
        await check("搜索歌曲") { "返回 \(try await self.searchSongs(keyword: "周杰伦").count) 首" }
        await check("搜索歌单") { "返回 \(try await self.searchPlaylists(keyword: "周杰伦").count) 个" }
        await check("搜索专辑") { "返回 \(try await self.searchAlbums(keyword: "周杰伦").count) 张" }
        await check("推荐歌单") { "返回 \(try await self.recommendPlaylists().count) 个" }
        await check("每日推荐") { "返回 \(try await self.dailyRecommend().count) 首" }
        await check("我的歌单") { "返回 \(try await self.myPlaylists().count) 个" }
        await check("用户信息") { "昵称 \(try await self.userProfile().nickname)" }
        await check("播放地址与歌词") {
            let songs = try await self.searchSongs(keyword: "周杰伦")
            guard let song = songs.first(where: { $0.visible }) ?? songs.first else {
                return "搜索无歌曲可测"
            }
            _ = try await self.playURL(song: song)
            let lines = try await self.lyric(song: song)
            return "《\(song.name)》地址已返回，歌词 \(lines.count) 行"
        }
        return results
    }
}
