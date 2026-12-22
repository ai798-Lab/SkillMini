import SwiftUI
import AppKit
import ServiceManagement
import SkillMiniCore

// 菜单栏常驻：图标、快捷弹层、关窗口后留在菜单栏、开机启动。
// 版式见 design/ui/菜单栏弹层稿-0.3.2.html。

// MARK: - 常驻开关与 Dock 图标

@MainActor
enum MenuBar {
    static let showKey = "SkillMiniMenuBar"
    static let introKey = "SkillMiniMenuBarIntroSeen"
    static let windowID = "main"
    /// 是否在菜单栏显示；默认显示
    static var on: Bool { UserDefaults.standard.object(forKey: showKey) as? Bool ?? true }

    /// 开机自动启动的这一次：不弹主窗口。用户主动打开窗口后就失效
    static var quiet = false

    /// 主窗口、设置、更新提示这类正经窗口；弹层和菜单栏图标自己的窗口不算
    private static var realWindows: [NSWindow] {
        NSApp.windows.filter { $0.styleMask.contains(.titled) && $0.canBecomeMain && !($0 is NSPanel) && ($0.isVisible || $0.isMiniaturized) }
    }

    /// 有窗口就有 Dock 图标，没窗口就只留菜单栏图标
    static func syncDock() {
        let want: NSApplication.ActivationPolicy = realWindows.isEmpty && on ? .accessory : .regular
        if NSApp.activationPolicy() != want { NSApp.setActivationPolicy(want) }
    }

    /// 要开窗口之前调用：先把 Dock 图标放回来，窗口才会到最前面
    static func willOpenWindow() {
        quiet = false
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// 设置里关掉，或者按住 ⌘ 把图标拖出菜单栏
    static func shownChanged(_ shown: Bool) {
        LoginItem.shared.menuBarChanged(shown)
        if !shown, realWindows.isEmpty { NSApp.terminate(nil) } else { syncDock() }
    }
}

// MARK: - 开机启动

/// 默认打开。以系统「登录项」里的真实状态为准，用户在系统设置里关掉的不会被重新打开。
@MainActor
final class LoginItem: ObservableObject {
    static let shared = LoginItem()
    private static let decidedKey = "SkillMiniLoginItemDecided", fakeKey = "SkillMiniLoginItemFake", pausedKey = "SkillMiniLoginItemPaused"
    @Published private(set) var isOn = false
    @Published private(set) var failed = false

    /// 只有装在「应用程序」里的正式版才登记；沙盒演示和临时构建只改自己的标记，不碰系统登录项
    private let real: Bool = {
        let p = Bundle.main.bundlePath
        return ProcessInfo.processInfo.environment["SKILLMINI_HOME"] == nil
            && (p.hasPrefix("/Applications/") || p.hasPrefix(NSHomeDirectory() + "/Applications/"))
    }()

    private init() { refresh() }

    func refresh() { isOn = real ? SMAppService.mainApp.status == .enabled : UserDefaults.standard.bool(forKey: Self.fakeKey) }

    /// 第一次用到带菜单栏的版本时打开一次；之后全听用户的
    func turnOnOnce() {
        guard MenuBar.on, !UserDefaults.standard.bool(forKey: Self.decidedKey) else { return }
        set(true)
    }

    func set(_ on: Bool) {
        UserDefaults.standard.set(true, forKey: Self.decidedKey)
        failed = false
        if real {
            do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { failed = on }
            if on, SMAppService.mainApp.status == .requiresApproval { failed = true }
        } else { UserDefaults.standard.set(on, forKey: Self.fakeKey) }
        refresh()
    }

    /// 菜单栏图标关了，开机启动后就什么都看不见，所以先暂停；图标放回来时按原来的选择恢复
    func menuBarChanged(_ shown: Bool) {
        let d = UserDefaults.standard
        if !shown {
            d.set(isOn, forKey: Self.pausedKey)
            if isOn { set(false) }
        } else if d.bool(forKey: Self.pausedKey) {
            d.removeObject(forKey: Self.pausedKey)
            set(true)
        }
    }

