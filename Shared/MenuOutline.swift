import Foundation

/// One line of the menu editor: the expanded menu, the fold that separates the
/// first level from the Dextra submenu, then the actions that are switched off.
enum OutlineRow: Equatable, Identifiable {
    case entry(MenuEntry, Action), idle(Action), fold, tray, hidden(Action)

    enum ID: Hashable { case action(Action), template(UUID), fold, tray }

    var id: ID {
        switch self {
        case .entry(let entry, let action): entry.row ?? .action(action)
        case .idle(let action), .hidden(let action): .action(action)
        case .fold: .fold
        case .tray: .tray
        }
    }

    var action: Action? {
        switch self {
        case .entry(_, let action), .idle(let action), .hidden(let action): action
        case .fold, .tray: nil
        }
    }
}

extension Context {
    /// The example selection that the editor and the preview share.
    var sample: Selection {
        let root = URL(fileURLWithPath: "/Example", isDirectory: true)
        let file = root.appendingPathComponent("README.md", isDirectory: false)
        switch self {
        case .background: return Selection(items: [], background: root)!
        case .folder: return Selection(items: [root])!
        case .file: return Selection(items: [file])!
        case .multiple: return Selection(items: [file, root.appendingPathComponent("todo.txt", isDirectory: false)])!
        }
    }
}

extension MenuEntry {
    /// The editor row that stands for this entry. The Dextra submenu is the fold.
    var row: OutlineRow.ID? {
        switch id {
        case .action(let action): .action(action)
        case .template(let id): .template(id)
        case .overflow: .fold
        default: nil
        }
    }

    /// The layout action behind a first-level entry. Pinned templates belong to "新建文件".
    var source: Action? {
        switch id {
        case .action(let action): action
        case .template: .create
        default: nil
        }
    }
}

extension MenuSettings {
    private func expanded(_ context: Context, _ installed: (String) -> Bool) -> [MenuEntry] {
        menu(for: context.sample, presentation: .expanded, installed: installed)
    }

    func outline(_ context: Context, installed: (String) -> Bool) -> [OutlineRow] {
        let layout = self[context]
        let entries = expanded(context, installed)
        var rows: [OutlineRow] = []
        var count = 0
        for action in layout.order where !layout.hidden.contains(action) {
            let own = entries.filter { $0.source == action }
            if own.isEmpty { rows.append(.idle(action)) }
            for entry in own {
                if count == layout.directCount { rows.append(.fold) }
                rows.append(.entry(entry, action))
                count += 1
            }
        }
        if !rows.contains(.fold) { rows.append(.fold) }
        let hidden = layout.order.filter(layout.hidden.contains)
        if !hidden.isEmpty { rows += [.tray] + hidden.map(OutlineRow.hidden) }
        return rows
    }

    /// `destination` counts rows before the move, like SwiftUI's `onMove`.
    mutating func moveRow(from source: Int, to destination: Int, in context: Context, installed: (String) -> Bool) {
        var rows = outline(context, installed: installed)
        guard rows.indices.contains(source), rows[source] != .tray, (0...rows.count).contains(destination) else { return }
        let row = rows[source]
        let tray = rows.firstIndex(of: .tray) ?? rows.count
        // All entries of an action travel together. The fold stays above the tray.
        let belongs: (OutlineRow) -> Bool = { row.action == nil ? $0 == row : $0.action == row.action }
        let target = row == .fold ? min(destination, tray) : destination
        let moved = rows.filter(belongs)
        let index = rows[..<target].filter { !belongs($0) }.count
        rows.removeAll(where: belongs)
        rows.insert(contentsOf: moved, at: index)

        let end = rows.firstIndex(of: .tray) ?? rows.count
        var visible: [Action] = []
        for action in rows[..<end].compactMap(\.action) where !visible.contains(action) { visible.append(action) }
        var layout = self[context]
        layout.hidden = Set(rows[end...].compactMap(\.action))
        // Hidden actions keep their slot, so switching one back on restores its place.
        var next = visible.makeIterator()
        layout.order = layout.order.map { layout.hidden.contains($0) ? $0 : next.next() ?? $0 }
        self[context] = layout

        let above = rows[..<(rows.firstIndex(of: .fold) ?? end)]
        let entries = expanded(context, installed)
        let direct = entries.filter { entry in
            above.contains {
                if case .entry(let old, _) = $0 { old.id == entry.id } else { $0.action == entry.source }
            }
        }.count
        self[context].directCount = direct == entries.count ? 99 : direct
    }

    /// Other rows keep their side of the fold when an action is switched on or off.
    mutating func setHidden(_ hidden: Bool, _ action: Action, in context: Context, installed: (String) -> Bool) {
        guard self[context].hidden.contains(action) != hidden else { return }
        if !hidden { self[context].hidden.remove(action) }
        let count = self[context].directCount
        let own = expanded(context, installed).enumerated().filter { $0.element.source == action }.map(\.offset)
        if hidden { self[context].hidden.insert(action) }
        guard count != 99 else { return }
        self[context].directCount = hidden ? count - own.filter { $0 < count }.count
                                           : count + ((own.first ?? count) < count ? own.count : 0)
    }

    mutating func setDirectCount(_ count: Int, in context: Context, installed: (String) -> Bool) {
        self[context].directCount = count >= expanded(context, installed).count ? 99 : max(0, count)
    }
}
