import AppKit
import SwiftUI

/// Visual language: one accent (the teal of the icon), quiet solid cards for content,
/// Liquid Glass only for floating chrome such as the search bar.
enum Theme {
    static let accent = Color(nsColor: NSColor(name: nil) { appearance in
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(srgbRed: 0.25, green: 0.76, blue: 0.72, alpha: 1)
            : NSColor(srgbRed: 0.059, green: 0.486, blue: 0.478, alpha: 1)
    })

    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .rounded) }
}

// MARK: - Surfaces

/// Content card: solid, concentric corners (radius 14 around 16 pt padding), hairline edge instead of a shadow.
struct CardSurface: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.07)))
    }
}

extension View {
    func cardSurface(padding: CGFloat = 16) -> some View { modifier(CardSurface(padding: padding)) }

    /// Floating capsule for the search field: glass on macOS 26, a quiet fill before that.
    @ViewBuilder func floatingCapsule() -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(.regular, in: Capsule())
        } else {
            self.background(.quaternary.opacity(0.7), in: Capsule())
        }
    }

    /// Soft fade under floating chrome instead of a divider line.
    @ViewBuilder func softTopEdge() -> some View {
        if #available(macOS 26.0, *) {
            self.scrollEdgeEffectStyle(.soft, for: .top)
        } else {
            self
        }
    }
}

// MARK: - Small components

struct FieldChip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .background(Theme.accent.opacity(0.12), in: Capsule())
    }
}

struct SourceBadge: View {
    let entry: Entry
    var body: some View {
        Text(entry.aiGenerated ? "AI · not verified" : entry.source.label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(entry.aiGenerated ? Color.orange : Color.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(.quaternary.opacity(0.8), in: Capsule())
            .help(entry.source.longLabel)
    }
}

/// How much of all MEDLINE definitions of this abbreviation use this meaning.
struct ShareBar: View {
    let share: Double
    let count: Int
    let abbr: String

    var body: some View {
        HStack(spacing: 10) {
            Capsule()
                .fill(.quaternary)
                .frame(width: 96, height: 6)
                .overlay(alignment: .leading) {
                    Capsule().fill(Theme.accent).frame(width: max(6, 96 * share), height: 6)
                }
            Text("\(Int((share * 100).rounded())) % of uses")
                .monospacedDigit()
            Text("· \(count.formatted())× in MEDLINE")
                .foregroundStyle(.tertiary)
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .help("How often this meaning was defined in MEDLINE abstracts, and its share of all meanings of \(abbr)")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(Int((share * 100).rounded())) percent of MEDLINE uses, \(count) times")
    }
}

/// Wraps its children onto new lines, like text.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(width: proposal.width ?? .infinity, subviews: subviews).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(width: bounds.width, subviews: subviews)
        for (i, p) in r.points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: .unspecified)
        }
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        var pts: [CGPoint] = []
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x > 0, x + sz.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            pts.append(CGPoint(x: x, y: y))
            x += sz.width + spacing
            rowH = max(rowH, sz.height)
            maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowH), pts)
    }
}

extension View {
    /// Before Liquid Glass the search bar needs a solid bar behind it; with glass it floats.
    @ViewBuilder func barBeforeGlass() -> some View {
        if #available(macOS 26.0, *) { self } else { self.background(.bar) }
    }
}
