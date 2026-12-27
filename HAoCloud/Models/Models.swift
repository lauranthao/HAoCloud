import Foundation
import Combine

struct Song: Identifiable, Hashable, Codable {
    var id: String { encryptedId.isEmpty ? originalId : encryptedId }
    let encryptedId: String
    let originalId: String
    let name: String
    let artists: String
    let albumName: String
    let coverURL: String
    let durationMs: Int
    let visible: Bool
    var durationText: String {
        guard durationMs > 0 else { return "--:--" }
        let s = durationMs / 1000
        return String(format: "%d:%02d", s / 60, s % 60)
    }
}

struct Playlist: Identifiable, Hashable {
    var id: String { encryptedId.isEmpty ? originalId : encryptedId }
    let encryptedId: String
    let originalId: String
    let name: String
    let coverURL: String
    let trackCount: Int
    let creator: String
    let description: String
}

struct Album: Identifiable, Hashable {
    var id: String { encryptedId.isEmpty ? originalId : encryptedId }
    let encryptedId: String
    let originalId: String
    let name: String
    let artists: String
    let coverURL: String
    let trackCount: Int
}

struct LyricLine: Identifiable, Hashable {
    var id: Double { time }
    let time: Double
    let text: String
}

enum PlayMode: String, CaseIterable {
    case sequential = "顺序播放"
    case shuffle = "随机播放"
    case repeatOne = "单曲循环"
    var icon: String {
        switch self {
        case .sequential: return "repeat"
        case .shuffle: return "shuffle"
        case .repeatOne: return "repeat.1"
        }
    }
    var next: PlayMode {
        switch self {
        case .sequential: return .shuffle
        case .shuffle: return .repeatOne
        case .repeatOne: return .sequential
        }
    }
}

struct APIError: LocalizedError {
    let message: String
    var code: Int? = nil
    var errorDescription: String? { message }
}

// 本地数据：最近播放、本地收藏、搜索历史。只存这台手机，不冒充账号同步。
@MainActor
final class LocalStore: ObservableObject {
    @Published var recentSongs: [Song] = []
    @Published var likedSongs: [Song] = []
    @Published var searchHistory: [String] = []

    private let defaults = UserDefaults.standard

    init() {
        recentSongs = Self.loadSongs(defaults, key: "recentSongs")
        likedSongs = Self.loadSongs(defaults, key: "likedSongs")
        searchHistory = defaults.stringArray(forKey: "searchHistory") ?? []
    }

    private static func loadSongs(_ defaults: UserDefaults, key: String) -> [Song] {
        guard let data = defaults.data(forKey: key),
              let songs = try? JSONDecoder().decode([Song].self, from: data) else { return [] }
        return songs
    }

    private func saveSongs(_ songs: [Song], key: String) {
        if let data = try? JSONEncoder().encode(songs) {
            defaults.set(data, forKey: key)
        }
    }

    func recordPlayed(_ song: Song) {
        recentSongs.removeAll { $0.id == song.id }
        recentSongs.insert(song, at: 0)
        if recentSongs.count > 50 { recentSongs = Array(recentSongs.prefix(50)) }
        saveSongs(recentSongs, key: "recentSongs")
    }

    func isLiked(_ song: Song) -> Bool {
        likedSongs.contains { $0.id == song.id }
    }

    func toggleLiked(_ song: Song) {
        if isLiked(song) {
            likedSongs.removeAll { $0.id == song.id }
        } else {
            likedSongs.insert(song, at: 0)
        }
        saveSongs(likedSongs, key: "likedSongs")
    }

    func recordSearch(_ keyword: String) {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        searchHistory.removeAll { $0 == text }
        searchHistory.insert(text, at: 0)
        if searchHistory.count > 20 { searchHistory = Array(searchHistory.prefix(20)) }
        defaults.set(searchHistory, forKey: "searchHistory")
    }

    func clearHistory() {
        searchHistory = []
        defaults.removeObject(forKey: "searchHistory")
    }

    func clearRecent() {
        recentSongs = []
        defaults.removeObject(forKey: "recentSongs")
    }
}
