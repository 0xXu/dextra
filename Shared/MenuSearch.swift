import Foundation

struct SearchAction: Identifiable {
    let id: MenuEntry.ID
    let title: String
    let detail: String
    let symbol: String
    let command: Command

    static func catalog(_ settings: MenuSettings, for selection: Selection?, installed: (String) -> Bool) -> [Self] {
        let entries = settings.menu(for: selection, presentation: .search, installed: installed)
        var seen = Set<CopyFormat>()
        return entries.flatMap { $0.children.isEmpty ? [$0] : $0.children }.compactMap { item in
            guard let command = item.command else { return nil }
            var title = item.title
            let detail: String
            switch command {
            case .create(let template):
                title = template.title
                detail = String(localized: "模板 · \(template.filename)")
            case .visit(let url):
                if settings.favorites.count == 1 { title = settings.favorites[0].name }
                detail = String(localized: "常用目录 · \(url.path)")
            case .copy(let format):
                guard seen.insert(format).inserted else { return nil }
                detail = String(localized: "复制为 · \(format.title)")
            case .open(let id, _): detail = String(localized: "常用应用 · \(id)")
            case .named: detail = String(localized: "选择模板并预览内容")
            case .clipboard: detail = String(localized: "TXT、Markdown 或 PNG")
            case .terminal: detail = String(localized: "在目标文件夹中打开")
            case .airdrop: detail = String(localized: "发送到附近的 Apple 设备")
            case .delete: detail = String(localized: "不进废纸篓，确认后无法恢复")
            case .visibility: detail = String(localized: "切换项目在访达中的隐藏状态")
            case .note: detail = String(localized: "在原文件旁创建 Markdown 笔记")
            }
            return Self(id: item.id, title: title, detail: detail, symbol: item.symbol, command: command)
        }
    }

    static func matches(_ query: String, in actions: [Self]) -> [Self] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return actions }
        var exact = [Self](), prefix = [Self](), other = [Self]()
        for action in actions {
            let name = action.title.lowercased()
            if name == needle { exact.append(action) }
            else if name.hasPrefix(needle) { prefix.append(action) }
            else if name.contains(needle) || action.detail.localizedStandardContains(needle) { other.append(action) }
        }
        return exact + prefix + other
    }
}
