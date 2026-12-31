import Foundation
import Testing

struct DextraTests {
    private let folder = URL(fileURLWithPath: "/tmp/Project", isDirectory: true)

    @Test func appMatchingResumesAfterEarlyRejectionsAcrossMixedSelections() throws {
        let files = ["a.md", "b.MD", "c.txt", "README"].map { folder.appendingPathComponent($0, isDirectory: false) }
        let selection = try #require(Selection(items: [folder] + files))
        var settings = MenuSettings()
        settings.applications = [
            LaunchApp(id: "files", name: "Files", folders: false),
            LaunchApp(id: "folders", name: "Folders", files: false),
            LaunchApp(id: "md", name: "Markdown", extensions: "md"),
            LaunchApp(id: "text", name: "Text", extensions: "md,txt"),
            LaunchApp(id: "all", name: "All"),
            LaunchApp(id: "parent", name: "Parents", openParent: true)
        ]
        let expected = settings.applications.filter { $0.accepts(selection) }.map(\.name)
        #expect(expected == ["All", "Parents"])
        let menu = settings.menu(for: selection, presentation: .expanded) { _ in true }
        let open = try #require(menu.first { $0.id == .action(.open) })
        #expect(open.children.map(\.title) == ["All", "Parents · 所在文件夹"])
        #expect(open.children.map(\.command) == [.open("all"), .open("parent", folders: true)])
    }

    @Test func contextsAndUnsafeSelections() throws {
        #expect(Selection(items: []) == nil)
        #expect(Selection(items: [URL(string: "https://example.org")!]) == nil)
        #expect(Selection(items: [], background: folder)?.context == .background)
        #expect(Selection(items: [folder])?.context == .folder)
        let first = folder.appendingPathComponent("a.swift", isDirectory: false)
        #expect(Selection(items: [first])?.destination?.path == folder.path)
        let selection = try #require(Selection(items: [first, folder.appendingPathComponent("lib/b.swift")]))
        #expect(selection.context == .multiple)
        #expect(selection.destination == nil)
        #expect(try selection.text(.relative) == "a.swift\nlib/b.swift")
        #expect(throws: LeafError.self) { try selection.note() }
        let entries = MenuSettings().menu(for: selection) { _ in false }
        #expect(!entries.flatMap { [$0] + $0.children }.contains { $0.command == .note || $0.title == Action.terminal.title })
    }

    @Test func layoutAndFiltering() throws {
        var settings = MenuSettings()
        settings[.folder].order.swapAt(0, 2)
        settings[.folder].directCount = 1
        settings[.folder].hidden.insert(.terminal)
        let selection = try #require(Selection(items: [folder]))
        let menu = settings.menu(for: selection) { _ in false }
        #expect(menu.map(\.title) == ["复制路径", "Dextra"])
        #expect(menu.last?.children.map(\.title) == ["新建文件", "直接删除…", "复制为", "隔空投送", "从剪贴板新建…", "新建并命名…"])
        #expect(settings[.file] == Layout(.file))
        settings.templates = []
        #expect(settings.menu(for: selection) { _ in false }.last?.children.map(\.title) == ["直接删除…", "复制为", "隔空投送", "从剪贴板新建…"])
        let editor = LaunchApp(id: "test", name: "Example", folders: false, extensions: ".md， TXt")
        #expect(!editor.accepts(selection))
        let md = folder.appendingPathComponent("a.MD")
        let txt = folder.appendingPathComponent("b.txt")
        #expect(editor.accepts(try #require(Selection(items: [md, txt]))))
        #expect(!editor.accepts(try #require(Selection(items: [md, folder]))))
    }

