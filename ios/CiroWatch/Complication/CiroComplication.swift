import SwiftUI
import WidgetKit

// Widget extension target: CiroComplication (embedded in CiroWatch Watch App).
// Also add Shared/*.swift and the Localizable.strings files to this target.

struct AllowanceEntry: TimelineEntry {
    let date: Date
    /// nil when signed out or nothing has been fetched yet.
    let summary: AllowanceSummary?
}

struct AllowanceProvider: TimelineProvider {
    func placeholder(in context: Context) -> AllowanceEntry {
        AllowanceEntry(date: .now, summary: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (AllowanceEntry) -> Void) {
        let now = Date.now
        let summary = context.isPreview ? AllowanceSummary.preview : SnapshotStore.load()
        completion(AllowanceEntry(date: now, summary: summary?.projected(to: now)))
    }

    /// Two entries from the v2 snapshot: the figures now, and the server's
    /// `nextDay` figures at the next 00:00 Riyadh (FR-091), so the reset needs
    /// no network. The app reloads this timeline whenever the summary changes.
    func getTimeline(in context: Context, completion: @escaping (Timeline<AllowanceEntry>) -> Void) {
        let now = Date.now
        guard let snapshot = SnapshotStore.load() else {
            completion(Timeline(entries: [AllowanceEntry(date: now, summary: nil)], policy: .never))
            return
        }
        var entries = [AllowanceEntry(date: now, summary: snapshot.projected(to: now))]
        let reset = snapshot.nextDay.startsAt
        if reset > now {
            entries.append(AllowanceEntry(date: reset, summary: snapshot.projected(to: reset)))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct AllowanceComplicationView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AllowanceEntry

    private var summary: AllowanceSummary? { entry.summary }
    private var isCardUsable: Bool { summary?.cardStatus == .active }
    private var progress: Double { isCardUsable ? (summary?.todayProgress ?? 0) : 0 }

    var body: some View {
        switch family {
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        case .accessoryCorner: corner
        default: circular
        }
    }

    private var circular: some View {
        Gauge(value: progress) {
            Image(systemName: "creditcard.fill")
        } currentValueLabel: {
            if let summary, isCardUsable {
                Text(Money.compactText(summary.availableTodayHalalas))
            } else if summary != nil {
                Image(systemName: "lock.fill")
            } else {
                Text(verbatim: "–")
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(CiroTheme.greenBright)
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("widget.today")
                .font(.headline)
                .widgetAccentable()
            if let summary {
                switch summary.cardStatus {
                case .active:
                    Text("widget.remaining \(Money.text(summary.availableTodayHalalas))")
                        .font(.body.weight(.semibold))
                        .minimumScaleFactor(0.7)
                    ProgressView(value: progress)
                        .tint(CiroTheme.greenBright)
                case .paused:
                    Label("card.paused", systemImage: "lock.fill")
                        .font(.body)
                case .inactive:
                    Label("card.inactive", systemImage: "lock.fill")
                        .font(.body)
                }
            } else {
                Text("widget.openApp")
                    .font(.caption)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var inline: some View {
        if let summary {
            switch summary.cardStatus {
            case .active:
                Text("widget.inline \(Money.text(summary.availableTodayHalalas))")
            case .paused:
                Label("card.paused", systemImage: "lock.fill")
            case .inactive:
                Label("card.inactive", systemImage: "lock.fill")
            }
        } else {
            Text("widget.name")
        }
    }

    private var corner: some View {
        Image(systemName: isCardUsable || summary == nil ? "creditcard.fill" : "lock.fill")
            .font(.title3)
            .widgetLabel {
                Gauge(value: progress) {
                    Text(verbatim: "")
                } currentValueLabel: {
                    if let summary, isCardUsable {
                        Text(Money.compactText(summary.availableTodayHalalas))
                    } else {
                        Text(verbatim: "–")
                    }
                }
                .tint(CiroTheme.greenBright)
            }
    }
}

struct AllowanceComplication: Widget {
    let kind = SnapshotStore.complicationKind

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: AllowanceProvider()) { entry in
            AllowanceComplicationView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

@main
struct CiroComplicationBundle: WidgetBundle {
    var body: some Widget {
        AllowanceComplication()
    }
}

#Preview(as: .accessoryRectangular) {
    AllowanceComplication()
} timeline: {
    AllowanceEntry(date: .now, summary: .preview)
    AllowanceEntry(date: .now, summary: nil)
}
