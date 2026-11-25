import ActivityKit
import SwiftUI
import WidgetKit

struct TimerLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            HStack {
                Image(systemName: "timer")
                Text("M0 test timer").font(.headline)
                Spacer()
                Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                    .monospacedDigit().font(.title3).bold()
            }
            .padding()
            .activityBackgroundTint(.purple.opacity(0.35))
            .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                        .monospacedDigit().font(.title3).bold()
                }
            } compactLeading: {
                Image(systemName: "timer")
            } compactTrailing: {
                Text(timerInterval: Date()...context.state.endDate, countsDown: true)
                    .monospacedDigit().frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "timer")
            }
        }
    }
}