    func openSystemSettings() { SMAppService.openSystemSettingsLoginItems() }
}

// MARK: - 菜单栏图标：App 图标那张脸的单色版

struct MenuBarLabel: View {
    @ObservedObject var store: AppStore
    var body: some View {
        let todo = store.plan.items.count
        Image(nsImage: todo > 0 ? Self.dotted : Self.plain)
            .accessibilityLabel(todo > 0 ? L("%@，%@", "Skill Mini", L("先处理这几个") + " \(todo)") : "Skill Mini")
    }
    static let plain = draw(dot: false), dotted = draw(dot: true)

    private static func draw(dot: Bool) -> NSImage {
        // 按 18 格画，y 向下
        let img = NSImage(size: NSSize(width: 18, height: 18), flipped: true) { _ in
            func round(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> NSBezierPath {
                NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
            }
            func cut(_ p: NSBezierPath) {
                NSGraphicsContext.current?.compositingOperation = .clear
                p.fill()
                NSGraphicsContext.current?.compositingOperation = .sourceOver
            }
            NSColor.black.set()
            round(1.5, 1.8, 15, 14.6, 3.6).fill()
            cut(round(3.6, 4, 10.8, 7.4, 2))
            NSColor.black.set()
            round(6, 5.6, 1.9, 4.2, 0.95).fill()
            round(10.1, 5.6, 1.9, 4.2, 0.95).fill()
            cut(NSBezierPath(ovalIn: NSRect(x: 11.7, y: 12.9, width: 2, height: 2)))
            if dot {
                cut(NSBezierPath(ovalIn: NSRect(x: 11.2, y: -0.6, width: 7.4, height: 7.4)))
                NSColor.black.set()
                NSBezierPath(ovalIn: NSRect(x: 12.4, y: 0.6, width: 5, height: 5)).fill()
            }
            return true
        }
        img.isTemplate = true     // 跟着菜单栏深浅变色
        return img
    }
}

// MARK: - 弹层

struct MenuPopover: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var rm
    @AppStorage(MenuBar.introKey) private var introSeen = false
    @ObservedObject private var login = LoginItem.shared
    @State private var query = ""
    @FocusState private var typing: Bool

    var q: String { query.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        VStack(spacing: 0) {
            search.padding(.init(top: 12, leading: 12, bottom: 0, trailing: 12))
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if !q.isEmpty { results } else {
                        if !introSeen { intro }
                        ScorePanel { go { store.healthScope = .overview; store.go(.health) } }
                        // 有说明时先不列，免得一打开就要滚动
                        if introSeen { if store.plan.items.isEmpty { usage } else { todo } }
                    }
                }
                .padding(.init(top: 10, leading: 12, bottom: 12, trailing: 12))
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(maxHeight: .infinity)
            if let m = store.toast { message(m) }
            footer
        }
        // 几种状态一样大：弹层随内容变高矮会跳
        .frame(width: 340, height: 412)
        .background(T.panel)
        .tint(T.org)
        .id(store.lang)
        .environment(\.layoutDirection, Loc.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Loc.locale)
        .background(OnOpen { opened() })
    }

    /// 每次点开：清掉上次搜的字，光标放进搜索框；离上次扫描超过 10 分钟就在后台重扫一次
    func opened() {
        query = ""
        DispatchQueue.main.async { typing = true }
        if let at = store.lastScanAt, Date().timeIntervalSince(at) > 600 { store.refresh() }
    }

    /// 收起弹层。交出焦点即可，由系统来关，图标的按下状态才会跟着复原
    func dismiss() { NSApp.windows.first { $0.isVisible && $0 is NSPanel && $0.contentView.map { v in OnOpen.find(in: v) } == true }?.resignKey() }

