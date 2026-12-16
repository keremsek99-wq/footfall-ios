import SwiftUI

/// Yorgan: the duvet who wants you back in bed. The app's mascot and the morning's opponent.
/// One body, ten faces. Drawn from the same paths as the design canvas, in a 200 × 160 box
/// (300 wide when an arm reaches out). He breathes on a 4-second loop and blinks; both stop
/// with Reduce Motion. Decorative for VoiceOver: what he says is in the text next to him.
struct Yorgan: View {
    enum Mood: String, CaseIterable, Sendable {
        case sweet, plotting, pleading, panic, deflated, smug, sulk, hiss, nervous, asleep
    }

    var mood: Mood
    var width: CGFloat = 200
    /// An arm stretched to the right, reaching for the person who is leaving.
    var reaching = false
    /// One still frame, eyes open: widgets, where nothing animates.
    var still = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var squash = false

    private var boxWidth: CGFloat { reaching ? 300 : 200 }
    private var scale: CGFloat { width / boxWidth }

    var body: some View {
        if still {
            frame(at: Self.restTime)
                .frame(width: width, height: 160 * scale)
                .accessibilityHidden(true)
        } else {
            animated
        }
    }

    /// A moment with the eyes open and the breath at its fullest. Time 0 falls inside a blink.
    private static let restTime: TimeInterval = 1

    private func frame(at time: TimeInterval) -> some View {
        Canvas { canvas, _ in
            canvas.scaleBy(x: scale, y: scale)
            draw(in: &canvas, time: time)
        }
    }

