import SwiftUI
import FinderSync

@main
struct DextraApp: App {
    @NSApplicationDelegateAdaptor(Session.self) private var session
    @Environment(\.openWindow) private var openWindow

    var body: some Scene {
        Window("Dextra", id: "main") {
            WorkspaceView(session: session)
                .frame(minWidth: 980, minHeight: 640)
        }
        .onChange(of: session.arrivals) { openWindow(id: "main") }
        // Files sent by the Finder extension go to AirDrop. They must not open this window.
        .handlesExternalEvents(matching: [])
        .windowToolbarStyle(.unified)
        .defaultSize(width: 1080, height: 700)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .newItem) {}
            CommandMenu("前往") {
                ForEach(Page.allCases, id: \.self) { page in
                    Button(page.title) { session.guiding = false; session.searching = false; session.page = page; openWindow(id: "main") }
                        .keyboardShortcut(KeyEquivalent(Character("\(page.rawValue + 1)")))
                }
                Divider()
                Button("搜索操作…") { session.searching.toggle(); openWindow(id: "main") }.keyboardShortcut("k")
            }
            CommandGroup(replacing: .help) {
                Button("新手指引") { session.show(); session.guiding = true }
            }
        }
    }
}

struct WorkspaceView: View {
    @Bindable var session: Session
    @State private var settings = MenuSettings()
    @State private var enabled = false
    @State private var saved: MenuSettings?
    private var loaded: Bool { saved != nil }
    @State private var error: String?
    @State private var scene = Context.background
    private var motion = Motion()

    init(session: Session) { self.session = session }

    var body: some View {
        ZStack {
            Color.canvas.ignoresSafeArea()
            detail
                .id(session.page)
                .transition(motion.page(forward: session.forward))
                .disabled(session.searching || session.busy)
                .accessibilityHidden(session.searching)
        }
        .animation(motion.reduced ? motion.fade : .smooth(duration: 0.24), value: session.page)
        .overlay { PaletteLayer(session: session, settings: settings) }
        .overlay(alignment: .bottom) { Toast(session: session) }
        .sheet(isPresented: $session.guiding) { GuideView(session: session, enabled: $enabled, settings: settings) }
        .toolbar { WorkspaceToolbar(session: session, enabled: enabled) }
        .toolbarBackground(.hidden, for: .windowToolbar)
        .navigationTitle("")
        .tint(.control)
        .onAppear {
            enabled = FIFinderSyncController.isExtensionEnabled
            guard !loaded else { return }
            do {
                settings = try MenuStore.shared.load()
                saved = settings
            } catch { self.error = error.localizedDescription }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            enabled = FIFinderSyncController.isExtensionEnabled
        }
        .onChange(of: settings) { _, new in save(new) }
        .alert(loaded ? "变更未保存" : "无法读取菜单", isPresented: .init(get: { error != nil }, set: { if !$0 { error = nil } })) {
            if loaded {
                Button("好") {}
            } else {
                Button("恢复默认设置", role: .destructive) {
                    do { try MenuStore.shared.save(settings); saved = settings }
                    catch { self.error = error.localizedDescription }
                }
                Button("退出 Dextra", role: .cancel) { NSApp.terminate(nil) }
            }
        } message: { Text(error ?? "") }
        .alert("操作未完成", isPresented: .init(get: { session.failure != nil }, set: { if !$0 { session.failure = nil } })) {
            Button("好") {}
        } message: { Text(session.failure ?? "") }
    }

    private func save(_ new: MenuSettings) {
        guard let old = saved, new != old else { return }
        do {
            let store = MenuStore.shared
            try store.save(new)
            saved = new
            if old.directories != new.directories || old.includeExternalVolumes != new.includeExternalVolumes {
                store.defaults?.synchronize()
                DistributedNotificationCenter.default().postNotificationName(MenuStore.scopeChanged, object: nil, userInfo: nil, deliverImmediately: true)
            }
        } catch {
            settings = old
            self.error = error.localizedDescription
        }
    }

