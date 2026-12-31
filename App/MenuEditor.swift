import SwiftUI

/// Left: pick where the click happens and edit that menu. Right: the result, as Finder would show it.
struct MenuEditor: View {
    @Binding var settings: MenuSettings
    @Binding var context: Context
    let open: (Page) -> Void
    @State private var focus: OutlineRow.ID?

    var body: some View {
        HStack(spacing: 0) {
            ActionList(settings: $settings, context: $context, focus: $focus, open: open)
                .frame(width: 400)
                .padding(EdgeInsets(top: 6, leading: 18, bottom: 18, trailing: 14))
            MenuStage(entries: settings.menu(for: context.sample, installed: Actions.installed),
                      context: $context, focus: focus)
                .padding(.trailing, 18).padding(.top, 6).padding(.bottom, 18)
        }
        .onChange(of: context) { focus = nil }
    }
}

private struct ActionList: View {
    @Binding var settings: MenuSettings
    @Binding var context: Context
    @Binding var focus: OutlineRow.ID?
    let open: (Page) -> Void
    @State private var confirm = false
    @State private var drag: RowDrag?
    private var motion = Motion()

    init(settings: Binding<MenuSettings>, context: Binding<Context>, focus: Binding<OutlineRow.ID?>, open: @escaping (Page) -> Void) {
        _settings = settings
        _context = context
        _focus = focus
        self.open = open
    }

    var body: some View {
        let rows = settings.outline(context, installed: Actions.installed)
        let fold = rows.firstIndex(of: .fold) ?? 0
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("右键单击时").font(.system(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { confirm = true } label: { Image(systemName: "arrow.counterclockwise").frame(width: 28, height: 28) }
                    .buttonStyle(QuietButtonStyle())
                    .disabled(settings[context] == Layout(context))
                    .help("恢复此场景的默认菜单").accessibilityLabel("恢复默认")
                    .confirmationDialog("恢复「\(context.title)」的默认菜单？", isPresented: $confirm) {
                        Button("恢复此场景", role: .destructive) {
                            withAnimation(motion.settle) { settings[context] = Layout(context) }
                        }
                    }
            }
            .padding(.leading, 14).padding(.trailing, 8).padding(.top, 8)
            Picker("右键单击的位置", selection: $context) {
                ForEach(Context.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().padding(.horizontal, 12)
            Text("拖动排序。拖到 Dextra 下面，就收进它的子菜单。")
                .font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 14).padding(.bottom, 2)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                        let lifted = drag?.id == row.id
                        content(row, index: index, fold: fold, rows: rows)
                            .frame(height: row.height)
                            .background { if lifted { RoundedRectangle(cornerRadius: 8).fill(Color.surface) } }
                            .shadow(color: .black.opacity(lifted ? 0.2 : 0), radius: 9, y: 4)
                            .scaleEffect(lifted && !motion.reduced ? 1.02 : 1)
                            .offset(y: offset(of: index, in: rows))
                            .animation(lifted ? nil : motion.settle, value: offset(of: index, in: rows))
                            .zIndex(lifted ? 1 : 0)
                            .gesture(reorder(row, in: rows), isEnabled: row != .tray)
                            .transition(motion.reveal)
                    }
                }
                .padding(.horizontal, 6).padding(.bottom, 8)
            }
            .scrollBounceBehavior(.basedOnSize)
            .id(context)
        }
        .card()
    }

    private func reorder(_ row: OutlineRow, in rows: [OutlineRow]) -> some Gesture {
        // Global coordinates: the row itself moves with the pointer.
        DragGesture(minimumDistance: 3, coordinateSpace: .global)
            .onChanged { value in
                focus = row.id
                drag = RowDrag(id: row.id, translation: value.translation.height)
            }
            .onEnded { value in
                let end = RowDrag(id: row.id, translation: value.translation.height)
                withAnimation(motion.settle) {
                    if let move = end.destination(in: rows) {
                        settings.moveRow(from: move.from, to: move.to, in: context, installed: Actions.installed)
                    }
                    drag = nil
                }
            }
    }

    /// Rows make room while the drag is live. Settings change once, on release.
    private func offset(of index: Int, in rows: [OutlineRow]) -> CGFloat {
        guard let drag, let move = drag.destination(in: rows) else { return 0 }
        if index == move.from { return drag.translation }
        if index > move.from && index < move.to { return -rows[move.from].height }
        if index < move.from && index >= move.to { return rows[move.from].height }
        return 0
    }

    @ViewBuilder private func content(_ row: OutlineRow, index: Int, fold: Int, rows: [OutlineRow]) -> some View {
        switch row {
        case .fold:
            let total = rows.filter { if case .entry = $0 { true } else { false } }.count
            let direct = min(settings[context].directCount, total)
            FoldRow(direct: direct, total: total) { count in
                withAnimation(motion.settle) {
                    settings.setDirectCount(count, in: context, installed: Actions.installed)
                }
            }
            .modifier(RowFocus(id: row.id, focus: $focus, locked: drag != nil))
        case .tray:
            Text("未显示").font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                .padding(.leading, 10).padding(.top, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
        case .entry(let entry, let action):
            actionRow(row.id, entry.title, entry.symbol, action, index: index, inside: index > fold, rows: rows)
        case .idle(let action):
            actionRow(row.id, action.title, action.symbol, action, note: idleNote(action), index: index, inside: index > fold, rows: rows)
        case .hidden(let action):
            actionRow(row.id, action.title, action.symbol, action, hidden: true, index: index, inside: false, rows: rows)
        }
    }

    private func actionRow(_ id: OutlineRow.ID, _ title: String, _ symbol: String, _ action: Action, note: String? = nil, hidden: Bool = false,
                           index: Int, inside: Bool, rows: [OutlineRow]) -> some View {
        let above = index > 0 && rows[index - 1] != .tray
        let below = index + 1 < rows.count && rows[index + 1] != .tray
        return ActionRow(title: title, symbol: symbol, note: note, hidden: hidden, inside: inside,
                         link: action.page,
                         toggle: {
                             withAnimation(motion.settle) {
                                 settings.setHidden(!hidden, action, in: context, installed: Actions.installed)
                             }
                         },
                         move: { step in
                             withAnimation(motion.settle) {
                                 settings.moveRow(from: index, to: step < 0 ? index - 1 : index + 2, in: context, installed: Actions.installed)
                             }
                         },
                         canMove: (up: above, down: below), open: open)
            .modifier(RowFocus(id: id, focus: $focus, locked: drag != nil))
    }

    private func idleNote(_ action: Action) -> String {
        switch action {
        case .create, .named: String(localized: "启用模板后出现")
        case .open: String(localized: "有匹配的应用时出现")
        case .favorites: String(localized: "收藏文件夹后出现")
        default: String(localized: "此场景暂不可用")
        }
    }
}

