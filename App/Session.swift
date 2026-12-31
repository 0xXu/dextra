import SwiftUI
import ServiceManagement

enum Page: Int, CaseIterable {
    case menu, templates, apps, favorites, quick, settings

    var title: String {
        switch self {
        case .menu: String(localized: "菜单")
        case .templates: String(localized: "模板")
        case .apps: String(localized: "应用")
        case .favorites: String(localized: "目录")
        case .quick: String(localized: "快捷面板")
        case .settings: String(localized: "设置")
        }
    }
}

/// Window state shared by the toolbar, menu bar commands, command palette and quick panel.
@MainActor @Observable
final class Session: NSObject, NSApplicationDelegate {
    var page = Page.menu {
        didSet { if page != oldValue { forward = page.rawValue > oldValue.rawValue } }
    }
    private(set) var forward = true
    var searching = false {
        didSet { if searching { guiding = false } }
    }
    private static let guideKey = "guideSeen"
    /// The first-run guide. Closing it in any way counts as seen.
    var guiding = !UserDefaults.standard.bool(forKey: guideKey) {
        didSet { if !guiding { UserDefaults.standard.set(true, forKey: Self.guideKey) } }
    }
    var urls: [URL] = []
    /// Increases when the window should open or come forward.
    private(set) var arrivals = 0
    private(set) var busy = false
    private(set) var message: String?
    var failure: String?
    private(set) var grants = FolderGrants().paths

    private static let menuBarKey = "showsMenuBar"
    @ObservationIgnored private var menuBar: MenuBar?
    var showsMenuBar = UserDefaults.standard.object(forKey: menuBarKey) as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(showsMenuBar, forKey: Self.menuBarKey)
            updateMenuBar()
            // Without the icon, a login launch would leave nothing to see.
            if !showsMenuBar, opensAtLogin { setLogin(false) }
        }
    }
    private(set) var login = SMAppService.mainApp.status
    var opensAtLogin: Bool { login == .enabled || login == .requiresApproval }

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.servicesProvider = self
        updateMenuBar()
        FolderGrants().activate()
        FolderGrants().publish()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
        let event = NSAppleEventManager.shared().currentAppleEvent
        if showsMenuBar, event?.eventID == AEEventID(kAEOpenApplication),
           event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue == OSType(keyAELaunchedAsLogInItem) {
            NSApp.setActivationPolicy(.accessory)
            DispatchQueue.main.async { NSApp.windows.filter(Self.isMain).forEach { $0.close() } }
        }
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        login = SMAppService.mainApp.status
        guard let folder = FolderGrants().takeWanted() else { return }
        if FileManager.default.isWritableFile(atPath: folder.path) { message = String(localized: "已允许，回访达再试一次") }
        else { DispatchQueue.main.async { self.allow(folder) } }
    }

    /// Asks for a folder the app and the Finder extension may use.
    func allow(_ folder: URL = FolderGrants.home) {
        do { if try FolderGrants().ask(for: folder) { message = String(localized: "已允许") } }
        catch { failure = error.localizedDescription }
        grants = FolderGrants().paths
    }

    func revoke(_ path: String) {
        FolderGrants().revoke(path)
        grants = FolderGrants().paths
    }

    /// The Finder extension opens files with Dextra to send them. Its document types have rank None, so Finder offers it to nobody else.
    func application(_ application: NSApplication, open urls: [URL]) {
        if let selection = Selection(items: urls.filter(\.isFileURL)) { run(.airdrop, selection) }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !showsMenuBar }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        show()
        return false
    }

    private func updateMenuBar() {
        if showsMenuBar { menuBar = menuBar ?? MenuBar(session: self) }
        else { menuBar?.remove(); menuBar = nil }
    }

    private static func isMain(_ window: NSWindow) -> Bool { window.identifier?.rawValue == "main" }

    /// The Dock icon comes and goes with the window.
    @objc private func windowWillClose(_ notification: Notification) {
        guard showsMenuBar, let window = notification.object as? NSWindow, Self.isMain(window) else { return }
        NSApp.setActivationPolicy(.accessory)
    }

    func show(_ page: Page? = nil) {
        if let page { self.page = page; guiding = false }
        searching = false
        NSApp.setActivationPolicy(.regular)
        arrivals += 1
        NSApp.activate()
    }

    func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch { failure = String(localized: "无法更改登录项：\(error.localizedDescription)") }
        login = SMAppService.mainApp.status
    }

    @objc func showSelection(_ board: NSPasteboard, userData: String?, error: AutoreleasingUnsafeMutablePointer<NSString?>) {
        guard let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
              !files.isEmpty, files.allSatisfy(\.isFileURL) else {
            error.pointee = String(localized: "请在访达中选取文件或文件夹。") as NSString
            return
        }
        urls = files
        show(.quick)
    }

    func notify(_ text: String) { message = text }
    func clearMessage() { message = nil }

    /// Runs a palette command. Asks for a folder when the selection cannot supply one.
    func execute(_ command: Command, on selection: Selection?) {
        var target = selection
        switch command {
        case .visit(let url):
            target = Selection(items: [], background: url)
        case .create, .named, .clipboard:
            if selection?.destination == nil { target = nil }
        default: break
        }
        if target == nil {
            let picker = NSOpenPanel()
            picker.canChooseDirectories = true
            picker.canChooseFiles = false
            picker.prompt = String(localized: "选取目标文件夹")
            guard picker.runModal() == .OK, let folder = picker.url else { return }
            target = Selection(items: [], background: folder)
            if urls.isEmpty { urls = [folder] }
        }
        if let target { run(command, target) }
    }

    func run(_ command: Command, _ selection: Selection) {
        guard !busy else { return }
        busy = true
        message = nil
        Task {
            defer { busy = false }
            do {
                message = try await Actions.run(command, on: selection)
                if message != nil { searching = false }
                grants = FolderGrants().paths
                if message != nil, case .delete = command { urls.removeAll(where: selection.urls.contains) }
            } catch {
                failure = error.localizedDescription
                // The alert needs a window.
                if !NSApp.windows.contains(where: { Self.isMain($0) && $0.isVisible }) { show() }
            }
        }
    }
}
