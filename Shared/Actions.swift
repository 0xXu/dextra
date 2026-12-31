import AppKit

/// Shows a dialog without stopping the main queue.
/// Finder asks the extension for menus on that queue. A modal loop started from a main-actor task
/// blocks it, and every Dextra item disappears from Finder until the dialog closes.
@MainActor func modal<T: Sendable>(_ body: @escaping @MainActor () -> T) async -> T {
    await withCheckedContinuation { done in
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                NSApp.activate()
                done.resume(returning: body())
            }
        }
    }
}

@MainActor
enum Actions {
    nonisolated static func installed(_ id: String) -> Bool {
        NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) != nil
    }

    /// The app's own icon for "open with" entries and the mark for the Dextra submenu. Nil means a system symbol.
    nonisolated static func icon(for command: Command?, symbol: String) -> NSImage? {
        if symbol == Mark.symbol { return Mark.template(12, in: 16) }
        guard case .open(let id, _) = command,
              let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return nil }
        return .bitmap(16) { _ in
            NSWorkspace.shared.icon(forFile: app.path).draw(in: NSRect(x: 0, y: 0, width: 16, height: 16))
        }
    }

    static func run(_ command: Command, on selection: Selection) async throws -> String? {
        switch command {
        case .copy(let format):
            let value = try selection.text(format)
            let board = NSPasteboard.general
            board.clearContents()
            guard board.setString(value, forType: .string) else { throw LeafError("写入剪贴板失败，请重试。") }
            return String(localized: "已复制\(format.title)")
        case .create, .named, .clipboard, .note:
            guard let folder = selection.destination else { throw LeafError("无法确定新建文件的位置。") }
            let draft: Draft
            var clipboard: ClipboardFile?
            if case .create(let template) = command {
                draft = try template.render(in: folder)
            } else if case .named(let templates) = command {
                guard !templates.isEmpty else { throw LeafError("请先启用一个文件模板。") }
                guard let edited = try await modal({ Result { try CreationDialog(in: folder, templates: templates).run() } }).get() else { return nil }
                draft = edited
            } else if case .clipboard = command {
                let snapshot = try await ClipboardFile.read(.general)
                guard let edited = try await modal({ Result { try CreationDialog(in: folder, clipboard: snapshot).run() } }).get() else { return nil }
                draft = edited
                clipboard = snapshot
            } else {
                draft = try selection.note()
            }
            guard try await access([folder], FileManager.default.isWritableFile) else { return nil }
            // The authorization panel may have been open while the clipboard changed.
            try clipboard?.check(.general)
            let result = try draft.write(in: folder)
            NSWorkspace.shared.activateFileViewerSelecting([result])
            return String(localized: "已新建 \(result.lastPathComponent)")
        case .terminal(let id):
            guard let folder = selection.destination else { throw LeafError("无法确定终端的工作目录。") }
            guard try await launch(app(id), urls: [folder], foldersOnly: true) else { return nil }
        case .open(let id, let folders):
            guard try await launch(app(id), urls: folders ? selection.foldersForOpening : selection.urls, foldersOnly: folders) else { return nil }
        case .visit(let folder):
            try visit(folder)
        case .airdrop:
            // Sharing services do not run inside an extension, so the app sends the files.
            if let host { return try await launch(host, urls: selection.urls, foldersOnly: false) ? String(localized: "已打开") : nil }
            guard try await access(selection.urls, FileManager.default.isReadableFile) else { return nil }
            guard let service = NSSharingService(named: .sendViaAirDrop), service.canPerform(withItems: selection.urls) else {
                throw LeafError("隔空投送现在不可用。请检查 Wi-Fi 和蓝牙是否已打开。")
            }
            NSApp.activate()
            service.perform(withItems: selection.urls)
            return nil
        case .visibility:
            guard try await access(selection.urls, FileManager.default.isWritableFile) else { return nil }
            return try selection.toggleHidden() ? String(localized: "已隐藏") : String(localized: "已取消隐藏")
        case .delete:
            if let item = selection.protected { throw LeafError("「\(item.lastPathComponent)」是系统或个人文件夹，不能直接删除。") }
            guard try await access(selection.urls.map { $0.deletingLastPathComponent() }, FileManager.default.isWritableFile),
                  await confirmDeletion(selection.urls) else { return nil }
            try selection.delete()
            return String(localized: "已删除 \(selection.urls.count) 项")
        }
        return String(localized: "已打开")
    }

    /// Always asks. Return does nothing and Escape cancels, so only a deliberate click deletes.
    private static func confirmDeletion(_ urls: [URL]) async -> Bool {
        await modal {
            let alert = NSAlert()
            alert.alertStyle = .critical
            alert.messageText = urls.count == 1 ? String(localized: "直接删除「\(urls[0].lastPathComponent)」？") : String(localized: "直接删除这 \(urls.count) 项？")
            let names = urls.count == 1 ? "" : urls.prefix(5).map { "· " + $0.lastPathComponent }.joined(separator: "\n")
                + (urls.count > 5 ? String(localized: "\n以及另外 \(urls.count - 5) 项") : "") + "\n\n"
            alert.informativeText = names + String(localized: "不会移到废纸篓，删除后无法恢复。文件夹会连同里面的内容一起删除。")
            alert.addButton(withTitle: String(localized: "取消"))
            let delete = alert.addButton(withTitle: String(localized: "删除"))
            delete.hasDestructiveAction = true
            alert.window.level = .floating
            return alert.runModal() == .alertSecondButtonReturn
        }
    }

    static func visit(_ folder: URL) throws {
        guard folder.isFileURL, folder.hasDirectoryPath,
              NSWorkspace.shared.selectFile(nil, inFileViewerRootedAtPath: folder.path) else {
            throw LeafError("访达无法打开这个目录。请检查它是否已移动或磁盘尚未连接。")
        }
    }

    /// The app that contains this extension. Nil in the app itself.
    nonisolated static var host: URL? {
        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "appex" else { return nil }
        return bundle.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    }

    private static func app(_ id: String) throws -> URL {
        guard let app = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
            throw LeafError("未找到指定应用，请检查「常用应用」设置。")
        }
        return app
    }

    private static func launch(_ app: URL, urls: [URL], foldersOnly: Bool) async throws -> Bool {
        // LaunchServices refuses a document that this sandboxed process cannot read itself.
        guard try await access(urls, FileManager.default.isReadableFile) else { return false }
        if foldersOnly {
            for folder in urls {
                guard try folder.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                    throw LeafError("目标不是可用的文件夹。")
                }
            }
        }
        _ = try await NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: .init())
        return true
    }

    /// Makes sure every item is within reach. The app asks for a missing folder. Returns false when the user cancels.
    private static func access(_ urls: [URL], _ allowed: (String) -> Bool) async throws -> Bool {
        let grants = FolderGrants()
        for url in urls where !allowed(url.path) {
            if host == nil { grants.activate() } else { grants.adopt() }
            if allowed(url.path) { continue }
            let folder = url.hasDirectoryPath ? url : url.deletingLastPathComponent()
            guard host == nil else { throw FolderAccessNeeded(folder: folder) }
            guard try await modal({ Result { try grants.ask(for: folder) } }).get() else { return false }
            guard allowed(url.path) else { throw LeafError("「\(url.lastPathComponent)」不可用，操作未执行。请检查它的权限。") }
        }
        return true
    }
}
