import AppKit

@MainActor
final class CreationDialog: NSObject, NSTextFieldDelegate {
    private let drafts: [Draft]
    private let alert = NSAlert()
    private let picker = NSPopUpButton(frame: .zero, pullsDown: false)
    private let name = NSTextField()
    private let suffix = NSTextField(labelWithString: "")
    private let preview = NSTextField(wrappingLabelWithString: "")
    private let hint = NSTextField(wrappingLabelWithString: "")
    private var selected: Draft { drafts[picker.indexOfSelectedItem] }

    convenience init(in folder: URL, templates: [FileTemplate]) {
        let variables = Draft.variables(in: folder)
        self.init(in: folder, drafts: templates.map { $0.proposal(variables: variables) }, titles: templates.map(\.title))
    }

    convenience init(in folder: URL, clipboard: ClipboardFile) {
        self.init(in: folder, drafts: clipboard.drafts, titles: nil)
    }

    private init(in folder: URL, drafts: [Draft], titles: [String]?) {
        self.drafts = drafts
        super.init()
        alert.messageText = titles == nil ? String(localized: "从剪贴板新建") : String(localized: "新建并命名")
        alert.addButton(withTitle: String(localized: "新建"))
        alert.addButton(withTitle: String(localized: "取消")).keyEquivalent = "\u{1b}"
        for (i, draft) in drafts.enumerated() {
            let format = draft.suffix == ".md" ? "Markdown" : (draft.png == nil ? String(localized: "纯文本 · TXT") : String(localized: "图像 · PNG"))
            picker.menu?.addItem(withTitle: titles?[i] ?? format, action: nil, keyEquivalent: "")
        }
        picker.selectItem(at: 0)
        picker.isEnabled = drafts.count > 1
        picker.target = self
        picker.action = #selector(didChoose)
        picker.cell?.lineBreakMode = .byTruncatingMiddle
        let label = titles == nil ? String(localized: "格式") : String(localized: "dialog.template", defaultValue: "模板")
        picker.setAccessibilityLabel(label)
        name.delegate = self
        name.placeholderString = String(localized: "文件名")
        name.setAccessibilityLabel(String(localized: "文件名"))
        name.setContentHuggingPriority(.defaultLow, for: .horizontal)
        name.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        suffix.textColor = .secondaryLabelColor
        suffix.lineBreakMode = .byTruncatingMiddle
        let filename = NSStackView(views: [name, suffix])
        filename.spacing = 4
        let location = NSTextField(labelWithString: folder.path)
        location.lineBreakMode = .byTruncatingMiddle
        location.toolTip = folder.path
        preview.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        preview.maximumNumberOfLines = 3
        preview.lineBreakMode = .byTruncatingTail
        hint.font = .systemFont(ofSize: 12)
        let sample: NSView
        if let png = drafts.first?.png, let image = NSImage(data: png) {
            let view = NSImageView(image: image)
            view.imageScaling = .scaleProportionallyDown
            view.imageAlignment = .alignLeft
            view.setAccessibilityLabel(String(localized: "待保存图片"))
            sample = view
        } else {
            sample = preview
        }
        let grid = NSGridView(views: [
            [NSTextField(labelWithString: label), picker],
            [NSTextField(labelWithString: String(localized: "名称")), filename],
            [NSTextField(labelWithString: String(localized: "位置")), location],
            [NSTextField(labelWithString: String(localized: "预览")), sample],
            [NSGridCell.emptyContentView, hint]
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .fill
        grid.column(at: 1).width = 312
        grid.rowSpacing = 10
        grid.row(at: 3).height = 54
        grid.row(at: 4).height = 34
        grid.row(at: 3).yPlacement = .fill
        grid.frame.size = grid.fittingSize
        alert.accessoryView = grid
        alert.window.level = .floating
        alert.window.initialFirstResponder = name
        didChoose()
    }

    @objc private func didChoose() {
        // Changing the clipboard format keeps the name the user has typed.
        if name.stringValue.isEmpty || !selected.variables.isEmpty {
            name.stringValue = selected.stem
        }
        suffix.stringValue = selected.suffix
        updatePreview()
    }

    func controlTextDidChange(_ notification: Notification) { updatePreview() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        switch selector {
        case #selector(NSResponder.insertNewline(_:)): alert.buttons[0].performClick(nil)
        case #selector(NSResponder.cancelOperation(_:)): alert.buttons[1].performClick(nil)
        default: return false
        }
        return true
    }

    private func updatePreview() {
        do {
            let draft = try selected.renamed(name.stringValue)
            let text = draft.text(for: draft.filename)
            preview.stringValue = OfficeFile(filename: draft.filename)?.blank ?? (text.isEmpty ? String(localized: "空文件") : String(text.prefix(240)))
            hint.stringValue = String(localized: "同名时自动追加编号，保留原文件。")
            hint.textColor = .secondaryLabelColor
            alert.buttons[0].isEnabled = true
        } catch {
            preview.stringValue = ""
            hint.stringValue = error.localizedDescription
            hint.textColor = .systemRed
            alert.buttons[0].isEnabled = false
        }
    }

    func run() throws -> Draft? {
        guard alert.runModal() == .alertFirstButtonReturn else { return nil }
        return try selected.renamed(name.stringValue)
    }
}
