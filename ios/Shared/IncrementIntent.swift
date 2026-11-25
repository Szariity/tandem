import AppIntents
import WidgetKit

/// Widget "+" button (iOS 17 interactive widgets). Runs inside the widget
/// extension process and writes to the shared App Group database.
struct IncrementIntent: AppIntent {
    static var title: LocalizedStringResource = "Increment counter"
    static var description = IntentDescription("M0 proof: widget writes to the shared App Group store.")

    func perform() async throws -> some IntentResult {
        _ = try? CounterStore().increment()
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
