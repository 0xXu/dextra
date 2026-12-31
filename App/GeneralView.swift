import SwiftUI
import ServiceManagement

struct GeneralView: View {
    @Bindable var session: Session
    private var motion = Motion()

    init(session: Session) { self.session = session }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Heading(title: "通用", caption: "访达右键菜单不依赖这两项，关掉也照常可用。") {
                Button("新手指引") { session.guiding = true }
            }
            VStack(spacing: 0) {
                row("在菜单栏显示图标", "关闭窗口后 Dextra 留在菜单栏，不占程序坞。关闭此项后，关窗即退出。",
                    isOn: $session.showsMenuBar)
                Divider().padding(.vertical, 13)
                row("登录时打开", "开机后只出现菜单栏图标，不弹窗口。", isOn: Binding(
                    get: { session.opensAtLogin }, set: { session.setLogin($0) }
                ))
                .disabled(!session.showsMenuBar)
                if session.login == .requiresApproval {
                    HStack {
                        Label("还需要在系统设置中允许 Dextra 登录时打开。", systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.orange)
                        Spacer()
                        Button("前往允许…") { SMAppService.openSystemSettingsLoginItems() }
                    }
                    .font(.callout).padding(.top, 12)
                }
            }
            .padding(17).card()
            .animation(motion.fade, value: session.login)
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch).controlSize(.small)
    }
}
