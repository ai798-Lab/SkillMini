import SwiftUI
import AppKit
import SkillMiniCore

@main
struct SkillMiniApp: App {
    @StateObject private var store = AppStore()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @AppStorage(MenuBar.showKey) private var menuBar = true

    var body: some Scene {
        // 只有一个主窗口：从菜单栏再打开时回到同一个，不会越开越多
        Window("Skill Mini", id: MenuBar.windowID) {
            RootView()
                .environmentObject(store)
                .frame(minWidth: 1040, minHeight: 680 - 66)   // 系统会再加上标题栏高度，窗口最小正好 1040×680
                .tint(T.org)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1280, height: 800)
        .commands {
            CommandGroup(replacing: .newItem) {}
            // 「关于」打开设置窗口的关于页；紧跟着放「检查更新…」
            CommandGroup(replacing: .appInfo) { AboutMenuItem() }
            CommandMenu("Skill") {
                Button(L("重新扫描")) { store.refresh(animated: true) }.keyboardShortcut("r")
                Button(L("撤销上一步")) { store.undoLast() }.keyboardShortcut("z").disabled(store.lastBatch == nil)
                Divider()
                Button(L("安装 Skill…")) { store.showInstall = true }.keyboardShortcut("i")
                Divider()
                Menu(L("语言")) {
                    Button((Loc.choice == nil ? "✓ " : "") + L("跟随系统")) { store.setLanguage(nil) }
                    Divider()
                    ForEach(Loc.supported, id: \.self) { l in
                        Button((Loc.choice == l ? "✓ " : "") + (Loc.nativeNames[l] ?? l)) { store.setLanguage(l) }
                    }
                }
            }
        }
        Settings {
            SettingsView().environmentObject(store)
        }
        MenuBarExtra(isInserted: $menuBar) {
            MenuPopover().environmentObject(store)
        } label: {
            MenuBarLabel(store: store)
        }
        .menuBarExtraStyle(.window)
        .onChange(of: menuBar) { _, on in MenuBar.shownChanged(on) }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        // 在窗口画出来之前就定好外观，免得先闪一下系统色
        // 外观按设置里选的来；验收用 SKILLMINI_APPEARANCE=dark / light 临时覆盖（不改存下的设置）
        switch ProcessInfo.processInfo.environment["SKILLMINI_APPEARANCE"] {
        case "dark": Appearance.dark.apply()
        case "light": Appearance.light.apply()
        default: Appearance.stored.apply()
        }
        noteLoginLaunch()
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        noteLoginLaunch()
        if MenuBar.quiet {
            NSApp.setActivationPolicy(.accessory)
        } else {
            NSApp.setActivationPolicy(.regular)
            NSApp.activate(ignoringOtherApps: true)
        }
        _ = Updater.shared   // 启动 Sparkle（打开了自动检查就按计划在后台查）
        // 老用户升级上来直接打开开机启动；新用户在隐私说明里看到开关，点「知道了」才生效
        if !Privacy.needsShowing { LoginItem.shared.turnOnOnce() }
        // 开了窗口就有 Dock 图标，窗口都关了就收起
        let nc = NotificationCenter.default
        for name in [NSWindow.didBecomeMainNotification, NSWindow.willCloseNotification] {
            nc.addObserver(forName: name, object: nil, queue: .main) { _ in
                DispatchQueue.main.async { MenuBar.syncDock() }
            }
        }
    }
    /// 系统登录时自动启动的：只出现在菜单栏，不弹主窗口。验收用 SKILLMINI_LOGIN_LAUNCH=1 模拟
    private func noteLoginLaunch() {
        guard MenuBar.on else { return }
        let e = NSAppleEventManager.shared().currentAppleEvent
        if e?.eventID == kAEOpenApplication, e?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem { MenuBar.quiet = true }
        if ProcessInfo.processInfo.environment["SKILLMINI_LOGIN_LAUNCH"] != nil { MenuBar.quiet = true }
    }
    /// 留在菜单栏时，关窗口不退出
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { !MenuBar.on }
    /// 已经在菜单栏里，又从「应用程序」点开一次：把主窗口打开
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { MenuBar.willOpenWindow() }
        return true
    }
}

