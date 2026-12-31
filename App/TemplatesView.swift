import SwiftUI

struct TemplateList: View {
    @Binding var settings: MenuSettings
    @State private var draft: FileTemplate?
    @State private var removing: FileTemplate?
    @State private var dropTarget: UUID?
    private var motion = Motion()

    init(settings: Binding<MenuSettings>) { _settings = settings }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Heading(title: "文件模板", caption: "点开编辑，拖动排序。图钉让模板直接出现在「新建文件」前面。") {
                Button { draft = FileTemplate(title: "", filename: "") } label: { Label("添加模板", systemImage: "plus") }
                    .buttonStyle(MarkerButtonStyle())
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 196, maximum: 280), spacing: 16)], spacing: 16) {
                    ForEach($settings.templates) { $template in
                        TemplateCard(template: $template, targeted: dropTarget == template.id,
                                     edit: { draft = template }, remove: { removing = template },
                                     move: { step in move(template.id, by: step) },
                                     canMove: (settings.templates.first?.id != template.id, settings.templates.last?.id != template.id))
                            .draggable(template.id.uuidString)
                            .dropDestination(for: String.self) { ids, _ in
                                dropTarget = nil
                                guard let from = settings.templates.firstIndex(where: { $0.id.uuidString == ids.first }),
                                      let to = settings.templates.firstIndex(where: { $0.id == template.id }) else { return false }
                                settings.templates.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
                                return true
                            } isTargeted: { inside in
                                if inside { dropTarget = template.id } else if dropTarget == template.id { dropTarget = nil }
                            }
                            .transition(motion.reveal)
                    }
                }
                .padding(3)
                .animation(motion.settle, value: settings.templates.map(\.id))
                if settings.templates.isEmpty {
                    ContentUnavailableView("还没有模板", systemImage: "doc.badge.plus",
                                           description: Text("添加模板后，菜单中会出现「新建文件」。"))
                }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .sheet(item: $draft) { value in
            TemplateEditor(template: value) { updated in
                if let index = settings.templates.firstIndex(where: { $0.id == updated.id }) {
                    settings.templates[index] = updated
                } else { settings.templates.append(updated) }
            }
        }
        .confirmationDialog("删除「\(removing?.title ?? "")」模板？", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { value in
            Button("删除模板", role: .destructive) { settings.templates.removeAll { $0.id == value.id } }
        } message: { _ in Text("不会删除已创建的文件。") }
    }

    private func move(_ id: UUID, by step: Int) {
        guard let index = settings.templates.firstIndex(where: { $0.id == id }),
              settings.templates.indices.contains(index + step) else { return }
        settings.templates.swapAt(index, index + step)
    }
}

/// A template looks like the file it creates. The sheet lifts under the pointer.
private struct TemplateCard: View {
    @Binding var template: FileTemplate
    let targeted: Bool
    let edit: () -> Void
    let remove: () -> Void
    let move: (Int) -> Void
    let canMove: (back: Bool, forward: Bool)
    @State private var hovered = false
    private var motion = Motion()

    init(template: Binding<FileTemplate>, targeted: Bool, edit: @escaping () -> Void, remove: @escaping () -> Void,
         move: @escaping (Int) -> Void, canMove: (back: Bool, forward: Bool)) {
        _template = template
        self.targeted = targeted
        self.edit = edit
        self.remove = remove
        self.move = move
        self.canMove = canMove
    }

    private var pinned: Bool { template.pinned == true }

