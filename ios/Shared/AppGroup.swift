import Foundation

/// Shared identifiers + App Group container access (app + widget extension).
enum AppGroup {
    static let id = "group.com.tandem.app"

    /// Nil when the App Group entitlement isn't effective (e.g. signing stripped it) —
    /// that's exactly what M0 tests on-device.
    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    static var databaseURL: URL? {
        containerURL?.appendingPathComponent("counter.sqlite")
    }
}
