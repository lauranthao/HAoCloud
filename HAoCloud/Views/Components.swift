import SwiftUI

struct CoverImage: View {
    let url: String
    var size: CGFloat = 52
    var corner: CGFloat = 8

    var body: some View {
        AsyncImage(url: URL(string: url)) { phase in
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