/// 窗口骨架用系统的：只加一条空的统一工具栏，让红黄绿灯落在 52 高的标题栏正中
private struct WindowSetup: NSViewRepresentable {
    /// 开机自动启动时，窗口还没露面就藏起来
    private final class Host: NSView {
        override func viewWillMove(toWindow w: NSWindow?) {
            super.viewWillMove(toWindow: w)
            if MenuBar.quiet { w?.alphaValue = 0 }
        }
    }
    func makeNSView(context: Context) -> NSView {
        let v = Host()
        DispatchQueue.main.async {
            guard let w = v.window else { return }
            if MenuBar.quiet { w.close(); w.alphaValue = 1; return }
            w.alphaValue = 1
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.styleMask.insert(.fullSizeContentView)
            if w.toolbar == nil {
                let tb = NSToolbar(identifier: "main")
                tb.showsBaselineSeparator = false
                w.toolbar = tb
            }
            w.toolbarStyle = .unified
            w.isMovableByWindowBackground = false
            // 验收用：SKILLMINI_WINDOW=1040x680 指定窗口大小
            if let v = ProcessInfo.processInfo.environment["SKILLMINI_WINDOW"] {
                let p = v.split(separator: "x").compactMap { Double($0) }
                if p.count == 2 { w.setFrame(NSRect(x: w.frame.minX, y: w.frame.maxY - p[1], width: p[0], height: p[1]), display: true) }
            }
        }
        return v
    }
    func updateNSView(_ nsView: NSView, context: Context) {}
}

enum Dim {
    static let sidebar: CGFloat = 216
    static let topBar: CGFloat = 52
}

struct RootView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var rm
    @State private var showPrivacy = Privacy.needsShowing

    var body: some View {
        HStack(spacing: 0) {
            Sidebar()
            VStack(spacing: 0) {
                // 三个页面常驻不销毁：切回来时停在离开的地方（分类、滚动位置、排序都还在），只换显示哪一个
                ZStack {
                    page(.health) { HealthView() }
                    page(.all) { AllSkillsView() }
                    page(.trash) { TrashView() }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(rm ? nil : .easeOut(duration: 0.12), value: store.tab)
                StatusBar()
            }
            .background(T.panel)
        }
        .ignoresSafeArea()
        // 换语言时整个界面重建；阿拉伯语整体从右往左排
        .id(store.lang)
        .environment(\.layoutDirection, Loc.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Loc.locale)
        .background(WindowSetup())
        .background(Color.clear.sheet(isPresented: $store.showIgnored) { IgnoredSheet().environmentObject(store) })
        .sheet(isPresented: $store.showInstall) { InstallSheet().environmentObject(store) }
        .background(Color.clear.sheet(isPresented: $showPrivacy) { PrivacyView(firstRun: true) { showPrivacy = false } })
        // 自动更新要重启安装时，先收起所有弹窗（不然系统不让退出）
        .onReceive(NotificationCenter.default.publisher(for: .skillMiniCloseSheets)) { _ in
            showPrivacy = false; store.showInstall = false; store.idleSheet = nil; store.showIgnored = false; store.pendingDelete = []; store.pendingPlugin = nil
        }
        .alert(pluginTitle, isPresented: Binding(get: { store.pendingPlugin != nil }, set: { if !$0 { store.pendingPlugin = nil } })) {
            Button(L("取消"), role: .cancel) { store.pendingPlugin = nil }
            Button(store.pendingPlugin?.isActive == true ? L("停用整个插件") : L("启用整个插件")) { store.confirmPluginToggle() }
        } message: {
            if let s = store.pendingPlugin {
                Text(s.isActive ? L("插件里的 Skill 不能单独开关。停用后，这个插件里的 %@ 个 Skill 会一起停用，随时可以改回来。", store.pluginSiblings(s))
                     : L("插件里的 Skill 不能单独开关。启用后，这个插件里的 %@ 个 Skill 会一起启用，随时可以改回来。", store.pluginSiblings(s)))
            }
        }
        .alert(deleteTitle, isPresented: Binding(get: { !store.pendingDelete.isEmpty }, set: { if !$0 { store.pendingDelete = [] } })) {
            Button(L("取消"), role: .cancel) { store.pendingDelete = [] }
            Button(affected.count > 1 ? L("移到回收站（影响 %@ 个工具）", affected.count) : L("移到回收站"), role: .destructive) { store.confirmDelete() }
        } message: {
            Text(affected.count > 1
                 ? L("这个文件夹由 %@ 共用，移走后它们都用不了这个 Skill。放进回收站，30 天内可以恢复。", affected.map(\.fullName).joined(separator: Loc.listGap))
                 : brokenLinks > 0
                 ? L("有 %@ 个快捷方式指向要移走的原文件，移走后会一起失效。放进回收站，30 天内可以恢复。", brokenLinks)
                 : store.pendingDelete.count == 1 && store.pendingDelete[0].isSymlink
                 ? L("只删这个快捷方式，原文件不动。放进回收站，30 天内可以恢复。")
                 : L("放进 Skill Mini 的回收站，30 天内可以恢复。如果是快捷方式，只删快捷方式本身，原文件不动。"))
        }
    }

    func page<V: View>(_ t: AppStore.MainTab, @ViewBuilder _ content: () -> V) -> some View {
        let on = store.tab == t
        return content().opacity(on ? 1 : 0).allowsHitTesting(on).accessibilityHidden(!on).zIndex(on ? 1 : 0)
    }

    /// 要移走的这一个会影响哪些工具（一次移多个时不逐个列）
    var affected: [Tool] { store.pendingDelete.count == 1 ? store.affected(store.pendingDelete[0]) : [] }

    /// 移走后会跟着失效的快捷方式
    var brokenLinks: Int { ToolDiscovery.brokenByMoving(store.pendingDelete, in: store.allItems).count }

    var pluginTitle: String {
        guard let s = store.pendingPlugin else { return "" }
        let name = String(s.plugin?.split(separator: "@").first ?? "")
        return s.isActive ? L("停用插件「%@」？", name) : L("启用插件「%@」？", name)
    }
    var deleteTitle: String {
        let d = store.pendingDelete
        return d.count == 1 ? L("把「%@」移到回收站？", d[0].name) : L("把 %@ 个 Skill 移到回收站？", d.count)
    }
}

