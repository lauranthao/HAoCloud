import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

struct CredentialFormView: View {
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var credentials: Credentials
    @State private var appId = ""
    @State private var privateKey = ""
    @State private var testing = false
    @State private var resultText: String?
    @State private var resultIsError = false

    var body: some View {
        Form {
            Section {
                Text("在开放平台控制台的应用详情里取 AppID 和 PrivateKey，填到这里。凭证只存在这台手机的 Keychain 里。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Link("打开开放平台控制台", destination: URL(string: "https://developer.music.163.com/st/developer/controlCenter/appManage")!)
                    .frame(minHeight: 44)
                Link("打开开放平台", destination: URL(string: "https://developer.music.163.com/st/developer")!)
                    .frame(minHeight: 44)
                Link("入驻指南", destination: URL(string: "https://developer.music.163.com/st/developer/document?docId=9504d35aa41a47c6ac9830b2dbf48f94")!)
                    .frame(minHeight: 44)
            }
            Section("凭证") {
                HStack(spacing: 12) {
                    TextField("AppID", text: $appId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("粘贴") { paste(into: $appId) }
                        .frame(minWidth: 44, minHeight: 44)
                }
                .frame(minHeight: 44)
                HStack(spacing: 12) {
                    SecureField("PrivateKey（完整粘贴）", text: $privateKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("粘贴") { paste(into: $privateKey) }
                        .frame(minWidth: 44, minHeight: 44)
                }
                .frame(minHeight: 44)
            }
            Section {
                Button {
                    save()
                } label: {
                    Text("保存凭证").frame(maxWidth: .infinity, minHeight: 44)
                }
                .disabled(appId.trimmingCharacters(in: .whitespaces).isEmpty ||
                          privateKey.trimmingCharacters(in: .whitespaces).isEmpty)
                Button {
                    Task { await test() }
                } label: {
                    HStack {
                        Spacer()
                        if testing { ProgressView() }
                        Text(testing ? "正在测试" : "测试连接")
                        Spacer()
                    }
                    .frame(minHeight: 44)
                }
                .disabled(testing || appId.trimmingCharacters(in: .whitespaces).isEmpty ||
                          privateKey.trimmingCharacters(in: .whitespaces).isEmpty)
                if let resultText {
                    Text(resultText)
                        .font(.subheadline)
                        .foregroundStyle(resultIsError ? .red : .green)
                }
            }
            if credentials.hasCredentials {
                Section {
                    Button(role: .destructive) {
                        credentials.clearCredentials()
                        appId = ""
                        privateKey = ""
                        resultText = "凭证已清除，登录状态也已退出。"
                        resultIsError = false
                    } label: {
                        Text("清除凭证").frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
            }
        }
        .navigationTitle("开放平台凭证")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            appId = credentials.appId
            privateKey = credentials.privateKey
        }
    }

    private func paste(into binding: Binding<String>) {
        if let text = UIPasteboard.general.string {
            binding.wrappedValue = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func save() {
        credentials.save(appId: appId, privateKey: privateKey)
        resultText = "已保存到 Keychain。"
        resultIsError = false
    }

    private func test() async {
        save()
        testing = true
        defer { testing = false }
        do {
            resultText = try await api.testConnection()
            resultIsError = false
        } catch {
            resultText = error.localizedDescription
            resultIsError = true
        }
    }
}

struct QRLoginView: View {
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var credentials: Credentials
    @Environment(\.dismiss) var dismiss
    @State private var qrImage: UIImage?
    @State private var statusText = "正在生成二维码"
    @State private var errorText: String?
    @State private var pollTask: Task<Void, Never>?

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if !credentials.hasCredentials {
                    StateView(icon: "key", title: "先填开放平台凭证",
                              message: "扫码登录也要先有 AppID 和 PrivateKey，到设置里填写。")
                } else {
                    if let qrImage {
                        Image(uiImage: qrImage)
                            .resizable()
                            .interpolation(.none)
                            .frame(width: 240, height: 240)
                            .padding(16)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 16))
                    } else if errorText == nil {
                        ProgressView().frame(width: 240, height: 240)
                    }
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if let errorText {
                        Text(errorText)
                            .font(.subheadline)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                        Button("重新生成二维码") {
                            Task { await start() }
                        }
                        .buttonStyle(.borderedProminent)
                        .frame(minHeight: 44)
                    }
                }
                Spacer()
            }
            .padding(24)
            .navigationTitle("扫码登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .task { await start() }
            .onDisappear { pollTask?.cancel() }
        }
    }

    private func start() async {
        guard credentials.hasCredentials else { return }
        pollTask?.cancel()
        errorText = nil
        qrImage = nil
        statusText = "正在生成二维码"
        do {
            let session = try await api.createQRCode()
            qrImage = Self.makeQRImage(content: session.content)
            statusText = "请用网易云音乐 App 扫码登录"
            pollTask = Task {
                for _ in 0..<100 {
                    if Task.isCancelled { return }
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    if Task.isCancelled { return }
                    do {
                        switch try await api.pollQRCode(session: session) {
                        case .waiting(let text):
                            statusText = text
                        case .expired:
                            errorText = "二维码已过期，请重新生成。"
                            statusText = "二维码已过期"
                            return
                        case .success(let token, let refreshToken, let expireTime):
                            credentials.setSession(token: token, refreshToken: refreshToken, expireTime: expireTime)
                            statusText = "登录成功"
                            dismiss()
                            return
                        }
                    } catch {
                        errorText = error.localizedDescription
                        statusText = "轮询登录状态失败"
                        return
                    }
                }
                errorText = "二维码已过期，请重新生成。"
                statusText = "二维码已过期"
            }
        } catch {
            errorText = error.localizedDescription
            statusText = "二维码生成失败"
        }
    }

    static func makeQRImage(content: String) -> UIImage? {
        let context = CIContext()
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(content.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 12, y: 12))
        guard let cgImage = context.createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

struct SettingsView: View {
    @EnvironmentObject var credentials: Credentials
    @EnvironmentObject var api: APIClient
    @EnvironmentObject var store: LocalStore
    @State private var showLogin = false
    @State private var profileName = ""
    @State private var profileAvatar = ""

    var body: some View {
        NavigationStack {
            List {
                Section("账号") {
                    if credentials.isLoggedIn {
                        HStack(spacing: 12) {
                            if profileAvatar.isEmpty {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.title2)
                                    .foregroundStyle(Color.accentColor)
                            } else {
                                CoverImage(url: profileAvatar, size: 36, corner: 18)
                            }
                            Text(profileName.isEmpty ? "网易云账号" : profileName)
                            Spacer()
                            Text("已登录").foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                        Button(role: .destructive) {
                            credentials.logout()
                        } label: {
                            Text("退出登录").frame(minHeight: 44)
                        }
                    } else {
                        Button {
                            showLogin = true
                        } label: {
                            HStack {
                                Image(systemName: "qrcode")
                                Text("扫码登录")
                                Spacer()
                                Text(credentials.hasExpiredSession ? "登录已过期" : "未登录").foregroundStyle(.secondary)
                            }
                            .frame(minHeight: 44)
                        }
                    }
                }
                Section("开放平台") {
                    NavigationLink {
                        CredentialFormView()
                    } label: {
                        HStack {
                            Image(systemName: "key")
                            Text("凭证管理")
                            Spacer()
                            Text(credentials.hasCredentials ? "已填写" : "未填写")
                                .foregroundStyle(.secondary)
                        }
                        .frame(minHeight: 44)
                    }
                    Link(destination: URL(string: "https://developer.music.163.com/st/developer")!) {
                        HStack {
                            Image(systemName: "safari")
                            Text("网易云音乐开放平台")
                        }
                        .frame(minHeight: 44)
                    }
                }
                Section("本地数据") {
                    HStack {
                        Text("最近播放")
                        Spacer()
                        Text("\(store.recentSongs.count) 首").foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                    HStack {
                        Text("本地收藏")
                        Spacer()
                        Text("\(store.likedSongs.count) 首").foregroundStyle(.secondary)
                    }
                    .frame(minHeight: 44)
                    Button(role: .destructive) {
                        store.clearRecent()
                        store.clearHistory()
                    } label: {
                        Text("清除最近播放和搜索历史").frame(minHeight: 44)
                    }
                }
                Section("诊断") {
                    NavigationLink {
                        DiagnosticsView()
                    } label: {
                        HStack {
                            Image(systemName: "stethoscope")
                            Text("接口诊断")
                        }
                        .frame(minHeight: 44)
                    }
                }
                Section("关于") {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("HAo 云音 \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "")（build \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "")）")
                            .font(.subheadline.weight(.medium))
                        Text("接入网易云音乐官方开放平台，只播官方接口按你的账号权益返回的歌曲。个人应用有每日调用额度（约 5000 次/天）；部分歌曲官方标记 visible=false 不可播，SVIP 也一样，App 会明确标注并跳过。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("设置")
            .sheet(isPresented: $showLogin) {
                QRLoginView()
            }
            .task(id: credentials.isLoggedIn) {
                guard credentials.isLoggedIn else {
                    profileName = ""
                    profileAvatar = ""
                    return
                }
                if let profile = try? await api.userProfile() {
                    profileName = profile.nickname
                    profileAvatar = profile.avatarURL
                }
            }
        }
    }
}

struct OnboardingView: View {
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Image(systemName: "music.note")
                        .font(.system(size: 48))
                        .foregroundStyle(Color.accentColor)
                    Text("HAo 云音")
                        .font(.largeTitle.weight(.bold))
                    Text("接入网易云音乐官方开放平台的 iOS 原生播放器。")
                        .foregroundStyle(.secondary)
                    step(number: 1, title: "个人入驻",
                         text: "打开开放平台，选个人开发者入驻，按页面填写并提交审核。")
                    Link("打开个人入驻申请",
                         destination: URL(string: "https://developer.music.163.com/st/developer/apply/account?type=INDIVIDUAL")!)
                        .frame(minHeight: 44)
                    step(number: 2, title: "拿到凭证",
                         text: "审核通过后在控制台取 AppID 和 PrivateKey。PrivateKey 要完整填写，漏掉尾部会认证失败。")
                    step(number: 3, title: "填进 App",
                         text: "到设置 → 凭证管理填写并测试连接。凭证只存在这台手机的 Keychain 里，不要发给任何人。")
                    step(number: 4, title: "扫码登录",
                         text: "填好凭证后在设置里扫码登录，就能看每日推荐和我的歌单。")
                    Text("提醒：个人应用有每日调用额度；部分歌曲官方标记不可播（visible=false），SVIP 也一样，App 会明确标注。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(14)
                        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    Button {
                        dismiss()
                    } label: {
                        Text("开始使用").frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .padding(24)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func step(number: Int, title: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Text("\(number)")
                .font(.headline)
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(Color.accentColor, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

struct DiagnosticsView: View {
    @EnvironmentObject var api: APIClient
    @State private var results: [(String, String)] = []
    @State private var running = false

    var body: some View {
        List {
            Section {
                Button {
                    running = true
                    Task {
                        results = await api.runDiagnostics()
                        running = false
                    }
                } label: {
                    HStack {
                        if running { ProgressView() }
                        Text(running ? "正在逐个检查接口" : "一键检查全部接口")
                    }
                    .frame(minHeight: 44)
                }
                .disabled(running)
            } footer: {
                Text("逐个调用官方接口，显示返回条数或服务端错误。结果不含凭证和登录信息。")
            }
            if !results.isEmpty {
                Section("结果") {
                    ForEach(results, id: \.0) { name, detail in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(name).font(.subheadline.weight(.medium))
                            Text(detail)
                                .font(.footnote)
                                .foregroundStyle(detail.hasPrefix("✓") ? Color.green : Color.red)
                                .textSelection(.enabled)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
        }
        .navigationTitle("接口诊断")
        .navigationBarTitleDisplayMode(.inline)
    }
}