    private var animated: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { context in
            frame(at: reduceMotion ? Self.restTime : context.date.timeIntervalSinceReferenceDate)
        }
        .frame(width: width, height: 160 * scale)
        .scaleEffect(x: squash ? 1.08 : 1, y: squash ? 0.9 : 1, anchor: .bottom)
        .animation(.spring(duration: 0.35, bounce: 0.5), value: squash)
        .onTapGesture {
            squash = true
            Task {
                try? await Task.sleep(for: .milliseconds(160))
                squash = false
            }
        }
        .accessibilityHidden(true)
    }

    // MARK: Drawing

    private func draw(in canvas: inout GraphicsContext, time: TimeInterval) {
        let ink = Palette.night
        if mood == .deflated {
            canvas.fill(SVGPath.make(Shapes.puddle), with: .color(Palette.duvet))
            stroke(&canvas, "M30 140 C70 132 120 136 176 138", Palette.duvetDeep, 4)
            stroke(&canvas, "M78 128 l10 10 m0 -10 l-10 10 M112 128 l10 10 m0 -10 l-10 10", ink, 4)
            stroke(&canvas, "M94 144 q6 -4 12 0", ink, 3.5)
            canvas.fill(SVGPath.make("M150 104 c12 -6 24 0 26 12 c-8 -3 -16 -3 -20 2 z"), with: .color(Palette.pillow))
            return
        }

        // Breathing: the body rises and settles from its base.
        let breath = (sin(time * .pi / 2) + 1) / 2
        var figure = canvas
        figure.translateBy(x: 100, y: 150)
        figure.scaleBy(x: 1 + 0.012 * breath, y: 1 - 0.025 * breath)
        figure.translateBy(x: -100, y: -150)

        figure.fill(Path(ellipseIn: CGRect(x: 17, y: 143, width: 168, height: 14)), with: .color(.black.opacity(0.18)))
        if mood == .hiss {
            stroke(&figure, "M24 112 C10 96 16 74 36 68", Palette.duvet, 16)
        }
        figure.fill(SVGPath.make(Shapes.body), with: .color(Palette.duvet))
        stroke(&figure, "M38 96 C62 88 82 98 104 90 C128 84 148 94 170 88", Palette.duvetDeep, 4)
        stroke(&figure, "M32 122 C58 114 84 124 110 116 C136 110 158 120 176 114", Palette.duvetDeep, 4)
        figure.fill(SVGPath.make(Shapes.pillow), with: .color(Palette.pillow))
        stroke(&figure, "M74 54 C92 48 118 48 136 56", Palette.pillowShade, 3)

        // A blink every 4.3 seconds, 130 ms long, on the moods whose eyes are open.
        let blinking = time > 0 && time.truncatingRemainder(dividingBy: 4.3) < 0.13
        face(&figure, ink: ink, blinking: blinking)

        if reaching {
            stroke(&figure, "M176 112 C210 108 240 112 270 104", Palette.duvet, 15)
            figure.fill(Path(ellipseIn: CGRect(x: 265, y: 91, width: 22, height: 22)), with: .color(Palette.duvet))
            stroke(&figure, "M282 93 l9 -7 M286 101 l11 -3 M284 110 l11 2", Palette.duvet, 5)
        }
    }

    private func face(_ c: inout GraphicsContext, ink: Color, blinking: Bool) {
        switch mood {
        case .sweet:
            stroke(&c, "M74 104 Q82 96 90 104 M112 104 Q120 96 128 104", ink, 4.5)
            stroke(&c, "M88 116 Q101 126 114 116", ink, 4)
            cheeks(&c)
        case .plotting:
            stroke(&c, "M72 96 L90 101 M130 96 L112 101", ink, 4)
            if blinking { stroke(&c, "M77 106 h10 M115 106 h10", ink, 3.5) } else {
                dot(&c, 82, 106, 4.5, ink); dot(&c, 120, 106, 4.5, ink)
            }
            stroke(&c, "M90 120 Q104 126 116 116", ink, 4)
        case .pleading:
            if blinking { closedEyes(&c, ink) } else {
                c.fill(Path(ellipseIn: CGRect(x: 73, y: 94, width: 18, height: 20)), with: .color(Palette.pillow))
                c.fill(Path(ellipseIn: CGRect(x: 111, y: 94, width: 18, height: 20)), with: .color(Palette.pillow))
                dot(&c, 83, 106, 6, ink); dot(&c, 121, 106, 6, ink)
                dot(&c, 85, 103, 2, Palette.pillow); dot(&c, 123, 103, 2, Palette.pillow)
            }
            stroke(&c, "M90 124 Q95 118 101 124 Q107 130 112 124", ink, 3.5)
            cheeks(&c)
        case .panic:
            dot(&c, 82, 104, 10, Palette.pillow); dot(&c, 120, 104, 10, Palette.pillow)
            dot(&c, 82, 104, 3.5, ink); dot(&c, 120, 104, 3.5, ink)
            c.fill(Path(ellipseIn: CGRect(x: 95, y: 116, width: 12, height: 16)), with: .color(ink))
            c.fill(SVGPath.make("M156 70 c-6 10 -6 16 0 18 c6 -2 6 -8 0 -18 z"), with: .color(Palette.sweat))
        case .smug:
            stroke(&c, "M74 102 Q82 108 90 102 M112 102 Q120 108 128 102", ink, 4.5)
            c.fill(SVGPath.make("M84 114 Q101 134 118 114 Z"), with: .color(ink))
            stroke(&c, "M94 124 Q101 128 108 124", Palette.blush, 4)
            cheeks(&c)
            c.fill(SVGPath.make("M86 42 l6 -14 l9 10 l9 -10 l6 14 z"), with: .color(Palette.sun))
        case .sulk:
            stroke(&c, "M72 98 L90 94 M112 94 L130 98", ink, 4)
            var lids = Path()
            lids.addArc(center: CGPoint(x: 82, y: 104), radius: 8, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            lids.addArc(center: CGPoint(x: 120, y: 104), radius: 8, startAngle: .zero, endAngle: .degrees(180), clockwise: false)
            c.fill(lids, with: .color(Palette.pillow))
            dot(&c, 78, 107, 3.5, ink); dot(&c, 116, 107, 3.5, ink)
            stroke(&c, "M94 122 Q101 116 108 122", ink, 4)
        case .hiss:
            stroke(&c, "M72 98 L88 104 L72 110 M130 98 L114 104 L130 110", ink, 4)
            stroke(&c, "M86 120 l5 -5 l5 5 l5 -5 l5 5 l5 -5 l5 5", ink, 3.5)
        case .nervous:
            if blinking { closedEyes(&c, ink) } else {
                dot(&c, 82, 104, 8, Palette.pillow); dot(&c, 120, 104, 8, Palette.pillow)
                dot(&c, 80, 105, 3.5, ink); dot(&c, 118, 105, 3.5, ink)
            }
            stroke(&c, "M88 122 h26", ink, 4)
            stroke(&c, "M92 118 v8 M101 118 v8 M110 118 v8", ink, 2)
            c.fill(SVGPath.make("M154 74 c-5 8 -5 13 0 15 c5 -2 5 -7 0 -15 z"), with: .color(Palette.sweat))
            c.fill(SVGPath.make("M42 80 c-4 7 -4 11 0 13 c4 -2 4 -6 0 -13 z"), with: .color(Palette.sweat))
        case .asleep:
            closedEyes(&c, ink)
            c.fill(Path(ellipseIn: CGRect(x: 97, y: 117, width: 8, height: 6)), with: .color(ink))
            cheeks(&c)
        case .deflated:
            break
        }
    }

    private func cheeks(_ c: inout GraphicsContext) {
        c.fill(Path(ellipseIn: CGRect(x: 60, y: 109.5, width: 16, height: 9)), with: .color(Palette.blush))
        c.fill(Path(ellipseIn: CGRect(x: 126, y: 109.5, width: 16, height: 9)), with: .color(Palette.blush))
    }

    private func closedEyes(_ c: inout GraphicsContext, _ ink: Color) {
        stroke(&c, "M74 104 Q82 108 90 104 M112 104 Q120 108 128 104", ink, 4)
    }

    private func stroke(_ c: inout GraphicsContext, _ d: String, _ color: Color, _ width: CGFloat) {
        c.stroke(SVGPath.make(d), with: .color(color),
                 style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }

    private func dot(_ c: inout GraphicsContext, _ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        c.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
    }

    enum Shapes {
        static let body = "M20 120 C18 80 44 56 100 54 C156 52 184 78 182 120 C184 134 170 142 156 138 C146 150 126 150 116 142 C106 150 86 150 76 142 C66 150 46 150 38 138 C24 142 18 132 20 120 Z"
        static let pillow = "M60 66 C60 44 88 38 108 40 C134 42 148 50 146 62 C144 72 124 76 102 76 C78 76 60 76 60 66 Z"
        static let puddle = "M8 146 C20 124 60 118 100 120 C146 122 186 126 194 146 C186 152 16 152 8 146 Z"
    }

    /// Yorgan's own colours. They stay the same in light and dark surroundings.
    enum Palette {
        static let night = Color(red: 0.090, green: 0.078, blue: 0.180)      // #17142E
        static let duvet = Color(red: 0.557, green: 0.525, blue: 0.878)      // #8E86E0
        static let duvetDeep = Color(red: 0.439, green: 0.404, blue: 0.800)  // #7067CC
        static let pillow = Color(red: 0.957, green: 0.945, blue: 1.0)       // #F4F1FF
        static let pillowShade = Color(red: 0.863, green: 0.839, blue: 0.980) // #DCD6FA
        static let blush = Color(red: 0.957, green: 0.561, blue: 0.694)      // #F48FB1
        static let sweat = Color(red: 0.620, green: 0.847, blue: 1.0)        // #9ED8FF
        static let sun = Color(red: 1.0, green: 0.478, blue: 0.239)          // #FF7A3D
    }
}

/// What Yorgan says, in a bubble pointing at him.
struct SpeechBubble: View {
    let text: LocalizedStringKey
    /// The side Yorgan stands on.
    var tail: HorizontalEdge = .leading
    var maxWidth: CGFloat = 230

    var body: some View {
        Text(text)
            .font(.system(.subheadline, design: .rounded, weight: .medium))
            .foregroundStyle(Yorgan.Palette.night)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Yorgan.Palette.pillow,
                        in: UnevenRoundedRectangle(
                            topLeadingRadius: 20,
                            bottomLeadingRadius: tail == .leading ? 4 : 20,
                            bottomTrailingRadius: tail == .trailing ? 4 : 20,
                            topTrailingRadius: 20,
                            style: .continuous))
            .frame(maxWidth: maxWidth, alignment: tail == .leading ? .leading : .trailing)
    }
}