private struct RowDrag {
    let id: OutlineRow.ID
    let translation: CGFloat

    /// Both indices count rows before the move.
    func destination(in rows: [OutlineRow]) -> (from: Int, to: Int)? {
        guard let from = rows.firstIndex(where: { $0.id == id }) else { return nil }
        var center = rows[from].height / 2 + translation
        for row in rows[..<from] { center += row.height }
        var top: CGFloat = 0
        var above = 0
        for (index, row) in rows.enumerated() {
            if index != from, top + row.height / 2 < center { above += 1 }
            top += row.height
        }
        let to = above >= from ? above + 1 : above
        let limit = rows[from] == .fold ? rows.firstIndex(of: .tray) ?? rows.count : rows.count
        return (from, min(to, limit))
    }
}

private extension OutlineRow {
    var height: CGFloat {
        switch self {
        case .fold: 40
        default: 36
        }
    }
}

private struct ActionRow: View {
    let title: String
    let symbol: String
    let note: String?
    let hidden: Bool
    let inside: Bool
    let link: Page?
    let toggle: () -> Void
    let move: (Int) -> Void
    let canMove: (up: Bool, down: Bool)
    let open: (Page) -> Void

    init(title: String, symbol: String, note: String?, hidden: Bool, inside: Bool, link: Page?,
         toggle: @escaping () -> Void, move: @escaping (Int) -> Void, canMove: (up: Bool, down: Bool),
         open: @escaping (Page) -> Void) {
        self.title = title
        self.symbol = symbol
        self.note = note
        self.hidden = hidden
        self.inside = inside
        self.link = link
        self.toggle = toggle
        self.move = move
        self.canMove = canMove
        self.open = open
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary).accessibilityHidden(true)
            Image(systemName: symbol).font(.system(size: 14)).frame(width: 20)
            Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            if let note { Text(note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 4)
            if let link, !hidden {
                Button { open(link) } label: {
                    HStack(spacing: 2) {
                        Text(link.title)
                        Image(systemName: "chevron.right").font(.system(size: 8, weight: .bold))
                    }
                    .font(.system(size: 11)).padding(.horizontal, 7).frame(height: 22).contentShape(Rectangle())
                }
                .buttonStyle(QuietButtonStyle(radius: 6)).foregroundStyle(.secondary)
                .help("前往\(link.title)页").accessibilityLabel("设置\(title)")
            }
            Button(action: toggle) {
                Image(systemName: hidden ? "plus.circle.fill" : "minus.circle")
                    .font(.system(size: 14)).frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(QuietButtonStyle(radius: 6)).foregroundStyle(hidden ? Color.accent : .secondary)
            .help(hidden ? "显示\(title)" : "隐藏\(title)").accessibilityLabel(hidden ? "显示\(title)" : "隐藏\(title)")
        }
        .opacity(hidden || note != nil ? 0.62 : 1)
        .padding(.leading, inside ? 24 : 10).padding(.trailing, 6).frame(height: 36)
        .contentShape(Rectangle())
        .contextMenu {
            Button("上移") { move(-1) }.disabled(!canMove.up)
            Button("下移") { move(1) }.disabled(!canMove.down)
            Divider()
            Button(hidden ? "显示" : "隐藏", action: toggle)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
        .accessibilityAction(named: "上移") { if canMove.up { move(-1) } }
        .accessibilityAction(named: "下移") { if canMove.down { move(1) } }
    }
}

/// The submenu's own row: rows below it are its contents. Drag it, or use the stepper.
private struct FoldRow: View {
    let direct: Int
    let total: Int
    let change: (Int) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "line.3.horizontal").font(.system(size: 10, weight: .semibold))
                .foregroundStyle(.tertiary).accessibilityHidden(true)
            EntryIcon(command: nil, symbol: Mark.symbol).frame(width: 20)
            Text("Dextra").font(.system(size: 13, weight: .semibold))
            Text(direct == total ? "没有收起的项" : "子菜单，含 \(total - direct) 项")
                .font(.system(size: 11)).foregroundStyle(.secondary).monospacedDigit()
                .contentTransition(.numericText(value: Double(direct)))
            Spacer()
            Stepper("直接显示的项数", value: Binding(get: { direct }, set: { change($0) }), in: 0...max(total, 0))
                .labelsHidden().controlSize(.small)
        }
        .padding(.leading, 10).padding(.trailing, 10).frame(height: 36)
        .background(.primary.opacity(0.055), in: .rect(cornerRadius: 8))
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .help("上下拖动这一行，调整直接显示的项数")
    }
}

