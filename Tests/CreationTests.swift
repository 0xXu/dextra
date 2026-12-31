import AppKit
import Testing

struct CreationTests {
    private let folder = URL(fileURLWithPath: "/tmp/Project", isDirectory: true)

    @Test func pinsUseTheCreateSlotWithoutDuplicatingDisabledOrFoldedItems() throws {
        var settings = MenuSettings()
        settings.templates.removeFirst(3)
        settings.templates[1].pinned = true
        settings.templates[2].pinned = true
        settings.templates[3].pinned = true
        settings.templates[3].enabled = false
        let selection = try #require(Selection(items: [folder]))
        settings[.folder].order.swapAt(0, 2)
        settings[.folder].directCount = 3
        func entries() -> [MenuEntry] { settings.menu(for: selection) { _ in false } }
        let first = entries()
        #expect(first.map(\.title) == ["复制路径", "在终端打开", "新建 Markdown", "Dextra"])
        #expect(first[2].command == .create(settings.templates[1]))
        let more = try #require(first.last?.children)
        #expect(more.first?.command == .create(settings.templates[2]))
        #expect(more[1].children.map(\.title) == ["纯文本", "Swift", "CSV"])
        #expect(more.last?.command == .named(settings.templates.filter(\.enabled)))
        settings[.folder].directCount = 0
        #expect(entries().map(\.id) == [.overflow])
        settings[.folder].hidden.formUnion([.create, .named])
        let visible = entries().flatMap(\.children)
        #expect(visible.contains { $0.command == .clipboard })
        #expect(!visible.contains { $0.title.hasPrefix("新建") })
        for i in settings.templates.indices { settings.templates[i].pinned = true }
        settings[.folder].hidden.remove(.create)
        #expect(!entries().flatMap(\.children).contains { $0.id == .action(.create) })
    }

