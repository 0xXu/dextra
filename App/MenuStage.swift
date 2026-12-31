import SwiftUI

/// The result: a stand-in Finder window with the pointer where the click happened and the menu open.
struct MenuStage: View {
    let entries: [MenuEntry]
    @Binding var context: Context
    let focus: OutlineRow.ID?
    /// A real click in the preview. Used only while its own scene is showing.
    @State private var click: (scene: Context, point: CGPoint)?
    @State private var trail: [MenuEntry.ID] = []
    @State private var opened = 0
    private var motion = Motion()

    init(entries: [MenuEntry], context: Binding<Context>, focus: OutlineRow.ID?) {
        self.entries = entries
        _context = context
        self.focus = focus
    }

    private static let bar: CGFloat = 38

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { _ in Circle().fill(.primary.opacity(0.14)).frame(width: 10, height: 10) }
                Text("访达中的效果").font(.system(size: 13, weight: .semibold)).padding(.leading, 10)
                Spacer()
                Text("预览，不会改动文件").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 14).frame(height: Self.bar)
            Divider()
            GeometryReader { proxy in
                let size = proxy.size
                ZStack(alignment: .topLeading) {
                    Color.surface.opacity(0.001).contentShape(Rectangle())
                        .onTapGesture { location in show(at: location) }
                    ForEach([Context.folder, .file, .multiple]) { scene in
                        let frame = Self.frame(of: scene)
                        Button { show(scene, at: nil) } label: { StageObject(scene: scene, selected: context == scene) }
                            .buttonStyle(.plain)
                            .frame(width: frame.width, height: frame.height)
                            .offset(x: frame.minX, y: frame.minY)
                    }
                    Ripple(trigger: opened).position(anchor(in: size))
                    MenuCascade(entries: entries, origin: anchor(in: size), bounds: size, focus: focus, trail: $trail)
                        .id(opened)
                        .transition(.identity)
                    // The pointer says "clicked here" without a label.
                    Image(nsImage: NSCursor.arrow.image)
                        .offset(x: anchor(in: size).x - NSCursor.arrow.hotSpot.x, y: anchor(in: size).y - NSCursor.arrow.hotSpot.y)
                        .animation(motion.settle, value: context)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                .overlay(RightClickArea { show(at: $0) })
            }
        }
        .background(Color.surface)
        .clipShape(.rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.primary.opacity(0.1)))
        .shadow(color: .black.opacity(0.08), radius: 14, y: 6)
        .onChange(of: context) { trail = []; opened += 1 }
    }

    static func frame(of scene: Context) -> CGRect {
        switch scene {
        case .folder: CGRect(x: 26, y: 24, width: 100, height: 112)
        case .file: CGRect(x: 138, y: 24, width: 100, height: 112)
        case .multiple: CGRect(x: 250, y: 24, width: 136, height: 112)
        case .background: .zero
        }
    }

    private func anchor(in size: CGSize) -> CGPoint {
        let frame = Self.frame(of: context)
        let clicked = click?.scene == context ? click?.point : nil
        let raw = clicked ?? (context == .background ? CGPoint(x: 96, y: 176) : CGPoint(x: frame.midX + 8, y: frame.midY - 16))
        return CGPoint(x: min(raw.x, size.width), y: min(raw.y, size.height))
    }

    private func show(at location: CGPoint) {
        let scene = Context.allCases.first { Self.frame(of: $0).contains(location) } ?? .background
        show(scene, at: location)
    }

    private func show(_ scene: Context, at location: CGPoint?) {
        click = location.map { (scene, $0) }
        trail = []
        if context == scene { opened += 1 } else { context = scene }
    }
}

private struct StageObject: View {
    let scene: Context
    let selected: Bool

