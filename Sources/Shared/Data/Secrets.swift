import Foundation
import Security

/**
 * Logins and the PIN, kept in the system Keychain (encrypted by the device) instead of in the app's settings file.
 * When the Keychain is not available (an unsigned test build), callers keep the value in the settings as before.
 */
enum Secrets {
    private static let service = "win.pawel.relaytv.logins"

    private static func query(_ key: String) -> [CFString: Any] {
        var q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: key]
        #if os(macOS)
        q[kSecUseDataProtectionKeychain] = true
        #endif
        return q
    }

    static func load(_ key: String) -> Data? {
        var q = query(key)
        q[kSecReturnData] = true
        q[kSecMatchLimit] = kSecMatchLimitOne
        var out: CFTypeRef?
        return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
    }

    /** True when the value is safely stored. */
    @discardableResult
    static func save(_ key: String, _ value: Data) -> Bool {
        if load(key) == value { return true }
        let status = SecItemUpdate(query(key) as CFDictionary, [kSecValueData: value] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        var q = query(key)
        q[kSecValueData] = value
        q[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func remove(_ key: String) { SecItemDelete(query(key) as CFDictionary) }
}

/** The private parts of a playlist: login, password and the full address (which can hold both). */
struct SourceSecret: Codable, Equatable {
    var username: String
    var password: String
    var url: String
}

enum SourceVault {
    typealias SaveFn = (String, Data) -> Bool

    /** Puts the private parts into the Keychain and returns the list that is safe to write to the settings. */
    static func sealed(_ sources: [Source], save: SaveFn = { Secrets.save($0, $1) }) -> [Source] {
        sources.map { s in
            guard s.kind != .demo else { return s }
            let secret = SourceSecret(username: s.username, password: s.password, url: s.url)
            guard let data = try? JSONEncoder().encode(secret), save("source-\(s.id)", data) else { return s }
            var bare = s
            bare.username = ""; bare.password = ""; bare.url = ""
            return bare
        }
    }

    /** Puts the private parts back after loading. A list saved by an older version, with everything in it, is left as it is. */
    static func opened(_ sources: [Source], load: (String) -> Data? = { Secrets.load($0) }) -> [Source] {
        sources.map { s in
            guard s.username.isEmpty, s.password.isEmpty, s.url.isEmpty, s.kind != .demo,
                  let data = load("source-\(s.id)"), let secret = try? JSONDecoder().decode(SourceSecret.self, from: data) else { return s }
            var full = s
            full.username = secret.username; full.password = secret.password; full.url = secret.url
            return full
        }
    }
}
