import Foundation

/// One snapshot per menu. A click on empty space must ignore a stale Finder selection.
struct Selection {
    let context: Context
    let urls: [URL]
    let destination: URL?

    init?(items: [URL], background: URL? = nil) {
        guard let first = items.first else {
            guard let background, background.isFileURL else { return nil }
            context = .background
            urls = [background]
            destination = background
            return
        }
        guard items.allSatisfy(\.isFileURL) else { return nil }
        urls = items
        if items.count == 1, Self.directory(first) {
            context = .folder
            destination = first
        } else {
            context = items.count > 1 ? .multiple : .file
            let parent = first.deletingLastPathComponent()
            destination = items.allSatisfy { $0.deletingLastPathComponent().path == parent.path } ? parent : nil
        }
    }

    private static func directory(_ url: URL) -> Bool {
        guard url.hasDirectoryPath else { return false }
        if ["app", "pages", "numbers", "key", "xcodeproj", "xcworkspace", "rtfd"].contains(url.pathExtension.lowercased()) {
            return false
        }
        return true
    }

    func isFolder(_ url: URL) -> Bool {
        context == .background || Self.directory(url)
    }

    var foldersForOpening: [URL] {
        var paths = Set<String>()
        return urls.compactMap { url in
            let folder = isFolder(url) ? url : url.deletingLastPathComponent()
            return paths.insert(folder.standardizedFileURL.path).inserted ? folder : nil
        }
    }

    var commonParent: URL {
        if context == .multiple, let destination { return destination }
        var root = urls[0].deletingLastPathComponent()
        for url in urls.dropFirst() {
            let components = url.deletingLastPathComponent().pathComponents
            while !components.starts(with: root.pathComponents) && root.path != "/" {
                root.deleteLastPathComponent()
            }
        }
        return root
    }

    private static let relativeLinkCharacters = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._~/"))

    func text(_ format: CopyFormat) throws -> String {
        if format == .json {
            let encoder = JSONEncoder()
            encoder.outputFormatting = .withoutEscapingSlashes
            let data = try encoder.encode(urls.map(\.path))
            return String(decoding: data, as: UTF8.self)
        }
        let skip = format == .checklist || format == .relative ? commonParent.pathComponents.count : 0
        return urls.map { url in
            switch format {
            case .path: return url.path
            case .name: return url.lastPathComponent
            case .stem: return url.deletingPathExtension().lastPathComponent
            case .url: return url.absoluteString
            case .shell: return "'" + url.path.replacingOccurrences(of: "'", with: "'\\''") + "'"
            case .markdown: return Self.markdown(url.lastPathComponent, link: url.absoluteString)
            case .relative, .checklist:
                let relative = url.pathComponents.dropFirst(skip).joined(separator: "/")
                if format == .relative { return relative.isEmpty ? "." : relative }
                let link = relative.addingPercentEncoding(withAllowedCharacters: Self.relativeLinkCharacters) ?? ""
                return "- [ ] " + Self.markdown(url.lastPathComponent, link: "./" + link)
            case .json: return ""
            }
        }.joined(separator: format == .shell ? " " : "\n")
    }

    private static func markdown(_ name: String, link: String) -> String {
        let title = name.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "[", with: "\\[").replacingOccurrences(of: "]", with: "\\]")
            .replacingOccurrences(of: "\n", with: " ").replacingOccurrences(of: "\r", with: " ")
        let target = link.replacingOccurrences(of: "(", with: "%28").replacingOccurrences(of: ")", with: "%29")
        return "[\(title)](\(target))"
    }

    /// Hides every item, or shows every item when the first one is hidden. Returns true after hiding.
    func toggleHidden() throws -> Bool {
        guard !urls.contains(where: { $0.lastPathComponent.hasPrefix(".") }) else {
            throw LeafError("名称以点开头的项目始终隐藏。要显示它，请先重命名。")
        }
        var first = urls[0]
        first.removeAllCachedResourceValues()
        var values = URLResourceValues()
        values.isHidden = try first.resourceValues(forKeys: [.isHiddenKey]).isHidden != true
        for var url in urls { try url.setResourceValues(values) }
        return values.isHidden == true
    }

    /// The first item that must not be deleted: the disk, a volume, an app or account folder, or a standard folder in one.
    var protected: URL? {
        let standard: Set = ["Desktop", "Documents", "Downloads", "Library", "Movies", "Music", "Pictures", "Public"]
        return urls.first {
            let parts = $0.standardizedFileURL.pathComponents
            return parts.count <= 3 || parts.count == 4 && parts[1] == "Users" && standard.contains(parts[3])
        }
    }

    /// Removes every item for good. A link is removed, not what it points to.
    func delete() throws {
        guard context != .background, protected == nil else { throw LeafError("这个位置不能直接删除。") }
        for (done, url) in urls.enumerated() {
            do { try FileManager.default.removeItem(at: url) } catch {
                throw done > 0
                    ? LeafError("无法删除「\(url.lastPathComponent)」：\(error.localizedDescription)\n前 \(done) 项已经删除。")
                    : LeafError("无法删除「\(url.lastPathComponent)」：\(error.localizedDescription)")
            }
        }
    }

    func note() throws -> Draft {
        guard destination != nil else { throw LeafError("请选取同一文件夹中的项目。") }
        let stem = urls[0].deletingPathExtension().lastPathComponent
        let title = urls.count == 1 ? String(localized: "\(stem) 笔记") : String(localized: "文件清单")
        return Draft(filename: title + ".md", content: "# \(title)\n\n\(try text(.checklist))\n\n## \(String(localized: "备注"))\n\n")
    }
}

enum CopyFormat: String, CaseIterable {
    case path, name, stem, shell, relative, url, markdown, checklist, json

    var title: String {
        switch self {
        case .path: String(localized: "完整路径")
        case .name: String(localized: "文件名")
        case .stem: String(localized: "名称（不含扩展名）")
        case .shell: String(localized: "Shell 参数")
        case .relative: String(localized: "相对路径")
        case .url: String(localized: "文件 URL")
        case .markdown: String(localized: "Markdown 链接")
        case .checklist: String(localized: "Markdown 清单")
        case .json: String(localized: "JSON 数组")
        }
    }

    var symbol: String {
        switch self {
        case .path, .url: "link"
        case .name, .stem: "tag"
        case .shell: "terminal"
        case .relative: "point.topleft.down.to.point.bottomright.curvepath"
        case .markdown: "link.badge.plus"
        case .checklist: "checklist"
        case .json: "curlybraces"
        }
    }
}
