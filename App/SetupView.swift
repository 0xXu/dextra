import SwiftUI
import FinderSync

struct SetupView: View {
    let session: Session
    @Binding var enabled: Bool
    @Binding var settings: MenuSettings
    private var motion = Motion()

    init(session: Session, enabled: Binding<Bool>, settings: Binding<MenuSettings>) {
        self.session = session
        _enabled = enabled
        _settings = settings
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Heading(title: "访达扩展", caption: "启用后即可在访达中使用右键菜单，主窗口可以关闭。") {
                Button("重新检测") { enabled = FIFinderSyncController.isExtensionEnabled }
            }
            HStack(spacing: 14) {
                SymbolTile(symbol: enabled ? "checkmark.circle.fill" : "puzzlepiece.extension", color: enabled ? .accent : .orange)
                VStack(alignment: .leading, spacing: 5) {
                    Text(enabled ? "Dextra 已启用" : "等待启用 Dextra").font(.headline)
                    Text(enabled ? "右键单击本地文件夹中的空白处试试。" : "请从「应用程序」启动 Dextra，再到系统设置启用。")
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("打开系统设置…") { FIFinderSyncController.showExtensionManagementInterface() }
                    .buttonStyle(MarkerButtonStyle())
            }
            .padding(18).card()
            .animation(motion.fade, value: enabled)
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("右键菜单范围").font(.headline)
                        Spacer()
                        if settings.directories != nil {
                            Button("恢复全部目录") { settings.directories = nil }
                        }
                        Button(action: addFolders) { Label("指定文件夹…", systemImage: "folder.badge.plus") }
                    }
                    if let folders = settings.directories {
                        Text(folders.isEmpty ? "尚未选择目录，右键菜单已暂停。" : "仅在下列文件夹及其子目录中显示。")
                            .foregroundStyle(.secondary)
                        ForEach(folders, id: \.self) { folder in
                            HStack {
                                Label(folder.path, systemImage: "folder").lineLimit(1).truncationMode(.middle)
                                Spacer()
                                Button { settings.directories?.removeAll { $0 == folder } } label: {
                                    Image(systemName: "minus.circle")
                                }
                                .buttonStyle(.borderless).accessibilityLabel("移除\(folder.path)")
                            }
                        }
                    } else {
                        Text("已登记系统根目录。与其他右键工具并用时，可以指定文件夹以减少冲突。")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Divider()
                        Toggle(isOn: $settings.includeExternalVolumes) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("在外接卷显示").fontWeight(.medium)
                                Text(settings.includeExternalVolumes
                                     ? "重连、改名或弹出后自动更新范围。可能影响访达侧边栏的卷图标。"
                                     : "跟随移动硬盘或 U 盘的连接状态。可能影响访达侧边栏的卷图标。")
                                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .toggleStyle(.switch).controlSize(.small)
                        .animation(motion.fade, value: settings.includeExternalVolumes)
                    }
                }
                .padding(17).card().padding(1).padding(.bottom, 6)
                .animation(motion.settle, value: settings.directories)
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("允许使用的文件夹").font(.headline)
                        Spacer()
                        Button { session.allow() } label: { Label("允许文件夹…", systemImage: "lock.open") }
                    }
                    Text(session.grants.isEmpty
                         ? "还没有。新建、删除、隐藏和打开文件前，需要先选一次。建议选个人文件夹。"
                         : "右键菜单和快捷面板都能使用下列文件夹及其子目录。移除不会删除文件。")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    ForEach(session.grants, id: \.self) { path in
                        HStack {
                            Label(path, systemImage: "folder").lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button { session.revoke(path) } label: { Image(systemName: "minus.circle") }
                                .buttonStyle(.borderless).accessibilityLabel("不再允许使用\(path)")
                        }
                    }
                }
                .padding(17).card().padding(1).padding(.bottom, 6)
                .animation(motion.settle, value: session.grants)
                VStack(alignment: .leading, spacing: 16) {
                    detail("gearshape", "在系统设置中找到扩展", "在「通用 → 登录项与扩展」中选择「按 App」，点 Dextra 旁的信息按钮，打开「文件提供程序」。部分系统版本将它列在「访达扩展」中。")
                    detail("rectangle.topthird.inset.filled", "其他入口", "在访达选择「显示 → 自定工具栏」，把 Dextra 拖到工具栏。云盘目录中也可尝试「服务 → 用 Dextra 处理所选项目」，或将文件拖入「快捷面板」。")
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(18).card().padding(1)
            }
        }
    }

    private func addFolders() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = true
        panel.prompt = String(localized: "添加")
        panel.message = String(localized: "右键菜单将只在指定的文件夹及其子目录中显示。")
        if panel.runModal() == .OK {
            var roots = settings.directories ?? []
            for url in panel.urls where !roots.contains(url) { roots.append(url) }
            settings.directories = roots
        }
    }

    private func detail(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            SymbolTile(symbol: symbol)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).fontWeight(.semibold)
                Text(detail).foregroundStyle(.secondary).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
