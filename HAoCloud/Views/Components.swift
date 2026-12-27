import SwiftUI

struct CoverImage: View {
    let url: String
    var size: CGFloat = 52
    var corner: CGFloat = 8

    var body: some View {
        AsyncImage(url: URL(string: url.hasPrefix("http://") ? "https://" + url.dropFirst(7) : url)) { phase in
            switch phase {
            case .success(let image):
                image.resizable().scaledToFill()
            default:
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: "music.note")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: corner, style: .continuous))
    }
}

struct SongRow: View {
    let song: Song
    var isCurrent: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: song.coverURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(song.name)
                    .font(.body)
                    .foregroundStyle(song.visible ? .primary : .secondary)
                    .lineLimit(1)
                Text(song.artists.isEmpty ? song.albumName : song.artists)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if isCurrent {
                Image(systemName: "speaker.wave.2.fill")
                    .foregroundStyle(Color.accentColor)
            }
            if song.visible {
                Text(song.durationText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            } else {
                Text("不可播")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
            }
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
        .opacity(song.visible ? 1 : 0.65)
    }
}

struct PlaylistCard: View {
    let playlist: Playlist

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoverImage(url: playlist.coverURL, size: 148, corner: 12)
            Text(playlist.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .frame(width: 148, alignment: .leading)
            if playlist.trackCount > 0 {
                Text("\(playlist.trackCount) 首")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

struct StateView: View {
    let icon: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 40))
                .foregroundStyle(.secondary)
            Text(title).font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(.borderedProminent)
                    .frame(minHeight: 44)
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity)
    }
}

struct PlaylistRow: View {
    let playlist: Playlist

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: playlist.coverURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(playlist.name).lineLimit(1)
                Text(playlist.trackCount > 0 ? "\(playlist.trackCount) 首" : playlist.creator)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

struct AlbumRow: View {
    let album: Album

    var body: some View {
        HStack(spacing: 12) {
            CoverImage(url: album.coverURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(album.name).lineLimit(1)
                Text(album.artists)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.footnote)
                .foregroundStyle(.tertiary)
        }
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

// 歌曲长按菜单：播放、下一首、入队、本地收藏。
struct SongContextMenu: ViewModifier {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    let song: Song
    let queueSongs: [Song]
    let index: Int

    func body(content: Content) -> some View {
        content.contextMenu {
            Button {
                if song.visible {
                    player.play(songs: queueSongs, startAt: index)
                } else {
                    player.notice = "《\(song.name)》官方标记不可播。"
                }
            } label: {
                Label("播放", systemImage: "play.fill")
            }
            Button {
                player.playNext(song)
            } label: {
                Label("下一首播放", systemImage: "text.line.first.and.arrowtriangle.forward")
            }
            Button {
                player.addToQueue(song)
            } label: {
                Label("加入播放队列", systemImage: "text.append")
            }
            Button {
                store.toggleLiked(song)
            } label: {
                Label(store.isLiked(song) ? "取消本地收藏" : "本地收藏",
                      systemImage: store.isLiked(song) ? "heart.slash" : "heart")
            }
        }
    }
}

extension View {
    func songContextMenu(song: Song, queueSongs: [Song], index: Int) -> some View {
        modifier(SongContextMenu(song: song, queueSongs: queueSongs, index: index))
    }
}

// 页面内错误条：有内容时也不藏错误，可重试。
struct ErrorBanner: View {
    let message: String
    let retry: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.orange)
            Text(message)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button("重试", action: retry)
                .font(.footnote.weight(.medium))
                .frame(minWidth: 44, minHeight: 44)
        }
        .padding(.horizontal, 12)
        .background(Color.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
    }
}
