import SwiftUI
import UprightCore

/// One thing Yorgan drops when he loses a morning. Drawn from simple shapes in a 44 × 44 box;
/// the list itself is generated (LostItems.swift).
struct LostItem: Identifiable {
    enum Part {
        case fill(String, Color)
        case stroke(String, Color, CGFloat)
        case circle(CGFloat, CGFloat, CGFloat, Color)
        case ring(CGFloat, CGFloat, CGFloat, Color, CGFloat)
    }

    let name: LocalizedStringResource
    let parts: [Part]
    var id: String { name.key }

    static func at(_ index: Int) -> LostItem? {
        all.indices.contains(index) ? all[index] : nil
    }
}

extension Color {
    static func hex(_ value: UInt32) -> Color {
        Color(red: Double((value >> 16) & 0xFF) / 255,
              green: Double((value >> 8) & 0xFF) / 255,
              blue: Double(value & 0xFF) / 255)
    }
}

struct LostItemIcon: View {
    let item: LostItem
    var size: CGFloat = 44

    var body: some View {
        Canvas { context, _ in
            context.scaleBy(x: size / 44, y: size / 44)
            for part in item.parts {
                switch part {
                case let .fill(d, color):
                    context.fill(SVGPath.make(d), with: .color(color))
                case let .stroke(d, color, width):
                    context.stroke(SVGPath.make(d), with: .color(color),
                                   style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
                case let .circle(x, y, r, color):
                    context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(color))
                case let .ring(x, y, r, color, width):
                    context.stroke(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)),
                                   with: .color(color), lineWidth: width)
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The collection: what Yorgan dropped running away, one thing per won morning.
struct LostAndFoundView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)

    var body: some View {
        let found = LostAndFound.found(wins: store.wins)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.down").foregroundStyle(Theme.inkDim)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel("Close")
                    Spacer()
                    Text("\(found) of \(LostAndFound.total) found")
                        .font(.subheadline.weight(.bold)).foregroundStyle(Theme.inkDim)
                }
                Text("Lost and found")
                    .font(.system(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Everything Yorgan dropped running away. One thing per win.")
                    .font(Theme.body).foregroundStyle(Theme.inkDim)
                LazyVGrid(columns: columns, spacing: 10) {
                    ForEach(Array(LostItem.all.enumerated()), id: \.offset) { index, item in
                        cell(item, found: index < found)
                    }
                }
                .padding(.top, 6)
                HStack(alignment: .bottom, spacing: 8) {
                    Yorgan(mood: found >= LostAndFound.total ? .deflated : .sulk, width: 90)
                    SpeechBubble(text: found >= LostAndFound.total
                                 ? "The collection is complete. I have nothing left to lose."
                                 : YorganLine.collection.text(store.attitude),
                                 maxWidth: 200)
                }
                .padding(.top, 10)
            }
            .padding(20)
        }
        .nightScreen()
    }

    @ViewBuilder private func cell(_ item: LostItem, found: Bool) -> some View {
        VStack(spacing: 6) {
            if found {
                LostItemIcon(item: item)
                Text(item.name).font(.caption).foregroundStyle(Theme.inkDim)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            } else {
                Text("?").font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.line).frame(width: 44, height: 44)
                Text("Win more").font(.caption).foregroundStyle(Theme.inkDim.opacity(0.6))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 96)
        .padding(.horizontal, 4)
        .background(found ? Theme.surface : .clear, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            if !found {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(Theme.line, style: StrokeStyle(lineWidth: 1.5, dash: [5]))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(found ? Text(item.name) : Text("Not found yet"))
    }
}

/// On the dawn screen: what Yorgan dropped this morning.
struct FoundItemCard: View {
    let index: Int

    var body: some View {
        if let item = LostItem.at(index) {
            HStack(spacing: 14) {
                LostItemIcon(item: item, size: 52)
                    .padding(8)
                    .background(Theme.night, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("YORGAN DROPPED").font(Theme.label).kerning(1.5)
                        .foregroundStyle(Theme.dawnInk.opacity(0.6))
                    Text(item.name).font(.headline).foregroundStyle(Theme.dawnInk)
                    Text("\(index + 1) of \(LostAndFound.total) found")
                        .font(.footnote).foregroundStyle(Theme.dawnInk.opacity(0.6))
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .accessibilityElement(children: .combine)
        }
    }
}

/// On Home: the last thing found and how many so far. Opens the collection.
struct LostAndFoundRow: View {
    @Environment(AppStore.self) private var store

    var body: some View {
        let found = LostAndFound.found(wins: store.wins)
        HStack(spacing: 14) {
            if found > 0, let last = LostItem.at(found - 1) {
                LostItemIcon(item: last, size: 40)
            } else {
                Image(systemName: "questionmark").font(.title3.weight(.heavy))
                    .foregroundStyle(Theme.inkDim).frame(width: 40, height: 40)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Lost and found").font(.headline).foregroundStyle(Theme.ink)
                Text(found == 0 ? LocalizedStringKey("Win a morning and Yorgan drops something.")
                                : LocalizedStringKey("\(found) of \(LostAndFound.total) found"))
                    .font(.subheadline).foregroundStyle(Theme.inkDim)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").foregroundStyle(Theme.inkDim).accessibilityHidden(true)
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Lost and found.")
    }
}
