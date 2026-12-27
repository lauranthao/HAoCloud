import SwiftUI

struct SearchView: View {
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var credentials: Credentials
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    @State private var keyword = ""
    @State private var scope = 0
    @State private var songs: [Song] = []
    @State private var playlists: [Playlist] = []
    @State private var albums: [Album] = []
    @State private var searching = false
    @State private var errorText: String?
    @State private var searched = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("类型", selection: $scope) {
                    Text("歌曲").tag(0)
                    Text("歌单").tag(1)
                    Text("专辑").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .onChange(of: scope) { _, _ in
                    if searched { Task { await search() } }
                }

                if !credentials.hasCredentials {
                    StateView(icon: "key", title: "先填开放平台凭证",
                              message: "到设置里填写 AppID 和 PrivateKey 后再搜索。")
                    Spacer()
                } else if searching {
                    Spacer()
                    ProgressView("正在搜索")
                    Spacer()
                } else if let errorText {
                    StateView(icon: "exclamationmark.triangle", title: "搜索失败",
                              message: errorText, actionTitle: "重试") {
                        Task { await search() }
                    }
                    Spacer()
                } else if !searched {
                    if store.searchHistory.isEmpty {
                        StateView(icon: "magnifyingglass", title: "搜索音乐",
                                  message: "输入歌名、歌手、歌单或专辑名。不可播的歌会明确标注。")
                        Spacer()
                    } else {
                        List {
                            Section {
                                ForEach(store.searchHistory, id: \.self) { word in
                                    Button {
                                        keyword = word
                                        Task { await search() }
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "clock.arrow.circlepath")
                                                .foregroundStyle(.secondary)
                                            Text(word).foregroundStyle(.primary)
                                            Spacer()
                                        }
                                        .frame(minHeight: 44)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                }
                            } header: {
                                HStack {
                                    Text("搜索历史")
                                    Spacer()
                                    Button("清除") { store.clearHistory() }
                                        .font(.footnote)
                                        .frame(minWidth: 44, minHeight: 44)
                                }
                            }
                        }
                        .listStyle(.plain)
                    }
                } else {
                    List {
                        if scope == 0 {
                            if songs.isEmpty {
                                StateView(icon: "magnifyingglass", title: "没有找到歌曲",
                                          message: "换个关键词试试。")
                            }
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
                        } else if scope == 1 {
                            if playlists.isEmpty {
                                StateView(icon: "music.note.list", title: "没有找到歌单",
                                          message: "换个关键词试试。")
                            }
                            ForEach(playlists) { playlist in
                                NavigationLink(value: playlist) {
                                    PlaylistRow(playlist: playlist)
                                }
                            }
                        } else {
                            if albums.isEmpty {
                                StateView(icon: "square.stack", title: "没有找到专辑",
                                          message: "换个关键词试试。")
                            }
                            ForEach(albums) { album in
                                NavigationLink(value: album) {
                                    AlbumRow(album: album)
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("搜索")
            .searchable(text: $keyword, prompt: "歌名、歌手、歌单、专辑")
            .onSubmit(of: .search) { Task { await search() } }
            .navigationDestination(for: Playlist.self) { PlaylistDetailView(playlist: $0) }
            .navigationDestination(for: Album.self) { AlbumDetailView(album: $0) }
        }
    }

    private func search() async {
        let text = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        store.recordSearch(text)
        searching = true
        searched = true
        errorText = nil
        defer { searching = false }
        do {
            switch scope {
            case 0: songs = try await api.searchSongs(keyword: text)
            case 1: playlists = try await api.searchPlaylists(keyword: text)
            default: albums = try await api.searchAlbums(keyword: text)
            }
        } catch {
            errorText = error.localizedDescription
        }
    }
}

struct LibraryView: View {
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var credentials: Credentials
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    @State private var playlists: [Playlist] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var showLogin = false

    var body: some View {
        NavigationStack {
            List {
                Section("本地收藏") {
                    if store.likedSongs.isEmpty {
                        Text("还没有本地收藏。长按任意歌曲选「本地收藏」，只存在这台手机，不同步到账号。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        Button {
                            player.play(songs: store.likedSongs, startAt: 0)
                        } label: {
                            Label("播放全部（\(store.likedSongs.count) 首）", systemImage: "play.fill")
                                .frame(minHeight: 44)
                        }
                        ForEach(Array(store.likedSongs.enumerated()), id: \.element.id) { index, song in
                            Button {
                                if song.visible {
                                    player.play(songs: store.likedSongs, startAt: index)
                                } else {
                                    player.notice = "《\(song.name)》官方标记不可播。"
                                }
                            } label: {
                                SongRow(song: song, isCurrent: player.currentSong?.id == song.id)
                            }
                            .buttonStyle(.plain)
                            .songContextMenu(song: song, queueSongs: store.likedSongs, index: index)
                        }
                        .onDelete { offsets in
                            for offset in offsets {
                                store.toggleLiked(store.likedSongs[offset])
                            }
                        }
                    }
                }
                Section("最近播放") {
                    if store.recentSongs.isEmpty {
                        Text("播过的歌会出现在这里。")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.vertical, 4)
                    } else {
                        ForEach(Array(store.recentSongs.prefix(20).enumerated()), id: \.element.id) { index, song in
                            Button {
                                if song.visible {
                                    player.play(songs: store.recentSongs, startAt: index)
                                } else {
                                    player.notice = "《\(song.name)》官方标记不可播。"
                                }
                            } label: {
                                SongRow(song: song, isCurrent: player.currentSong?.id == song.id)
                            }
                            .buttonStyle(.plain)
                            .songContextMenu(song: song, queueSongs: store.recentSongs, index: index)
                        }
                        Button(role: .destructive) {
                            store.clearRecent()
                        } label: {
                            Text("清除最近播放").frame(minHeight: 44)
                        }
                    }
                }
                Section("我的歌单（官方账号）") {
                    if !credentials.hasCredentials {
                        Text("先到设置里填写开放平台凭证。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else if !credentials.isLoggedIn {
                        Button {
                            showLogin = true
                        } label: {
                            HStack {
                                Image(systemName: "qrcode")
                                Text("扫码登录后读取")
                                Spacer()
                            }
                            .frame(minHeight: 44)
                        }
                    } else if loading && playlists.isEmpty {
                        HStack { Spacer(); ProgressView("正在加载"); Spacer() }
                            .padding(.vertical, 8)
                    } else if let errorText, playlists.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(errorText)
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                            Button("重试") { Task { await load() } }
                                .frame(minHeight: 44)
                        }
                        .padding(.vertical, 4)
                    } else if playlists.isEmpty {
                        Text("官方接口没有返回你的歌单，下拉刷新试试。")
                            .font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        ForEach(playlists) { playlist in
                            NavigationLink(value: playlist) {
                                PlaylistRow(playlist: playlist)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("资料库")
            .navigationDestination(for: Playlist.self) { PlaylistDetailView(playlist: $0) }
            .refreshable { await load() }
            .task { await load() }
            .sheet(isPresented: $showLogin) {
                QRLoginView()
            }
            .onChange(of: credentials.isLoggedIn) { _, loggedIn in
                if loggedIn { Task { await load() } }
            }
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: player.currentSong == nil ? 0 : 76)
            }
        }
    }

    private func load() async {
        guard credentials.hasCredentials, credentials.isLoggedIn else { return }
        loading = true
        defer { loading = false }
        do {
            playlists = try await api.myPlaylists()
            errorText = nil
        } catch {
            errorText = error.localizedDescription
        }
    }
}
