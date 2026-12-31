import SwiftUI

struct FavoritesView: View {
    @Binding var settings: MenuSettings
    @State private var targeted = false
    @State private var editing: FavoriteFolder?
    @State private var title = ""
    @State private var removing: FavoriteFolder?
    @State private var failure: String?
    private var motion = Motion()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Heading(title: "常用目录", caption: "在访达右键菜单中快速前往收藏的文件夹。") {
                Button(action: choose) { Label("收藏文件夹", systemImage: "plus") }
                    .buttonStyle(MarkerButtonStyle())
            }
            VStack(spacing: 10) {
                Image(systemName: targeted ? "folder.fill.badge.plus" : "folder").font(.system(size: 34, weight: .light))
                    .contentTransition(motion.reduced ? .identity : .symbolEffect(.replace))
                    .offset(y: targeted && !motion.reduced ? -4 : 0)
                Text(targeted ? "松开即可收藏" : "把文件夹拖到这里").font(.headline)
                Text("仅保存本机路径，不移动文件，也不授予写入权限。")
                    .foregroundStyle(.secondary).font(.callout)
            }
            .frame(maxWidth: .infinity, maxHeight: settings.favorites.isEmpty ? .infinity : 128)
            .modifier(DropArea(targeted: targeted))
            .animation(motion.settle, value: targeted)
            .dropDestination(for: URL.self) { urls, _ in add(urls) } isTargeted: { targeted = $0 }
            if !settings.favorites.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(settings.favorites) { folder in
                            HStack(spacing: 14) {
                                SymbolTile(symbol: "folder.fill", color: .accent)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(folder.name).fontWeight(.medium)
                                    Text((folder.id as NSString).abbreviatingWithTildeInPath)
                                        .font(.callout).foregroundStyle(.secondary).truncationMode(.middle)
                                }
                                .lineLimit(1).help(folder.id)
                                Spacer()
                                Button {
                                    do { try Actions.visit(folder.url) }
                                    catch { failure = error.localizedDescription }
                                } label: { Image(systemName: "arrow.up.forward.square") }
                                .buttonStyle(.borderless).help("在访达中打开").accessibilityLabel("前往\(folder.name)")
                                Reorder(items: $settings.favorites, item: folder, name: folder.name)
                                EditButtons(title: folder.name, edit: {
                                    title = folder.name
                                    editing = folder
                                }, remove: { removing = folder })
                            }
                            .padding(.horizontal, 14).frame(height: 60).background(Color.surface)
                            .transition(motion.reveal)
                            if folder.id != settings.favorites.last?.id { Divider().padding(.leading, 60) }
                        }
                    }
                    .clipShape(.rect(cornerRadius: 12)).card().padding(1)
                }
                .scrollBounceBehavior(.basedOnSize)
                .transition(motion.reveal)
            }
            Label("仅有一个收藏时，菜单直接显示「前往」。你可以在「菜单」中调整位置。", systemImage: "lightbulb")
                .font(.callout).foregroundStyle(.secondary)
        }
        .animation(motion.settle, value: settings.favorites.map(\.id))
        .alert("更改菜单名称", isPresented: .init(get: { editing != nil }, set: { if !$0 { editing = nil } }), presenting: editing) { item in
            TextField("名称", text: $title)
            Button("取消", role: .cancel) {}
            Button("保存") {
                if let index = settings.favorites.firstIndex(where: { $0.id == item.id }) {
                    settings.favorites[index].name = trimmed
                }
            }
            .disabled(!FavoriteFolder.validName(trimmed) || settings.favorites.contains { $0.id != item.id && $0.name == trimmed })
        } message: { _ in Text("请使用不同的名称。原文件夹不会改名。") }
        .confirmationDialog("从收藏中移除「\(removing?.name ?? "")」？",
                            isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { item in
            Button("移除收藏", role: .destructive) { settings.favorites.removeAll { $0.id == item.id } }
        } message: { _ in Text("原文件夹和内容会保留。") }
        .alert("目录操作未完成", isPresented: .init(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("好") {}
        } message: { Text(failure ?? "") }
    }

    private var trimmed: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "收藏")
        if panel.runModal() == .OK { _ = add(panel.urls) }
    }

    private func add(_ urls: [URL]) -> Bool {
        guard !urls.isEmpty, urls.allSatisfy({ url in
            guard url.isFileURL, let info = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]) else { return false }
            return info.isDirectory == true && info.isPackage != true
        }) else {
            failure = String(localized: "请选择普通文件夹。")
            return false
        }
        let count = settings.favorites.count
        settings.addFavorites(urls.map { URL(fileURLWithPath: $0.path, isDirectory: true) })
        if count == settings.favorites.count { failure = String(localized: "这些文件夹已在收藏中。") }
        return count != settings.favorites.count
    }
}
