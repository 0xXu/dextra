import Foundation

struct LeafError: LocalizedError {
    let errorDescription: String?
    init(_ message: String.LocalizationValue) { errorDescription = String(localized: message) }
}

/// Office files are archives, so they cannot come from template text. These start from a bundled blank file.
enum OfficeFile: String {
    case docx, xlsx, pptx

    init?(filename: String) { self.init(rawValue: (filename as NSString).pathExtension.lowercased()) }

    var blank: String {
        switch self {
        case .docx: String(localized: "空白 Word 文档")
        case .xlsx: String(localized: "空白 Excel 表格")
        case .pptx: String(localized: "空白 PowerPoint 演示")
        }
    }

    func data() throws -> Data {
        guard let url = Bundle(for: Token.self).url(forResource: "blank", withExtension: rawValue) else {
            throw LeafError("应用缺少\(blank)，请重新安装 Dextra。")
        }
        return try Data(contentsOf: url)
    }

    private final class Token {}
}

struct FileTemplate: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var filename: String
    var content = ""
    var enabled = true
    var pinned: Bool?
    var creationTitle: String { title.first?.isASCII == true ? String(localized: "新建 \(title)") : String(localized: "新建\(title)") }

    // Fixed identifiers: every process that upgrades older settings must add the same templates.
    static let office = [
        FileTemplate(id: UUID(uuidString: "D0C00000-0000-4000-8000-000000000001")!, title: String(localized: "Word 文档"), filename: String(localized: "未命名.docx")),
        FileTemplate(id: UUID(uuidString: "D0C00000-0000-4000-8000-000000000002")!, title: String(localized: "Excel 表格"), filename: String(localized: "未命名.xlsx")),
        FileTemplate(id: UUID(uuidString: "D0C00000-0000-4000-8000-000000000003")!, title: String(localized: "PowerPoint 演示"), filename: String(localized: "未命名.pptx"))
    ]

    static let presets = office + [
        FileTemplate(title: String(localized: "纯文本"), filename: String(localized: "未命名.txt")),
        FileTemplate(title: "Markdown", filename: String(localized: "未命名.md"), content: "# {{name}}\n\n"),
        FileTemplate(title: String(localized: "会议记录"), filename: String(localized: "{{date}} 会议记录.md"),
                     content: String(localized: "# {{folder}} · 会议记录\n\n{{date}} {{time}}\n\n## 讨论\n\n- \n\n## 待办\n\n- [ ] \n")),
        FileTemplate(title: "JSON", filename: String(localized: "数据.json"), content: "{\n  \n}\n"),
        FileTemplate(title: "Swift", filename: "Untitled.swift", content: "import Foundation\n\n"),
        FileTemplate(title: "CSV", filename: String(localized: "表格.csv"), content: String(localized: "名称,日期,备注\n"))
    ]

    func validate() throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, title.count <= 50,
              title.rangeOfCharacter(from: .controlCharacters) == nil else {
            throw LeafError("请在一行内输入 1 至 50 个字符的菜单标题。")
        }
        guard !filename.contains("{{name}}") else { throw LeafError("{{name}} 只能用于正文。") }
        try Draft.validate(Draft.expand(filename, ["date": "2000-01-01", "time": "12-00", "folder": "Example"]))
    }

    func render(in directory: URL, now: Date = .now) throws -> Draft {
        let draft = proposal(variables: Draft.variables(in: directory, now: now))
        try Draft.validate(draft.filename)
        return draft
    }

    func proposal(variables: [String: String]) -> Draft {
        Draft(filename: Draft.expand(filename, variables), content: content, variables: variables)
    }
}

struct Draft {
    var filename: String
    let content: String
    var variables: [String: String] = [:]
    var png: Data?

    static func variables(in directory: URL, now: Date = .now) -> [String: String] {
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.dateFormat = "yyyy-MM-dd"
        let today = date.string(from: now)
        date.dateFormat = "HH-mm"
        let time = date.string(from: now)
        return ["date": today, "time": time, "folder": directory.lastPathComponent]
    }

    var stem: String { (filename as NSString).deletingPathExtension }
    var suffix: String {
        let ext = (filename as NSString).pathExtension
        return ext.isEmpty ? "" : "." + ext
    }

    func renamed(_ stem: String) throws -> Draft {
        try Self.validate(stem)
        var draft = self
        draft.filename = stem + suffix
        try Self.validate(draft.filename)
        return draft
    }

    func text(for leaf: String) -> String {
        guard !variables.isEmpty else { return content }
        var values = variables
        values["name"] = (leaf as NSString).deletingPathExtension
        return Self.expand(content, values)
    }

    fileprivate static func expand(_ source: String, _ values: [String: String]) -> String {
        source.replacing(/\{\{(date|time|folder|name)\}\}/) { match in
            values[String(match.1)] ?? String(match.0)
        }
    }

    static func validate(_ name: String) throws {
        guard name != ".", name != "..", !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !name.contains("/"), !name.contains(":"), name.rangeOfCharacter(from: .controlCharacters) == nil,
              name.utf8.count <= 255 else { throw LeafError("请输入单个有效文件名，不能包含斜杠、冒号或控制字符，长度不超过 255 字节。") }
    }

    func write(in directory: URL) throws -> URL {
        guard directory.isFileURL else { throw LeafError("请选择本地文件夹。") }
        try Self.validate(filename)
        let base = stem, ext = suffix
        let fixed = try png ?? OfficeFile(filename: filename)?.data() ?? (variables.isEmpty ? Data(content.utf8) : nil)
        for index in 1...1000 {
            let leaf = index == 1 ? filename : "\(base) \(index)\(ext)"
            try Self.validate(leaf)
            let target = directory.appendingPathComponent(leaf, isDirectory: false)
            do {
                // Exclusive creation also protects against a second Finder process winning the race.
                let data = fixed ?? Data(text(for: leaf).utf8)
                try data.write(to: target, options: .withoutOverwriting)
                return target
            } catch CocoaError.fileWriteFileExists { continue }
        }
        throw LeafError("同名文件过多，请更换模板中的文件名。")
    }
}
