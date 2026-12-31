import SwiftUI
import UniformTypeIdentifiers

extension LaunchApp {
    var ruleSummary: String {
        let types = fileTypes
        var detail = types.isEmpty ? String(localized: "所有文件") : types.joined(separator: String(localized: "、"))
        if opensFolders { detail += String(localized: " → 所在文件夹") }
        return [folders ? String(localized: "文件夹") : nil, files ? detail : nil].compactMap { $0 }.joined(separator: " · ")
    }

    static func visibilityLabel(_ value: Visibility?) -> String {
        switch value {
        case nil: String(localized: "右键和工具栏")
        case .contextOnly: String(localized: "仅右键")
        case .toolbarOnly: String(localized: "仅工具栏")
        case .hidden: String(localized: "暂停显示")
        }
    }
}

struct ApplicationList: View {
    @Binding var settings: MenuSettings
    @State private var draft: LaunchApp?
    @State private var error: String?
    @State private var removing: LaunchApp?
    @State private var suggested: [LaunchApp] = []
    @Environment(\.scenePhase) private var phase
    private var motion = Motion()

    private var available: [LaunchApp] {
        suggested.filter { candidate in !settings.applications.contains { $0.id == candidate.id } }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Heading(title: "常用应用", caption: "菜单只显示能匹配全部所选项目的已安装应用。") {
                HStack {
                    if !available.isEmpty {
                        Menu("快速添加") {
                            ForEach(available) { app in
                                Button { draft = app } label: {
                                    Label(app.name, systemImage: app.isTerminal ? "terminal" : "app")
                                }
                            }
                        }
                        .fixedSize().help("从本机的默认应用和终端中选择")
                    }
                    Button(action: choose) { Label("添加应用", systemImage: "plus") }.buttonStyle(MarkerButtonStyle())
                }
            }
            HStack(spacing: 14) {
                SymbolTile(symbol: "terminal", color: .primary)
                VStack(alignment: .leading, spacing: 4) {
                    Text("默认终端").fontWeight(.medium)
                    Text("选中文件时，打开它所在的文件夹。").font(.callout).foregroundStyle(.secondary)
                }
                Spacer()
                Picker("默认终端", selection: $settings.terminalID) {
                    ForEach(LaunchApp.terminals.filter { Actions.installed($0.id) || $0.id == settings.terminalID }) { app in
                        Text(Actions.installed(app.id) ? app.name : String(localized: "\(app.name)（改用系统终端）")).tag(app.id)
                    }
                }
                .labelsHidden().frame(width: 194)
            }
            .padding(14).card()
            ScrollView {
                VStack(spacing: 0) {
                    ForEach($settings.applications) { $app in
                        let location = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id)
                        HStack(spacing: 14) {
                            if let location {
                                Image(nsImage: NSWorkspace.shared.icon(forFile: location.path)).resizable().frame(width: 36, height: 36)
                            } else { SymbolTile(symbol: "app.dashed", color: .secondary) }
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(app.name).fontWeight(.medium).lineLimit(1)
                                    if location == nil {
                                        Text("未安装 · 已隐藏").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Text(app.ruleSummary)
                                    .foregroundStyle(.secondary).lineLimit(1)
                            }
                            .opacity(app.visibility == .hidden ? 0.55 : 1)
                            .animation(motion.fade, value: app.visibility)
                            Spacer()
                            Picker("\(app.name) 显示位置", selection: $app.visibility) {
                                ForEach([LaunchApp.Visibility?.none, .contextOnly, .toolbarOnly, .hidden], id: \.self) { value in
                                    Text(LaunchApp.visibilityLabel(value)).tag(value)
                                }
                            }
                            .labelsHidden().controlSize(.small).frame(width: 156)
                            .help("快捷面板和菜单预览沿用右键设置")
                            Reorder(items: $settings.applications, item: app, name: app.name)
                            EditButtons(title: app.name, edit: { draft = app }, remove: { removing = app })
                        }
                        .padding(.horizontal, 14).frame(height: 60)
                        .background(Color.surface)
                        .transition(motion.reveal)
                        if app != settings.applications.last { Divider().padding(.leading, 64) }
                    }
                }
                .clipShape(.rect(cornerRadius: 12)).card().padding(1)
                .animation(motion.settle, value: settings.applications.map(\.id))
                if settings.applications.isEmpty { ContentUnavailableView("还没有常用应用", systemImage: "square.grid.2x2") }
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .onChange(of: phase, initial: true) { _, phase in
            if phase == .active || suggested.isEmpty { suggested = Self.installedSuggestions() }
        }
        .sheet(item: $draft) { item in
            ApplicationEditor(app: item) { app in
                if let i = settings.applications.firstIndex(where: { $0.id == app.id }) {
                    settings.applications[i] = app
                } else { settings.applications.append(app) }
            }
        }
        .alert("无法添加应用", isPresented: .init(get: { error != nil }, set: { if !$0 { error = nil } })) {
            Button("好") {}
        } message: { Text(error ?? "") }
        .confirmationDialog("从菜单移除「\(removing?.name ?? "")」？", isPresented: .init(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { app in
            Button("从菜单移除", role: .destructive) { settings.applications.removeAll { $0.id == app.id } }
        }
    }

    // Ask macOS for the user's preferred handlers instead of scanning application folders.
    private static func installedSuggestions() -> [LaunchApp] {
        var apps: [LaunchApp] = []
        for ext in ["md", "txt", "swift", "json", "csv", "html", "pdf", "png", "jpg", "jpeg",
                    "heic", "mov", "mp4", "docx", "xlsx", "pptx"] {
            guard let type = UTType(filenameExtension: ext),
                  let url = NSWorkspace.shared.urlForApplication(toOpen: type),
                  let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                  !LaunchApp.terminals.contains(where: { $0.id == id }) else { continue }
            if let i = apps.firstIndex(where: { $0.id == id }) {
                apps[i].extensions += ", " + ext
            } else {
                apps.append(LaunchApp(id: id, name: url.deletingPathExtension().lastPathComponent,
                                      folders: false, extensions: ext))
            }
        }
        return apps + LaunchApp.terminals.filter { Actions.installed($0.id) }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.prompt = String(localized: "添加")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier,
              Actions.installed(id) else { error = String(localized: "请选择已安装且可由系统打开的其他应用。"); return }
        draft = settings.applications.first { $0.id == id } ?? LaunchApp(id: id, name: url.deletingPathExtension().lastPathComponent)
    }
}

private struct ApplicationEditor: View {
    @State var app: LaunchApp
    let save: (LaunchApp) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(app.name).font(.title2.bold())
            Toggle("选中文件夹或在空白处右键时显示", isOn: $app.folders)
            Toggle("选中文件时显示", isOn: $app.files)
            TextField("文件扩展名，如 md, txt, csv", text: $app.extensions)
                .textFieldStyle(.roundedBorder).disabled(!app.files).accessibilityLabel("文件扩展名")
            Text("用逗号分隔，不区分大小写。留空可匹配所有文件。")
                .font(.callout).foregroundStyle(.secondary)
            if app.files {
                Divider()
                if app.isTerminal {
                    Label("终端仅打开文件所在的文件夹。", systemImage: "terminal")
                } else {
                    Toggle("选中文件时，打开它所在的文件夹", isOn: Binding(
                        get: { app.opensFolders }, set: { app.openParent = $0 }
                    ))
                }
                Text(app.opensFolders ? "同一文件夹只打开一次。选中的文件夹会直接打开。" : "关闭时，应用会直接打开选中的文件。")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") { save(app); dismiss() }.keyboardShortcut(.defaultAction)
                    .disabled(!app.folders && !app.files)
            }
        }
        .padding(26).frame(width: 420)
    }
}