    @Test func appPlacementRespectsFiltersAndOldSettings() throws {
        var settings = MenuSettings()
        let legacy = Data(#"{"id":"editor","name":"Editor","files":true,"folders":false,"extensions":"md"}"#.utf8)
        let editor = try JSONDecoder().decode(LaunchApp.self, from: legacy)
        let terminal = LaunchApp(id: "com.apple.Terminal", name: "终端", visibility: .toolbarOnly)
        let paused = LaunchApp(id: "paused", name: "Paused", visibility: .hidden)
        settings.applications = [editor, terminal, paused]
        settings[.file].directCount = 99
        let selection = try #require(Selection(items: [folder.appendingPathComponent("a.MD")]))
        func commands(_ presentation: MenuPresentation) -> [Command] {
            let menu = settings.menu(for: selection, presentation: presentation) { _ in true }
            guard let open = menu.first(where: { $0.id == .action(.open) }) else { return [] }
            return ([open] + open.children).compactMap(\.command)
        }
        #expect(commands(.context) == [.open("editor")])
        #expect(commands(.expanded) == [.open("editor")])
        #expect(commands(.toolbar) == [.open("editor"), .open(terminal.id, folders: true)])
        settings.applications[0].visibility = .contextOnly
        settings.applications[0].openParent = true
        #expect(commands(.context) == [.open("editor", folders: true)])
        #expect(commands(.toolbar) == [.open(terminal.id, folders: true)])
        settings.applications[0].extensions = "txt"
        #expect(commands(.expanded).isEmpty)
        #expect(try JSONDecoder().decode(MenuSettings.self, from: JSONEncoder().encode(settings)) == settings)
    }

    @Test func containingFoldersKeepOrderAndDoNotDecodeLiteralPercentSigns() throws {
        let sub = folder.appendingPathComponent("A%20B", isDirectory: true)
        let file = sub.appendingPathComponent("notes.txt", isDirectory: false)
        let package = folder.appendingPathComponent("Demo.xcodeproj", isDirectory: true)
        let other = folder.appendingPathComponent("A B", isDirectory: true)
        let selection = try #require(Selection(items: [file, sub, package, folder, other, file]))
        #expect(selection.foldersForOpening.map(\.path) == [sub.path, folder.path, other.path])
        #expect(selection.urls.first == file)
        #expect(try #require(Selection(items: [], background: sub)).foldersForOpening == [sub])
    }

    @Test func directoryScopeMatchesWholePaths() throws {
        var settings = MenuSettings()
        let local = folder.appendingPathComponent("lib/a.swift")
        let other = URL(fileURLWithPath: "/tmp/Project-other/a.swift")
        let selection = try #require(Selection(items: [local]))
        #expect(settings.includes(selection))
        settings.directories = []
        #expect(!settings.includes(selection))
        settings.directories = [folder]
        #expect(settings.includes(selection))
        #expect(!settings.includes(try #require(Selection(items: [local, other]))))
        #expect(!settings.includes(try #require(Selection(items: [folder.appendingPathComponent("../Private")]))))
    }

    @Test func singleChoiceBecomesOneClick() throws {
        let selection = try #require(Selection(items: [folder]))
        var settings = MenuSettings()
        settings.templates = [FileTemplate(title: "日记", filename: "{{date}}.md")]
        settings[.folder].directCount = 99
        let entries = settings.menu(for: selection) { $0 == "com.microsoft.VSCode" }
        #expect(entries.first?.command == .create(settings.templates[0]))
        #expect(entries.contains { $0.title == "用 Visual Studio Code 打开" && $0.command == .open("com.microsoft.VSCode") })
    }

    @Test func previewFollowsActionsAcrossEdits() throws {
        let selection = try #require(Selection(items: [folder]))
        var settings = MenuSettings()
        settings[.folder].directCount = 0
        settings.templates = [FileTemplate(title: "文档", filename: "a.txt"),
                              FileTemplate(title: "文档", filename: "b.md")]
        let path: [MenuEntry.ID] = [.overflow, .action(.create)]
        func parents() -> [MenuEntry] {
            MenuEntry.submenus(in: settings.menu(for: selection) { _ in false }, path: path)
        }
        let before = try #require(parents().last).children.map(\.id)
        #expect(Set(before).count == 2)
        settings.templates.reverse()
        settings[.folder].order.swapAt(0, 1)
        #expect(parents().map(\.id) == path)
        #expect(parents().last?.children.map(\.id) == Array(before.reversed()))
        settings.templates[0].enabled = false
        #expect(parents().map(\.id) == [.overflow])
        settings[.folder].directCount = 99
        #expect(parents().isEmpty)
    }

    @Test func noteKeepsLiteralTokensAndDoesNotFollowSymlinks() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let source = dir.appendingPathComponent("{{name}}.txt")
        try Data("intact".utf8).write(to: source)
        let note = try #require(Selection(items: [source])).note()
        try FileManager.default.createSymbolicLink(at: dir.appendingPathComponent(note.filename), withDestinationURL: source)
        let result = try note.write(in: dir)
        #expect(result.lastPathComponent == "{{name}} 笔记 2.md")
        #expect(try String(contentsOf: result, encoding: .utf8) == note.content)
        #expect(try String(contentsOf: source, encoding: .utf8) == "intact")
    }

