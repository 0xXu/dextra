import Foundation
import Testing

struct TransferTests {
    private let first = URL(fileURLWithPath: "/tmp/PrivateA/Projects", isDirectory: true)
    private let second = URL(fileURLWithPath: "/tmp/PrivateB/Projects", isDirectory: true)

    @Test func oldPreferencesAndBackupsUpgradeOnceWithoutChangingTheOriginal() throws {
        let domain = "DextraMigrationTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let store = MenuStore(defaults: defaults)
        var original = MenuSettings()
        original[.folder].order.swapAt(0, 1)
        original[.folder].directCount = 1
        original[.background].hidden.insert(.create)
        var legacy = original
        for context in [Context.folder, .background] {
            legacy[context].order.removeLast(2)
        }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        var object = try #require(JSONSerialization.jsonObject(with: encoder.encode(legacy)) as? [String: Any])
        object.removeValue(forKey: "includeExternalVolumes")
        let data = try JSONSerialization.data(withJSONObject: object)
        defaults.set(data, forKey: "settings.v1")
        original[.background].hidden.formUnion([.clipboard, .named])
        #expect(try store.load() == original)
        var backup = try #require(JSONSerialization.jsonObject(with: encoder.encode(SettingsBackup(legacy))) as? [String: Any])
        backup["version"] = 1
        let imported = try SettingsBackup.decode(JSONSerialization.data(withJSONObject: backup))
        #expect(try imported.applying(to: MenuSettings()) == original)
        original.templates[1].pinned = true
        try store.save(original)
        #expect(defaults.data(forKey: "settings.v1") == data)
        #expect(try store.load() == original)
        #expect(try SettingsBackup.decode(SettingsBackup(original).encoded()).applying(to: MenuSettings()) == original)
        defaults.set(data, forKey: "settings.v2")
        // Rows that a layout lacks are added, whatever version saved it.
        #expect(try store.load()[.folder] == original[.folder])
    }