    var body: some View {
        VStack(spacing: 0) {
            Button(action: edit) {
                ZStack(alignment: .bottom) {
                    Color.desk
                    preview
                        .font(.system(size: 8, design: .monospaced)).lineSpacing(2)
                        .foregroundStyle(Color.markerInk.opacity(0.75))
                        .padding(10)
                        .frame(width: 116, height: 112, alignment: .topLeading)
                        .background(.white, in: .rect(topLeadingRadius: 5, topTrailingRadius: 5))
                        .shadow(color: .black.opacity(0.16), radius: 5, y: 2)
                        .rotationEffect(.degrees(hovered && !motion.reduced ? 3 : 0), anchor: .bottomLeading)
                        .offset(y: hovered && !motion.reduced ? 2 : 10)
                }
                .frame(height: 122).clipped()
                .opacity(template.enabled ? 1 : 0.45)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel("编辑\(template.title)")
            .overlay(alignment: .topTrailing) { pin.padding(8) }
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(template.title).font(.system(size: 13, weight: .semibold))
                    Text(template.filename).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
                }
                .lineLimit(1).truncationMode(.middle)
                .opacity(template.enabled ? 1 : 0.55)
                Spacer(minLength: 0)
                Menu { actions } label: { Image(systemName: "ellipsis").frame(width: 20, height: 22).contentShape(Rectangle()) }
                    .menuStyle(.button).buttonStyle(QuietButtonStyle(radius: 6)).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("\(template.title)的更多操作")
                Toggle("启用\(template.title)", isOn: $template.enabled)
                    .toggleStyle(.switch).controlSize(.mini).labelsHidden()
            }
            .padding(.horizontal, 12).frame(height: 54)
        }
        .clipShape(.rect(cornerRadius: 12)).card()
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.marker, lineWidth: targeted ? 3 : 0))
        .contextMenu { actions }
        .onHover { hovered = $0 }
        .animation(motion.pop, value: hovered)
        .animation(motion.fade, value: template.enabled)
        .animation(motion.fade, value: targeted)
    }

    @ViewBuilder private var preview: some View {
        if let office = OfficeFile(filename: template.filename) {
            Image(systemName: office.symbol).font(.system(size: 34, weight: .light)).foregroundStyle(office.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            Text(template.content.isEmpty ? " " : String(template.content.prefix(300)))
        }
    }

    private var pin: some View {
        let label = pinned ? String(localized: "取消置顶\(template.title)") : String(localized: "置顶\(template.title)")
        return Button { template.pinned = pinned ? nil : true } label: {
            Image(systemName: pinned ? "pin.fill" : "pin").font(.system(size: 12, weight: .medium))
                .foregroundStyle(pinned ? Color.markerInk : .secondary)
                .frame(width: 26, height: 26)
                .background(pinned ? Color.marker : Color.surface.opacity(0.85), in: .circle)
                .rotationEffect(.degrees(pinned || motion.reduced ? 0 : 35))
                .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                .contentShape(Circle())
        }
        .buttonStyle(.plain).disabled(!template.enabled)
        .animation(motion.pop, value: pinned)
        .help(label).accessibilityLabel(label).accessibilityAddTraits(pinned ? .isSelected : [])
    }

    @ViewBuilder private var actions: some View {
        Button("编辑…", action: edit)
        Button("前移") { move(-1) }.disabled(!canMove.back)
        Button("后移") { move(1) }.disabled(!canMove.forward)
        Divider()
        Button("删除…", role: .destructive, action: remove)
    }
}

private extension OfficeFile {
    var symbol: String {
        switch self {
        case .docx: "doc.text"
        case .xlsx: "tablecells"
        case .pptx: "play.rectangle"
        }
    }

    var color: Color {
        switch self {
        case .docx: Color(red: 0.17, green: 0.34, blue: 0.67)
        case .xlsx: Color(red: 0.13, green: 0.45, blue: 0.27)
        case .pptx: Color(red: 0.78, green: 0.27, blue: 0.15)
        }
    }
}

struct EditButtons: View {
    let title: String
    let edit: () -> Void
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: edit) { Image(systemName: "pencil").frame(width: 22, height: 24) }
                .help("编辑\(title)").accessibilityLabel("编辑\(title)")
            Button(action: remove) { Image(systemName: "trash").frame(width: 22, height: 24) }
                .help("移除\(title)").accessibilityLabel("移除\(title)")
        }
        .foregroundStyle(.secondary).buttonStyle(.borderless)
    }
}

private struct TemplateEditor: View {
    @State var template: FileTemplate
    let save: (FileTemplate) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(template.title.isEmpty ? "新模板" : "编辑模板").font(.title2.bold())
            LabeledContent("菜单标题") { TextField("例如：工作周报", text: $template.title).labelsHidden() }
            LabeledContent("文件名称") { TextField("例如：{{date}} 周报.md", text: $template.filename).labelsHidden() }
            if let office = OfficeFile(filename: template.filename.trimmingCharacters(in: .whitespacesAndNewlines)) {
                Text("新建的是\(office.blank)，没有初始文字。").foregroundStyle(.secondary)
            } else {
                Text("初始内容").fontWeight(.medium)
                TextEditor(text: $template.content).font(.system(.body, design: .monospaced))
                    .scrollContentBackground(.hidden).padding(8).frame(height: 164)
                    .background(Color.canvas, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.quaternary))
                    .accessibilityLabel("模板正文")
            }
            Text("文件名和正文支持 {{date}} 日期、{{time}} 时间、{{folder}} 文件夹名。正文还可用 {{name}} 插入最终文件名（不含扩展名）。")
                .foregroundStyle(.secondary).font(.callout).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
            if let error { Text(error).foregroundStyle(.red).font(.callout) }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    do {
                        template.title = template.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        template.filename = template.filename.trimmingCharacters(in: .whitespacesAndNewlines)
                        try template.validate()
                        save(template)
                        dismiss()
                    } catch { self.error = error.localizedDescription }
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .textFieldStyle(.roundedBorder).padding(26).frame(width: 520)
    }
}
