import CryptoKit
import Foundation
import Security

public enum EnvCryptoError: Error, CustomStringConvertible {
    case keychain(OSStatus)
    case invalidData(String)

    public var description: String {
        switch self {
        case .keychain(let status):
            return "Keychain 오류 (OSStatus \(status))"
        case .invalidData(let msg):
            return "잘못된 암호화 데이터: \(msg)"
        }
    }
}

/// 시크릿 암호화 (crypto.rs 포팅). AES-256-GCM, 저장 포맷 `enc:v1:` + base64(nonce‖ct‖tag).
/// Rust aes-gcm의 nonce(12)‖ciphertext(태그 포함) 결합이 CryptoKit
/// `AES.GCM.SealedBox(combined:)`와 정확히 일치해 기존 암호문을 그대로 복호화한다.
/// 키는 Rust 버전과 동일한 Keychain 항목을 재사용 — 마이그레이션 불필요.
public enum EnvCrypto {
    /// 평문과 구분하기 위한 접두사.
    public static let encryptedPrefix = "enc:v1:"

    static let keychainService = "apple-container-desktop"
    static let keychainAccount = "env-encryption-key"
    static let nonceSize = 12
    static let keySize = 32

    public static func isEncrypted(_ value: String) -> Bool {
        value.hasPrefix(encryptedPrefix)
    }

    // ─── 순수 암호화 (키 주입 — 체크 러너는 Keychain 없이 이 경로 사용) ───

    public static func encrypt(_ plaintext: String, key: SymmetricKey) throws -> String {
        let sealed = try AES.GCM.seal(Data(plaintext.utf8), using: key)
        guard let combined = sealed.combined else {
            throw EnvCryptoError.invalidData("nonce가 표준 크기가 아님")
        }
        return encryptedPrefix + combined.base64EncodedString()
    }

    /// `enc:v1:` 접두사가 없으면 평문 passthrough (암호화 도입 전 데이터 호환).
    public static func decrypt(_ value: String, key: SymmetricKey) throws -> String {
        guard isEncrypted(value) else { return value }
        guard let combined = Data(base64Encoded: String(value.dropFirst(encryptedPrefix.count))) else {
            throw EnvCryptoError.invalidData("base64 디코딩 실패")
        }
        guard combined.count >= nonceSize else {
            throw EnvCryptoError.invalidData("too short")
        }
        let box = try AES.GCM.SealedBox(combined: combined)
        let plain = try AES.GCM.open(box, using: key)
        guard let text = String(data: plain, encoding: .utf8) else {
            throw EnvCryptoError.invalidData("복호화 결과가 UTF-8이 아님")
        }
        return text
    }

    /// 이미 암호화된 값은 그대로 — 이중 암호화 방지.
    public static func ensureEncrypted(_ value: String, key: SymmetricKey) throws -> String {
        isEncrypted(value) ? value : try encrypt(value, key: key)
    }

    // ─── Keychain 키 사용 편의 API (앱 경로) ───

    public static func encrypt(_ plaintext: String) throws -> String {
        try encrypt(plaintext, key: getOrCreateKey())
    }

    public static func decrypt(_ value: String) throws -> String {
        guard isEncrypted(value) else { return value }
        return try decrypt(value, key: getOrCreateKey())
    }

    public static func ensureEncrypted(_ value: String) throws -> String {
        isEncrypted(value) ? value : try encrypt(value)
    }

    // ─── 키 관리 — Rust와 동일한 generic password 항목 ───

    public static func getOrCreateKey() throws -> SymmetricKey {
        if let key = loadKeyFromKeychain() { return key }
        let key = SymmetricKey(size: .bits256)
        try saveKeyToKeychain(key)
        return key
    }

    static func loadKeyFromKeychain() -> SymmetricKey? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data, data.count == keySize
        else { return nil }
        return SymmetricKey(data: data)
    }

    static func saveKeyToKeychain(_ key: SymmetricKey) throws {
        let data = key.withUnsafeBytes { Data($0) }
        let base: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: keychainService,
            kSecAttrAccount as String: keychainAccount,
        ]
        SecItemDelete(base as CFDictionary) // 기존 항목 제거, 실패 무시 (crypto.rs와 동일)
        var add = base
        add[kSecValueData as String] = data
        let status = SecItemAdd(add as CFDictionary, nil)
        guard status == errSecSuccess else { throw EnvCryptoError.keychain(status) }
    }
}
