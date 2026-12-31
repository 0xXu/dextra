import Foundation

enum Context: String, CaseIterable, Identifiable, Codable {
    case background, folder, file, multiple
    var id: Self { self }

    var title: String {
        switch self {
        case .background: String(localized: "空白处")
        case .folder: String(localized: "文件夹")
        case .file: String(localized: "单个文件")
        case .multiple: String(localized: "多选")
        }
    }

    var symbol: String {
        switch self {
        case .background: "cursorarrow"
        case .folder: "folder"
        case .file: "doc"
        case .multiple: "square.stack"
        }
    }

    var actions: [Action] {
        switch self {
        case .background: [.create, .terminal, .path, .open, .formats, .name, .favorites, .clipboard, .named]
        case .folder: [.create, .terminal, .path, .delete, .open, .formats, .name, .airdrop, .visibility, .favorites, .clipboard, .named]
        case .file: [.path, .open, .note, .delete, .formats, .terminal, .name, .airdrop, .visibility, .favorites]
        case .multiple: [.checklist, .path, .open, .delete, .formats, .note, .name, .terminal, .airdrop, .visibility, .favorites]
        }
    }
}

enum Action: String, Codable, Identifiable, CaseIterable {
    case create, terminal, path, open, formats, name, note, checklist, favorites, clipboard, named, airdrop, visibility, delete
    var id: Self { self }

    var title: String {
        switch self {
        case .create: String(localized: "新建文件")
        case .clipboard: String(localized: "从剪贴板新建…")
        case .named: String(localized: "新建并命名…")
        case .terminal: String(localized: "在终端打开")
        case .path: String(localized: "复制路径")
        case .open: String(localized: "常用应用")
        case .formats: String(localized: "复制为")
        case .name: String(localized: "复制名称")
        case .note: String(localized: "生成配套笔记")
        case .checklist: String(localized: "复制 Markdown 清单")
        case .favorites: String(localized: "常用目录")
        case .airdrop: String(localized: "隔空投送")
        case .visibility: String(localized: "隐藏或取消隐藏")
        case .delete: String(localized: "直接删除…")
        }
    }

    var symbol: String {
        switch self {
        case .create: "doc.badge.plus"
        case .clipboard: "doc.on.clipboard"
        case .named: "square.and.pencil"
        case .terminal: "terminal"
        case .path: "link"
        case .open: "square.grid.2x2"
        case .formats: "doc.on.doc"
        case .name: "tag"
        case .note: "note.text"
        case .checklist: "checklist"
        case .favorites: "star"
        case .airdrop: "dot.radiowaves.left.and.right"
        case .visibility: "eye.slash"
        case .delete: "trash.slash"
        }
    }
}

struct Layout: Codable, Equatable {
    var order: [Action]
    var hidden: Set<Action>
    var directCount = 3
    /// Hiding by accident looks like losing a file, so that action starts switched off. Deleting always asks first.
    fileprivate static let offByDefault: Set<Action> = [.name, .visibility]

    init(_ context: Context) {
        order = context.actions
        hidden = Self.offByDefault.intersection(order)
        if order.contains(.delete) { directCount += 1 }
    }

    /// Adds the delete action as the last item above the Dextra submenu. Nothing else changes level.
    fileprivate mutating func addDelete(pinned: Int) {
        var room = directCount
        let index = order.firstIndex { action in
            if !hidden.contains(action) { room -= action == .create ? 1 + pinned : 1 }
            return room < 0
        }
        order.insert(.delete, at: index ?? order.endIndex)
        directCount += 1
    }
}

enum MenuPresentation {
    case context, expanded, toolbar, search
}

struct LaunchApp: Identifiable, Equatable, Codable {
    enum Visibility: String, Codable {
        case contextOnly, toolbarOnly, hidden
    }

    var id: String
    var name: String
    var folders = true
    var files = true
    var extensions = ""
    // Missing values in existing preferences keep both menus and the normal file target.
    var visibility: Visibility?
    var openParent: Bool?