// MARK: - 侧栏

struct Sidebar: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var rm
    @Namespace private var ns

    /// 现在选中的是哪一项
    var sel: String {
        switch store.tab {
        case .health: return "health"
        case .trash: return "trash"
        case .all:
            if case .tool(let t) = store.filter { return t.rawValue }
            return "all"
        }
    }

    var allCount: Int {
        let r = store.rows(.all)
        switch store.scope {
        case .own: return r.filter(\.own).count
        case .bundled: return r.filter { !$0.own }.count
        case .all: return r.count
        }
    }

    var body: some View {
        let todo = store.report.of(.removable).count + store.report.of(.duplicate).count
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: Dim.topBar)
            MonoLabel("SKILL MINI", tracking: 1.6).padding(.init(top: 16, leading: 12, bottom: 8, trailing: 12))
            SideItem(icon: "health", title: L("体检"), count: todo, on: sel == "health", ns: ns) { store.healthScope = .overview; store.go(.health) }
            SideItem(icon: "all", title: L("全部 Skill"), count: allCount, on: sel == "all", ns: ns) { store.go(.all, filter: .all) }
            SideItem(icon: "trash", title: L("回收站"), count: store.trash.count, on: sel == "trash", ns: ns) { store.go(.trash) }
            ScrollView {
                ToolSideList(sel: sel, ns: ns)
            }
            .scrollIndicators(.automatic)
            // 底部渐隐：提示下面还有
            .mask(VStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 16) })
            .frame(maxHeight: .infinity)
            SettingsSideButton().padding(.bottom, 8)
            VStack(alignment: .leading, spacing: 12) {
                Grille()
                Text(L("本机运行 · 不上传\nai798 Lab · v%@", AppVersion.short))
                    .font(T.mono(10, .medium)).tracking(T.trk(1)).lineSpacing(4).foregroundStyle(T.ink3)
            }
            .padding(.horizontal, 8)
        }
        .padding(.horizontal, 12).padding(.bottom, 12)
        // 选中底从旧的一项滑到新的一项：缓出、不回弹
        .animation(rm ? nil : .easeOut(duration: 0.18), value: sel)
        .frame(width: Dim.sidebar)
        .background(LinearGradient(colors: [T.chassis, T.chassis2], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .trailing) { T.line.frame(width: 1) }
    }
}