    @Test func renamedDraftKeepsTheExtensionAndUsesTheFinalNumberedName() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let original = try FileTemplate.presets[4].render(in: dir)
        let draft = try original.renamed("会议.版本 1")
        #expect(draft.filename == "会议.版本 1.md")
        #expect(draft.text(for: draft.filename) == "# 会议.版本 1\n\n")
        #expect(throws: LeafError.self) { try draft.renamed("") }
        #expect(throws: LeafError.self) { try draft.renamed("../a") }
        #expect(throws: LeafError.self) { try draft.renamed(String(repeating: "a", count: 254)) }
        let first = try draft.write(in: dir)
        let second = try draft.write(in: dir)
        #expect(try String(contentsOf: first, encoding: .utf8) == "# 会议.版本 1\n\n")
        #expect(try String(contentsOf: second, encoding: .utf8) == "# 会议.版本 1 2\n\n")
        #expect(try Draft(filename: ".env", content: "").renamed(".dev").filename == ".dev")
    }

    @MainActor @Test func clipboardTextIsLiteralAndStaleSnapshotsAreRejected() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let text = "  {{name}} 和 {{date}}\n\n"
        board.setString(text, forType: .string)
        let clip = try await ClipboardFile.read(board)
        try clip.check(board)
        #expect(clip.drafts.map(\.suffix) == [".txt", ".md"])
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        for draft in clip.drafts {
            let result = try draft.renamed("摘录").write(in: dir)
            #expect(try String(contentsOf: result, encoding: .utf8) == text)
        }
        board.clearContents()
        board.setString(text, forType: .string)
        #expect(throws: LeafError.self) { try clip.check(board) }
    }

    @MainActor @Test func clipboardImageRoundTripAndFilePrecedence() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let rep = try #require(NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 2, pixelsHigh: 1, bitsPerSample: 8,
                       samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0))
        rep.setColor(.red, atX: 0, y: 0)
        rep.setColor(.clear, atX: 1, y: 0)
        for type in [NSPasteboard.PasteboardType.png, .tiff] {
            let bytes = try #require(rep.representation(using: type == .png ? .png : .tiff, properties: [:]))
            board.clearContents()
            board.setData(bytes, forType: type)
            let clip = try await ClipboardFile.read(board)
            let draft = try #require(clip.drafts.first)
            #expect(draft.suffix == ".png")
            let data = try Data(contentsOf: draft.write(in: dir))
            #expect(data.starts(with: [137, 80, 78, 71, 13, 10, 26, 10]))
            let decoded = try #require(NSBitmapImageRep(data: data))
            #expect(decoded.pixelsWide == 2 && decoded.pixelsHigh == 1)
            #expect(decoded.colorAt(x: 1, y: 0)?.alphaComponent == 0)
            board.clearContents()
            let item = NSPasteboardItem()
            item.setString(folder.absoluteString, forType: .fileURL)
            item.setData(bytes, forType: type)
            item.setString("fake", forType: .string)
            board.writeObjects([item])
            await #expect(throws: LeafError.self) { try await ClipboardFile.read(board) }
        }
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path).sorted() == ["剪贴板 2.png", "剪贴板.png"])
    }

    @MainActor @Test func clipboardRejectsEmptyDamagedAndOversizedInput() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.clearContents()
        await #expect(throws: LeafError.self) { try await ClipboardFile.read(board) }
        board.setData(Data([1, 2, 3]), forType: .png)
        await #expect(throws: LeafError.self) { try await ClipboardFile.read(board) }
        board.clearContents()
        board.setString(String(repeating: "a", count: 8 * 1024 * 1024 + 1), forType: .string)
        await #expect(throws: LeafError.self) { try await ClipboardFile.read(board) }
    }

    @Test func aParentGrantOpensTheFoldersInsideIt() {
        let deep = URL(fileURLWithPath: "/tmp/Project/a/b", isDirectory: true)
        #expect(FolderGrants.covers(folder, deep) && FolderGrants.covers(deep, deep))
        #expect(!FolderGrants.covers(deep, folder))
        #expect(!FolderGrants.covers(folder, URL(fileURLWithPath: "/tmp/Project 2", isDirectory: true)))
    }

    @Test func officeTemplatesWriteTheBundledArchives() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        for template in FileTemplate.office {
            let file = try template.render(in: dir).write(in: dir)
            #expect(try Data(contentsOf: file) == OfficeFile(filename: template.filename)?.data())
            #expect(try Data(contentsOf: file).starts(with: Data("PK".utf8)))
        }
    }

    @Test func olderSettingsGainOfficeOnceAndDeletionSticks() throws {
        var settings = MenuSettings()
        settings.templates.removeFirst(3)
        let saved = try JSONEncoder().encode(settings)
        #expect(try JSONDecoder().decode(MenuSettings.self, from: saved) == settings)
        var old = try #require(JSONSerialization.jsonObject(with: saved) as? [String: Any])
        old["hasOffice"] = nil
        let upgraded = try JSONDecoder().decode(MenuSettings.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(upgraded.templates == FileTemplate.office + settings.templates)
    }

    @Test func hidingTogglesTheWholeSelectionAndRefusesDotFiles() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        let files = ["a.txt", "b.txt", ".env"].map { dir.appendingPathComponent($0, isDirectory: false) }
        for file in files { try Data().write(to: file) }
        func visible() throws -> Int {
            try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles).count
        }
        let pair = try #require(Selection(items: Array(files.prefix(2))))
        #expect(try pair.toggleHidden())
        #expect(try visible() == 0)
        #expect(try !pair.toggleHidden())
        #expect(try visible() == 2)
        #expect(throws: LeafError.self) { try #require(Selection(items: files)).toggleHidden() }
        #expect(try visible() == 2)
    }

    @Test func deletingRemovesOnlyTheSelectionAndRefusesPersonalFolders() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let folder = dir.appendingPathComponent("folder", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let kept = dir.appendingPathComponent("kept.txt"), inner = folder.appendingPathComponent("inner.txt")
        let link = dir.appendingPathComponent("link")
        for file in [kept, inner] { try Data().write(to: file) }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: kept)
        try #require(Selection(items: [folder, link])).delete()
        #expect(try FileManager.default.contentsOfDirectory(atPath: dir.path) == ["kept.txt"])
        #expect(throws: LeafError.self) { try #require(Selection(items: [], background: dir)).delete() }
        for path in ["/", "/Users/a", "/Users/a/Documents", "/Volumes/Disk", "/Applications/A.app", "/Users/a/x/../Desktop"] {
            #expect(Selection(items: [URL(fileURLWithPath: path, isDirectory: true)])?.protected != nil)
        }
        #expect(Selection(items: [URL(fileURLWithPath: "/Users/a/notes.txt")])?.protected == nil)
    }

    @Test func deleteJoinsTheFirstLevelAndTheUsersChoiceSticks() throws {
        let file = try #require(Selection(items: [URL(fileURLWithPath: "/Users/a/b.txt")]))
        func titles(_ settings: MenuSettings) -> [String] { settings.menu(for: file) { _ in true }.map(\.title) }
        #expect(titles(MenuSettings()) == ["复制路径", "常用应用", "生成配套笔记", "直接删除…", "Dextra"])
        var settings = MenuSettings()
        settings[.file].order = [.path, .name, .note, .open, .formats]
        settings[.file].hidden = [.name]
        settings[.file].directCount = 2
        func reloaded() throws -> MenuSettings { try JSONDecoder().decode(MenuSettings.self, from: JSONEncoder().encode(settings)) }
        settings = try reloaded()
        #expect(titles(settings) == ["复制路径", "生成配套笔记", "直接删除…", "Dextra"])
        settings[.file].hidden.insert(.delete)
        #expect(try reloaded() == settings)
    }

    @Test func newActionsJoinSavedLayoutsWithHidingSwitchedOff() throws {
        var settings = MenuSettings()
        settings[.file].order = [.open, .path, .note, .formats, .terminal, .name, .favorites]
        settings[.file].hidden = []
        settings[.file].directCount = 3
        settings.completeLayouts()
        #expect(settings[.file].order == [.open, .path, .note, .delete, .formats, .terminal, .name, .favorites, .airdrop, .visibility])
        #expect(settings[.file].hidden == [.visibility])
        #expect(settings[.file].directCount == 4)
        _ = try MenuStore.encoded(settings)
    }
}
