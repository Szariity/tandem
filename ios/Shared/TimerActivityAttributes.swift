import ActivityKit
import Foundation

/// M0 Live Activity: a fixed 2-minute countdown, also used to prove
/// Dynamic Island rendering on the iPhone.
struct TimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var endDate: Date
    }
}