/// 侧栏底部的设置入口：不用记 ⌘, 也能找到设置
struct SettingsSideButton: View {
    @Environment(\.openSettings) private var openSettings
    @State private var hover = false
    var body: some View {
        Button {
            UserDefaults.standard.set(SettingsTab.general.rawValue, forKey: "SkillMiniSettingsTab")
            openSettings()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "gearshape").font(.system(size: 14, weight: .medium)).frame(width: 25)
                Text(L("设置")).font(T.ui(13, .medium)).lineLimit(1)
                Spacer(minLength: 4)
                KeyHint("⌘,")
            }
            .foregroundStyle(T.ink2)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(Color(l: 0x000000, d: 0xFFFFFF, la: 0.04, da: 0.04)).opacity(hover ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(L("打开设置（⌘,）"))
    }
}

struct SideItem: View {
    let icon: String
    /// 工具行：图标小一号、行矮一点
    var tool: Tool?
    let title: String, count: Int, on: Bool
    var locked = false          // 这个工具里全是自带的
    var inferred = false        // 名字是从路径推断的
    let ns: Namespace.ID
    let action: () -> Void
    @EnvironmentObject private var store: AppStore
    @State private var hover = false
    @State private var play = 0
    @Environment(\.accessibilityReduceMotion) private var rm

    var body: some View {
        Button { play += 1; action() } label: {
            HStack(spacing: 8) {
                if let tool {
                    ToolIcon(tool: tool, size: 24, playTick: play, custom: store.isCustom(tool)).padding(.leading, -2)
                } else {
                    SideIcon(name: icon, size: 30, playTick: play)
                        .padding(.leading, -4).padding(.trailing, -1)
                }
                // 字重不随选中变化：变粗会让这一行左右挤一下
                Text(title).font(T.ui(13, .medium)).foregroundStyle(on ? T.ink : T.ink2).lineLimit(1).help(title)
                if inferred { Text(L("推断")).font(T.ui(10)).foregroundStyle(T.ink3).fixedSize().help(L("没有登记过的工具，名字是按文件夹推断的")) }
                Spacer(minLength: 4)
                if locked {
                    Image(systemName: "lock").font(.system(size: 9, weight: .semibold)).foregroundStyle(T.ink3)
                        .help(L("这个工具里都是自带的 Skill，只能看"))
                }
                Text("\(count)").font(T.mono(11, .medium)).foregroundStyle(on ? T.ink : T.ink3)
            }
            .padding(.horizontal, 12)
            .frame(height: tool == nil ? 40 : 34)
            .opacity(tool != nil && count == 0 && !on ? 0.55 : 1)
            .background {
                RoundedRectangle(cornerRadius: 8).fill(Color(l: 0x000000, d: 0xFFFFFF, la: 0.04, da: 0.04)).opacity(hover && !on ? 1 : 0)
                if on {
                    CapFace(radius: 8)
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 2).fill(T.org).frame(width: 3, height: 12).shadow(color: T.org, radius: 3).offset(x: -6)
                        }
                        .matchedGeometryEffect(id: "selected", in: ns)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // 划过只变底色；图标的动效只留给点击
        .onHover { hover = $0 }
        .animation(rm ? nil : .easeOut(duration: 0.12), value: hover)
        .accessibilityLabel(L("%@，%@", title, count))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - 标题栏（内容区顶部 52 高）

struct TopBar<Trailing: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(T.ui(15, .bold)).foregroundStyle(T.ink)
                Text(subtitle).font(T.ui(11)).foregroundStyle(T.ink3).lineLimit(1)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.horizontal, 20)
        // 界面是阿拉伯语、系统却是从左往右时，窗口左上角的红黄绿按钮还在左边，顶栏右侧（镜像后在左边）给它们让出位置
        .padding(.trailing, Loc.isRTL && NSApp.userInterfaceLayoutDirection == .leftToRight ? 64 : 0)
        .frame(height: Dim.topBar)
        .background(LinearGradient(colors: [T.panel.mix(T.chassis, 0.3), T.panel], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .bottom) { T.line.frame(height: 1) }
        // 往下滚时内容会伸到标题栏区域，顶栏要压在上面
        .zIndex(1)
    }
}

extension Color {
    /// 两个颜色按比例混合（跟随深浅色）
    func mix(_ other: Color, _ t: Double) -> Color {
        Color(nsColor: NSColor(name: nil) { ap in
            var out = NSColor.clear
            ap.performAsCurrentDrawingAppearance {
                let a = NSColor(self).usingColorSpace(.sRGB) ?? .clear, b = NSColor(other).usingColorSpace(.sRGB) ?? .clear
                out = a.blended(withFraction: t, of: b) ?? a
            }
            return out
        })
    }
}

/// 两颗全局键：重新扫描、安装
struct GlobalKeys: View {
    @EnvironmentObject var store: AppStore
    var compact = false
    /// 顶栏很挤时，查找进度只写「还在找…」
    var tight = false
    var body: some View {
        if store.sweeping { SweepMeter(short: tight) } else { rescan }
        Button { store.showInstall = true } label: {
            HStack(spacing: 8) { Image(systemName: "plus").font(.system(size: 11, weight: .bold)); Text(L("安装 Skill")).lineLimit(1) }
        }
        .key(.orange)
        .help(L("从 GitHub、文件夹或 zip 安装 Skill"))
    }