    var body: some View {
        VStack(spacing: 6) {
            Group {
                switch scene {
                case .folder: Image(nsImage: NSWorkspace.shared.icon(for: .folder)).resizable().scaledToFit()
                case .multiple:
                    HStack(spacing: 2) { document(["#", "–", "–"]); document(["[ ]", "[x]", "[ ]"]) }
                default: document(["#", "–", "–"])
                }
            }
            .frame(height: 60).padding(6)
            .background(.primary.opacity(selected ? 0.09 : 0), in: .rect(cornerRadius: 9))
            Text(title).font(.system(size: 12, weight: selected ? .semibold : .regular)).lineLimit(1)
                .foregroundStyle(selected ? Color.markerInk : .primary)
                .padding(.horizontal, 7).frame(height: 20)
                .background(selected ? Color.marker : .clear, in: .rect(cornerRadius: 5))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("右键\(scene.title)")
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private var title: String {
        switch scene {
        case .folder: String(localized: "文件夹")
        case .file: "README.md"
        case .multiple: String(localized: "多选 · 2 个文件")
        case .background: ""
        }
    }

    private func document(_ lines: [String]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, mark in
                HStack(spacing: 3) {
                    Text(mark).font(.system(size: 6, weight: .bold, design: .monospaced))
                    Capsule().frame(width: index == 1 ? 14 : 19, height: 2).opacity(0.45)
                }
            }
        }
        .foregroundStyle(Color.markerInk)
        .frame(width: 45, height: 57)
        .background(.white, in: .rect(cornerRadius: 4))
        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.black.opacity(0.16)))
        .shadow(color: .black.opacity(0.10), radius: 2, y: 1)
    }
}

/// The ring that marks where the click landed.
private struct Ripple: View {
    let trigger: Int
    private var motion = Motion()

    init(trigger: Int) { self.trigger = trigger }

    var body: some View {
        Circle().stroke(Color.marker, lineWidth: 3).frame(width: 44, height: 44)
            .keyframeAnimator(initialValue: 1.0, trigger: trigger) { view, progress in
                view.scaleEffect(0.2 + progress * 0.8).opacity(motion.reduced ? 0 : 1 - progress)
            } keyframes: { _ in
                MoveKeyframe(0)
                CubicKeyframe(1, duration: 0.42)
            }
            .allowsHitTesting(false).accessibilityHidden(true)
    }
}

private struct MenuCascade: View {
    let entries: [MenuEntry]
    let origin: CGPoint
    let bounds: CGSize
    let focus: OutlineRow.ID?
    @Binding var trail: [MenuEntry.ID]

    private struct Level: Identifiable {
        let id: Int
        let items: [MenuEntry]
        let frame: CGRect
        let opensLeft: Bool
    }

    private static let width: CGFloat = 204
    private var motion = Motion()

    init(entries: [MenuEntry], origin: CGPoint, bounds: CGSize, focus: OutlineRow.ID?, trail: Binding<[MenuEntry.ID]>) {
        self.entries = entries
        self.origin = origin
        self.bounds = bounds
        self.focus = focus
        _trail = trail
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(levels) { level in
                MenuPanel(items: level.items, highlighted: highlighted(level),
                          scrolls: CGFloat(level.items.count) * MenuPanel.row > level.frame.height) { item in
                    trail = Array(trail.prefix(level.id)) + (item.children.isEmpty ? [] : [item.id])
                }
                .frame(width: level.frame.width, height: level.frame.height)
                .modifier(PopIn(anchor: level.opensLeft ? .topTrailing : .topLeading))
                .offset(x: level.frame.minX, y: level.frame.minY)
                // A different submenu is a new panel, so it opens again.
                .id(level.id == 0 ? [] : Array(path.prefix(level.id)))
            }
        }
        .frame(width: bounds.width, height: bounds.height, alignment: .topLeading)
        .animation(motion.settle, value: entries)
    }

    private func highlighted(_ level: Level) -> MenuEntry.ID? {
        if path.indices.contains(level.id) { return path[level.id] }
        guard let focus else { return nil }
        return level.items.first { $0.row == focus }?.id
    }

    /// Pointing at a row in the editor opens the submenu it lives in.
    private var path: [MenuEntry.ID] {
        guard let focus else { return trail }
        let folded = entries.last { $0.id == .overflow }?.children ?? []
        return focus == .fold || folded.contains { $0.row == focus } ? [.overflow] : []
    }

    private var levels: [Level] {
        var result = [level(0, entries, at: origin, parent: nil)]
        for (depth, parent) in MenuEntry.submenus(in: entries, path: path).enumerated() {
            let previous = result[depth]
            let row = previous.items.firstIndex { $0.id == parent.id } ?? 0
            let y = previous.frame.minY + CGFloat(row) * MenuPanel.row
            result.append(level(depth + 1, parent.children, at: CGPoint(x: previous.frame.maxX - 3, y: y), parent: previous.frame))
        }
        return result
    }

    private func level(_ id: Int, _ items: [MenuEntry], at point: CGPoint, parent: CGRect?) -> Level {
        let margin: CGFloat = 8
        let height = min(CGFloat(max(items.count, 1)) * MenuPanel.row + MenuPanel.inset * 2, bounds.height - margin * 2)
        var x = point.x
        let overflows = x + Self.width > bounds.width - margin
        if overflows, let parent { x = parent.minX - Self.width + 3 }
        x = max(margin, min(x, bounds.width - Self.width - margin))
        let y = max(margin, min(point.y, bounds.height - height - margin))
        return Level(id: id, items: items, frame: CGRect(x: x, y: y, width: Self.width, height: height),
                     opensLeft: overflows && parent != nil)
    }
}

