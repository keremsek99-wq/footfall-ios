import ActivityKit
import AlarmKit
import SwiftUI
import WidgetKit

/// AlarmKit shows an alarm outside the lock screen through a Live Activity.
/// Without a widget extension, an alarm that fires while the phone is in use
/// is reported to play sound with no alert to act on. This is that extension.
@main
struct FootfallWidgets: WidgetBundle {
    var body: some Widget {
        AlarmActivity()
    }
}

private enum Palette {
    static let night = Color(red: 0.043, green: 0.043, blue: 0.059)
    static let sun = Color(red: 1.0, green: 0.416, blue: 0.169)
}

struct AlarmActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<UprightMetadata>.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "alarm.fill")
                    .font(.title2)
                    .foregroundStyle(Palette.sun)
                VStack(alignment: .leading, spacing: 2) {
                    Text(context.attributes.presentation.alert.title)
                        .font(.headline)
                        .foregroundStyle(.white)
                    Text("Open Footfall to finish your mission.")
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
                    Image(systemName: "alarm.fill").foregroundStyle(Palette.sun)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(context.attributes.presentation.alert.title)
                        .font(.headline)
                        .lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text("Open Footfall to finish your mission.")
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