    @Test func copyFormatsEscapeSpecialNames() throws {
        let urls = ["O'Brien $1.txt", "a [b](c)#%.md"].map { folder.appendingPathComponent($0) }
        let selection = try #require(Selection(items: urls))
        #expect(try selection.text(.shell) == "'/tmp/Project/O'\\''Brien $1.txt' '/tmp/Project/a [b](c)#%.md'")
        let json = try selection.text(.json)
        #expect(try JSONDecoder().decode([String].self, from: Data(json.utf8)) == urls.map(\.path))
        let checklist = try selection.text(.checklist)
        #expect(checklist.contains("[a \\[b\\](c)#%.md](./a%20%5Bb%5D%28c%29%23%25.md)"))
        #expect(!checklist.contains(folder.path))
        #expect(try selection.note().content.contains(checklist))
        #expect(try selection.text(.stem) == "O'Brien $1\na [b](c)#%")
        #expect(try selection.text(.markdown).contains("%28c%29"))
    }

    @Test(arguments: ["", ".", "..", "a/b", "../data", "/tmp/write", "bad:name", "a\0b", "ok\nnot", String(repeating: "x", count: 256)])
    func invalidLeafNames(name: String) {
        #expect(throws: LeafError.self) { try Draft.validate(name) }
    }

    @Test func concurrentCreationIsExclusive() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let original = dir.appendingPathComponent("Notes.md")
        try Data("original".utf8).write(to: original)
        let template = FileTemplate(title: "Notes", filename: "Notes.md", content: "# {{name}} · {{folder}}")
        let draft = try template.render(in: dir)
        let files = try await withThrowingTaskGroup(of: URL.self) { group in
            for _ in 1...8 { group.addTask { try draft.write(in: dir) } }
            var files: [URL] = []
            for try await file in group { files.append(file) }
            return files
        }
        #expect(Set(files).count == 8)
        #expect(try Data(contentsOf: original) == Data("original".utf8))
        for file in files {
            #expect(try String(contentsOf: file, encoding: .utf8) == "# \(file.deletingPathExtension().lastPathComponent) · \(dir.lastPathComponent)")
        }
        let dot = Draft(filename: ".env", content: "")
        _ = try dot.write(in: dir)
        #expect(try dot.write(in: dir).lastPathComponent == ".env 2")
    }

    @Test func preferencesRoundTrip() throws {
        let domain = "DextraTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = MenuStore(defaults: defaults)
        var settings = try store.load()
        settings[.file].hidden.insert(.path)
        settings.templates.removeFirst()
        try store.save(settings)
        #expect(try store.load() == settings)
        var oversized = settings
        oversized.templates[0].content = String(repeating: "x", count: 530_000)
        #expect(throws: LeafError.self) { try store.save(oversized) }
        #expect(try store.load() == settings)

        let writer = MenuStore(defaults: UserDefaults(suiteName: domain))
        settings.directories = []
        try writer.save(settings)
        #expect(try store.load().observedDirectories.isEmpty)
        defaults.set(Data("broken".utf8), forKey: "settings.v2")
        #expect(throws: DecodingError.self) { try store.load() }
        defaults.set(Data(count: 512 * 1024 + 1), forKey: "settings.v2")
        #expect(throws: LeafError.self) { try store.load() }
        defaults.removeObject(forKey: "settings.v2")
        #expect(try store.load() == MenuSettings())
    }
}
