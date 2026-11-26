import Foundation

/// Reads the app groups that were ACTUALLY granted, straight from the
/// embedded provisioning profile — Sideloadly may rewrite the group ID,
/// so we never hard-code it.
enum ProvisioningInfo {
    static var grantedAppGroups: [String] {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let raw = try? Data(contentsOf: URL(fileURLWithPath: path)),
              let text = String(data: raw, encoding: .isoLatin1),
              let s = text.range(of: "<?xml"),
              let e = text.range(of: "</plist>", options: .backwards)
        else { return [] }
        let plistText = String(text[s.lowerBound..<e.upperBound])
        guard let plistData = plistText.data(using: .utf8),
              let dict = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil) as? [String: Any],
              let ent = dict["Entitlements"] as? [String: Any],
              let groups = ent["com.apple.security.application-groups"] as? [String]
        else { return [] }
        return groups
    }
}