    var rescan: some View {
        Button { store.refresh(animated: true) } label: {
            // 窄的时候也带文字：只留一个刷新图标，看不出是「重新扫描」
            HStack(spacing: 8) {
                Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                Text(L("重新扫描")).lineLimit(1)
                if !compact { KeyHint("⌘R") }
            }
        }
        .key()
        .help(L("重新扫描本机所有 Skill（⌘R）"))
        .disabled(store.scanning)
    }
}

// MARK: - 底部状态条：结果提示 + 撤销。推上来时内容区让位，不挡东西。

struct StatusBar: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var rm

    var body: some View {
        let msg = store.toast
        let failed = store.toastFailed
        // 这一条常驻：有没有提示，高度都不变，页面内容不会被它顶上顶下
        HStack(spacing: 12) {
            LED(color: msg == nil ? T.ink2.opacity(0.35) : (failed ? T.red : (store.countingUsage ? T.amb : T.grn)))
            Text(msg ?? L("停用和移到回收站都可以撤销"))
                .font(T.ui(12)).foregroundStyle(msg == nil ? T.ink2 : T.ink).lineLimit(1).truncationMode(.middle).help(msg ?? "")
                .id(msg ?? "").transition(.opacity)
            Spacer(minLength: 12)
            if store.lastBatch != nil {
                Button { store.undoLast() } label: { HStack(spacing: 4) { Text(L("撤销")); KeyHint("⌘Z") } }.key(height: 24)
                    .transition(.opacity)
            }
            if msg != nil {
                Button { store.toast = nil } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(T.ink2) }
                    .key(height: 24, square: true).help(L("关闭")).accessibilityLabel(L("关闭"))
                    .transition(.opacity)
            }
        }
        .padding(.horizontal, 20)
        .frame(height: 36)
        .background(T.chassis)
        .overlay(alignment: .top) { T.line.frame(height: 1) }
        .animation(rm ? nil : .easeOut(duration: 0.16), value: msg)
        .animation(rm ? nil : .easeOut(duration: 0.16), value: store.lastBatch != nil)
        // 普通提示 5 秒后淡回常驻的那句（⌘Z 仍然可以撤销）；失败和进行中的提示留着
        .task(id: msg) {
            guard msg != nil, !failed, !store.countingUsage else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, store.toast == msg { store.toast = nil }
        }
    }
}
