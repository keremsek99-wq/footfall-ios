import Charts
import SwiftUI
import UprightCore

/// The record behind the morning number: thirty days of time to floor, and how steady
/// the wake-up moment is. Everything is computed on the phone from the stored mornings.
struct InsightsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let calendar = Calendar.current
        let list = store.floorTimes
        let target = store.profile.targetSeconds
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if list.isEmpty {
                        Card {
                            Text("Your first alarm morning starts this record.")
                                .font(Theme.body).foregroundStyle(Theme.inkDim)
                        }
                    } else {
                        timeCard(list, target: target, calendar: calendar)
                        regularityCard(list, calendar: calendar)
                    }
                    Text("Computed on this iPhone from your mornings. Nothing leaves the phone.")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                }
                .padding(20)
            }
            .nightScreen()
            .navigationTitle("Insights")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.foregroundStyle(Theme.sun)
                }
            }
        }
    }

    // MARK: Time to floor

    private func timeCard(_ list: [FloorTime], target: Int?, calendar: Calendar) -> some View {
        let start = calendar.date(byAdding: .day, value: -29, to: calendar.startOfDay(for: .now)) ?? .now
        let month = list.filter { $0.firedAt >= start }
        let under = FloorTimes.underTarget(list, target: target, now: .now, calendar: calendar)
        let usual = FloorTimes.usual(list, now: .now, calendar: calendar)
        // Axis marks on whole minutes: 1, 2 or 5 apart, by the tallest bar.
        let top = max(month.map(\.seconds).max() ?? 60, target ?? 0)
        let step = top <= 240 ? 60 : (top <= 600 ? 120 : 300)
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("TIME TO FLOOR · 30 DAYS").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                Chart {
                    ForEach(Array(month.enumerated()), id: \.offset) { _, entry in
                        BarMark(
                            x: .value("Day", entry.firedAt, unit: .day),
                            y: .value("Seconds", entry.seconds)
                        )
                        .foregroundStyle(target.map { entry.seconds <= $0 } == true ? Theme.sun : Theme.sun.opacity(0.35))
                        .cornerRadius(3)
                    }
                    if let target {
                        RuleMark(y: .value("Target", target))
                            .foregroundStyle(Theme.ink.opacity(0.5))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .stride(by: Double(step))) { value in
                        AxisGridLine().foregroundStyle(Theme.line)
                        AxisValueLabel {
                            if let seconds = value.as(Int.self) {
                                Text(FloorTimes.clock(seconds)).foregroundStyle(Theme.inkDim)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                            .foregroundStyle(Theme.inkDim)
                    }
                }
                .frame(height: 160)
                .accessibilityLabel("Time to floor for the last 30 days")
                HStack(spacing: 0) {
                    stat("Usual", usual.map(FloorTimes.clock) ?? "--:--")
                    stat("Best", FloorTimes.best(month).map(FloorTimes.clock) ?? "--:--")
                    if let under {
                        stat("Under target", "\(under.under)/\(under.total)")
                    }
                    stat("Streak", "\(store.streak)")
                }
            }
        }
    }

    // MARK: Regularity

    @ViewBuilder
    private func regularityCard(_ list: [FloorTime], calendar: Calendar) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("ON YOUR FEET AT · 14 DAYS").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
                if let r = WakeRegularity.make(list, now: .now, calendar: calendar) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(WakeRegularity.clockTime(r.averageMinute))
                            .font(Theme.numeral(44)).foregroundStyle(Theme.ink)
                        Text("± \(r.spreadMinutes) min").font(Theme.title).foregroundStyle(Theme.inkDim)
                    }
                    .accessibilityElement(children: .combine)
                    Text(levelText(r.level)).font(Theme.body).foregroundStyle(Theme.ink)
                    if let shift = r.weekendShiftMinutes, abs(shift) >= 30 {
                        Label(shift > 0
                              ? String(localized: "Weekends you are up \(shift) minutes later than on weekdays. Under an hour makes Monday easier.")
                              : String(localized: "Weekends you are up \(-shift) minutes earlier than on weekdays."),
                              systemImage: "calendar")
                            .font(.subheadline).foregroundStyle(Theme.inkDim)
                    }
                    Text("Research links a steady wake time to better sleep, more than sleep length (Windred et al., SLEEP 2024).")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                } else {
                    Text("After \(WakeRegularity.minimumMornings) alarm mornings this shows how steady your wake-up time is.")
                        .font(Theme.body).foregroundStyle(Theme.inkDim)
                }
            }
        }
    }

    private func levelText(_ level: WakeRegularity.Level) -> String {
        switch level {
        case .steady: return String(localized: "Steady. You are up at about the same time every morning.")
        case .shifting: return String(localized: "Shifting a little. Keeping one time every day makes mornings easier.")
        case .irregular: return String(localized: "Moving a lot. One wake time every day, weekends included, is the habit research supports most.")
        }
    }

    private func stat(_ label: LocalizedStringKey, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(.headline, design: .rounded).monospacedDigit()).foregroundStyle(Theme.ink)
            Text(label).font(.footnote).foregroundStyle(Theme.inkDim)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
