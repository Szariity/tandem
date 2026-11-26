import ActivityKit
import SwiftUI
import WidgetKit

/// Live Activity for a running focus session — segment countdown on the lock
/// screen, pause-aware, tinted by segment kind.
struct TimerLiveActivity: Widget {
    private var purple = Color(red: 0.62, green: 0.45, blue: 0.98)
    private var green = Color(red: 0.30, green: 0.78, blue: 0.52)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            let isBreak = context.state.kind != "focus"
            HStack(spacing: 10) {
                Image(systemName: context.state.paused ? "pause.fill"
                      : isBreak ? "cup.and.saucer.fill" : "timer")
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.state.title).font(.headline).lineLimit(1)
                    Text(isBreak ? "Break" : "Focus").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if context.state.paused {
                    Text("Paused").font(.title3).bold().foregroundStyle(.secondary)
                } else {
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .monospacedDigit().font(.title3).bold()
                }
            }
            .padding()
            .activityBackgroundTint((isBreak ? green : purple).opacity(0.4))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let isBreak = context.state.kind != "focus"
            return DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    if context.state.paused {
                        Text("Paused").monospacedDigit().font(.title3).bold()
                    } else {
                        Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                            .monospacedDigit().font(.title3).bold()
                    }
                }
            } compactLeading: {
                Image(systemName: context.state.paused ? "pause.fill"
                      : isBreak ? "cup.and.saucer.fill" : "timer")
            } compactTrailing: {
                if context.state.paused {
                    Image(systemName: "pause.fill")
                } else {
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .monospacedDigit().frame(maxWidth: 44)
                }
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }
}