private struct MenuPanel: View {
    static let row: CGFloat = 26
    static let inset: CGFloat = 5
    let items: [MenuEntry]
    let highlighted: MenuEntry.ID?
    let scrolls: Bool
    let enter: (MenuEntry) -> Void
    @State private var hovered: MenuEntry.ID?
    private var motion = Motion()

    init(items: [MenuEntry], highlighted: MenuEntry.ID?, scrolls: Bool, enter: @escaping (MenuEntry) -> Void) {
        self.items = items
        self.highlighted = highlighted
        self.scrolls = scrolls
        self.enter = enter
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if items.isEmpty {
                    Text("没有可用操作").foregroundStyle(.secondary).frame(height: Self.row)
                }
                ForEach(items) { item in
                    let active = item.id == (hovered ?? highlighted)
                    Button { enter(item) } label: {
                        HStack(spacing: 8) {
                            EntryIcon(command: item.command, symbol: item.symbol).frame(width: 17)
                            Text(item.title).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 0)
                            if !item.children.isEmpty { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)) }
                        }
                        .font(.system(size: 13))
                        .foregroundStyle(active ? Color.markerInk : .primary)
                        .padding(.horizontal, 8).frame(height: Self.row)
                        .background(active ? Color.marker : .clear, in: .rect(cornerRadius: 6))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .onHover { inside in
                        if inside { hovered = item.id; enter(item) } else if hovered == item.id { hovered = nil }
                    }
                    .transition(motion.reveal)
                }
            }
            .padding(Self.inset)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(scrolls ? .automatic : .never)
        .background(.regularMaterial, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.primary.opacity(0.13)).allowsHitTesting(false))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 7)
        .animation(motion.settle, value: items)
    }
}

/// SwiftUI has no secondary-click gesture with a location. This view claims only those clicks.
private struct RightClickArea: NSViewRepresentable {
    let action: (CGPoint) -> Void

    func makeNSView(context: NSViewRepresentableContext<Self>) -> Catcher { Catcher() }
    func updateNSView(_ view: Catcher, context: NSViewRepresentableContext<Self>) { view.action = action }

    final class Catcher: NSView {
        var action: (CGPoint) -> Void = { _ in }
        override var isFlipped: Bool { true }

        override func hitTest(_ point: NSPoint) -> NSView? {
            guard let event = NSApp.currentEvent else { return nil }
            let secondary = event.type == .rightMouseDown || event.type == .leftMouseDown && event.modifierFlags.contains(.control)
            return secondary ? super.hitTest(point) : nil
        }
        override func rightMouseDown(with event: NSEvent) { action(convert(event.locationInWindow, from: nil)) }
        override func mouseDown(with event: NSEvent) { rightMouseDown(with: event) }
    }
}
