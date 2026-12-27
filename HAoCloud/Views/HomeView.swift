import SwiftUI

struct HomeView: View {
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var credentials: Credentials
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    @State private var daily: [Song] = []
    @State private var playlists: [Playlist] = []
    @State private var loading = false
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if !credentials.hasCredentials {
                        StateView(
                            icon: "key",
                            title: "先填开放平台凭证",
                            message: "去网易云音乐开放平台个人入驻，拿到 AppID 和 PrivateKey 后到设置里填写。",
                            actionTitle: "打开开放平台"
                        ) {
                            if let url = URL(string: "https://developer.music.163.com/st/developer") {
                                UIApplication.shared.open(url)
                            }
                        }
                    } else if loading && daily.isEmpty && playlists.isEmpty {
                        ProgressView("正在加载")
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    } else if let errorText, daily.isEmpty && playlists.isEmpty {
                        StateView(icon: "exclamationmark.triangle", title: "加载失败",
                                  message: errorText, actionTitle: "重试") {
                            Task { await load() }
                        }
                    } else {
                        if !credentials.isLoggedIn {
                            HStack(spacing: 10) {
                                Image(systemName: "person.crop.circle")
                                Text("未登录：每日推荐需要登录，搜索可以直接用。登录在设置里。")
                                    .font(.subheadline)
                                Spacer()
                            }
                            .padding(14)
                            .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        }
                        if let errorText {
                            ErrorBanner(message: errorText) {
                                Task { await load() }
                            }
                        }
                        if !store.recentSongs.isEmpty {
                            songSection(title: "最近播放", songs: store.recentSongs)
                        }
                        if !store.likedSongs.isEmpty {
                            songSection(title: "本地收藏", songs: store.likedSongs)
                        }
                        if !playlists.isEmpty {
                            sectionTitle("推荐歌单")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(alignment: .top, spacing: 16) {
                                    ForEach(playlists) { playlist in
                                        NavigationLink(value: playlist) {
                                            PlaylistCard(playlist: playlist)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 20)
                            }
                            .padding(.horizontal, -20)
                        }
                        if !daily.isEmpty {
                            HStack {
                                sectionTitle("每日推荐")
                                Spacer()
                                Button {
                                    player.play(songs: daily, startAt: 0)
                                } label: {
                                    Label("播放全部", systemImage: "play.fill")
                                        .font(.subheadline.weight(.medium))
                                }
                                .frame(minHeight: 44)
                            }
                            let invisible = daily.filter { !$0.visible }.count
                            if invisible > 0 {
                                Text("其中 \(invisible) 首官方标记不可播，会自动跳过。")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            LazyVStack(spacing: 0) {
                                ForEach(Array(daily.enumerated()), id: \.element.id) { index, song in
                                    Button {
                                        if song.visible {
                                            player.play(songs: daily, startAt: index)
                                        } else {
                                            player.notice = "《\(song.name)》官方标记不可播（visible=false）。"
                                        }
                                    } label: {
                                        SongRow(song: song, isCurrent: player.currentSong?.id == song.id)
                                    }
                                    .buttonStyle(.plain)
                                    .songContextMenu(song: song, queueSongs: daily, index: index)
                                    Divider().padding(.leading, 64)
                                }
                            }
                        }
                        if daily.isEmpty && playlists.isEmpty && store.recentSongs.isEmpty && store.likedSongs.isEmpty && !loading {
                            StateView(icon: "music.note.list", title: "暂时没有推荐内容",
                                      message: "登录后下拉刷新，或先去搜索听歌。", actionTitle: "刷新") {
                                Task { await load() }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .padding(.bottom, player.currentSong == nil ? 0 : 76)
            }
            .navigationTitle("HAo 云音")
            .navigationDestination(for: Playlist.self) { playlist in
                PlaylistDetailView(playlist: playlist)
            }
            .refreshable { await load() }
            .task { await load() }
        }
    }

    @ViewBuilder
    private func songSection(title: String, songs: [Song]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                sectionTitle(title)
                Spacer()
                Button {
                    player.play(songs: songs, startAt: 0)
                } label: {
                    Label("播放全部", systemImage: "play.fill")
                        .font(.subheadline.weight(.medium))
                }
                .frame(minHeight: 44)
            }
            LazyVStack(spacing: 0) {
                ForEach(Array(songs.prefix(10).enumerated()), id: \.element.id) { index, song in
                    Button {
                        if song.visible {
                            player.play(songs: songs, startAt: index)
                        } else {
                            player.notice = "《\(song.name)》官方标记不可播。"
                        }
                    } label: {
                        SongRow(song: song, isCurrent: player.currentSong?.id == song.id)
                    }
                    .buttonStyle(.plain)
                    .songContextMenu(song: song, queueSongs: songs, index: index)
                    Divider().padding(.leading, 64)
                }
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text).font(.title3.weight(.bold))
    }

    private func load() async {
        guard credentials.hasCredentials else { return }
        loading = true
        defer { loading = false }
        var errors: [String] = []
        do { playlists = try await api.recommendPlaylists() }
        catch { errors.append(error.localizedDescription) }
        if credentials.isLoggedIn {
            do { daily = try await api.dailyRecommend() }
            catch { errors.append(error.localizedDescription) }
        }
        errorText = errors.first
    }
}

struct PlaylistDetailView: View {
    let playlist: Playlist
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    CoverImage(url: playlist.coverURL, size: 96, corner: 12)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(playlist.name).font(.headline)
                        if !playlist.creator.isEmpty {
                            Text(playlist.creator).font(.subheadline).foregroundStyle(.secondary)
                        }
                        if playlist.trackCount > 0 {
                            Text("\(playlist.trackCount) 首").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                .padding(.vertical, 6)
                Button {
                    player.play(songs: songs, startAt: 0)
                } label: {
                    Label("播放全部", systemImage: "play.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(songs.filter(\.visible).isEmpty)
                Button {
                    player.mode = .shuffle
                    player.play(songs: songs.shuffled(), startAt: 0)
                } label: {
                    Label("随机播放", systemImage: "shuffle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(songs.filter(\.visible).isEmpty)
                if !playlist.description.isEmpty {
                    Text(playlist.description)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if let errorText {
                StateView(icon: "exclamationmark.triangle", title: "加载失败",
                          message: errorText, actionTitle: "重试") {
                    Task { await load() }
                }
            } else if songs.isEmpty {
                StateView(icon: "music.note.list", title: "没有歌曲",
                          message: "官方接口没有返回这个歌单的歌曲。", actionTitle: "重试") {
                    Task { await load() }
                }
            } else {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    Button {
                        if song.visible {
                            player.play(songs: songs, startAt: index)
                        } else {
                            player.notice = "《\(song.name)》官方标记不可播（visible=false）。"
                        }
                    } label: {
                        SongRow(song: song, isCurrent: player.currentSong?.id == song.id)
                    }
                    .buttonStyle(.plain)
                    .songContextMenu(song: song, queueSongs: songs, index: index)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("歌单")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: player.currentSong == nil ? 0 : 76) }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            songs = try await api.playlistSongs(playlist)
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}

struct AlbumDetailView: View {
    let album: Album
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var player: Player
    @State private var songs: [Song] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        List {
            Section {
                HStack(spacing: 16) {
                    CoverImage(url: album.coverURL, size: 96, corner: 12)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(album.name).font(.headline)
                        Text(album.artists).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
                Button {
                    player.play(songs: songs, startAt: 0)
                } label: {
                    Label("播放全部", systemImage: "play.fill")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(songs.filter(\.visible).isEmpty)
                Button {
                    player.mode = .shuffle
                    player.play(songs: songs.shuffled(), startAt: 0)
                } label: {
                    Label("随机播放", systemImage: "shuffle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .disabled(songs.filter(\.visible).isEmpty)
            }
            if loading {
                HStack { Spacer(); ProgressView(); Spacer() }
            } else if let errorText {
                StateView(icon: "exclamationmark.triangle", title: "加载失败",
                          message: errorText, actionTitle: "重试") {
                    Task { await load() }
                }
            } else if songs.isEmpty {
                StateView(icon: "music.note.list", title: "没有歌曲",
                          message: "官方接口没有返回这张专辑的歌曲。", actionTitle: "重试") {
                    Task { await load() }
                }
            } else {
                ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
                    Button {
                        if song.visible {
                            player.play(songs: songs, startAt: index)
                        } else {
                            player.notice = "《\(song.name)》官方标记不可播（visible=false）。"
                        }
                    } label: {
                        SongRow(song: song, isCurrent: player.currentSong?.id == song.id)
                    }
                    .buttonStyle(.plain)
                    .songContextMenu(song: song, queueSongs: songs, index: index)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("专辑")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { Color.clear.frame(height: player.currentSong == nil ? 0 : 76) }
        .task { await load() }
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            songs = try await api.albumSongs(album)
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}