    var isTerminal: Bool { Self.terminals.contains { $0.id == id } }
    var opensFolders: Bool { isTerminal || openParent == true }

    var fileTypes: [String] {
        extensions.lowercased().split { ",，. ".contains($0) || $0.isWhitespace }.map(String.init)
    }

    // A rejected app can stop early. The next rule checks the known kinds,
    // then resumes at the first unexamined URL in this same menu.
    struct Targets {
        let selection: Selection
        private var inspected = 0
        private var hasFolders = false
        private var suffixes = Set<String>()
        var hasFiles: Bool { !suffixes.isEmpty }

        init(_ selection: Selection) { self.selection = selection }

        mutating func matches(_ app: LaunchApp) -> Bool {
            if hasFolders && !app.folders { return false }
            let allowed = app.fileTypes
            func supports(_ suffix: String) -> Bool {
                app.files && (allowed.isEmpty || allowed.contains(suffix))
            }
            guard suffixes.allSatisfy(supports) else { return false }
            for url in selection.urls.dropFirst(inspected) {
                inspected += 1
                if selection.isFolder(url) {
                    hasFolders = true
                    if !app.folders { return false }
                } else {
                    let suffix = url.pathExtension.lowercased()
                    if suffixes.insert(suffix).inserted && !supports(suffix) { return false }
                }
            }
            return true
        }
    }

    func accepts(_ selection: Selection, in presentation: MenuPresentation = .context) -> Bool {
        var targets = Targets(selection)
        return accepts(&targets, in: presentation)
    }

    func accepts(_ targets: inout Targets, in presentation: MenuPresentation) -> Bool {
        switch visibility {
        case .hidden: return false
        case .toolbarOnly where presentation != .toolbar: return false
        case .contextOnly where presentation == .toolbar: return false
        default: break
        }
        return targets.matches(self)
    }

    static let terminals = [
        LaunchApp(id: "com.apple.Terminal", name: String(localized: "终端")),
        LaunchApp(id: "com.googlecode.iterm2", name: "iTerm2"),
        LaunchApp(id: "dev.warp.Warp-Stable", name: "Warp"),
        LaunchApp(id: "com.mitchellh.ghostty", name: "Ghostty"),
        LaunchApp(id: "net.kovidgoyal.kitty", name: "kitty"),
        LaunchApp(id: "org.alacritty", name: "Alacritty"),
        LaunchApp(id: "com.github.wez.wezterm", name: "WezTerm"),
        LaunchApp(id: "org.tabby", name: "Tabby"),
        LaunchApp(id: "co.zeit.hyper", name: "Hyper")
    ]
}

struct FavoriteFolder: Identifiable, Codable, Equatable {
    let url: URL
    var name: String
    var id: String { url.standardizedFileURL.path }

    static func validName(_ name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            name.rangeOfCharacter(from: .controlCharacters) == nil
    }
}

struct MenuSettings: Codable, Equatable {
    var layouts: [String: Layout] = [:]
    var templates = FileTemplate.presets
    var applications = [
        LaunchApp(id: "com.microsoft.VSCode", name: "Visual Studio Code"),
        LaunchApp(id: "com.apple.dt.Xcode", name: "Xcode", extensions: "swift, m, h, c, cpp, plist"),
        LaunchApp(id: "abnerworks.Typora", name: "Typora", folders: false, extensions: "md, markdown"),
        LaunchApp(id: "com.apple.TextEdit", name: String(localized: "文本编辑"), folders: false, extensions: "txt, md, log, json, csv, html, rtf")
    ]
    var terminalID = LaunchApp.terminals[0].id
    var directories: [URL]?
    var includeExternalVolumes = false
    var favorites: [FavoriteFolder] = []
    /// Missing in settings saved before the Office templates existed. Once set, deleting them sticks.
    private var hasOffice = true

