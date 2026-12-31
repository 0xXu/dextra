import AppKit
import FinderSync

final class FinderSync: FIFinderSync {
    private let store = MenuStore.shared

    override init() {
        super.init()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(refreshScope(_:)),
                                                           name: MenuStore.scopeChanged, object: nil)
        for name in [NSWorkspace.didMountNotification, NSWorkspace.didUnmountNotification, NSWorkspace.didRenameVolumeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshScope(_:)), name: name, object: nil)
        }
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(refreshGrants), name: FolderGrants.changed, object: nil)
        refreshScope()
        refreshGrants()
    }

    @objc private func refreshGrants() {
        Task { @MainActor in FolderGrants().adopt() }
    }

    @objc private func refreshScope(_ event: Notification? = nil) {
        let controller = FIFinderSyncController.default()
        guard let settings = try? store.load() else { controller.directoryURLs = []; return }
        controller.directoryURLs = Self.directoryURLs(settings, event: event, external: Self.externalVolumes())
    }

    static func directoryURLs(_ settings: MenuSettings, event: Notification?, external: @autoclosure () -> [URL]) -> Set<URL> {
        var roots = settings.observedDirectories
        guard settings.directories == nil, settings.includeExternalVolumes else { return roots }
        // The mount list can still include the old path when the notification arrives.
        let key = event?.name == NSWorkspace.didUnmountNotification ? NSWorkspace.volumeURLUserInfoKey : NSWorkspace.oldVolumeURLUserInfoKey
        let old = event?.userInfo?[key] as? URL
        for volume in external() where volume.path != old?.path { roots.insert(volume) }
        return roots
    }

    private static func externalVolumes() -> [URL] {
        let keys: Set<URLResourceKey> = [.volumeIsLocalKey, .volumeIsInternalKey, .volumeIsRemovableKey, .volumeIsEjectableKey]
        let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: .skipHiddenVolumes) ?? []
        return volumes.filter { url in
            guard url.deletingLastPathComponent().path == "/Volumes",
                  let info = try? url.resourceValues(forKeys: keys), info.volumeIsLocal == true else { return false }
            return info.volumeIsInternal == false || info.volumeIsRemovable == true || info.volumeIsEjectable == true
        }
    }

    override var toolbarItemName: String { "Dextra" }
    override var toolbarItemToolTip: String { String(localized: "Dextra · 文件操作") }
    override var toolbarItemImage: NSImage {
        let image = Mark.template(14, in: 18)
        image.accessibilityDescription = "Dextra"
        return image
    }

    // Finder forwards the numeric tag across processes, not a Swift representedObject.
    private let actionLock = NSLock()
    private var actions: [Int: (Command, Selection)] = [:]
    private var nextTag = 0

    override func menu(for menuKind: FIMenuKind) -> NSMenu? {
        // Finder owns the mouse event. The extension may not have received the modifier change.
        let expand = NSEvent.modifierFlags.contains(.option)
            || CGEventSource.flagsState(.combinedSessionState).contains(.maskAlternate)
            || CGEventSource.flagsState(.hidSystemState).contains(.maskAlternate)
        let controller = FIFinderSyncController.default()
        return makeMenu(for: menuKind, target: controller.targetedURL(),
                        selected: controller.selectedItemURLs() ?? [], settings: try? store.load(),
                        expand: expand)
    }

    func makeMenu(for menuKind: FIMenuKind, target: URL?, selected: [URL], settings: MenuSettings?,
                  expand: Bool = false) -> NSMenu? {
        let selection: Selection?
        switch menuKind {
        case .contextualMenuForContainer:
            selection = Selection(items: [], background: target)
        case .contextualMenuForItems:
            selection = Selection(items: selected)
        case .contextualMenuForSidebar:
            selection = Selection(items: target.map { [$0] } ?? selected)
        case .toolbarItemMenu:
            selection = Selection(items: selected, background: target)
        @unknown default: return nil
        }
        let menu = NSMenu()
        actionLock.withLock {
            actions.removeAll(keepingCapacity: true)
            if let selection, let settings,
               menuKind == .toolbarItemMenu || settings.includes(selection) {
                let presentation: MenuPresentation = menuKind == .toolbarItemMenu ? .toolbar : (expand ? .expanded : .context)
                let entries = settings.menu(for: selection, presentation: presentation, installed: Actions.installed)
                populate(menu, entries, selection)
            }
        }
        if menuKind == .toolbarItemMenu {
            if !menu.items.isEmpty { menu.addItem(.separator()) }
            menu.addItem(withTitle: String(localized: "打开 Dextra"), action: #selector(openSettings), keyEquivalent: "").target = self
        }
        return menu.items.isEmpty ? nil : menu
    }

    private func populate(_ menu: NSMenu, _ entries: [MenuEntry], _ selection: Selection) {
        for entry in entries {
            let item = NSMenuItem(title: entry.title, action: nil, keyEquivalent: "")
            item.image = Actions.icon(for: entry.command, symbol: entry.symbol)
                ?? NSImage(systemSymbolName: entry.symbol, accessibilityDescription: nil)
            if let command = entry.command {
                nextTag += 1
                item.tag = nextTag
                actions[nextTag] = (command, selection)
                item.target = self
                item.action = #selector(performAction(_:))
            } else {
                let sub = NSMenu(title: entry.title)
                populate(sub, entry.children, selection)
                item.submenu = sub
            }
            menu.addItem(item)
        }
    }

    // Finder invokes selectors on an XPC queue. Snapshot the command before hopping to AppKit.
    @objc private func performAction(_ item: NSMenuItem) {
        guard let (command, selection) = actionLock.withLock({ actions.removeValue(forKey: item.tag) }) else { return }
        Task { @MainActor in
            do { _ = try await Actions.run(command, on: selection) }
            catch let needed as FolderAccessNeeded { await Self.requestAccess(to: needed.folder) }
            catch { await Self.show(error) }
        }
    }

    @MainActor private static func requestAccess(to folder: URL) async {
        let agreed = await modal {
            let alert = NSAlert()
            alert.messageText = String(localized: "先允许 Dextra 使用这个文件夹")
            alert.informativeText = String(localized: "macOS 要求你亲自选一次。选个人文件夹，以后里面的文件夹都不再询问。")
            alert.addButton(withTitle: String(localized: "去选择…"))
            alert.addButton(withTitle: String(localized: "取消"))
            alert.window.level = .floating
            return alert.runModal() == .alertFirstButtonReturn
        }
        guard agreed, let host = Actions.host else { return }
        FolderGrants().want(folder)
        do { _ = try await NSWorkspace.shared.openApplication(at: host, configuration: .init()) }
        catch { await show(error) }
    }

    @MainActor private static func show(_ error: Error) async {
        let alert = NSAlert(error: error)
        // The extension is not the active app, so a normal window can open behind Finder.
        alert.window.level = .floating
        _ = await modal { alert.runModal() }
    }

    @objc private func openSettings() {
        guard let host = Actions.host else { return }
        Task { @MainActor in
            do { _ = try await NSWorkspace.shared.openApplication(at: host, configuration: .init()) }
            catch { await Self.show(error) }
        }
    }
}