/// A small subset of SVG path data: M L H V C Q Z, absolute and relative. Enough for Yorgan.
enum SVGPath {
    nonisolated(unsafe) private static var cache: [String: Path] = [:]
    private static let lock = NSLock()

    static func make(_ d: String) -> Path {
        lock.lock(); defer { lock.unlock() }
        if let cached = cache[d] { return cached }
        let path = parse(d)
        cache[d] = path
        return path
    }

    private static func parse(_ d: String) -> Path {
        var path = Path()
        var tokens = tokenize(d)[...]
        var current = CGPoint.zero
        var start = CGPoint.zero
        var command: Character = "M"

        func number() -> CGFloat? {
            guard case .number(let value)? = tokens.first else { return nil }
            tokens.removeFirst()
            return value
        }

        while let token = tokens.first {
            if case .command(let c) = token {
                command = c
                tokens.removeFirst()
                if c == "Z" || c == "z" {
                    path.closeSubpath()
                    current = start
                    continue
                }
            }
            let relative = command.isLowercase
            let base = relative ? current : .zero
            switch command.uppercased() {
            case "M":
                guard let x = number(), let y = number() else { return path }
                current = CGPoint(x: base.x + x, y: base.y + y)
                start = current
                path.move(to: current)
                // Pairs after a moveto are linetos.
                command = relative ? "l" : "L"
            case "L":
                guard let x = number(), let y = number() else { return path }
                current = CGPoint(x: base.x + x, y: base.y + y)
                path.addLine(to: current)
            case "H":
                guard let x = number() else { return path }
                current = CGPoint(x: (relative ? current.x : 0) + x, y: current.y)
                path.addLine(to: current)
            case "V":
                guard let y = number() else { return path }
                current = CGPoint(x: current.x, y: (relative ? current.y : 0) + y)
                path.addLine(to: current)
            case "C":
                guard let x1 = number(), let y1 = number(), let x2 = number(), let y2 = number(),
                      let x = number(), let y = number() else { return path }
                let end = CGPoint(x: base.x + x, y: base.y + y)
                path.addCurve(to: end,
                              control1: CGPoint(x: base.x + x1, y: base.y + y1),
                              control2: CGPoint(x: base.x + x2, y: base.y + y2))
                current = end
            case "Q":
                guard let x1 = number(), let y1 = number(), let x = number(), let y = number() else { return path }
                let end = CGPoint(x: base.x + x, y: base.y + y)
                path.addQuadCurve(to: end, control: CGPoint(x: base.x + x1, y: base.y + y1))
                current = end
            default:
                return path
            }
        }
        return path
    }

    private enum Token { case command(Character), number(CGFloat) }

    private static func tokenize(_ d: String) -> [Token] {
        var tokens: [Token] = []
        var numberText = ""
        func flush() {
            if let value = Double(numberText) { tokens.append(.number(CGFloat(value))) }
            numberText = ""
        }
        for ch in d {
            if "MmLlHhVvCcQqZz".contains(ch) {
                flush()
                tokens.append(.command(ch))
            } else if ch == "-" {
                flush()
                numberText = "-"
            } else if ch.isNumber || ch == "." {
                if ch == ".", numberText.contains(".") { flush() }
                numberText.append(ch)
            } else {
                flush()
            }
        }
        flush()
        return tokens
    }
}