    /// 打开主窗口并跳到某处
    func go(_ act: () -> Void = {}) {
        act()
        dismiss()
        MenuBar.willOpenWindow()
        openWindow(id: MenuBar.windowID)
    }

    // MARK: 搜索

    var search: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .medium)).foregroundStyle(T.ink3)
            TextField("", text: $query, prompt: Text(L("找 Skill，直接开关")).foregroundStyle(T.ink3))
                .textFieldStyle(.plain).font(T.ui(13)).foregroundStyle(T.ink).focused($typing)
                .accessibilityLabel(L("找 Skill，直接开关"))
                .onExitCommand { if query.isEmpty { dismiss() } else { query = "" } }
            if !query.isEmpty {
                Button { query = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(T.ink3) }
                    .buttonStyle(.plain).help(L("清空搜索")).accessibilityLabel(L("清空搜索"))
            }
        }
        .padding(.horizontal, 10).frame(height: 32)
        .background(WellFace())
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(T.org, lineWidth: 1.5).opacity(typing && !query.isEmpty ? 1 : 0))
    }

    @ViewBuilder var results: some View {
        let list = store.rows(.all).filter { store.matches($0, q) }
            .sorted { ($0.own ? 1 : 0, $0.last90, $0.total, $1.lead.name.lowercased()) > ($1.own ? 1 : 0, $1.last90, $1.total, $0.lead.name.lowercased()) }
        if list.isEmpty {
            Text(L("没找到「%@」。换个名字或用途试试。", q)).font(T.ui(12)).foregroundStyle(T.ink2).padding(.horizontal, 4)
        } else {
            LazyVStack(alignment: .leading, spacing: 4) {
                HStack { Text(L("找到 %@ 个", list.count)); Spacer(minLength: 8); if !store.usage.isEmpty { Text(L("近 90 天调用")) } }
                    .font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1).padding(.horizontal, 4).padding(.bottom, 2)
                ForEach(list) { r in ResultRow(row: r) { go { store.show(r.lead.id) } } }
            }
        }
    }

    // MARK: 先处理这几个 / 没有要处理的

    var todo: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(L("先处理这几个")).font(T.ui(12, .semibold)).foregroundStyle(T.ink)
                Spacer(minLength: 0)
                let now = store.report.score.total
                if store.plan.after > now { Text(L("总分能从 %@ 到 %@", now, store.plan.after)).font(T.ui(12)).foregroundStyle(T.ink2) }
            }
            .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, 6).frame(height: 22)
            ForEach(store.plan.items.prefix(3)) { p in
                PopRow(tool: p.tool, title: title(p), value: p.gain > 0 ? L("涨 %@ 分", p.gain) : L("腾出 %@ 字符", p.chars.formatted())) {
                    go { store.start(p) }
                }
            }
        }
        .padding(6).background(TrayFace(radius: 12))
    }

    func title(_ p: Priority) -> String {
        switch p.kind {
        case .idle: return L("%@ 个没用过的", p.skillIDs.count)
        case .heavy: return L("插件「%@」（%@ 个 Skill）", p.name, p.skillIDs.count)
        case .duplicate: return L("%@ 重复", p.name)
        case .long: return L("%@ 描述太长", p.name)
        }
    }

    var usage: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(L("描述占的位置")).font(T.ui(12, .semibold)).foregroundStyle(T.ink).lineLimit(1).padding(.horizontal, 6).frame(height: 22)
            ForEach(Tool.rated.filter { (store.toolCounts[$0]?.all ?? 0) > 0 }, id: \.self) { t in
                PopRow(tool: t, title: t.fullName, value: "\(store.toolReports[t]?.budgets.first { $0.tool == t }?.percent ?? 0)%") {
                    go { store.healthScope = .tool(t); store.go(.health) }
                }
            }
        }
        .padding(6).background(TrayFace(radius: 12))
    }

    // MARK: 第一次出现的说明

    var intro: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(L("Skill Mini 以后就在这里")).font(T.ui(13, .semibold)).foregroundStyle(T.ink)
                Text(login.isOn ? L("关掉窗口也不会退出。开机时会自动启动，只出现在菜单栏，不弹窗口。") : L("关掉窗口也不会退出。"))
                    .font(T.ui(12)).lineSpacing(2).foregroundStyle(T.ink2)
            }
            .fixedSize(horizontal: false, vertical: true)
            ViewThatFits(in: .horizontal) { HStack(spacing: 8) { introKeys }; VStack(alignment: .leading, spacing: 8) { introKeys } }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(TrayFace(radius: 10))
    }
    @ViewBuilder var introKeys: some View {
        Button(L("知道了")) { introSeen = true }.key(height: 28)
        if login.isOn { Button(L("不要开机启动")) { login.set(false); introSeen = true }.key(height: 28) }
    }

    // MARK: 底部

    func message(_ m: String) -> some View {
        HStack(spacing: 8) {
            LED(color: store.toastFailed ? T.red : (store.countingUsage ? T.amb : T.grn))
            Text(m).font(T.ui(12)).foregroundStyle(T.ink).lineLimit(2).fixedSize(horizontal: false, vertical: true).help(m)
            Spacer(minLength: 4)
            if store.lastBatch != nil { Button(L("撤销")) { store.undoLast() }.key(height: 24) }
            else if store.toastFailed {
                Button { store.toast = nil } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                    .key(height: 24, square: true).accessibilityLabel(L("关闭"))
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 36)
        .background(T.chassis)
        .overlay(alignment: .top) { T.line.frame(height: 1) }
        // 主窗口关着的时候，由这里负责到点收起
        .task(id: m) {
            guard !store.toastFailed, !store.countingUsage else { return }
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled, store.toast == m { store.toast = nil }
        }
    }

    var footer: some View {
        HStack(spacing: 8) {
            Button(L("打开主窗口")) { go() }.key(.orange, height: 28)
            Spacer(minLength: 4)
            small("arrow.clockwise", L("重新扫描")) { store.refresh(animated: true) }.disabled(store.scanning)
            small("gearshape", L("设置")) {
                UserDefaults.standard.set(SettingsTab.general.rawValue, forKey: "SkillMiniSettingsTab")
                dismiss()
                MenuBar.willOpenWindow()
                openSettings()
            }
            small("power", L("退出 Skill Mini")) { NSApp.terminate(nil) }
        }
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 12)
        .overlay(alignment: .top) { T.line.frame(height: 1) }
    }
    func small(_ icon: String, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: icon).font(.system(size: 12, weight: .semibold)) }
            .key(height: 28, square: true).help(name).accessibilityLabel(name)
    }
}

