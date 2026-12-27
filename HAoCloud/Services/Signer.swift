import Foundation
import Security

// RSA_SHA256 签名器，隔离在一处。
// 已核实拼串规则：参与参数按名 ASCII 字典序，key=value 以 & 连接，
// bizContent/device 以 JSON 字符串原样参与，空值参数与 sign 本身不参与，
// UTF-8 后用私钥做 RSA_SHA256 PKCS#1 v1.5 签名，结果 Base64 放 sign。
enum Signer {
    static func sign(params: [String: String], privateKeyPEM: String) throws -> String {
        let content = params.keys.sorted()
            .filter { $0 != "sign" && !(params[$0] ?? "").isEmpty }
            .map { "\($0)=\(params[$0] ?? "")" }
            .joined(separator: "&")
        let key = try makePrivateKey(from: privateKeyPEM)
        var error: Unmanaged<CFError>?
        guard let signature = SecKeyCreateSignature(
            key,
            .rsaSignatureMessagePKCS1v15SHA256,
            Data(content.utf8) as CFData,
            &error
        ) as Data? else {
            throw APIError(message: "私钥签名失败，请检查 PrivateKey 是否完整填写。")
        }
        return signature.base64EncodedString()
    }

    private static func makePrivateKey(from pem: String) throws -> SecKey {
        let cleaned = pem
            .replacingOccurrences(of: "-----BEGIN PRIVATE KEY-----", with: "")
            .replacingOccurrences(of: "-----END PRIVATE KEY-----", with: "")
            .replacingOccurrences(of: "-----BEGIN RSA PRIVATE KEY-----", with: "")
            .replacingOccurrences(of: "-----END RSA PRIVATE KEY-----", with: "")
            .components(separatedBy: .whitespacesAndNewlines)
            .joined()
        guard let data = Data(base64Encoded: cleaned) else {
            throw APIError(message: "PrivateKey 不是有效的 Base64 内容，请重新完整填写。")
        }
        let attrs: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeRSA,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate
        ]
        var error: Unmanaged<CFError>?
        if let key = SecKeyCreateWithData(data as CFData, attrs as CFDictionary, &error) {
            return key
        }
        // PKCS#8 包装时取出内层 PKCS#1 再试。
        if let inner = pkcs8InnerKey(data) {
            error = nil
            if let key = SecKeyCreateWithData(inner as CFData, attrs as CFDictionary, &error) {
                return key
            }
        }
        throw APIError(message: "PrivateKey 无法解析，请确认填写的是控制台的完整 PrivateKey。")
    }

    // 最小 ASN.1 读取：SEQUENCE { INTEGER, SEQUENCE, OCTET STRING }
    private static func pkcs8InnerKey(_ data: Data) -> Data? {
        var reader = ASN1Reader(bytes: [UInt8](data))
        guard reader.readTag() == 0x30, reader.readLength() != nil else { return nil }
        guard reader.skipElement(), reader.skipElement() else { return nil }
        guard reader.readTag() == 0x04, let length = reader.readLength() else { return nil }
        return reader.readBytes(length)
    }
}

private struct ASN1Reader {
    let bytes: [UInt8]
    var offset = 0

    mutating func readTag() -> UInt8? {
        guard offset < bytes.count else { return nil }
        defer { offset += 1 }
        return bytes[offset]
    }

    mutating func readLength() -> Int? {
        guard offset < bytes.count else { return nil }
        let first = Int(bytes[offset])
        offset += 1
        if first < 0x80 { return first }
        let count = first & 0x7F
        guard count > 0, count <= 4, offset + count <= bytes.count else { return nil }
        var value = 0
        for _ in 0..<count {
            value = (value << 8) | Int(bytes[offset])
            offset += 1
        }
        return value
    }

    mutating func skipElement() -> Bool {
        guard readTag() != nil, let length = readLength(),
              offset + length <= bytes.count else { return false }
        offset += length
        return true
    }

    mutating func readBytes(_ count: Int) -> Data? {
        guard offset + count <= bytes.count else { return nil }
        defer { offset += count }
        return Data(bytes[offset..<(offset + count)])
    }
}
