import Foundation

/// Resolves the active App Group identifier dynamically from embedded.mobileprovision
/// so the main app and widget extension still share storage after sideloading/resigning
/// with tools like AltStore, SideStore, Sideloadly, or ESign.
public enum AppGroupHelper {
    public static let defaultGroupID = "group.com.vocabwidget.app"

    public static let resolvedGroupID: String = {
        if let provisioned = extractAppGroupFromMobileProvision(), !provisioned.isEmpty {
            return provisioned
        }
        return defaultGroupID
    }()

    public static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: resolvedGroupID)
    }

    public static var sharedDefaults: UserDefaults {
        UserDefaults(suiteName: resolvedGroupID) ?? .standard
    }

    private static func extractAppGroupFromMobileProvision() -> String? {
        guard let provisionURL = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let rawData = try? Data(contentsOf: provisionURL),
              let content = String(data: rawData, encoding: .isoLatin1) else {
            return nil
        }

        guard let startRange = content.range(of: "<plist"),
              let endRange = content.range(of: "</plist>") else {
            return nil
        }

        let plistString = String(content[startRange.lowerBound..<endRange.upperBound])
        guard let plistData = plistString.data(using: .utf8),
              let plist = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String],
              let firstGroup = groups.first else {
            return nil
        }

        return firstGroup
    }
}
