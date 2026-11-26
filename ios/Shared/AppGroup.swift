import Foundation

/// Shared identifiers + App Group container access (app + widget extension).
enum AppGroup {
    static let id = "group.com.tandem.app"

    /// First group that iOS actually grants a container for: try every group the
    /// provisioning profile carries (Sideloadly may rewrite it), then our nominal id.
    static var containerURL: URL? {
        for gid in ProvisioningInfo.grantedAppGroups + [id] {
            if let url = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: gid) {
                return url
            }
        }
        return nil
    }

    /// The group ID that produced `containerURL`, for on-screen diagnostics.
    static var activeGroupID: String? {
        for gid in ProvisioningInfo.grantedAppGroups + [id] {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: gid) != nil {
                return gid
            }
        }
        return nil
    }

    static var databaseURL: URL? {
        containerURL?.appendingPathComponent("counter.sqlite")
    }
}
