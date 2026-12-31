import SwiftUI
import FinderSync

/// The first-run guide: try the menu, switch the extension on, then learn where the rest lives.
struct GuideView: View {
    let session: Session
    @Binding var enabled: Bool
    let settings: MenuSettings
    @State private var step = 0
    @State private var forward = true
    @State private var scene = Context.background
    private var motion = Motion()

    init(session: Session, enabled: Binding<Bool>, settings: MenuSettings) {
        self.session = session
        _enabled = enabled
        self.settings = settings
    }

    private static let steps: [(title: LocalizedStringKey, text: LocalizedStringKey)] = [
        (title: "右键，就是工具箱", text: "新建文件、用常用应用打开、复制路径，都在访达的右键菜单里。\n\n在右边随便点右键试试。这里只是预览，不会改动文件。"),
        (title: "在系统设置里打开它", text: "macOS 要求你亲自启用访达扩展。只需要做一次。\n\n打开后回到这里，会自动显示已启用。"),
        (title: "允许使用你的文件夹", text: "新建、删除和打开文件前，macOS 要求你亲自选一次文件夹。\n\n选个人文件夹，以后里面的文件夹都不再询问。"),
        (title: "按你的习惯来", text: "不用记，需要时再回来调整。\n\n这份指引在「帮助」菜单里随时可以重看。")
    ]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 28) {
                VStack(alignment: .leading, spacing: 14) {
                    Text(title).font(.system(size: 24, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text(text).font(.system(size: 14)).foregroundStyle(.secondary).lineSpacing(5)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(width: 236, alignment: .leading)
                illustration.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .id(step)
            .transition(motion.page(forward: forward))
            .padding(28)
            Divider()
            footer.padding(.horizontal, 28).frame(height: 60)
        }
        .frame(width: 860, height: 520)
        .background(Color.canvas)
        .tint(.control)
        .task {
            // System Settings sends no notice when the switch changes.
            while !Task.isCancelled {
                enabled = FIFinderSyncController.isExtensionEnabled
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private var allowed: Bool { !session.grants.isEmpty }
    private var title: LocalizedStringKey {
        switch step {
        case 1 where enabled: "访达扩展已启用"
        case 2 where allowed: "文件夹可以用了"
        default: Self.steps[step].title
        }
    }
    private var text: LocalizedStringKey {
        switch step {
        case 1 where enabled: "右键菜单已经在访达里了，不需要 Dextra 一直开着。"
        case 2 where allowed: "以后想增减，在「设置 → 允许使用的文件夹」里改。"
        default: Self.steps[step].text
        }
    }

    @ViewBuilder private var illustration: some View {
        switch step {
        case 0:
            MenuStage(entries: settings.menu(for: scene.sample, installed: Actions.installed), context: $scene, focus: nil)
        case 1: SwitchOn(on: enabled, done: String(localized: "已启用，可以用了"), waiting: String(localized: "等待启用"), rows: [
            String(localized: "点下面的「打开系统设置…」"), String(localized: "在「登录项与扩展」选「按 App」，点 Dextra 旁的信息按钮"), String(localized: "打开「文件提供程序」，有的系统叫「访达扩展」")])
        case 2: SwitchOn(on: allowed, done: String(localized: "已允许"), waiting: String(localized: "等待选择"), rows: [
            String(localized: "点下面的「选择文件夹…」"), String(localized: "窗口会直接停在你的个人文件夹"), String(localized: "什么都不用选，点「允许」")])
        default: Tips(session: session)
        }
    }

    private var footer: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Self.steps.indices, id: \.self) { index in
                    Capsule().fill(index == step ? Color.accent : .primary.opacity(0.16))
                        .frame(width: index == step ? 18 : 6, height: 6)
                }
            }
            .animation(motion.settle, value: step)
            .accessibilityElement().accessibilityLabel("第 \(step + 1) 步，共 \(Self.steps.count) 步")
            Spacer()
            if step == 0 {
                Button("跳过") { session.guiding = false }.keyboardShortcut(.cancelAction)
            } else {
                Button("上一步") { go(step - 1) }
            }
            switch step {
            case 1 where !enabled:
                Button("稍后启用") { go(2) }
                main("打开系统设置…") { FIFinderSyncController.showExtensionManagementInterface() }
            case 2 where !allowed:
                Button("稍后再说") { go(3) }
                main("选择文件夹…") { session.allow() }
            case 3 where enabled:
                Button("完成") { session.guiding = false }.keyboardShortcut(.cancelAction)
                main("去访达试试") {
                    session.guiding = false
                    let home = FolderGrants.home
                    session.run(.visit(home), Selection(items: [], background: home)!)
                }
            case 3: main("开始使用") { session.guiding = false }
            default: main("下一步") { go(step + 1) }
            }
        }
    }

    private func main(_ title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(title, action: action).buttonStyle(MarkerButtonStyle()).keyboardShortcut(.defaultAction)
    }

    private func go(_ next: Int) {
        forward = next > step
        withAnimation(motion.reduced ? motion.fade : .smooth(duration: 0.24)) { step = next }
    }
}

/// The mark doubles as the switch: its row slides out once the step is done.
private struct SwitchOn: View {
    let on: Bool, done: String, waiting: String, rows: [String]
    private var motion = Motion()

    init(on: Bool, done: String, waiting: String, rows: [String]) {
        (self.on, self.done, self.waiting, self.rows) = (on, done, waiting, rows)
    }

    var body: some View {
        VStack(spacing: 22) {
            BrandMark(size: 84, open: on).opacity(on ? 1 : 0.45)
            Label(on ? done : waiting, systemImage: on ? "checkmark.circle.fill" : "circle.dotted")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(on ? .primary : .secondary)
            if !on {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(rows.indices, id: \.self) { row($0 + 1, rows[$0]) }
                }
                .transition(.opacity)
            }
        }
        .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).card()
        .animation(motion.pop, value: on)
        .onChange(of: on) { _, on in
            if on { AccessibilityNotification.Announcement(done).post() }
        }
    }

    private func row(_ number: Int, _ text: String) -> some View {
        HStack(spacing: 10) {
            Text("\(number)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.markerInk)
                .frame(width: 22, height: 22).background(Color.marker, in: .circle)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Tips: View {
    let session: Session

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            tip("slider.horizontal.3", "调整右键菜单", "在「菜单」页拖动排序，不用的点减号收起。") {}
            Divider()
            tip("folder.badge.plus", "收藏常用目录", "在「目录」页添加，之后从右键菜单或菜单栏直达。") {}
            Divider()
            tip("magnifyingglass", "用键盘找操作", "在 Dextra 里按 ⌘K，输入名称就能执行。") {}
            Divider()
            tip("menubar.arrow.up.rectangle", "登录时打开", "只在菜单栏放一个图标，不弹窗口。右键菜单不需要它。") {
                Toggle("登录时打开", isOn: Binding(get: { session.opensAtLogin }, set: { session.setLogin($0) }))
                    .toggleStyle(.switch).controlSize(.small).labelsHidden()
                    .disabled(!session.showsMenuBar)
            }
        }
        .padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity).card()
    }

    private func tip(_ symbol: String, _ title: LocalizedStringKey, _ detail: LocalizedStringKey, @ViewBuilder control: () -> some View) -> some View {
        HStack(spacing: 14) {
            SymbolTile(symbol: symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 14, weight: .semibold))
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            control()
        }
        .frame(maxHeight: .infinity)
    }
}
