import SwiftUI
import WidgetKit

struct CounterEntry: TimelineEntry {
    let date: Date
    let value: Int
}

struct CounterProvider: TimelineProvider {
    func placeholder(in context: Context) -> CounterEntry {
        CounterEntry(date: .now, value: 0)
    }

    func getSnapshot(in context: Context, completion: @escaping (CounterEntry) -> Void) {
        completion(load())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CounterEntry>) -> Void) {
        completion(Timeline(entries: [load()], policy: .after(Date().addingTimeInterval(15 * 60))))
    }

    private func load() -> CounterEntry {
        let v = (try? CounterStore().value()) ?? -1
        return CounterEntry(date: .now, value: v)
    }
}

struct CounterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "com.tandem.counter", provider: CounterProvider()) { entry in
            CounterWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Tandem counter")
        .description("M0 proof — shared App Group counter.")
        .supportedFamilies([.systemSmall])
    }
}

struct CounterWidgetView: View {
    let entry: CounterEntry

    var body: some View {
        VStack(spacing: 6) {
            Text("COUNTER")
                .font(.caption2).bold().foregroundStyle(.secondary)
            Text(entry.value >= 0 ? "\(entry.value)" : "—")
                .font(.system(.largeTitle, design: .rounded)).bold()
            Button(intent: IncrementIntent()) {
                Label("Add", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(4)
    }
}