/// 分数、等级、一句为什么
private struct ScorePanel: View {
    @EnvironmentObject var store: AppStore
    let open: () -> Void
    var body: some View {
        let s = store.report.score
        let ready = !store.skills.isEmpty
        Button(action: open) {
            LCDPanel(radius: 13) {
                VStack(alignment: .leading, spacing: 10) {
                    if ready {
                        HStack(alignment: .bottom, spacing: 10) {
                            DotMatrix(text: Fmt.pad(s.total), dot: 4.6)
                            LED(color: s.grade.led).padding(.bottom, 2)
                            Text(s.grade.label).font(T.ui(18, .bold)).foregroundStyle(Color(hex: 0xFF8A3D)).lineLimit(1).minimumScaleFactor(0.6)
                            Spacer(minLength: 0)
                        }
                        // 时间放右上角，状态词在右下，两者错开高度，长的语言也不互相挤
                        .overlay(alignment: .topTrailing) {
                            Text(store.scanning ? L("正在扫描…") : (store.lastScanAt.map { L("扫描于 %@", Fmt.time($0)) } ?? ""))
                                .font(T.ui(11)).foregroundStyle(Color(hex: 0xA8A49B)).lineLimit(1).fixedSize()
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(ready ? store.headline : (store.scanning ? L("正在扫描…") : L("这台电脑上还没有装 Skill。打开主窗口可以安装。")))
                        .font(T.ui(12)).lineSpacing(2).foregroundStyle(T.lcdText).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(ready ? L("健康总分 %@ 分，%@", s.total, s.grade.label) : (store.scanning ? L("正在扫描…") : L("打开主窗口")))
    }
}

/// 弹层里的一行：图标、名字、数值，点了去主窗口
private struct PopRow: View {
    let tool: Tool, title: String, value: String
    let action: () -> Void
    @State private var hover = false
    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                ToolIcon(tool: tool, size: 20)
                Text(title).font(T.ui(13)).foregroundStyle(T.ink).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                Text(value).font(T.ui(12, .semibold)).foregroundStyle(T.ink).fixedSize()
                Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(T.ink3)
            }
            .lineLimit(1).padding(.horizontal, 10).frame(height: 36)
            .background(StripFace(hovering: hover)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { hover = $0 }.help(title)
        .accessibilityLabel(L("%@，%@", tool.fullName, title) + " " + value)
    }
}

/// 搜到的一个 Skill：只有一份、又能单独开关的，直接给开关；其余点进主窗口处理
private struct ResultRow: View {
    @EnvironmentObject var store: AppStore
    let row: AppStore.ListRow
    let open: () -> Void
    @State private var hover = false
    var body: some View {
        let s = row.lead, n = row.group.copies.count
        let direct = n == 1 && s.canToggle && !s.togglesWholePlugin && !s.symlinkBroken
        HStack(spacing: 8) {
            Button(action: open) {
                HStack(spacing: 8) {
                    ToolIcon(tool: s.tool, size: 20, custom: store.isCustom(s.tool))
                    Text(s.name).font(T.mono(12)).foregroundStyle(T.ink).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                    Text(note(n)).font(T.ui(11)).foregroundStyle(T.ink3).fixedSize()
                    if !direct { Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(T.ink3) }
                }
                .frame(maxHeight: .infinity).contentShape(Rectangle())
            }
            .buttonStyle(.plain).help(s.name)
            if direct {
                Toggle(L("启用 %@", s.name), isOn: Binding(get: { s.isActive }, set: { _ in store.toggle(s) }))
                    .toggleStyle(SlideToggleStyle()).labelsHidden()
            }
        }
        .lineLimit(1).padding(.leading, 10).padding(.trailing, direct ? 6 : 10).frame(height: 36)
        .background(StripFace(hovering: hover)).opacity(s.isActive || !direct ? 1 : 0.7)
        .onHover { hover = $0 }
    }
    func note(_ n: Int) -> String {
        if n > 1 { return L("%@ 份", n) }
        if row.lead.togglesWholePlugin { return L("插件") }
        guard row.lead.tool.isScored, !store.usage.isEmpty else { return "" }
        return row.last90 > 0 ? L("%@ 次", row.last90) : L("没用过")
    }
}

/// 弹层每次点开时通知一声（弹层的窗口不销毁，onAppear 只在第一次来）
private struct OnOpen: NSViewRepresentable {
    let act: () -> Void
    final class V: NSView {
        var act: () -> Void = {}
        private var token: NSObjectProtocol?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let token { NotificationCenter.default.removeObserver(token) }
            token = nil
            guard let window else { return }
            token = NotificationCenter.default.addObserver(forName: NSWindow.didBecomeKeyNotification, object: window, queue: .main) { [weak self] _ in self?.act() }
        }
        deinit { if let token { NotificationCenter.default.removeObserver(token) } }
    }
    static func find(in v: NSView) -> Bool { v is V || v.subviews.contains(where: find) }
    func makeNSView(context: Context) -> V { let v = V(); v.act = act; return v }
    func updateNSView(_ v: V, context: Context) { v.act = act }
}