    init() {}

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        layouts = try values.decode([String: Layout].self, forKey: .layouts)
        templates = try values.decode([FileTemplate].self, forKey: .templates)
        if !values.contains(.hasOffice) {
            let existing = templates.compactMap { OfficeFile(filename: $0.filename) }
            templates.insert(contentsOf: FileTemplate.office.filter { !existing.contains(OfficeFile(filename: $0.filename)!) }, at: 0)
        }
        applications = try values.decode([LaunchApp].self, forKey: .applications)
        terminalID = try values.decode(String.self, forKey: .terminalID)
        directories = try values.decodeIfPresent([URL].self, forKey: .directories)
        includeExternalVolumes = try values.decodeIfPresent(Bool.self, forKey: .includeExternalVolumes) ?? false
        favorites = try values.decodeIfPresent([FavoriteFolder].self, forKey: .favorites) ?? []
        completeLayouts()
    }

    /// Adds the actions a newer version introduced to saved layouts, after the user's own order.
    /// Deleting is the exception. It goes to the first level.
    mutating func completeLayouts() {
        let pinned = templates.filter { $0.enabled && $0.pinned == true }.count
        for context in Context.allCases {
            guard var layout = layouts[context.rawValue] else { continue }
            let missing = context.actions.filter { !layout.order.contains($0) && $0 != .delete }
            let lacksDelete = context.actions.contains(.delete) && !layout.order.contains(.delete)
            layout.order += missing
            layout.hidden.formUnion(Layout.offByDefault.intersection(missing))
            if lacksDelete { layout.addDelete(pinned: pinned) }
            self[context] = layout
        }
    }

    /// Version 1 had one switch for every way to create a file.
    mutating func upgradeV1Layouts() {
        for context in [Context.background, .folder] where self[context].hidden.contains(.create) {
            self[context].hidden.formUnion([.clipboard, .named])
        }
    }

    mutating func addFavorites(_ urls: [URL]) {
        var paths = Set(favorites.map(\.id))
        var names = Set(favorites.map(\.name))
        for url in urls where url.isFileURL && url.hasDirectoryPath {
            let folder = url.standardizedFileURL
            guard paths.insert(folder.path).inserted else { continue }
            let base = FavoriteFolder.validName(folder.lastPathComponent) ? folder.lastPathComponent : String(localized: "文件夹")
            var name = base
            var number = 2
            while !names.insert(name).inserted {
                name = "\(base) \(number)"
                number += 1
            }
            favorites.append(FavoriteFolder(url: folder, name: name))
        }
    }

    var observedDirectories: Set<URL> {
        Set(directories ?? [URL(fileURLWithPath: "/", isDirectory: true)])
    }

    func includes(_ selection: Selection) -> Bool {
        guard let directories else { return true }
        let roots = directories.map { $0.standardizedFileURL.pathComponents }
        return selection.urls.allSatisfy { url in
            let components = url.standardizedFileURL.pathComponents
            return roots.contains { components.starts(with: $0) }
        }
    }

    subscript(context: Context) -> Layout {
        get { layouts[context.rawValue] ?? Layout(context) }
        set { layouts[context.rawValue] = newValue }
    }

    func menu(for selection: Selection?, presentation: MenuPresentation = .context,
              installed: (String) -> Bool) -> [MenuEntry] {
        guard selection != nil || presentation == .search else { return [] }
        var layout = self[selection?.context ?? .background]
        if presentation == .search, !layout.order.contains(.create) {
            let background = self[.background]
            layout.order += background.order.filter {
                [.create, .clipboard, .named].contains($0) && !background.hidden.contains($0)
            }
        }
        let active = layout.order.contains(.create) || layout.order.contains(.named) ? templates.filter(\.enabled) : []
        var all = [MenuEntry]()
        for action in layout.order where !layout.hidden.contains(action) {
            switch action {
            case .create:
                for template in active where template.pinned == true {
                    all.append(MenuEntry(.template(template.id), template.creationTitle, "pin", .create(template)))
                }
                let regular = active.filter { $0.pinned != true }
                if regular.count == 1, let template = regular.first {
                    all.append(MenuEntry(.action(action), template.creationTitle, action.symbol, .create(template)))
                } else if !regular.isEmpty {
                    all.append(MenuEntry(action, regular.map {
                        MenuEntry(.template($0.id), $0.title, action.symbol, .create($0))
                    }))
                }
            case .named:
                if !active.isEmpty {
                    all.append(MenuEntry(action, .named(active)))
                }
            case .clipboard:
                all.append(MenuEntry(action, .clipboard))
            case .open:
                guard let selection else { continue }
                var targets = LaunchApp.Targets(selection)
                let matching = applications.filter { $0.accepts(&targets, in: presentation) && installed($0.id) }
                guard !matching.isEmpty else { continue }
                let single = matching.count == 1
                let children = matching.map { app in
                    let parent = app.opensFolders && targets.hasFiles
                    let title = single ? (parent ? String(localized: "用 \(app.name) 打开所在文件夹") : String(localized: "用 \(app.name) 打开"))
                                       : (parent ? String(localized: "\(app.name) · 所在文件夹") : app.name)
                    return MenuEntry(single ? .action(action) : .app(app.id), title,
                                     app.isTerminal ? "terminal" : (parent ? "folder" : "app"),
                                     .open(app.id, folders: app.opensFolders))
                }
                all.append(single ? children[0] : MenuEntry(action, children))
            case .formats:
                let children = CopyFormat.allCases.map { MenuEntry(.format($0), $0.title, $0.symbol, .copy($0)) }
                all.append(MenuEntry(action, children))
            case .favorites:
                guard let first = favorites.first else { continue }
                if favorites.count == 1 {
                    all.append(MenuEntry(.action(action), String(localized: "前往「\(first.name)」"), action.symbol, .visit(first.url)))
                } else {
                    all.append(MenuEntry(action, favorites.map {
                        MenuEntry(.folder($0.id), $0.name, "folder", .visit($0.url))
                    }))
                }
            case .terminal:
                guard selection == nil || selection?.destination != nil else { continue }
                let id = installed(terminalID) ? terminalID : LaunchApp.terminals[0].id
                all.append(MenuEntry(action, .terminal(id)))
            case .note:
                if selection?.destination != nil { all.append(MenuEntry(action, .note)) }
            case .checklist: all.append(MenuEntry(action, .copy(.checklist)))
            case .path: all.append(MenuEntry(action, .copy(.path)))
            case .name: all.append(MenuEntry(action, .copy(.name)))
            case .airdrop: all.append(MenuEntry(action, .airdrop))
            case .visibility: all.append(MenuEntry(action, .visibility))
            case .delete: all.append(MenuEntry(action, .delete))
            }
        }
        let count = max(0, layout.directCount)
        guard presentation != .expanded, presentation != .search, count < all.count else { return all }
        return Array(all.prefix(count)) + [MenuEntry(.overflow, "Dextra", Mark.symbol, children: Array(all.dropFirst(count)))]
    }
}

