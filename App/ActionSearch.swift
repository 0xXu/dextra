import SwiftUI

struct ActionSearch: View {
    let actions: [SearchAction]
    let selection: Selection?
    let close: () -> Void
    let run: (Command) -> Void
    @State private var query = ""
    @State private var highlight: MenuEntry.ID?
    @FocusState private var focused: Bool
    private var motion = Motion()

    var body: some View {
        let results = SearchAction.matches(query, in: actions)
        let index = selectedIndex(in: results)
        let selected = results.isEmpty ? nil : results[index]
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索操作、模板或常用目录", text: $query)
                        .textFieldStyle(.plain).focused($focused)
                        .onSubmit {
                            // A focused text field can retain the submit closure from before an arrow key.
                            let current = SearchAction.matches(query, in: actions)
                            if !current.isEmpty { run(current[selectedIndex(in: current)].command) }
                        }
                        .onKeyPress(.downArrow) {
                            if index + 1 < results.count { highlight = results[index + 1].id }
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            if index > 0 { highlight = results[index - 1].id }
                            return .handled
                        }
                        .onExitCommand(perform: close)
                    if !query.isEmpty {
                        Button { query = ""; focused = true } label: { Image(systemName: "xmark.circle.fill") }
                            .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("清空搜索")
                    }
                    Text("\(results.count) 项").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                }
                .font(.system(size: 17)).padding(.horizontal, 18).frame(height: 54)
                Divider()
                if results.isEmpty {
                    ContentUnavailableView("没有匹配的操作", systemImage: "magnifyingglass",
                                           description: Text("试试模板名称、扩展名或常用目录。"))
                } else {
                    ScrollViewReader { reader in
                        ScrollView {
                            LazyVStack(spacing: 3) {
                                ForEach(results) { item in
                                    row(item, selected: item.id == selected?.id)
                                }
                            }
                            .padding(9)
                        }
                        .scrollBounceBehavior(.basedOnSize)
                        .onChange(of: selected?.id) { _, id in if let id { reader.scrollTo(id) } }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            Divider()
            HStack(spacing: 16) {
                Text(target).lineLimit(1).truncationMode(.middle)
                Spacer()
                Label("执行", systemImage: "return")
                Button(action: close) { Label("退出", systemImage: "escape") }
                    .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }
            .font(.system(size: 12)).foregroundStyle(.secondary).padding(.horizontal, 18).frame(height: 36)
        }
        .background(Color.surface, in: .rect(cornerRadius: 16))
        .clipShape(.rect(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.12)))
        .shadow(color: .black.opacity(0.28), radius: 34, y: 16)
        .accessibilityAddTraits(.isModal)
        .onChange(of: query) { highlight = nil }
        .onAppear { focused = true }
    }

    private func selectedIndex(in results: [SearchAction]) -> Int {
        results.firstIndex { $0.id == highlight } ?? 0
    }

    private var target: String {
        guard let selection else { return String(localized: "打开常用目录，或在执行操作时选取目标文件夹。") }
        let name = selection.urls.count == 1 ? selection.urls[0].lastPathComponent : String(localized: "\(selection.urls.count) 个项目")
        return name + "  ·  " + (selection.destination.map { String(localized: "新建到 \($0.path)") } ?? String(localized: "新建时选取文件夹"))
    }

    private func row(_ item: SearchAction, selected: Bool) -> some View {
        Button { run(item.command) } label: {
            HStack(spacing: 13) {
                EntryIcon(command: item.command, symbol: item.symbol).font(.system(size: 15)).frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.system(size: 14, weight: .medium))
                    Text(item.detail).font(.system(size: 11)).opacity(0.66)
                }
                .lineLimit(1).truncationMode(.middle)
                Spacer()
                if selected { Image(systemName: "return").accessibilityHidden(true) }
            }
            .foregroundStyle(selected ? Color.markerInk : .primary)
            .padding(.horizontal, 11).frame(height: 44)
            .background(selected ? Color.marker : .clear, in: .rect(cornerRadius: 9))
            .contentShape(Rectangle())
        }
        .buttonStyle(QuietButtonStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
        .animation(.easeOut(duration: 0.08), value: selected)
    }
}
