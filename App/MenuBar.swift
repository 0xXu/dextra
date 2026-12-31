import AppKit
import FinderSync

/// The menu bar item. Its menu is built each time it opens, so folders and states are current.
@MainActor
final class MenuBar: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private unowned let session: Session

    init(session: Session) {
        self.session = session
        super.init()
        item.button?.image = Mark.template(14, in: 18)
        item.button?.setAccessibilityLabel("Dextra")
        item.menu = NSMenu()
        item.menu?.delegate = self
    }

    func remove() { NSStatusBar.system.removeStatusItem(item) }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !FIFinderSyncController.isExtensionEnabled {
            add(to: menu, String(localized: "启用访达扩展…"), "exclamationmark.circle") { $0.show(.settings) }
            menu.addItem(.separator())
        }
        let favorites = (try? MenuStore.shared.load())?.favorites ?? []
        if !favorites.isEmpty {
            menu.addItem(.sectionHeader(title: String(localized: "常用目录")))
            for folder in favorites {
                add(to: menu, folder.name, "folder") { $0.run(.visit(folder.url), Selection(items: [folder.url])!) }
            }
            menu.addItem(.separator())
        }
        add(to: menu, String(localized: "打开 Dextra"), "macwindow") { $0.show() }
        add(to: menu, String(localized: "快捷面板"), "tray.and.arrow.down") { $0.show(.quick) }
        add(to: menu, String(localized: "搜索操作…"), "magnifyingglass") { $0.show(); $0.searching = true }
        menu.addItem(.separator())
        add(to: menu, String(localized: "登录时打开"), nil) { $0.setLogin(!$0.opensAtLogin) }.state = session.opensAtLogin ? .on : .off
        add(to: menu, String(localized: "设置…"), "gearshape") { $0.show(.settings) }
        menu.addItem(.separator())
        add(to: menu, String(localized: "退出 Dextra"), nil) { _ in NSApp.terminate(nil) }
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ symbol: String?, action: @escaping (Session) -> Void) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: #selector(choose(_:)), keyEquivalent: "")
        item.target = self
        item.representedObject = action
        item.image = symbol.flatMap { NSImage(systemSymbolName: $0, accessibilityDescription: nil) }
        return item
    }

    @objc private func choose(_ item: NSMenuItem) {
        (item.representedObject as? (Session) -> Void)?(session)
    }
}
