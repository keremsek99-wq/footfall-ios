import ActivityKit
import AlarmKit
import SwiftUI
import UprightCore
import WidgetKit

/// AlarmKit shows an alarm outside the lock screen through a Live Activity.
/// Without a widget extension, an alarm that fires while the phone is in use
/// is reported to play sound with no alert to act on. This is that extension.
/// It also carries the next-alarm widget for the Lock Screen, Home Screen and StandBy.
@main
struct FootfallWidgets: WidgetBundle {
    var body: some Widget {
        AlarmActivity()
        NextAlarmWidget()
    }
}

private typealias Palette = FaceColor

struct NextAlarmEntry: TimelineEntry {
    let date: Date
    /// Nil until the app has written one, or while the keychain is locked after a restart.
    let board: AlarmBoard?
}

/// Reads the board the app wrote and lays out one entry per change: each ring and each
/// midnight. The app reloads the timeline when its alarms change.
struct NextAlarmProvider: TimelineProvider {
    static let sample = AlarmBoard(alarms: [
        AlarmBoard.Alarm(hour: 7, minute: 0, weekdays: [1, 2, 3, 4, 5, 6, 7], backupUntil: .distantFuture)
    ])

    func placeholder(in context: Context) -> NextAlarmEntry {
        NextAlarmEntry(date: .now, board: Self.sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (NextAlarmEntry) -> Void) {
        let board = SharedBoard.read()
        completion(NextAlarmEntry(date: .now, board: board ?? (context.isPreview ? Self.sample : nil)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NextAlarmEntry>) -> Void) {
        let now = Date.now
        guard let board = SharedBoard.read() else {
            // Locked after a restart, or never written: look again shortly.
            let entry = NextAlarmEntry(date: now, board: nil)
            completion(Timeline(entries: [entry], policy: .after(now.addingTimeInterval(15 * 60))))
            return
        }
        let changes = board.changes(after: now, calendar: .current)
        let entries = [NextAlarmEntry(date: now, board: board)]
            + changes.map { NextAlarmEntry(date: $0, board: board) }
        completion(Timeline(entries: entries, policy: changes.isEmpty ? .never : .atEnd))
    }
}

struct NextAlarmView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NextAlarmEntry

    private var face: AlarmFace {
        let board = entry.board ?? AlarmBoard()
        return AlarmFace(status: board.status(at: entry.date, calendar: .current),
                         now: entry.date, known: entry.board != nil)
    }

    var body: some View {
        Group {
            switch family {
            case .accessoryRectangular: RectangularFace(face: face)
            case .accessoryCircular: CircularFace(face: face)
            case .accessoryInline: InlineFace(face: face)
            default: SmallFace(face: face)
            }
        }
        .containerBackground(for: .widget) {
            if family == .systemSmall { Palette.night } else { Color.clear }
        }
    }
}

/// "Will it ring tomorrow?" on the Lock Screen, the Home Screen and in StandBy.
struct NextAlarmWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: SharedBoard.widgetKind, provider: NextAlarmProvider()) { entry in
            NextAlarmView(entry: entry)
        }
        .configurationDisplayName("Next alarm")
        .description("When Yorgan rings next, and whether that morning is covered.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline, .systemSmall])
    }
}

struct AlarmActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<UprightMetadata>.self) { context in
            HStack(spacing: 12) {
                // The morning's opponent, pleading, on the Lock Screen while the alarm runs.
                Yorgan(mood: .pleading, width: 64, still: true)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.presentation.alert.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Open Yorgan to finish your mission.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            .padding(16)
            .activityBackgroundTint(Palette.night)
            .activitySystemActionForegroundColor(Palette.sun)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Yorgan(mood: .pleading, width: 44, still: true)
                        .accessibilityHidden(true)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.presentation.alert.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Open Yorgan to finish your mission.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            } compactLeading: {
                Image(systemName: "alarm.fill").foregroundStyle(Palette.sun)
            } compactTrailing: {
                Text("Up").font(.caption.weight(.bold)).foregroundStyle(Palette.sun)
            } minimal: {
                Image(systemName: "alarm.fill").foregroundStyle(Palette.sun)
            }
            .keylineTint(Palette.sun)
        }
    }
}
