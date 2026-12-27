import Foundation
import Security

enum KeychainStore {
    private static let service = "com.haostudio.haocloud"

    static func set(_ value: String?, for key: String) {
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(base as CFDictionary)
        guard let value, !value.isEmpty else { return }
        var item = base
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }

    static func get(_ key: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}

@MainActor
final class Credentials: ObservableObject {
    @Published var appId: String = KeychainStore.get("appId") ?? ""
    @Published var privateKey: String = KeychainStore.get("privateKey") ?? ""
    @Published var accessToken: String = KeychainStore.get("accessToken") ?? ""
    @Published var refreshToken: String = KeychainStore.get("refreshToken") ?? ""
    @Published var tokenExpireTime: String = KeychainStore.get("tokenExpireTime") ?? ""

    init() {
        // 旧版本存过、现已不用的字段清掉，避免留无用凭证。
        KeychainStore.set(nil, for: "appSecret")
        KeychainStore.set(nil, for: "nickname")
    }

    var hasCredentials: Bool {
        !appId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !privateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // expireTime 格式以服务端为准；只有能明确解析成过去的时间戳才判过期，
    // 解析不了就按未过期处理，过期与否最终由服务端返回决定。
    var isTokenExpired: Bool {
        guard !accessToken.isEmpty, let value = Double(tokenExpireTime), value > 0 else { return false }
        let seconds = value > 1_000_000_000_000 ? value / 1000 : value
        guard seconds > 1_577_836_800, seconds < 4_102_444_800 else { return false }
        return Date().timeIntervalSince1970 > seconds
    }
    var isLoggedIn: Bool { !accessToken.isEmpty && !isTokenExpired }
    var hasExpiredSession: Bool { !accessToken.isEmpty && isTokenExpired }

    func save(appId: String, privateKey: String) {
        self.appId = appId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.privateKey = privateKey.trimmingCharacters(in: .whitespacesAndNewlines)
        KeychainStore.set(self.appId, for: "appId")
        KeychainStore.set(self.privateKey, for: "privateKey")
    }

    func clearCredentials() {
        save(appId: "", privateKey: "")
        logout()
    }

    func setSession(token: String, refreshToken: String, expireTime: String) {
        accessToken = token
        self.refreshToken = refreshToken
        tokenExpireTime = expireTime
        KeychainStore.set(token, for: "accessToken")
        KeychainStore.set(refreshToken, for: "refreshToken")
        KeychainStore.set(expireTime, for: "tokenExpireTime")
    }

    func logout() {
        accessToken = ""
        refreshToken = ""
        tokenExpireTime = ""
        KeychainStore.set(nil, for: "accessToken")
        KeychainStore.set(nil, for: "refreshToken")
        KeychainStore.set(nil, for: "tokenExpireTime")
    }
}
