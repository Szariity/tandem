import UIKit

/// Thin haptics wrapper — tiny ticks for selection changes, a soft thunk for
/// commits (set logged, save). No quiet hours per Bjorn's call; keep it subtle.
enum TDHaptics {
    private static let sel = UISelectionFeedbackGenerator()
    private static let impact = UIImpactFeedbackGenerator(style: .light)
    private static let note = UINotificationFeedbackGenerator()

    static func prepare() { sel.prepare(); impact.prepare(); note.prepare() }
    static func tick() { sel.selectionChanged(); sel.prepare() }
    static func thunk() { impact.impactOccurred(); impact.prepare() }
    static func success() { note.notificationOccurred(.success); note.prepare() }
}