    @Test func legacyLayoutsKeepTheirOrderWhenFavoritesAreAdded() throws {
        var settings = MenuSettings()
        settings[.file].order.swapAt(0, 2)
        settings[.file].hidden.insert(.open)
        settings[.file].directCount = 1
        var legacy = settings
        legacy[.file].order.removeAll { $0 == .favorites }
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(legacy)) as? [String: Any])
        object.removeValue(forKey: "favorites")
        let upgraded = try JSONDecoder().decode(MenuSettings.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(upgraded == settings)
        #expect(throws: LeafError.self) { try MenuStore.encoded(legacy) }
        #expect(try JSONDecoder().decode(MenuSettings.self, from: MenuStore.encoded(upgraded)) == settings)
    }

    @Test func favoritesRespectMenuRulesAndNeverChangeScope() throws {
        let selected = try #require(Selection(items: [first]))
        var settings = MenuSettings()
        settings.directories = [second]
        func favorite() -> MenuEntry? {
            settings.menu(for: selected, presentation: .expanded) { _ in false }
                .first { $0.id == .action(.favorites) }
        }
        #expect(favorite() == nil)
        settings.addFavorites([first, first, URL(string: "https://example.org/")!,
                               first.appendingPathComponent("a.md", isDirectory: false)])
        #expect(favorite()?.command == .visit(first))
        settings.addFavorites([second])
        #expect(favorite()?.children.map(\.title) == ["Projects", "Projects 2"])
        settings.favorites.swapAt(0, 1)
        settings.favorites[0].name = "工作区"
        #expect(favorite()?.children.first?.command == .visit(second))
        #expect(favorite()?.children.first?.title == "工作区")
        #expect(try JSONDecoder().decode(MenuSettings.self, from: MenuStore.encoded(settings)) == settings)
        settings[.folder].hidden.insert(.favorites)
        #expect(favorite() == nil)
        #expect(!settings.includes(selected))
        #expect(settings.directories == [second])
        settings.favorites[0].name = settings.favorites[1].name
        #expect(throws: LeafError.self) { try MenuStore.encoded(settings) }
    }

    @Test func backupRoundTripPreviewsAndRestoresWithoutLocalPaths() throws {
        var source = MenuSettings()
        source.directories = [first]
        source.includeExternalVolumes = true
        source.addFavorites([second])
        source.templates = [FileTemplate(title: "日记", filename: "{{date}}.md", content: "# {{name}}\n")]
        source[.multiple].order.swapAt(0, 2)
        source.applications[0].openParent = true
        source.applications[1].visibility = .toolbarOnly
        source.terminalID = "com.googlecode.iterm2"

        let data = try SettingsBackup(source).encoded()
        let text = String(decoding: data, as: UTF8.self)
        #expect(!text.contains("PrivateA") && !text.contains("PrivateB"))
        let object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["layouts", "templates", "applications", "terminalID", "version", "exportedAt"])
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        try data.write(to: file, options: .withoutOverwriting)
        defer { try? FileManager.default.removeItem(at: file) }

        var local = MenuSettings()
        local.directories = []
        local.addFavorites([first])
        let rollback = try SettingsBackup(local).encoded()
        let candidate = try SettingsBackup.read(file).applying(to: local)
        var expected = source
        expected.includeExternalVolumes = false
        expected.favorites = local.favorites
        expected.directories = []
        #expect(candidate == expected)
        #expect(local.templates == FileTemplate.presets)
        var after = candidate
        after.addFavorites([second])
        after.directories = [second]
        let restored = try SettingsBackup.decode(rollback).applying(to: after)
        local.favorites = after.favorites
        local.directories = after.directories
        #expect(restored == local)
    }

    @Test func maliciousOrDamagedBackupsCannotReplaceLocalSettings() throws {
        let local = MenuSettings()
        var invalid = local
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        func apply() throws -> MenuSettings {
            try SettingsBackup.decode(encoder.encode(SettingsBackup(invalid))).applying(to: local)
        }
        invalid.templates[0].filename = "../other.txt"
        #expect(throws: LeafError.self) { try apply() }
        #expect(throws: LeafError.self) { try SettingsBackup(invalid).encoded() }
        invalid = local
        invalid.applications[0].id = "com.Dextra"
        #expect(throws: LeafError.self) { try apply() }
        invalid = local
        invalid.terminalID = "unrecognized.terminal"
        #expect(throws: LeafError.self) { try apply() }
        invalid = local
        invalid.applications.append(invalid.applications[0])
        #expect(throws: LeafError.self) { try apply() }
        invalid = local
        invalid[.file].order[0] = .create
        #expect(throws: LeafError.self) { try apply() }
        invalid = local
        invalid[.multiple].directCount = -1
        #expect(throws: LeafError.self) { try apply() }
        #expect(throws: LeafError.self) { try SettingsBackup.decode(Data("broken".utf8)) }
        #expect(throws: LeafError.self) { try SettingsBackup.decode(Data(count: 600_000)) }

        let data = try SettingsBackup(local).encoded()
        var object = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["version"] = 100
        #expect(throws: LeafError.self) { try SettingsBackup.decode(JSONSerialization.data(withJSONObject: object)) }
        object["version"] = 1
        object["directories"] = [first.absoluteString]
        object["favorites"] = [["name": "假目录", "url": second.absoluteString]]
        let imported = try SettingsBackup.decode(JSONSerialization.data(withJSONObject: object)).applying(to: local)
        #expect(imported == local)
    }

    @Test func mergedSizeIsCheckedBeforeImport() throws {
        var source = MenuSettings()
        let headroom = try MenuStore.sizeLimit - MenuStore.encoded(source).count
        source.templates[0].content = String(repeating: "x", count: headroom)
        let backup = try SettingsBackup.decode(SettingsBackup(source).encoded())
        #expect(try backup.applying(to: MenuSettings()) == source)
        var local = MenuSettings()
        local.addFavorites([first])
        #expect(throws: LeafError.self) { try backup.applying(to: local) }
        #expect(local.templates == FileTemplate.presets)
        #expect(local.favorites.map(\.url) == [first])
    }

    @MainActor @Test func theExtensionFollowsTheGrantsTheAppOffers() throws {
        let domains = ["app", "finder", "group"].map { "DextraGrantTests.\($0).\(UUID().uuidString)" }
        let stores = try domains.map { try #require(UserDefaults(suiteName: $0)) }
        defer { for (store, name) in zip(stores, domains) { store.removePersistentDomain(forName: name) } }
        let app = FolderGrants(defaults: stores[0], shared: stores[2]), finder = FolderGrants(defaults: stores[1], shared: stores[2])
        let dir = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: dir) }
        try app.add(dir)
        finder.adopt()
        #expect(app.paths.count == 1 && finder.paths == app.paths)
        app.revoke(app.paths[0])
        finder.adopt()
        #expect(finder.paths.isEmpty)
        finder.want(dir)
        #expect(app.takeWanted()?.path == dir.path)
        #expect(app.takeWanted() == nil)
    }

    @Test func forgettingOneGrantLeavesNeighborsAndOtherDefaultsAlone() throws {
        let domain = "DextraGrantTests." + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: domain))
        defer { defaults.removePersistentDomain(forName: domain) }
        let grants = FolderGrants(defaults: defaults)
        let paths = [first.path, first.path + "/Run", first.path + "-other"]
        for path in paths { defaults.set(Data([42]), forKey: FolderGrants.key(for: path)) }
        defaults.set("keep", forKey: "access.unrelated")
        defaults.set(Data([7]), forKey: "settings.v1")
        #expect(Set(grants.paths) == Set(paths))
        grants.forget(first.path)
        #expect(Set(grants.paths) == Set(paths.dropFirst()))
        #expect(defaults.object(forKey: FolderGrants.key(for: first.path)) == nil)
        for path in grants.paths { grants.forget(path) }
        #expect(grants.paths.isEmpty)
        #expect(defaults.string(forKey: "access.unrelated") == "keep")
        #expect(defaults.data(forKey: "settings.v1") == Data([7]))
    }
}
