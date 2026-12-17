import SwiftUI

/// The walk as an escape: Yorgan's bed on the left, the door on the right, you in between.
/// Decorative: the step count above it is what VoiceOver reads.
struct EscapeTrack: View {
    var progress: Double
    var count: Int
    var target: Int
    /// Off where the screen already shows the count in large type.
    var showsCount = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: 10) {
                Image(systemName: "bed.double.fill")
                    .font(.title3).foregroundStyle(Yorgan.Palette.duvet)
                GeometryReader { geo in
                    let p = min(max(progress, 0), 1)
                    let width = geo.size.width
                    ZStack(alignment: .bottomLeading) {
                        Capsule().fill(Color.black.opacity(0.28)).frame(height: 8)
                        Capsule().fill(Theme.sun).frame(width: max(8, width * p), height: 8)
                        Image(systemName: p >= 1 ? "figure.wave" : "figure.walk")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Theme.ink)
                            .frame(width: 28)
                            .offset(x: min(max(width * p - 14, 0), width - 28), y: -12)
                    }
                    .frame(height: geo.size.height, alignment: .bottom)
                    .animation(reduceMotion ? nil : .snappy, value: p)
                }
                .frame(height: 46)
                Image(systemName: "door.left.hand.open")
                    .font(.title3).foregroundStyle(Theme.sun)
            }
            HStack {
                Text("Bed")
                Spacer()
                if showsCount {
                    Text("\(count) of \(target) steps").foregroundStyle(Theme.ink)
                    Spacer()
                }
                Text("Door")
            }
            .font(Theme.label)
            .foregroundStyle(Theme.inkDim)
        }
        .accessibilityHidden(true)
    }
}

/// Digits for the sums, in the app's own colours instead of the grey system keyboard.
struct NumberPad: View {
    let onDigit: (Int) -> Void
    let onDelete: () -> Void

    /// -1 is the delete key, nil an empty corner.
    private let rows: [[Int?]] = [[1, 2, 3], [4, 5, 6], [7, 8, 9], [nil, 0, -1]]

    var body: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(rows.indices, id: \.self) { row in
                GridRow {
                    ForEach(rows[row].indices, id: \.self) { column in
                        key(rows[row][column])
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func key(_ value: Int?) -> some View {
        if let value {
            Button {
                if value < 0 { onDelete() } else { onDigit(value) }
            } label: {
                Group {
                    if value < 0 {
                        Image(systemName: "delete.left").font(.title2.weight(.semibold))
                    } else {
                        Text(verbatim: "\(value)").font(Theme.numeral(30))
                    }
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(Theme.line))
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(KeyPress())
            .accessibilityLabel(value < 0 ? Text("Delete") : Text(verbatim: "\(value)"))
        } else {
            Color.clear.frame(height: 58).accessibilityHidden(true)
        }
    }
}

/// A key sinks a little while pressed.
private struct KeyPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A short side-to-side shake for a wrong answer. Each change of `trigger` shakes once.
struct Shake: GeometryEffect {
    var travel: CGFloat = 10
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: travel * sin(animatableData * .pi * 4), y: 0))
    }
}

/// One step of the trial timeline on the paywall: a dot, a line down to the next step, two lines of text.
struct TimelineStep: View {
    let title: String
    let detail: String
    var symbol: String
    var first = false
    var last = false

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(spacing: 0) {
                ZStack {
                    Circle().fill(first ? Theme.sun : Theme.night)
                    Circle().stroke(Theme.sun, lineWidth: 2)
                    Image(systemName: symbol)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(first ? Theme.night : Theme.sun)
                }
                .frame(width: 28, height: 28)
                if !last {
                    Rectangle().fill(Theme.sun.opacity(0.35)).frame(width: 2).frame(maxHeight: .infinity)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                Text(detail).font(.footnote).foregroundStyle(Theme.inkDim)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 4)
            .padding(.bottom, last ? 0 : 16)
            Spacer(minLength: 0)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

extension MissionKind {
    /// The round's name above the clock during a mission: "ROUND 8 · ESCAPE WALK".
    var roundName: String {
        switch self {
        case .anchor: return String(localized: "ANCHOR SCAN")
        case .steps: return String(localized: "ESCAPE WALK")
        case .light: return String(localized: "LET THE LIGHT IN")
        case .photo: return String(localized: "SPOT PHOTO")
        case .math: return String(localized: "SUMS")
        }
    }
}
