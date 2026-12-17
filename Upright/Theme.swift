import SwiftUI

/// Design system: Yorgan's night. A deep violet surface, one warm accent, and the cream
/// "dawn" screen after a won morning. Yorgan's own colours are in `Yorgan.Palette`.
enum Theme {
    static let night = Color(red: 0.090, green: 0.078, blue: 0.180)      // #17142E
    static let surface = Color(red: 0.141, green: 0.122, blue: 0.271)    // #241F45
    static let line = Color(red: 0.227, green: 0.204, blue: 0.388)       // #3A3463
    static let ink = Color(red: 0.957, green: 0.945, blue: 1.0)          // #F4F1FF
    static let inkDim = Color(red: 0.788, green: 0.769, blue: 0.949)     // #C9C4F2
    static let sun = Color(red: 1.0, green: 0.478, blue: 0.239)          // #FF7A3D, actions and progress
    /// Problems the person should act on (permission off, alarm not scheduled). Not used for buttons.
    static let warning = Color(red: 1.0, green: 0.78, blue: 0.29)       // #FFC74A
    /// Live sensor feedback: the step count or the light reading is coming in.
    static let live = Color(red: 0.557, green: 0.890, blue: 0.710)       // #8EE3B5
    static let liveSurface = Color(red: 0.118, green: 0.231, blue: 0.180) // #1E3B2E
    static let dawn = Color(red: 1.0, green: 0.957, blue: 0.886)         // #FFF4E2
    static let dawnInk = Color(red: 0.169, green: 0.129, blue: 0.094)    // #2B2118

    /// Clocks and counts. Bricolage Grotesque, the store's typeface, with tabular digits so a
    /// running clock does not jitter. Fixed size: these are already the largest thing on screen.
    static func numeral(_ size: CGFloat) -> Font {
        .custom("BricolageGrotesque-Display", fixedSize: size).monospacedDigit()
    }
    /// Hero lines ("Yorgan lost.", "Your bed wants you back."). Scales with Dynamic Type.
    static func display(_ size: CGFloat) -> Font {
        .custom("BricolageGrotesque-Display", size: size, relativeTo: .largeTitle)
    }
    // Text styles, so these follow the Dynamic Type size set in Settings. Letters Bricolage
    // lacks (Japanese) fall back to the system font.
    static let title = Font.custom("BricolageGrotesque-Title", size: 28, relativeTo: .title)
    static let subtitle = Font.custom("BricolageGrotesque-Title", size: 21, relativeTo: .title3)
    static let body = Font.system(.body, design: .rounded)
    static let label = Font.system(.footnote, design: .rounded, weight: .semibold)
}

struct Wordmark: View {
    var size: CGFloat = 22
    var color: Color = Theme.ink

    var body: some View {
        Text("yorgan")
            .font(.custom("Nunito-Black", size: size))
            .tracking(size * -0.035)
            .foregroundStyle(color)
            .accessibilityLabel("Yorgan")
    }
}

struct PrimaryButton: View {
    let title: LocalizedStringKey
    var enabled: Bool = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(enabled ? Theme.night : Theme.inkDim)
                .frame(maxWidth: .infinity)
                .frame(height: 58)
                .background(enabled ? Theme.sun : Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .disabled(!enabled)
    }
}

struct Card<Content: View>: View {
    private let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .multilineTextAlignment(.leading)
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line))
    }
}

extension View {
    func nightScreen() -> some View {
        self
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.night.ignoresSafeArea())
            .preferredColorScheme(.dark)
    }
}

/// A thick rounded progress bar, used by the missions and the try-out.
struct ProgressTrack: View {
    var progress: Double
    /// A thin mark where "enough" is, for readings that can go past it (the light meter).
    var mark: Double?
    var tint: Color = Theme.sun
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let clamped = min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.28))
                Capsule().fill(tint).frame(width: max(14, geo.size.width * clamped))
                if let mark {
                    RoundedRectangle(cornerRadius: 2).fill(Theme.ink)
                        .frame(width: 3, height: geo.size.height + 12)
                        .offset(x: geo.size.width * min(max(mark, 0), 1) - 1.5)
                }
            }
            .animation(reduceMotion ? nil : .snappy, value: clamped)
        }
        .frame(height: 14)
        .accessibilityHidden(true)
    }
}

/// A small pill that says the sensor is working, or that it is waiting.
struct LiveChip: View {
    var live: Bool
    let liveText: LocalizedStringKey
    let waitingText: LocalizedStringKey

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(live ? Theme.live : Theme.inkDim).frame(width: 8, height: 8)
            Text(live ? liveText : waitingText)
        }
        .font(.system(.footnote, design: .rounded, weight: .bold))
        .foregroundStyle(live ? Theme.live : Theme.inkDim)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(live ? Theme.liveSurface : Theme.surface, in: Capsule())
        .accessibilityElement(children: .combine)
    }
}