/// Pointing at a row lights it here and shows where it sits in the menu.
private struct RowFocus: ViewModifier {
    let id: OutlineRow.ID
    @Binding var focus: OutlineRow.ID?
    /// While a row is dragged, the pointer passes over others that must not take the focus.
    let locked: Bool
    private var motion = Motion()

    init(id: OutlineRow.ID, focus: Binding<OutlineRow.ID?>, locked: Bool) {
        self.id = id
        _focus = focus
        self.locked = locked
    }

    func body(content: Content) -> some View {
        content
            .background(Color.marker.opacity(focus == id ? 0.3 : 0), in: .rect(cornerRadius: 8))
            .animation(motion.fade, value: focus == id)
            .onHover { inside in
                guard !locked else { return }
                if inside { focus = id } else if focus == id { focus = nil }
            }
    }
}

private extension Action {
    var page: Page? {
        switch self {
        case .create, .named: .templates
        case .open, .terminal: .apps
        case .favorites: .favorites
        default: nil
        }
    }
}

struct Reorder<Item: Equatable>: View {
    @Binding var items: [Item]
    let item: Item
    let name: String

    var body: some View {
        VStack(spacing: 0) {
            ForEach([-1, 1], id: \.self) { step in
                let index = (items.firstIndex(of: item) ?? 0) + step
                let label = step < 0 ? String(localized: "上移\(name)") : String(localized: "下移\(name)")
                Button {
                    guard let current = items.firstIndex(of: item), items.indices.contains(current + step) else { return }
                    items.swapAt(current, current + step)
                } label: {
                    Image(systemName: step < 0 ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold)).frame(width: 22, height: 17)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain).foregroundStyle(.secondary).disabled(!items.indices.contains(index))
                .accessibilityLabel(label).help(label)
            }
        }
    }
}
