import SwiftUI

/// Design system. One dark surface, one accent. The only light screen in the app
/// is the "dawn" state shown after a mission is completed.
enum Theme {
    static let night = Color(red: 0.043, green: 0.043, blue: 0.059)      // #0B0B0F
    static let surface = Color(red: 0.086, green: 0.090, blue: 0.118)    // #16171E
    static let line = Color.white.opacity(0.08)
    static let ink = Color.white
    static let inkDim = Color.white.opacity(0.55)
    static let sun = Color(red: 1.0, green: 0.416, blue: 0.169)          // #FF6A2B, actions and progress
    /// Problems the person should act on (permission off, alarm not scheduled). Not used for buttons.
    static let warning = Color(red: 1.0, green: 0.78, blue: 0.29)       // #FFC74A
    static let dawn = Color(red: 1.0, green: 0.953, blue: 0.898)         // #FFF3E5
    static let dawnInk = Color(red: 0.11, green: 0.09, blue: 0.07)

    static func numeral(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy, design: .rounded).monospacedDigit()
    }
    // Text styles, so these follow the Dynamic Type size set in Settings.
    static let title = Font.system(.title, design: .rounded, weight: .bold)
    static let body = Font.system(.body, design: .rounded)
    static let label = Font.system(.footnote, design: .rounded, weight: .semibold)
}

struct Wordmark: View {
    var size: CGFloat = 22
    var color: Color = Theme.ink

    var body: some View {
        Text("footfall")
            .font(.custom("Nunito-Black", size: size))
            .tracking(size * -0.035)
            .foregroundStyle(color)
            .accessibilityLabel("Footfall")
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