    @ViewBuilder private var detail: some View {
        switch session.page {
        case .menu: MenuEditor(settings: $settings, context: $scene) { session.page = $0 }
        case .templates: TemplateList(settings: $settings).pagePadding()
        case .apps: ApplicationList(settings: $settings).pagePadding()
        case .favorites: FavoritesView(settings: $settings).pagePadding()
        case .quick: QuickPanel(session: session, settings: settings).pagePadding()
        case .settings: SettingsView(session: session, enabled: $enabled, settings: $settings)
        }
    }
}

private extension View {
    func pagePadding() -> some View {
        padding(.horizontal, 28).padding(.top, 14).padding(.bottom, 22)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

private struct WorkspaceToolbar: ToolbarContent {
    @Bindable var session: Session
    let enabled: Bool

    var body: some ToolbarContent {
        if #available(macOS 26.0, *) {
            ToolbarItem(placement: .navigation) { BrandTitle() }.sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .navigation) { BrandTitle() }
        }
        ToolbarItem(placement: .principal) {
            Picker("页面", selection: $session.page) {
                ForEach(Page.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden()
        }
        ToolbarItemGroup(placement: .primaryAction) {
            if !enabled {
                Button { session.page = .settings } label: {
                    Label("启用扩展", systemImage: "exclamationmark.circle.fill").labelStyle(.titleAndIcon)
                        .foregroundStyle(.orange)
                }
                .help("访达扩展尚未启用")
            }
            Button { session.searching.toggle() } label: { Label("搜索操作", systemImage: "magnifyingglass") }
                .help("搜索操作、模板和常用目录 (⌘K)")
        }
    }
}

private struct BrandTitle: View {
    @State private var hovered = false

    var body: some View {
        HStack(spacing: 7) {
            BrandMark(size: 18, open: !hovered)
            Text("Dextra").font(.system(size: 15, weight: .bold))
        }
        .padding(.horizontal, 6)
        .onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
    }
}

/// ⌘K floats above any page, so a search never loses the current one.
private struct PaletteLayer: View {
    let session: Session
    let settings: MenuSettings
    private var motion = Motion()

    init(session: Session, settings: MenuSettings) {
        self.session = session
        self.settings = settings
    }

    var body: some View {
        ZStack(alignment: .top) {
            if session.searching {
                let selection = Selection(items: session.urls)
                Color.black.opacity(0.22).ignoresSafeArea()
                    .onTapGesture { session.searching = false }
                    .accessibilityHidden(true)
                    .transition(.opacity)
                ActionSearch(actions: SearchAction.catalog(settings, for: selection, installed: Actions.installed),
                             selection: selection, close: { session.searching = false }) { command in
                    session.execute(command, on: selection)
                }
                .disabled(session.busy)
                .frame(width: 580).frame(maxHeight: 440).padding(.top, 34)
                .transition(motion.drop)
            }
        }
        .animation(motion.pop, value: session.searching)
    }
}

private struct Toast: View {
    let session: Session
    private var motion = Motion()

    init(session: Session) { self.session = session }

    var body: some View {
        ZStack {
            if let message = session.message {
                Label(message, systemImage: "checkmark")
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    .foregroundStyle(Color.markerInk)
                    .padding(.horizontal, 16).frame(height: 34).frame(maxWidth: 460).fixedSize()
                    .background(Color.marker, in: .capsule)
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 5)
                    .padding(.bottom, 20)
                    .transition(motion.reduced ? .opacity : .opacity.combined(with: .offset(y: 16)))
            }
        }
        .animation(motion.pop, value: session.message)
        .allowsHitTesting(false)
        .onChange(of: session.message) { _, text in
            if let text { AccessibilityNotification.Announcement(text).post() }
        }
        .task(id: session.message) {
            guard session.message != nil else { return }
            do { try await Task.sleep(for: .seconds(2.2)) } catch { return }
            session.clearMessage()
        }
    }
}
