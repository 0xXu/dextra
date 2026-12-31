import AppKit
import FinderSync
import Testing

@MainActor
struct FinderMenuTests {
    private let folder = URL(fileURLWithPath: "/tmp/Dextra", isDirectory: true)
    private let file = URL(fileURLWithPath: "/tmp/Dextra/file.txt", isDirectory: false)

    @Test func creationCommandsAreWiredInBothFolderMenus() throws {
        let finder = FinderSync()
        var settings = MenuSettings()
        settings.templates[5].pinned = true
        settings[.folder].directCount = 99
        settings[.background].directCount = 99
        for kind in [FIMenuKind.contextualMenuForItems, .contextualMenuForContainer, .toolbarItemMenu] {
            let menu = try #require(finder.makeMenu(for: kind, target: folder, selected: [folder], settings: settings))
            let pin = try #require(menu.items.first)
            #expect(pin.title == "新建会议记录")
            let children = try #require(menu.item(withTitle: "新建文件")?.submenu?.items)
            #expect(!children.contains { $0.title == "会议记录" })
            let commands = [pin, try #require(menu.item(withTitle: "从剪贴板新建…")),
                             try #require(menu.item(withTitle: "新建并命名…"))]
            #expect(Set(commands.map(\.tag)).count == 3)
            #expect(commands.allSatisfy { $0.image != nil && $0.target === finder && $0.action != nil && $0.submenu == nil })
        }
        let clicked = try #require(finder.makeMenu(for: .contextualMenuForItems, target: folder, selected: [file],
                                                  settings: settings, expand: true))
        #expect(clicked.item(withTitle: "从剪贴板新建…") == nil)
        #expect(clicked.item(withTitle: "新建并命名…") == nil)
    }

    @Test func volumeChangesNeverExpandRestrictedOrPausedScope() {
        var settings = MenuSettings()
        let root = URL(fileURLWithPath: "/", isDirectory: true)
        let disk = URL(fileURLWithPath: "/Volumes/Work", isDirectory: true)
        let another = URL(fileURLWithPath: "/Volumes/Work 1", isDirectory: true)
        let renamed = URL(fileURLWithPath: "/Volumes/Studio", isDirectory: true)
        var scans = 0
        func listed(_ urls: [URL]) -> [URL] { scans += 1; return urls }
        func roots(_ event: Notification?, _ volumes: [URL]) -> Set<URL> {
            FinderSync.directoryURLs(settings, event: event, external: listed(volumes))
        }
        let mount = Notification(name: NSWorkspace.didMountNotification, userInfo: [NSWorkspace.volumeURLUserInfoKey: disk])
        let eject = Notification(name: NSWorkspace.didUnmountNotification, userInfo: [NSWorkspace.volumeURLUserInfoKey: disk])
        let rename = Notification(name: NSWorkspace.didRenameVolumeNotification, userInfo: [
            NSWorkspace.oldVolumeURLUserInfoKey: disk, NSWorkspace.volumeURLUserInfoKey: renamed
        ])
        #expect(roots(mount, [disk]) == [root])
        settings.includeExternalVolumes = true
        settings.directories = []
        #expect(roots(mount, [disk]).isEmpty)
        settings.directories = [folder]
        #expect(roots(mount, [disk]) == [folder])
        #expect(scans == 0)
        settings.directories = nil
        #expect(roots(nil, [disk, another]) == [root, disk, another])
        #expect(roots(eject, [disk, another]) == [root, another])
        #expect(roots(mount, [disk]) == [root, disk])
        #expect(roots(rename, [disk, renamed, another]) == [root, renamed, another])
    }

    @Test func nativeMenusRespectScopeAndSelection() throws {
        let finder = FinderSync()
        var settings = MenuSettings()
        settings.directories = [folder]
        let other = URL(fileURLWithPath: "/tmp/Dextra-Other", isDirectory: true)
        let blank = try #require(finder.makeMenu(for: .contextualMenuForContainer, target: folder,
                                                selected: [other], settings: settings))
        #expect(blank.items.first?.title == "新建文件")
        let templates = try #require(blank.items.first?.submenu)
        #expect(templates.items.map(\.title) == settings.templates.map(\.title))
        let tags = Set(templates.items.map(\.tag))
        #expect(tags.count == settings.templates.count)
        for item in templates.items {
            let selector = try #require(item.action)
            #expect(item.target === finder)
            #expect(finder.responds(to: selector))
        }

        let clicked = try #require(finder.makeMenu(for: .contextualMenuForItems, target: folder,
                                                  selected: [file], settings: settings))
        #expect(clicked.items.first?.title == "复制路径")
        #expect(!tags.contains(try #require(clicked.items.first).tag))
        let multiple = try #require(finder.makeMenu(for: .contextualMenuForItems, target: folder,
                                                   selected: [file, folder.appendingPathComponent("b.txt")], settings: settings))
        #expect(multiple.items.first?.title == "复制 Markdown 清单")
        #expect(finder.makeMenu(for: .contextualMenuForItems, target: folder, selected: [file, other], settings: settings) == nil)
        #expect(finder.makeMenu(for: .contextualMenuForContainer, target: other, selected: [], settings: settings) == nil)
        #expect(finder.makeMenu(for: .contextualMenuForItems, target: folder, selected: [], settings: settings) == nil)
    }

    @Test func favoritesUseNativeActionsAndFollowTheLayout() throws {
        let finder = FinderSync()
        var settings = MenuSettings()
        settings.directories = [folder]
        settings[.file].directCount = 99
        func menu(_ kind: FIMenuKind = .contextualMenuForItems) throws -> NSMenu {
            try #require(finder.makeMenu(for: kind, target: folder, selected: [file], settings: settings))
        }
        #expect(try menu().item(withTitle: "常用目录") == nil)
        settings.addFavorites([folder])
        let item = try #require(menu().item(withTitle: "前往「Dextra」"))
        #expect(item.submenu == nil)
        #expect(item.target === finder)
        let selector = try #require(item.action)
        #expect(finder.responds(to: selector))
        settings.addFavorites([folder.appendingPathComponent("Notes", isDirectory: true)])
        settings.favorites.swapAt(0, 1)
        for kind in [FIMenuKind.contextualMenuForItems, .toolbarItemMenu] {
            let submenu = try #require(menu(kind).item(withTitle: "常用目录")?.submenu)
            #expect(submenu.items.map(\.title) == ["Notes", "Dextra"])
            #expect(Set(submenu.items.map(\.tag)).count == 2)
            #expect(submenu.items.allSatisfy { $0.target === finder && $0.action == item.action })
        }
        settings[.file].hidden.insert(.favorites)
        #expect(try menu().item(withTitle: "常用目录") == nil)
    }

    @Test func toolbarAlwaysOffersSettings() throws {
        let finder = FinderSync()
        let toolbar = try #require(finder.makeMenu(for: .toolbarItemMenu, target: nil, selected: [], settings: nil))
        #expect(toolbar.items.map(\.title) == ["打开 Dextra"])
        #expect(finder.makeMenu(for: .contextualMenuForContainer, target: folder, selected: [], settings: nil) == nil)
    }

    @Test func optionOnlyExpandsVisibleActionsForOneContextMenu() throws {
        let finder = FinderSync()
        var settings = MenuSettings()
        settings[.background].directCount = 0
        settings[.background].hidden.formUnion([.terminal, .open])
        func titles(_ kind: FIMenuKind, expand: Bool) -> [String] {
            finder.makeMenu(for: kind, target: folder, selected: [], settings: settings,
                            expand: expand)?.items.map(\.title) ?? []
        }
        #expect(titles(.contextualMenuForContainer, expand: false) == ["Dextra"])
        #expect(titles(.contextualMenuForContainer, expand: true) == ["新建文件", "复制路径", "复制为", "从剪贴板新建…", "新建并命名…"])
        #expect(titles(.contextualMenuForContainer, expand: false) == ["Dextra"])
        #expect(titles(.toolbarItemMenu, expand: true).first == "Dextra")
        settings.directories = []
        #expect(titles(.contextualMenuForContainer, expand: true).isEmpty)
    }

    @Test func finderCanDeliverAnExpiredActionOffMainThread() async throws {
        try await Task.detached {
            dispatchPrecondition(condition: .notOnQueue(.main))
            let finder = FinderSync()
            let root = FileManager.default.temporaryDirectory
            let menu = try #require(finder.makeMenu(for: .contextualMenuForContainer, target: root,
                                                  selected: [], settings: MenuSettings()))
            let stale = try #require(menu.items.first?.submenu?.items.first)
            let action = try #require(stale.action)
            // Invalidate the tag so this exercises the Objective-C entry point without creating a file.
            _ = finder.makeMenu(for: .toolbarItemMenu, target: nil, selected: [], settings: nil)
            _ = finder.perform(action, with: stale)
        }.value
    }
}
