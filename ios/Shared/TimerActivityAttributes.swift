import ActivityKit
import Foundation

/// Focus-session Live Activity: the current segment's countdown on the lock
/// screen and Dynamic Island. `paused` swaps the countdown for a Paused label.
struct TimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var endDate: Date
        var title: String
        var kind: String   // "focus" | "break" | "done"
        var paused: Bool
    }
}
