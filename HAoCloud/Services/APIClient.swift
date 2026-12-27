import Foundation
import UIKit

// 官方开放平台客户端。公共参数形态已核实：
// appId、signType=RSA_SHA256、timestamp、device(JSON)、bizContent(JSON)、accessToken。
@MainActor
final class APIClient: ObservableObject {
    let credentials: Credentials

    init(credentials: Credentials) {
        self.credentials = credentials
    }

    // MARK: - 基础请求

    func request(path: String, biz: [String: Any]) async throws -> Any {
        guard credentials.hasCredentials else {
            throw APIError(message: "还没有填写开放平台凭证，请先到设置里填写 AppID 和 PrivateKey。")
        }
        let bizData = try JSONSerialization.data(withJSONObject: biz, options: [.sortedKeys])
        let device: [String: Any] = [
            "deviceType": "ios",
            "os": "ios",
            "osVer": UIDevice.current.systemVersion,
            "appVer": "0.1.0",
            "model": UIDevice.current.model,
            "brand": "Apple",
            "channel": "appstore",
            "deviceId": UIDevice.current.identifierForVendor?.uuidString ?? "unknown"
        ]
        let deviceData = try JSONSerialization.data(withJSONObject: device, options: [.sortedKeys])
        var params: [String: String] = [
            "appId": credentials.appId,
            "signType": "RSA_SHA256",
            "timestamp": String(Int64(Date().timeIntervalSince1970 * 1000)),
            "device": String(data: deviceData, encoding: .utf8) ?? "{}",
            "bizContent": String(data: bizData, encoding: .utf8) ?? "{}"
        ]
        if !credentials.accessToken.isEmpty {
            params["accessToken"] = credentials.accessToken
        }
        if !credentials.appSecret.isEmpty {
            params["appSecret"] = credentials.appSecret
        }
        params["sign"] = try Signer.sign(params: params, privateKeyPEM: credentials.privateKey)

        var components = URLComponents(string: APIEndpoints.baseURL + path)
        components?.queryItems = params.keys.sorted().map {
            URLQueryItem(name: $0, value: params[$0])
        }
        guard let url = components?.url else {
            throw APIError(message: "请求地址生成失败。")
        }
        var req = URLRequest(url: url)
        req.timeoutInterval = 20
        let (data, response) = try await URLSession.shared.data(for: req)
        let http = response as? HTTPURLResponse
        guard let json = try? JSONSerialization.jsonObject(with: data) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw APIError(message: "服务端返回了无法解析的内容（HTTP \(http?.statusCode ?? 0)）：\(String(body.prefix(200)))")
        }
        if let dict = json as? [String: Any] {
            let code = Self.int(dict["code"])
            if code != 0 && code != 200 {
                let msg = Self.string(dict["message"]) ?? Self.string(dict["msg"]) ?? "未知错误"
                throw APIError(message: "服务端返回错误（code \(code)）：\(msg)")
            }
            return dict["data"] ?? dict
        }
        return json
    }

    // MARK: - 业务接口

    func testConnection() async throws -> String {
        let data = try await request(path: APIEndpoints.searchSong, biz: [
            "keyword": "周杰伦", "limit": 1, "offset": 0
        ])
        let songs = Self.parseSongs(data)
        if songs.isEmpty {
            return "请求已到达服务端并返回，但没有解析到歌曲。凭证可能可用，搜索接口路径或返回结构待核对。"
        }
        return "连接成功，搜索接口返回了歌曲数据。"
    }

    func searchSongs(keyword: String) async throws -> [Song] {
        let data = try await request(path: APIEndpoints.searchSong, biz: [
            "keyword": keyword, "limit": 30, "offset": 0
        ])
        return Self.parseSongs(data)
    }

    func searchPlaylists(keyword: String) async throws -> [Playlist] {
        let data = try await request(path: APIEndpoints.searchPlaylist, biz: [
            "keyword": keyword, "limit": 30, "offset": 0
        ])
        return Self.parsePlaylists(data)
    }

    func searchAlbums(keyword: String) async throws -> [Album] {
        let data = try await request(path: APIEndpoints.searchAlbum, biz: [
            "keyword": keyword, "limit": 30, "offset": 0
        ])
        return Self.parseAlbums(data)
    }

    func dailyRecommend() async throws -> [Song] {
        let data = try await request(path: APIEndpoints.dailyRecommend, biz: ["limit": 30])
        return Self.parseSongs(data)
    }

    func recommendPlaylists() async throws -> [Playlist] {
        let data = try await request(path: APIEndpoints.recommendPlaylist, biz: ["limit": 20])
        return Self.parsePlaylists(data)
    }

    func playlistSongs(_ playlist: Playlist) async throws -> [Song] {
        let data = try await request(path: APIEndpoints.playlistSongs, biz: [
            "playlistId": playlist.id, "limit": 200, "offset": 0
        ])
        return Self.parseSongs(data)
    }

    func albumSongs(_ album: Album) async throws -> [Song] {
        let data = try await request(path: APIEndpoints.albumSongs, biz: [
            "albumId": album.id, "limit": 200, "offset": 0
        ])
        return Self.parseSongs(data)
    }

    func myPlaylists() async throws -> [Playlist] {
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
        let data = try await request(path: APIEndpoints.playURL, biz: [
            "songId": song.id, "level": "exhigh"
        ])
        if let urlString = Self.findFirstString(data, keys: ["url", "playUrl", "audioUrl"]),
           let url = URL(string: urlString), url.scheme?.hasPrefix("http") == true {
            return url
        }
        throw APIError(message: "官方接口没有返回这首歌的播放地址，可能受版权或账号权益限制。")
    }

    func lyric(song: Song) async throws -> [LyricLine] {
        let data = try await request(path: APIEndpoints.lyric, biz: ["songId": song.id])
        guard let text = Self.findFirstString(data, keys: ["lyric", "txtLyric"]) else {
            return []
        }
        return Self.parseLRC(text)
    }

    // MARK: - 扫码登录

    struct QRSession {
        let key: String
        let content: String
    }

    func createQRCode() async throws -> QRSession {
        let data = try await request(path: APIEndpoints.qrCode, biz: [:])
        let content = Self.findFirstString(data, keys: ["qrContent", "qrUrl", "url", "content", "qrcode"])
        let key = Self.findFirstString(data, keys: ["key", "qrKey", "unikey", "token", "identifier"])
        guard let content, !content.isEmpty else {
            throw APIError(message: "服务端没有返回二维码内容，扫码登录接口路径待核对。")
        }
        return QRSession(key: key ?? content, content: content)
    }

    enum QRStatus {
        case waiting(String)
        case success(token: String, nickname: String)
        case expired
    }

    func pollQRCode(key: String) async throws -> QRStatus {
        let data = try await request(path: APIEndpoints.qrStatus, biz: ["key": key])
        if let token = Self.findFirstString(data, keys: ["accessToken", "token"]), !token.isEmpty {
            let nickname = Self.findFirstString(data, keys: ["nickname", "userName", "name"]) ?? ""
            return .success(token: token, nickname: nickname)
        }
        let statusText = (Self.findFirstString(data, keys: ["status", "state", "message", "msg"]) ?? "").lowercased()
        let code = Self.findFirstInt(data, keys: ["status", "code", "state"])
        if statusText.contains("expire") || statusText.contains("过期") || code == 800 {
            return .expired
        }
        if statusText.contains("scan") || statusText.contains("已扫") || code == 802 {
            return .waiting("已扫码，请在网易云音乐 App 里确认登录")
        }
        return .waiting("请用网易云音乐 App 扫码登录")
    }

    func userNickname() async throws -> String {
        let data = try await request(path: APIEndpoints.userInfo, biz: [:])
        return Self.findFirstString(data, keys: ["nickname", "userName", "name"]) ?? ""
    }

    // MARK: - 灵活解析（返回结构待凭证实测后收紧）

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
        for key in ["artists", "ar", "artistList", "singers"] {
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
        return string(dict["artistName"]) ?? string(dict["singer"]) ?? ""
    }

    static func coverText(_ dict: [String: Any]) -> String {
        for key in ["picUrl", "coverImgUrl", "coverUrl", "albumPicUrl", "imageUrl", "cover"] {
            if let s = string(dict[key]), s.hasPrefix("http") { return s }
        }
        if let album = dict["album"] as? [String: Any] ?? dict["al"] as? [String: Any] {
            for key in ["picUrl", "coverUrl", "imageUrl"] {
                if let s = string(album[key]), s.hasPrefix("http") { return s }
            }
        }
        return ""
    }

    static func parseSongs(_ data: Any) -> [Song] {
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        var seen = Set<String>()
        var songs: [Song] = []
        for dict in dicts {
            guard let name = string(dict["name"]) ?? string(dict["songName"]) ?? string(dict["title"]),
                  !name.isEmpty else { continue }
            let encrypted = string(dict["encryptedId"]) ?? string(dict["songId"]) ?? ""
            let original = string(dict["originalId"]) ?? string(dict["id"]) ?? ""
            // 歌曲对象应带歌手或专辑或时长，避免把歌单/专辑对象误认成歌曲。
            let artists = artistText(dict)
            let albumDict = dict["album"] as? [String: Any] ?? dict["al"] as? [String: Any]
            let duration = int(dict["duration"] ?? dict["dt"] ?? dict["durationMs"])
            guard !artists.isEmpty || albumDict != nil || duration > 0 else { continue }
            guard !encrypted.isEmpty || !original.isEmpty else { continue }
            let visible = (dict["visible"] as? Bool) ?? true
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
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        var seen = Set<String>()
        var result: [Playlist] = []
        for dict in dicts {
            guard let name = string(dict["name"]) ?? string(dict["playlistName"]) ?? string(dict["title"]),
                  !name.isEmpty else { continue }
            let encrypted = string(dict["encryptedId"]) ?? string(dict["playlistId"]) ?? ""
            let original = string(dict["originalId"]) ?? string(dict["id"]) ?? ""
            let count = int(dict["trackCount"] ?? dict["songCount"] ?? dict["count"])
            let cover = coverText(dict)
            guard count > 0 || !cover.isEmpty else { continue }
            // 带歌手字段的是歌曲，不是歌单。
            guard artistText(dict).isEmpty else { continue }
            let playlist = Playlist(
                encryptedId: encrypted,
                originalId: original,
                name: name,
                coverURL: cover,
                trackCount: count,
                creator: (dict["creator"] as? [String: Any]).flatMap { string($0["nickname"]) } ?? "",
                description: string(dict["description"]) ?? string(dict["desc"]) ?? ""
            )
            guard !playlist.id.isEmpty else { continue }
            if seen.insert(playlist.id).inserted { result.append(playlist) }
        }
        return result
    }

    static func parseAlbums(_ data: Any) -> [Album] {
        var dicts: [[String: Any]] = []
        collectDicts(data, into: &dicts)
        var seen = Set<String>()
        var result: [Album] = []
        for dict in dicts {
            guard let name = string(dict["name"]) ?? string(dict["albumName"]) ?? string(dict["title"]),
                  !name.isEmpty else { continue }
            let encrypted = string(dict["encryptedId"]) ?? string(dict["albumId"]) ?? ""
            let original = string(dict["originalId"]) ?? string(dict["id"]) ?? ""
            let artists = artistText(dict)
            let count = int(dict["size"] ?? dict["trackCount"] ?? dict["songCount"])
            guard !artists.isEmpty, count > 0 || !coverText(dict).isEmpty else { continue }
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
