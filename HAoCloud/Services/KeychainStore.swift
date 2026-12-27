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
    @Published var appSecret: String = KeychainStore.get("appSecret") ?? ""
    @Published var accessToken: String = KeychainStore.get("accessToken") ?? ""
    @Published var nickname: String = KeychainStore.get("nickname") ?? ""

    var hasCredentials: Bool {
        !appId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
        !privateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var isLoggedIn: Bool { !accessToken.isEmpty }

    func save(appId: String, privateKey: String, appSecret: String) {
        self.appId = appId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.privateKey = privateKey.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appSecret = appSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        KeychainStore.set(self.appId, for: "appId")
        KeychainStore.set(self.privateKey, for: "privateKey")
        KeychainStore.set(self.appSecret, for: "appSecret")
    }

    func clearCredentials() {
        save(appId: "", privateKey: "", appSecret: "")
        logout()
    }

    func setSession(token: String, nickname: String) {
        accessToken = token
        self.nickname = nickname
        KeychainStore.set(token, for: "accessToken")
        KeychainStore.set(nickname, for: "nickname")
    }

    func logout() {
        accessToken = ""
        nickname = ""
        KeychainStore.set(nil, for: "accessToken")
        KeychainStore.set(nil, for: "nickname")
    }
}
