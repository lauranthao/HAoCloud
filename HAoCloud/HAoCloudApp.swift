import SwiftUI

@main
struct HAoCloudApp: App {
    @StateObject private var credentials: Credentials
    @StateObject private var api: APIClient
    @StateObject private var player: Player
    @StateObject private var store = LocalStore()

    init() {
        let credentials = Credentials()
        let api = APIClient(credentials: credentials)
        _credentials = StateObject(wrappedValue: credentials)
        _api = StateObject(wrappedValue: api)
        _player = StateObject(wrappedValue: Player(api: api))
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(credentials)
                .environmentObject(api)
                .environmentObject(player)
                .environmentObject(store)
                .tint(Color(red: 0.0, green: 0.62, blue: 0.62))
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var credentials: Credentials
    @EnvironmentObject var player: Player
    @EnvironmentObject var store: LocalStore
    @State private var showFullPlayer = false
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @State private var showOnboarding = false

    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("首页", systemImage: "house") }
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
            LibraryView()
                .tabItem { Label("资料库", systemImage: "square.stack.fill") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
        .overlay(alignment: .bottom) {
            if player.currentSong != nil {
                MiniPlayerView(showFullPlayer: $showFullPlayer)
                    .padding(.bottom, 56)
            }
        }
        .sheet(isPresented: $showFullPlayer) {
            FullPlayerView()
        }
        .sheet(isPresented: $showOnboarding, onDismiss: { hasSeenOnboarding = true }) {
            OnboardingView()
        }
        .alert("提示", isPresented: Binding(
            get: { player.notice != nil },
            set: { if !$0 { player.notice = nil } }
        )) {
            Button("知道了", role: .cancel) { player.notice = nil }
        } message: {
            Text(player.notice ?? "")
        }
        .onAppear {
            player.store = store
            if !hasSeenOnboarding && !credentials.hasCredentials {
                showOnboarding = true
            }
        }
    }
}
