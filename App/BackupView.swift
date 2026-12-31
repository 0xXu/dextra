import SwiftUI
import UniformTypeIdentifiers

struct BackupView: View {
    @Binding var settings: MenuSettings
    @AppStorage("dextra.beforeImport.v1") private var previous: Data?
    @State private var review: BackupReview?
    @State private var message: String?
    @State private var failure: String?
    private var motion = Motion()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Heading(title: "备份与恢复", caption: "保存当前设置，或将另一台 Mac 的 Dextra 配置迁移到这里。") {
                EmptyView()
            }
            HStack(spacing: 16) {
                transferCard("导出配置", symbol: "square.and.arrow.up", color: .accent,
                             detail: "备份包括完整模板正文。分享前请检查其中是否有私人信息。",
                             button: "导出 JSON…", action: exportFile)
                transferCard("导入配置", symbol: "square.and.arrow.down", color: .accent,
                             detail: "先预览变更和未安装的应用，确认后才替换当前配置。",
                             button: "选择备份…", action: chooseFile)
            }
            VStack(alignment: .leading, spacing: 16) {
                Text("当前配置").font(.headline)
                HStack {
                    Label("\(Context.allCases.count) 种菜单场景", systemImage: "filemenu.and.selection")
                    Spacer()
                    Label("\(settings.templates.count) 个模板", systemImage: "doc.on.doc")
                    Spacer()
                    Label("\(settings.applications.count) 个应用", systemImage: "square.grid.2x2")
                    Spacer()
                    Label(terminal(settings.terminalID), systemImage: "terminal")
                }
                .foregroundStyle(.secondary)
                Divider()
                Label("常用目录、右键菜单范围和文件夹授权留在本机，导入时保持原样。", systemImage: "lock")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(20).card()
            if let previous {
                HStack(spacing: 12) {
                    SymbolTile(symbol: "clock.arrow.circlepath", color: .orange)
                    VStack(alignment: .leading, spacing: 5) {
                        Text("上次导入前的配置").fontWeight(.medium)
                        Text("本机只保留最近一份回退副本，恢复后会移除。").font(.callout).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("预览并恢复…") {
                        prepare(restore: true) { try SettingsBackup.decode(previous) }
                    }
                }
                .padding(18).card().transition(motion.reveal)
            }
            if let message {
                Label(message, systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.accent).transition(motion.reveal)
            }
        }
        .animation(motion.settle, value: previous != nil)
        .animation(motion.fade, value: message)
        .sheet(item: $review) { plan in
            BackupPreview(current: settings, plan: plan) {
                do {
                    let replacement = try plan.backup.applying(to: settings)
                    previous = plan.restore ? nil : try SettingsBackup(settings).encoded()
                    settings = replacement
                    message = plan.restore ? String(localized: "已恢复导入前的配置") : String(localized: "配置已导入，随时可恢复上一个版本")
                } catch { failure = error.localizedDescription }
                review = nil
            }
        }
        .alert("备份操作未完成", isPresented: .init(get: { failure != nil }, set: { if !$0 { failure = nil } })) {
            Button("好") {}
        } message: { Text(failure ?? "") }
    }

    private func transferCard(_ title: LocalizedStringKey, symbol: String, color: Color, detail: LocalizedStringKey,
                              button: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                SymbolTile(symbol: symbol, color: color)
                Text(title).font(.title3.weight(.semibold))
            }
            Text(detail).foregroundStyle(.secondary).lineSpacing(3).lineLimit(2, reservesSpace: true)
            Button(button, action: action)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(20).card()
    }

    private func exportFile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Dextra.json"
        panel.allowedContentTypes = [.json]
        panel.prompt = String(localized: "导出")
        panel.message = String(localized: "文件包含可直接阅读的模板正文，请保存在安全的位置。")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try SettingsBackup(settings).encoded().write(to: url, options: .atomic)
            message = String(localized: "已导出 \(url.lastPathComponent)")
        } catch { failure = error.localizedDescription }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.prompt = String(localized: "预览")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        prepare(restore: false) { try SettingsBackup.read(url) }
    }

    private func prepare(restore: Bool, read: () throws -> SettingsBackup) {
        message = nil
        do {
            let backup = try read()
            let result = try backup.applying(to: settings)
            review = BackupReview(backup: backup, result: result, restore: restore)
        } catch { failure = error.localizedDescription }
    }
}

