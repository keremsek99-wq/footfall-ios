import SwiftUI
import UprightCore

/// The short routine after the mission. Used on the dawn screen (light) and on Home (dark).
struct RoutineList: View {
    @Environment(AppStore.self) private var store
    var ink: Color
    var dim: Color
    var surface: Color
    var line: Color

    var body: some View {
        let steps = store.routine
        let done = store.routineDone()
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FIRST MINUTES").font(Theme.label).kerning(2).foregroundStyle(dim)
                Spacer()
                Text("\(done.count) of \(steps.count)").font(Theme.label).foregroundStyle(dim)
            }
            .accessibilityElement(children: .combine)
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                let ticked = done.contains(index)
                Button { store.toggleRoutine(index) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: ticked ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(ticked ? Theme.sun : dim)
                            .accessibilityHidden(true)
                        Text(step).font(Theme.body).foregroundStyle(ink)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(14)
                    .background(surface)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(line))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(ticked ? .isSelected : [])
                .sensoryFeedback(.selection, trigger: ticked)
            }
        }
    }
}

/// The image shared from the dawn screen. Fixed sizes: it is rendered, not laid out on screen.
struct ShareCard: View {
    let seconds: Int
    let day: Int
    let target: Int?

    var body: some View {
        VStack(spacing: 16) {
            Wordmark(size: 28, color: Theme.dawnInk)
            Spacer()
            Image("DawnMark").resizable().scaledToFit().frame(width: 84)
            Text("FEET ON THE FLOOR IN")
                .font(.system(size: 15, weight: .semibold, design: .rounded)).kerning(2.5)
                .foregroundStyle(Theme.dawnInk.opacity(0.6))
            Text(FloorTimes.clock(seconds))
                .font(.system(size: 120, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(Theme.dawnInk)
                .minimumScaleFactor(0.5).lineLimit(1)
            if let target, seconds <= target {
                Text("Under my \(FloorTimes.clock(target)) target")
                    .font(.system(size: 20, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.dawnInk)
            }
            Spacer()
            Text(day == 1 ? "Day 1" : "Day \(day)")
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.dawnInk.opacity(0.7))
        }
        .padding(36)
        .frame(width: 390, height: 520)
        .background(Theme.dawn)
    }

    @MainActor
    static func render(seconds: Int, day: Int, target: Int?) -> Image? {
        let renderer = ImageRenderer(content: ShareCard(seconds: seconds, day: day, target: target))
        renderer.scale = 3
        guard let image = renderer.uiImage else { return nil }
        return Image(uiImage: image)
    }
}
