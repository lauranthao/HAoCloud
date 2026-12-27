import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    @Binding var showFullPlayer: Bool

    var body: some View {
        if let song = player.currentSong {
            HStack(spacing: 12) {
                Button {
                    showFullPlayer = true
                } label: {
                    HStack(spacing: 12) {
                        CoverImage(url: song.coverURL, size: 44, corner: 6)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(song.name).font(.subheadline.weight(.medium)).lineLimit(1)
                            Text(song.artists).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if player.isLoading {
                    ProgressView().frame(width: 44, height: 44)
                } else {
                    Button {
                        player.togglePlay()
                    } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.title3)
                            .frame(width: 44, height: 44)
                    }
                }
                Button {
                    player.next()
                } label: {
                    Image(systemName: "forward.fill")
                        .frame(width: 44, height: 44)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .bottom) {
                GeometryReader { geo in
                    let fraction = player.duration > 0 ? min(max(player.currentTime / player.duration, 0), 1) : 0
                    Capsule()
                        .fill(Color.accentColor)
                        .frame(width: geo.size.width * fraction, height: 2)
                }
                .frame(height: 2)
                .padding(.horizontal, 16)
            }
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
            .padding(.horizontal, 12)
        }
    }
}

struct FullPlayerView: View {
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    @Environment(\.dismiss) var dismiss
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0

    var body: some View {
        ZStack {
            background
            if let song = player.currentSong {
                VStack(spacing: 0) {
                    grabber
                    if showLyrics {
                        lyricsView
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        Spacer(minLength: 12)
                        CoverImage(url: song.coverURL, size: 320, corner: 12)
                            .shadow(color: .black.opacity(0.35), radius: 24, y: 12)
                            .scaleEffect(player.isPlaying ? 1 : 0.86)
                            .animation(.spring(response: 0.45, dampingFraction: 0.85), value: player.isPlaying)
                            .onTapGesture { showLyrics = true }
                        Spacer(minLength: 12)
                    }
                    titleRow(song)
                    progressBar
                    controls
                    volumeBar
                    bottomRow
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            } else {
                StateView(icon: "music.note", title: "没有正在播放的歌曲",
                          message: "去首页或搜索选一首歌。")
            }
        }
        .sheet(isPresented: $showQueue) {
            QueueView()
        }
    }

    // 封面模糊铺满背景，Apple Music 式
    private var background: some View {
        Group {
            if let song = player.currentSong, let url = URL(string: song.coverURL.hasPrefix("http://") ? "https://" + song.coverURL.dropFirst(7) : song.coverURL), !song.coverURL.isEmpty {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color(.systemBackground)
                }
                .blur(radius: 60)
                .overlay(Color.black.opacity(0.25))
            } else {
                Color(.systemBackground)
            }
        }
        .ignoresSafeArea()
    }

    private var grabber: some View {
        Capsule()
            .fill(.white.opacity(0.5))
            .frame(width: 36, height: 5)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { dismiss() }
    }

