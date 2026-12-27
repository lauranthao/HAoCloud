import Foundation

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
