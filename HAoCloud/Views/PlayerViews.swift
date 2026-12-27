import SwiftUI

struct MiniPlayerView: View {
    @EnvironmentObject var player: Player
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
            .shadow(color: .black.opacity(0.12), radius: 12, y: 4)
            .padding(.horizontal, 12)
        }
    }
}

struct FullPlayerView: View {
    @EnvironmentObject var player: Player
    @Environment(\.dismiss) var dismiss
    @State private var showLyrics = false
    @State private var showQueue = false
    @State private var scrubbing = false
    @State private var scrubValue: Double = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if let song = player.currentSong {
                    if showLyrics {
                        lyricsView
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(Rectangle())
                            .onTapGesture { showLyrics = false }
                    } else {
                        Button {
                            showLyrics = true
                        } label: {
                            CoverImage(url: song.coverURL, size: 300, corner: 16)
                                .shadow(color: .black.opacity(0.2), radius: 20, y: 8)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("点按查看歌词")
                    }
                    VStack(spacing: 4) {
                        Text(song.name)
                            .font(.title3.weight(.bold))
                            .lineLimit(1)
                        Text(song.artists)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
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
                        HStack {
                            Text(timeText(scrubbing ? scrubValue : player.currentTime))
                            Spacer()
                            Text(timeText(player.duration))
                        }
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                    }
                    HStack(spacing: 28) {
                        Button {
                            player.cycleMode()
                        } label: {
                            Image(systemName: player.mode.icon)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(player.mode.rawValue)
                        Button {
                            player.previous()
                        } label: {
                            Image(systemName: "backward.fill")
                                .font(.title2)
                                .frame(width: 52, height: 52)
                        }
                        Button {
                            player.togglePlay()
                        } label: {
                            if player.isLoading {
                                ProgressView().frame(width: 64, height: 64)
                            } else {
                                Image(systemName: player.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 64))
                                    .frame(width: 64, height: 64)
                            }
                        }
                        Button {
                            player.next()
                        } label: {
                            Image(systemName: "forward.fill")
                                .font(.title2)
                                .frame(width: 52, height: 52)
                        }
                        Button {
                            showQueue = true
                        } label: {
                            Image(systemName: "list.bullet")
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("播放队列")
                    }
                    Text(player.mode.rawValue)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button("重试这首") {
                        player.retryCurrent()
                    }
                    .frame(minHeight: 44)
                } else {
                    StateView(icon: "music.note", title: "没有正在播放的歌曲",
                              message: "去首页或搜索选一首歌。")
                }
            }
            .padding(24)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "chevron.down")
                            .frame(width: 44, height: 44)
                    }
                }
                ToolbarItem(placement: .principal) {
                    Text(showLyrics ? "歌词" : "正在播放")
                        .font(.subheadline.weight(.medium))
                }
            }
            .sheet(isPresented: $showQueue) {
                QueueView()
            }
        }
    }

    private var lyricsView: some View {
        Group {
            if player.lyrics.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "text.quote")
                        .font(.title)
                        .foregroundStyle(.secondary)
                    Text("这首歌没有歌词，或歌词还没加载出来。")
                        .foregroundStyle(.secondary)
                    Text("点按回到封面")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 16) {
                            ForEach(player.lyrics) { line in
                                Text(line.text)
                                    .font(line.time <= player.currentTime &&
                                          (nextLineTime(after: line) > player.currentTime)
                                          ? .title3.weight(.bold) : .body)
                                    .foregroundStyle(line.time <= player.currentTime ? .primary : .secondary)
                                    .multilineTextAlignment(.center)
                                    .id(line.id)
                                    .onTapGesture { player.seek(to: line.time) }
                            }
                        }
                        .padding(.vertical, 40)
                        .frame(maxWidth: .infinity)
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
