import Foundation

public struct ProvisioningInfo {
    public let appGroupID: String?
    public let teamID: String?
    public let keychainGroups: [String]
}

/// Resolves the active App Group and Keychain Access Group dynamically from embedded.mobileprovision
/// so the main app and widget extension share storage seamlessly across Xcode, AltStore, SideStore,
/// Sideloadly (including free Apple IDs), ESign, Feather, and TrollStore.
public enum AppGroupHelper {
    public static let defaultGroupID = "group.com.vocabwidget.app"
    public static let sharedKeychainSuffix = "com.vocabwidget.shared"

    public static let provisioningInfo: ProvisioningInfo = parseMobileProvision()

    public static let resolvedGroupID: String = {
        if let provisioned = provisioningInfo.appGroupID, !provisioned.isEmpty {
            return provisioned
        }
        return defaultGroupID
    }()

    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: resolvedGroupID)
    }

    public static var isAppGroupAvailable: Bool {
        containerURL != nil
    }

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: resolvedGroupID) ?? .standard
    }

    public static var candidateKeychainAccessGroups: [String] {
        var candidates: [String] = []
        if let teamID = provisioningInfo.teamID, !teamID.isEmpty {
            candidates.append("\(teamID).\(sharedKeychainSuffix)")
        }
        for group in provisioningInfo.keychainGroups where !group.contains("*") {
            if !candidates.contains(group) {
                candidates.append(group)
            }
        }
        if !candidates.contains("0000000000.\(sharedKeychainSuffix)") {
            candidates.append("0000000000.\(sharedKeychainSuffix)")
        }
        return candidates
    }

    private static func parseMobileProvision() -> ProvisioningInfo {
        guard let provisionURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let rawData = try? Data(contentsOf: provisionURL),
              let content = String(data: rawData, encoding: .isoLatin1),
              let startRange = content.range(of: "<plist"),
              let endRange = content.range(of: "</plist>") else {
            return ProvisioningInfo(appGroupID: nil, teamID: nil, keychainGroups: [])
        }

        let plistString = String(content[startRange.lowerBound..<endRange.upperBound])
        guard let plistData = plistString.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any] else {
            return ProvisioningInfo(appGroupID: nil, teamID: nil, keychainGroups: [])
        }

        let groups = entitlements["com.apple.security.application-groups"] as? [String] ?? []
        let kcGroups = entitlements["keychain-access-groups"] as? [String] ?? []

        var teamID = entitlements["com.apple.developer.team-identifier"] as? String
        if (teamID == nil || teamID?.isEmpty == true),
           let appID = entitlements["application-identifier"] as? String,
           let dotIndex = appID.firstIndex(of: ".") {
            teamID = String(appID[..<dotIndex])
        }

        return ProvisioningInfo(
            appGroupID: groups.first,
            teamID: teamID,
            keychainGroups: kcGroups
        )
    }
}
