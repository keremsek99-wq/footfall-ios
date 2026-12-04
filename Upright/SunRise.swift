import SwiftUI

/// The Footfall mark in motion: the sun comes up from behind the floor line.
/// At progress 0 it is hidden under the line; at 1 it rests on it, as in the app icon.
/// Proportions follow Brand/app-icon.svg: a 194 radius sun on a 580 × 76 bar.
struct SunRise: View {
    var progress: Double
    var width: CGFloat = 240
    var sun: Color = Theme.sun
    var floor: Color = Theme.dawn
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var scale: CGFloat { width / 580 }
    private var radius: CGFloat { 194 * scale }
    private var barHeight: CGFloat { 76 * scale }
    /// Room above the line for the sun and its glow.
    private var height: CGFloat { radius * 2.6 + barHeight }
    private var clamped: Double { min(max(progress, 0), 1) }

    var body: some View {
        let barTop = height - barHeight
        // Hidden: the sun's top just under the line. Risen: its bottom on the line.
        let hiddenY = barTop + radius + 2
        let risenY = barTop - radius
        let y = hiddenY + (risenY - hiddenY) * clamped
        ZStack(alignment: .topLeading) {
            RadialGradient(
                colors: [sun.opacity(0.35 * clamped), sun.opacity(0)],
                center: UnitPoint(x: 0.5, y: risenY / height),
                startRadius: 0,
                // Inside the frame on every side, so the glow fades out instead of ending in a box.
                endRadius: min(width / 2, risenY) * 0.95
            )
            Circle()
                .fill(sun)
                .frame(width: radius * 2, height: radius * 2)
                .position(x: width / 2, y: y)
                .mask(alignment: .top) {
                    // Only the part above the floor line shows.
                    Rectangle().frame(height: barTop)
                }
            Capsule()
                .fill(floor)
                .frame(width: width, height: barHeight)
                .offset(y: barTop)
        }
        .frame(width: width, height: height)
        .animation(reduceMotion ? nil : .spring(duration: 0.45, bounce: 0.15), value: clamped)
        .accessibilityHidden(true)
    }
}