private func terminal(_ id: String) -> String {
    LaunchApp.terminals.first(where: { $0.id == id })?.name ?? id
}

private struct BackupReview: Identifiable {
    let id = UUID()
    let backup: SettingsBackup
    let result: MenuSettings
    let restore: Bool
}

private struct BackupPreview: View {
    let current: MenuSettings
    let plan: BackupReview
    let apply: () -> Void
    @Environment(\.dismiss) private var dismiss

    private func changes<T: Equatable>(_ before: [T], _ after: [T]) -> String {
        if before == after { return String(localized: "无变化") }
        if before.count == after.count { return String(localized: "\(after.count) 项 · 有变更") }
        return "\(before.count) → \(after.count)"
    }

    private func summary(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(value).fontWeight(.medium)
        }
    }

    var body: some View {
        let next = plan.result
        let layouts = Context.allCases.filter { current[$0] != next[$0] }.map(\.title)
        VStack(alignment: .leading, spacing: 16) {
            Text(plan.restore ? "恢复导入前的配置" : "检查备份").font(.title2.bold())
            Text("备份时间  \(plan.backup.exportedAt.formatted(date: .long, time: .shortened))")
                .font(.callout).foregroundStyle(.secondary)
            VStack(spacing: 10) {
                summary("菜单布局", layouts.isEmpty ? String(localized: "无变化") : layouts.joined(separator: String(localized: "、")))
                summary("文件模板", changes(current.templates, next.templates))
                summary("常用应用", changes(current.applications, next.applications))
                summary("默认终端", current.terminalID == next.terminalID ? String(localized: "无变化") :
                    "\(terminal(current.terminalID)) → \(terminal(next.terminalID))")
            }
            .padding(16).card()
            HStack {
                Text("应用与模板").font(.headline)
                Spacer()
                Text("展开模板可查看正文").font(.callout).foregroundStyle(.secondary)
            }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if !Actions.installed(next.terminalID) {
                        Label("未安装默认终端，将使用系统终端。", systemImage: "exclamationmark.triangle")
                    }
                    ForEach(next.applications) { app in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(app.name).lineLimit(1)
                                Text(app.id).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle).help(app.id)
                                Spacer()
                                if !Actions.installed(app.id) { Text("未安装 · 隐藏").foregroundStyle(.orange) }
                            }
                            Text(LaunchApp.visibilityLabel(app.visibility) + " · " + app.ruleSummary)
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    ForEach(next.templates) { item in
                        DisclosureGroup(item.title + " · " + item.filename + (item.pinned == true ? String(localized: " · 置顶") : "") + (item.enabled ? "" : String(localized: " · 已停用"))) {
                            Text(OfficeFile(filename: item.filename)?.blank ?? (item.content.isEmpty ? String(localized: "空文件") : item.content))
                                .font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading).padding(8)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 164).scrollBounceBehavior(.basedOnSize)
            Text(plan.restore ? "恢复将覆盖上次导入后的修改。常用目录、菜单范围和授权不变。"
                              : "请确认来源可信。菜单布局、应用规则、默认终端和模板会整体替换。当前配置将成为新的回退副本。")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                if next == current { Text("与当前配置相同").foregroundStyle(.secondary) }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button(plan.restore ? "确认恢复" : "确认导入", action: apply)
                    .buttonStyle(MarkerButtonStyle()).disabled(next == current)
            }
        }
        .padding(24).frame(width: 510)
    }
}
