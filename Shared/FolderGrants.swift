import AppKit

/// Folders the user allowed. The sandbox opens nothing else.
///
/// Only the app can ask, because an open panel inside a Finder extension does not hand its folder back.
/// The app keeps its own security-scoped bookmarks and publishes plain ones in the app group.
/// A plain bookmark carries access to another process until the Mac restarts, so the extension turns it into its own.
struct FolderGrants {
    var defaults: UserDefaults = .standard
    var shared: UserDefaults? = .group
    static let changed = Notification.Name("com.Dextra.Menu.grantsChanged")
    private static let prefix = "access."
    private static let sharedKey = "grants"
    private static let wantedKey = "wantedFolder"
    /// Open for the life of the process.
    @MainActor private static var active: [String: URL] = [:]

    /// The sandbox reports its own container as the home folder.
    static var home: URL {
        let path = getpwuid(getuid()).flatMap { $0.pointee.pw_dir }.map { String(cString: $0) }
        return URL(filePath: path ?? NSHomeDirectory(), directoryHint: .isDirectory)
    }

    static func key(for path: String) -> String { prefix + path }

    static func covers(_ granted: URL, _ folder: URL) -> Bool {
        folder.resolvingSymlinksInPath().pathComponents.starts(with: granted.resolvingSymlinksInPath().pathComponents)
    }

    var paths: [String] {
        defaults.dictionaryRepresentation().compactMap { key, value in
            guard key.hasPrefix(Self.prefix + "/"), value is Data else { return nil }
            return String(key.dropFirst(Self.prefix.count))
        }.sorted()
    }

    func forget(_ path: String) {
        let key = Self.key(for: path)
        if path.hasPrefix("/"), defaults.data(forKey: key) != nil { defaults.removeObject(forKey: key) }
    }

    private func save(_ folder: URL) throws {
        let data = try folder.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: Self.key(for: folder.standardizedFileURL.path))
    }

    private static func resolve(_ data: Data, _ path: String, scoped: Bool) -> (url: URL, stale: Bool)? {
        var stale = false
        let options: URL.BookmarkResolutionOptions = scoped ? [.withSecurityScope, .withoutUI, .withoutMounting] : [.withoutUI, .withoutMounting]
        guard let url = try? URL(resolvingBookmarkData: data, options: options, relativeTo: nil, bookmarkDataIsStale: &stale),
              url.standardizedFileURL.path == path else { return nil }
        return (url, stale)
    }

    /// Opens every saved grant. A folder on a disconnected disk is tried again next time.
    @MainActor func activate() {
        for path in paths where Self.active[path] == nil {
            guard let data = defaults.data(forKey: Self.key(for: path)), let found = Self.resolve(data, path, scoped: true),
                  found.url.startAccessingSecurityScopedResource() else { continue }
            Self.active[path] = found.url
            if found.stale { try? save(found.url) }
        }
    }

    // MARK: App

    /// Asks for a folder. The user may choose a parent. Returns false when the user cancels.
    @MainActor func ask(for folder: URL) throws -> Bool {
        let panel = NSOpenPanel()
        panel.title = String(localized: "允许使用文件夹")
        panel.message = String(localized: "允许 Dextra 使用「\(folder.lastPathComponent)」。选它的上级（如个人文件夹），里面的文件夹以后都不再询问。")
        panel.prompt = String(localized: "允许")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = Self.covers(Self.home, folder) ? Self.home : folder
        panel.level = .floating
        guard panel.runModal() == .OK, let chosen = panel.url else { return false }
        guard Self.covers(chosen, folder) else { throw LeafError("所选文件夹不包含「\(folder.lastPathComponent)」，操作未执行。") }
        try add(chosen)
        return true
    }

    @MainActor func add(_ folder: URL) throws {
        try save(folder)
        activate()
        publish()
    }

    @MainActor func revoke(_ path: String) {
        forget(path)
        Self.active.removeValue(forKey: path)?.stopAccessingSecurityScopedResource()
        publish()
    }

    /// Offers the app's grants to the extension. Also runs at launch, because plain bookmarks lose their access on restart.
    @MainActor func publish() {
        let old = shared?.dictionary(forKey: Self.sharedKey) as? [String: Data] ?? [:]
        var offer: [String: Data] = [:]
        for path in paths { offer[path] = (try? Self.active[path]?.bookmarkData()) ?? old[path] ?? Data() }
        shared?.set(offer, forKey: Self.sharedKey)
        shared?.synchronize()
        DistributedNotificationCenter.default().postNotificationName(Self.changed, object: nil, userInfo: nil, deliverImmediately: true)
    }

    /// The folder the extension could not use, once.
    func takeWanted() -> URL? {
        guard let path = shared?.string(forKey: Self.wantedKey) else { return nil }
        shared?.removeObject(forKey: Self.wantedKey)
        return URL(filePath: path, directoryHint: .isDirectory)
    }

    // MARK: Extension

    func want(_ folder: URL) {
        shared?.set(folder.path, forKey: Self.wantedKey)
        shared?.synchronize()
    }

    /// Makes the extension's grants match the ones the app offers.
    @MainActor func adopt() {
        guard let offer = shared?.dictionary(forKey: Self.sharedKey) as? [String: Data] else { return }
        for path in paths where offer[path] == nil {
            forget(path)
            Self.active.removeValue(forKey: path)?.stopAccessingSecurityScopedResource()
        }
        activate()
        let own = Set(paths)
        for (path, data) in offer where Self.active[path] == nil || !own.contains(path) {
            if let found = Self.resolve(data, path, scoped: false) { try? save(found.url) }
        }
        activate()
    }
}

/// The extension needs a folder that only the app can ask for.
struct FolderAccessNeeded: Error { let folder: URL }
