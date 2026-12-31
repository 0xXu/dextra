import Foundation
import os

extension UserDefaults {
    /// Settings in the app group. The app and its Finder extension both use them.
    static var group: UserDefaults? {
        (Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String).flatMap(UserDefaults.init(suiteName:))
    }
}

struct MenuStore {
    static var shared: MenuStore { MenuStore(defaults: .group) }
    static let scopeChanged = Notification.Name("com.Dextra.Menu.directoriesChanged")
    let defaults: UserDefaults?
    private let key = "settings.v2"
    static let sizeLimit = 512 * 1024
    private let decoded = OSAllocatedUnfairLock<(data: Data, legacy: Bool, settings: MenuSettings)?>(initialState: nil)

    func load() throws -> MenuSettings {
        guard let defaults else { throw LeafError("无法访问共享菜单设置。") }
        let current = defaults.data(forKey: key)
        guard let data = current ?? defaults.data(forKey: "settings.v1") else { return MenuSettings() }
        guard data.count <= Self.sizeLimit else { throw LeafError("菜单配置超过 512 KB，无法载入。") }
        // Other processes can edit the preferences. Reuse only a byte-identical, validated snapshot.
        return try decoded.withLock { last in
            let legacy = current == nil
            if let last, last.legacy == legacy, last.data == data { return last.settings }
            var settings = try JSONDecoder().decode(MenuSettings.self, from: data)
            if legacy { settings.upgradeV1Layouts() }
            try Self.validate(settings)
            last = (data, legacy, settings)
            return settings
        }
    }

    private static func validate(_ settings: MenuSettings) throws {
        guard settings.directories?.allSatisfy(\.isFileURL) != false,
              settings.favorites.allSatisfy({ $0.url.isFileURL && $0.url.hasDirectoryPath && FavoriteFolder.validName($0.name) }),
              Set(settings.favorites.map(\.id)).count == settings.favorites.count,
              Set(settings.favorites.map(\.name)).count == settings.favorites.count,
              Set(settings.templates.map(\.id)).count == settings.templates.count,
              Set(settings.applications.map(\.id)).count == settings.applications.count,
              settings.layouts.keys.allSatisfy({ Context(rawValue: $0) != nil }),
              Context.allCases.allSatisfy({ context in
                  let layout = settings[context]
                  let actions = Set(context.actions)
                  return Set(layout.order) == actions && layout.order.count == actions.count
                      && layout.hidden.isSubset(of: actions)
                      && (0...99).contains(layout.directCount)
              }) else { throw LeafError("菜单配置不完整，无法载入。") }
    }

    static func encoded(_ settings: MenuSettings) throws -> Data {
        try validate(settings)
        let data = try JSONEncoder().encode(settings)
        guard data.count <= sizeLimit else { throw LeafError("模板和设置合计超过 512 KB，请缩短模板正文。") }
        return data
    }

    func save(_ settings: MenuSettings) throws {
        guard let defaults else { throw LeafError("无法保存共享菜单设置。") }
        defaults.set(try Self.encoded(settings), forKey: key)
    }
}