    private func titleRow(_ song: Song) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(song.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(song.artists)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.65))
                    .lineLimit(1)
            }
            Spacer()
            Menu {
                Button {
                    player.retryCurrent()
                } label: {
                    Label("重试这首", systemImage: "arrow.clockwise")
                }
                Button {
                    showLyrics.toggle()
                } label: {
                    Label(showLyrics ? "看封面" : "看歌词", systemImage: "quote.bubble")
                }
                Button {
                    store.toggleLiked(song)
                } label: {
                    Label(store.isLiked(song) ? "取消本地收藏" : "本地收藏",
                          systemImage: store.isLiked(song) ? "heart.fill" : "heart")
                }
                Menu {
                    Button("关闭") { player.setSleepTimer(minutes: nil) }
                    Button("15 分钟后停止") { player.setSleepTimer(minutes: 15) }
                    Button("30 分钟后停止") { player.setSleepTimer(minutes: 30) }
                    Button("60 分钟后停止") { player.setSleepTimer(minutes: 60) }
                } label: {
                    Label(player.sleepMinutes.map { "睡眠定时（\($0) 分钟）" } ?? "睡眠定时", systemImage: "moon.zzz")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(.white.opacity(0.18), in: Circle())
            }
            .frame(width: 44, height: 44)
        }
        .padding(.top, 8)
    }

    private var progressBar: some View {
        VStack(spacing: 6) {
            Slider(
                value: Binding(
                    get: { scrubbing ? scrubValue : player.currentTime },
                    set: { scrubValue = $0 }
                ),
                in: 0...max(player.duration, 1),
                onEditingChanged: { editing in
                    scrubbing = editing
                    if !editing { player.seek(to: scrubValue) }
                }
            )
            .tint(.white.opacity(0.85))
            HStack {
                Text(timeText(scrubbing ? scrubValue : player.currentTime))
                Spacer()
                Text("-" + timeText(max(player.duration - (scrubbing ? scrubValue : player.currentTime), 0)))
            }
            .font(.caption)
            .foregroundStyle(.white.opacity(0.65))
            .monospacedDigit()
        }
        .padding(.top, 14)
    }

    private var controls: some View {
        HStack {
            Spacer()
            Button {
                player.previous()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
            }
            Spacer()
            Button {
                player.togglePlay()
            } label: {
                if player.isLoading {
                    ProgressView()
                        .tint(.white)
                        .frame(width: 72, height: 72)
                } else {
                    Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(.white)
                        .frame(width: 72, height: 72)
                }
            }
            Spacer()
            Button {
                player.next()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
            }
            Spacer()
        }
        .padding(.top, 10)
    }

    private var volumeBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
            Slider(
                value: Binding(
                    get: { Double(player.volume) },
                    set: { player.setVolume(Float($0)) }
                ),
                in: 0...1
            )
            .tint(.white.opacity(0.85))
            Image(systemName: "speaker.wave.3.fill")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.65))
        }
        .padding(.top, 16)
    }

    private var bottomRow: some View {
        HStack {
            Button {
                showLyrics.toggle()
            } label: {
                Image(systemName: "quote.bubble")
                    .font(.title3)
                    .foregroundStyle(showLyrics ? .white : .white.opacity(0.65))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("歌词")
            Spacer()
            Button {
                player.cycleMode()
            } label: {
                Image(systemName: player.mode.icon)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel(player.mode.rawValue)
            Spacer()
            Button {
                showQueue = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.65))
                    .frame(width: 48, height: 48)
            }
            .accessibilityLabel("播放队列")
        }
        .padding(.top, 8)
    }

    private var lyricsView: some View {
        Group {
            if player.lyricsLoading {
                VStack(spacing: 12) {
                    ProgressView().tint(.white)
                    Text("正在加载歌词")
                        .foregroundStyle(.white.opacity(0.65))
                }
            } else if player.lyrics.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "text.quote")
                        .font(.title)
                        .foregroundStyle(.white.opacity(0.65))
                    Text("这首歌没有歌词，或歌词还没加载出来。")
                        .foregroundStyle(.white.opacity(0.65))
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(player.lyrics) { line in
                                Text(line.text)
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(isCurrent(line) ? .white : .white.opacity(0.45))
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .id(line.id)
                                    .onTapGesture { player.seek(to: line.time) }
                            }
                        }
                        .padding(.vertical, 40)
                    }
                    .onChange(of: currentLyricID) { _, id in
                        if let id {
                            withAnimation { proxy.scrollTo(id, anchor: .center) }
                        }
                    }
                }
            }
        }
    }

    private func isCurrent(_ line: LyricLine) -> Bool {
        line.time <= player.currentTime && nextLineTime(after: line) > player.currentTime
    }

    private var currentLyricID: Double? {
        player.lyrics.last(where: { $0.time <= player.currentTime })?.id
    }

    private func nextLineTime(after line: LyricLine) -> Double {
        guard let index = player.lyrics.firstIndex(of: line),
              player.lyrics.indices.contains(index + 1) else { return .infinity }
        return player.lyrics[index + 1].time
    }

    private func timeText(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0:00" }
        let total = Int(seconds)
        return String(format: "%d:%02d", total / 60, total % 60)
    }
}

struct QueueView: View {
    @EnvironmentObject var player: Player
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            List {
                if player.queue.isEmpty {
                    StateView(icon: "music.note.list", title: "队列是空的",
                              message: "去首页或搜索选一首歌播放。")
                }
                if player.skippedInvisibleCount > 0 {
                    Text("已跳过 \(player.skippedInvisibleCount) 首官方标记不可播的歌。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ForEach(Array(player.queue.enumerated()), id: \.element.id) { index, song in
                    Button {
                        player.play(songs: player.queue, startAt: index)
                        dismiss()
                    } label: {
                        SongRow(song: song, isCurrent: index == player.currentIndex)
                    }
                    .buttonStyle(.plain)
                    .songContextMenu(song: song, queueSongs: player.queue, index: index)
                }
                .onDelete { offsets in
                    for offset in offsets.sorted(by: >) {
                        player.removeFromQueue(at: offset)
                    }
                }
                if player.queue.count > player.currentIndex + 1 {
                    Button(role: .destructive) {
                        player.clearUpcoming()
                    } label: {
                        Text("清除待播歌曲").frame(minHeight: 44)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("播放队列（\(player.queue.count)）")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
