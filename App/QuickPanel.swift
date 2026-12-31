import SwiftUI

struct QuickPanel: View {
    @Bindable var session: Session
    let settings: MenuSettings
    @State private var targeted = false
    private var motion = Motion()

    init(session: Session, settings: MenuSettings) {
        self.session = session
        self.settings = settings
    }

    var body: some View {
        ZStack {
            if let selection = Selection(items: session.urls) {
                HStack(alignment: .top, spacing: 18) {
                    SelectionColumn(session: session, selection: selection, choose: choose,
                                    entries: settings.menu(for: selection, presentation: .expanded, installed: Actions.installed)
                                        // The list on the right already covers every format.
                                        .filter { $0.id != .action(.formats) })
                        .frame(width: 310)
                    CopyList(session: session, selection: selection)
                }
                .overlay {
                    if targeted { Color.clear.modifier(DropArea(targeted: true)).allowsHitTesting(false) }
                }
                .transition(motion.reveal)
            } else {
                VStack(spacing: 12) {
                    BrandMark(size: 64, open: targeted)
                    Text(targeted ? "松开就好" : "把文件或文件夹拖到这里").font(.system(size: 20, weight: .bold)).padding(.top, 10)
                    Text("不启用访达扩展也能用。多选时可生成清单、相对路径和 JSON。").foregroundStyle(.secondary)
                    Button("选取文件…", action: choose).buttonStyle(MarkerButtonStyle()).padding(.top, 6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .modifier(DropArea(targeted: targeted))
                .transition(motion.reveal)
            }
        }
        .animation(motion.settle, value: session.urls.isEmpty)
        .contentShape(Rectangle())
        .dropDestination(for: URL.self) { dropped, _ in
            guard !dropped.isEmpty, dropped.allSatisfy(\.isFileURL) else { return false }
            session.urls = dropped
            return true
        } isTargeted: { targeted = $0 }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = true
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "选取")
        if panel.runModal() == .OK { session.urls = panel.urls }
    }
}

private struct SelectionColumn: View {
    let session: Session
    let selection: Selection
    let choose: () -> Void
    let entries: [MenuEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(session.urls.count) 个项目").font(.system(size: 16, weight: .bold))
                    Spacer()
                    Button("重选…", action: choose)
                    Button("清空") { session.urls = [] }
                }
                .controlSize(.small)
                ForEach(session.urls.prefix(4), id: \.self) { url in
                    HStack(spacing: 8) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 22, height: 22)
                        Text(url.lastPathComponent).font(.system(size: 13)).lineLimit(1).truncationMode(.middle)
                    }
                    .help(url.path)
                }
                if session.urls.count > 4 {
                    Text("还有 \(session.urls.count - 4) 个").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(14).frame(maxWidth: .infinity, alignment: .leading).card()
            Text("菜单操作").font(.system(size: 13, weight: .semibold)).padding(.leading, 4)
            ScrollView {
                VStack(spacing: 0) {
                    if entries.isEmpty { Text("此场景没有可用操作").foregroundStyle(.secondary).padding(10) }
                    ForEach(entries) { entry in
                        ActionButton(entry: entry, top: true) { session.run($0, selection) }
                    }
                }
                .padding(6)
            }
            .scrollBounceBehavior(.basedOnSize).card()
        }
    }
}

private struct ActionButton: View {
    let entry: MenuEntry
    var top = false
    let run: (Command) -> Void

    var body: some View {
        if let command = entry.command {
            if top {
                Button { run(command) } label: { label }.buttonStyle(QuietButtonStyle(radius: 7))
            } else {
                Button { run(command) } label: {
                    Label { Text(entry.title) } icon: { EntryIcon(command: entry.command, symbol: entry.symbol) }
                }
            }
        } else if top {
            Menu { children } label: { label }
                .menuStyle(.button).buttonStyle(QuietButtonStyle(radius: 7)).menuIndicator(.hidden)
        } else {
            Menu(entry.title) { children }
        }
    }

    private var children: some View {
        ForEach(entry.children) { ActionButton(entry: $0, run: run) }
    }

    private var label: some View {
        HStack(spacing: 10) {
            EntryIcon(command: entry.command, symbol: entry.symbol).frame(width: 20).accessibilityHidden(true)
            Text(entry.title).lineLimit(1).truncationMode(.middle)
            Spacer()
            if entry.command == nil { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary).accessibilityHidden(true) }
        }
        .font(.system(size: 13)).padding(.horizontal, 9).frame(height: 32).contentShape(Rectangle())
    }
}

/// Every format shows its result. One click copies it.
private struct CopyList: View {
    let session: Session
    let selection: Selection
    @State private var results: [CopyFormat: String] = [:]
    @State private var copied: CopyFormat?
    private var motion = Motion()

    init(session: Session, selection: Selection) {
        self.session = session
        self.selection = selection
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("复制为").font(.system(size: 16, weight: .bold))
                Text("点一行即可复制").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .padding(.leading, 4)
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(formats, id: \.self) { format in
                        Button {
                            copied = format
                            session.run(.copy(format), selection)
                        } label: { row(format) }
                            .buttonStyle(QuietButtonStyle())
                            .disabled(results[format] == nil)
                    }
                }
                .padding(6)
            }
            .scrollBounceBehavior(.basedOnSize).card()
        }
        .onChange(of: session.urls, initial: true) {
            copied = nil
            // ponytail: generated once per selection on the main actor; move to a task if huge selections stall.
            results = Dictionary(uniqueKeysWithValues: CopyFormat.allCases.compactMap { format in
                (try? selection.text(format)).map { (format, String($0.prefix(400))) }
            })
        }
        .onChange(of: session.message) { _, message in if message == nil { copied = nil } }
    }

    private var formats: [CopyFormat] {
        selection.context == .multiple ? [.checklist] + CopyFormat.allCases.filter { $0 != .checklist } : CopyFormat.allCases
    }

    private func row(_ format: CopyFormat) -> some View {
        let done = copied == format && session.message != nil
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(format.title).font(.system(size: 13, weight: .semibold))
                Text(verbatim: results[format] ?? String(localized: "无法生成")).font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(done ? AnyShapeStyle(Color.markerInk) : AnyShapeStyle(.secondary))
                    .lineLimit(selection.context == .multiple ? 3 : 1).truncationMode(.middle)
                    .multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            Image(systemName: done ? "checkmark" : "doc.on.doc").font(.system(size: 12, weight: .semibold))
                .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                .opacity(done ? 1 : 0.4).padding(.top, 2)
        }
        .foregroundStyle(done ? Color.markerInk : .primary)
        .padding(.horizontal, 12).padding(.vertical, 9)
        .background(done ? Color.marker : .clear, in: .rect(cornerRadius: 8))
        .animation(motion.pop, value: done)
        .contentShape(Rectangle())
    }
}