enum Command: Equatable {
    case copy(CopyFormat), create(FileTemplate), note, terminal(String), open(String, folders: Bool = false)
    case named([FileTemplate]), clipboard
    case visit(URL), airdrop, visibility, delete
}

struct MenuEntry: Equatable, Identifiable {
    enum ID: Hashable {
        case action(Action), template(UUID), app(String), folder(String), format(CopyFormat), overflow
    }

    let id: ID
    let title: String
    let symbol: String
    let command: Command?
    let children: [MenuEntry]

    static func submenus(in entries: [MenuEntry], path: [ID]) -> [MenuEntry] {
        var parents: [MenuEntry] = []
        for id in path {
            let level = parents.last?.children ?? entries
            guard let item = level.first(where: { $0.id == id }), !item.children.isEmpty else { break }
            parents.append(item)
        }
        return parents
    }

    init(_ id: ID, _ title: String, _ symbol: String, _ command: Command? = nil, children: [MenuEntry] = []) {
        self.id = id
        self.title = title
        self.symbol = symbol
        self.command = command
        self.children = children
    }

    init(_ action: Action, _ command: Command) {
        self.init(.action(action), action.title, action.symbol, command)
    }

    init(_ action: Action, _ children: [MenuEntry]) {
        self.init(.action(action), action.title, action.symbol, children: children)
    }
}
