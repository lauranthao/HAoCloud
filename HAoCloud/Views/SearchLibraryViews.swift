import SwiftUI

struct SearchView: View {
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var credentials: Credentials
    @EnvironmentObject var player: Player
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
                    StateView(icon: "magnifyingglass", title: "搜索音乐",
                              message: "输入歌名、歌手、歌单或专辑名。不可播的歌会明确标注。")
                    Spacer()
                } else {
                    List {
                        if scope == 0 {
                            if songs.isEmpty {
                                Text("没有找到歌曲").foregroundStyle(.secondary)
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
                            }
                        } else if scope == 1 {
                            if playlists.isEmpty {
                                Text("没有找到歌单").foregroundStyle(.secondary)
                            }
                            ForEach(playlists) { playlist in
                                NavigationLink(value: playlist) {
                                    PlaylistRow(playlist: playlist)
                                }
                            }
                        } else {
                            if albums.isEmpty {
                                Text("没有找到专辑").foregroundStyle(.secondary)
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
    @State private var playlists: [Playlist] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var showLogin = false

    var body: some View {
        NavigationStack {
            Group {
                if !credentials.hasCredentials {
                    StateView(icon: "key", title: "先填开放平台凭证",
                              message: "到设置里填写 AppID 和 PrivateKey。")
                } else if !credentials.isLoggedIn {
                    StateView(icon: "person.crop.circle", title: "登录后看我的歌单",
                              message: "用网易云音乐 App 扫码登录，只读取你账号的歌单。",
                              actionTitle: "扫码登录") {
                        showLogin = true
                    }
                } else if loading && playlists.isEmpty {
                    ProgressView("正在加载")
                } else if let errorText, playlists.isEmpty {
                    StateView(icon: "exclamationmark.triangle", title: "加载失败",
                              message: errorText, actionTitle: "重试") {
                        Task { await load() }
                    }
                } else if playlists.isEmpty {
                    StateView(icon: "music.note.list", title: "没有歌单",
                              message: "官方接口没有返回你的歌单，下拉刷新试试。")
                } else {
                    List(playlists) { playlist in
                        NavigationLink(value: playlist) {
                            PlaylistRow(playlist: playlist)
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("我的歌单")
            .navigationDestination(for: Playlist.self) { PlaylistDetailView(playlist: $0) }
            .refreshable { await load() }
            .task { await load() }
            .sheet(isPresented: $showLogin) {
                QRLoginView()
            }
            .onChange(of: credentials.isLoggedIn) { _, loggedIn in
                if loggedIn { Task { await load() } }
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
