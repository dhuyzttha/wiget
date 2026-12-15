import Foundation
import Security

/// Shared Keychain storage used alongside App Groups.
/// Even when a free Apple ID sideloading tool (such as Sideloadly) strips App Groups,
/// Apple's free provisioning profiles still allow shared keychain-access-groups (<TEAMID>.*),
/// allowing the Main App and Widget Extension to stay 100% synced.
public final class SharedKeychainStorage {
    public static let shared = SharedKeychainStorage()

    private let serviceName = "com.vocabwidget.sharedstore.v2"
    private var cachedWorkingAccessGroup: String?
    private var hasProbedGroup = false

    private init() {}

    public var activeAccessGroup: String? {
        if !hasProbedGroup {
            hasProbedGroup = true
            cachedWorkingAccessGroup = detectWorkingAccessGroup()
        }
        return cachedWorkingAccessGroup
    }

    public var isSharedKeychainAvailable: Bool {
        activeAccessGroup != nil
    }

    public func write(data: Data, forKey key: String) -> Bool {
        guard let group = activeAccessGroup else { return false }
        let compressed = (try? (data as NSData).compressed(using: .lzfse) as Data) ?? data

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecAttrAccessGroup as String: group
        ]

        let attributesToUpdate: [String: Any] = [
            kSecValueData as String: compressed,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock
        ]

        let updateStatus = SecItemUpdate(query as CFDictionary, attributesToUpdate as CFDictionary)
        if updateStatus == errSecSuccess {
            return true
        }

        var addQuery = query
        addQuery[kSecValueData as String] = compressed
        addQuery[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock

        let addStatus = SecItemAdd(addQuery as CFDictionary, nil)
        return addStatus == errSecSuccess
    }

    public func read(forKey key: String) -> Data? {
        guard let group = activeAccessGroup else { return nil }

        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: serviceName,
            kSecAttrAccount as String: key,
            kSecAttrAccessGroup as String: group,
            kSecReturnData as String: kCFBooleanTrue as Any,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]

        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let rawData = result as? Data else {
            return nil
        }

        if let decompressed = try? (rawData as NSData).decompressed(using: .lzfse) as Data {
            return decompressed
        }
        return rawData
    }

    private func detectWorkingAccessGroup() -> String? {
        for group in AppGroupHelper.candidateKeychainAccessGroups {
            let probeKey = "__vocab_sync_probe__"
            let probeQuery: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: serviceName,
                kSecAttrAccount as String: probeKey,
                kSecAttrAccessGroup as String: group,
                kSecReturnAttributes as String: kCFBooleanTrue as Any,
                kSecMatchLimit as String: kSecMatchLimitOne
            ]

            var result: AnyObject?
            let status = SecItemCopyMatching(probeQuery as CFDictionary, &result)
            if status == errSecSuccess || status == errSecItemNotFound {
                return group
            }
        }
        return nil
    }
}
