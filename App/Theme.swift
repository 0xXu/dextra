import SwiftUI

extension Color {
    /// Highlighter yellow. Always carries `markerInk` text, never white.
    static let marker = Color(red: 1, green: 0.82, blue: 0.13)
    static let markerInk = Color(red: 0.09, green: 0.09, blue: 0.10)
    /// Icons and emphasis on plain surfaces.
    static let accent = adaptive(0x17171A, 0xFFD43B)
    /// Switches keep a white knob, so the dark value stays deeper than the marker.
    static let control = adaptive(0x2A2A2E, 0xC79200)
    static let canvas = adaptive(0xF4F4F6, 0x1C1C1F)
    static let surface = adaptive(0xFFFFFF, 0x28282C)
    static let desk = adaptive(0xE6E7EB, 0x141416)

    static func adaptive(_ day: Int, _ night: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day
            return NSColor(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

/// The mark in color. The row slides out when `open`.
struct BrandMark: View {
    var size: CGFloat = 22
    var open = true
    private var motion = Motion()

    init(size: CGFloat = 22, open: Bool = true) {
        self.size = size
        self.open = open
    }

    var body: some View {
        ZStack {
            Path(Mark.letter(size)).fill(.primary)
            Path(Mark.row(size)).fill(Color.marker).offset(x: open ? 0 : size * -0.05)
        }
        .frame(width: size * Mark.aspect, height: size)
        .animation(motion.pop, value: open)
        .accessibilityHidden(true)
    }
}

struct Heading<Trailing: View>: View {
    let title: LocalizedStringKey
    let caption: LocalizedStringKey
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 20, weight: .bold)).accessibilityAddTraits(.isHeader)
                Text(caption).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            Spacer()
            trailing()
        }
    }
}

/// An app's own icon for "open with" entries, the mark for Dextra, a symbol for everything else.
struct EntryIcon: View {
    let command: Command?
    let symbol: String

    var body: some View {
        if let icon = Actions.icon(for: command, symbol: symbol) { Image(nsImage: icon) } else { Image(systemName: symbol) }
    }
}

struct SymbolTile: View {
    let symbol: String
    var color: Color = .accent

    var body: some View {
        Image(systemName: symbol).font(.system(size: 14, weight: .medium))
            .foregroundStyle(color).frame(width: 32, height: 32)
            .background(.primary.opacity(0.055), in: .rect(cornerRadius: 8))
    }
}

/// Dashed drop area used by the quick panel and the folder page.
struct DropArea: ViewModifier {
    let targeted: Bool
    private var motion = Motion()

    init(targeted: Bool) { self.targeted = targeted }

    func body(content: Content) -> some View {
        content
            .background(targeted ? Color.marker.opacity(0.22) : Color.surface.opacity(0.6), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(targeted ? Color.marker : .primary.opacity(0.2),
                                  style: StrokeStyle(lineWidth: targeted ? 2 : 1, dash: [6, 5]))
            }
            .contentShape(Rectangle())
            .animation(motion.fade, value: targeted)
    }
}

extension View {
    func card() -> some View {
        background(Color.surface, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.08)))
    }
}
