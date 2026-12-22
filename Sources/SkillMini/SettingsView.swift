import SwiftUI
import AppKit
import SkillMiniCore

// MARK: - 设置窗口（⌘,）：通用 + 关于

enum SettingsTab: String { case general, finder, about }

struct SettingsView: View {
    @EnvironmentObject var store: AppStore
    @AppStorage("SkillMiniSettingsTab") private var tab = SettingsTab.general.rawValue

    var body: some View {
        TabView(selection: $tab) {
            GeneralPane().tabItem { Label(L("通用"), systemImage: "gearshape") }.tag(SettingsTab.general.rawValue)
            FinderPane().tabItem { Label(L("查找"), systemImage: "magnifyingglass") }.tag(SettingsTab.finder.rawValue)
            AboutPane().tabItem { Label(L("关于"), systemImage: "info.circle") }.tag(SettingsTab.about.rawValue)
        }
        .frame(width: 520)
        .tint(T.org)
        // 换语言时设置窗口跟着重建
        .id(store.lang)
        .environment(\.layoutDirection, Loc.isRTL ? .rightToLeft : .leftToRight)
        .environment(\.locale, Loc.locale)
    }
}

/// 设置里的一行：左边名称 + 说明，右边控件
private struct SettingRow<Control: View>: View {
    let title: String
    var note: String? = nil
    @ViewBuilder var control: Control
    var body: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(T.ui(13, .medium)).foregroundStyle(T.ink)
                if let note { Text(note).font(T.ui(11)).foregroundStyle(T.ink3).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            control
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
}

private struct Group_<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(TrayFace(radius: 12))
    }
}

/// 外观：跟随系统 / 浅色 / 深色。存在 UserDefaults，重启后保持；改了马上作用到所有窗口。
enum Appearance: String {
    case system, light, dark
    static let key = "SkillMiniAppearance"
    static var stored: Appearance { Appearance(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .system }
    func apply() {
        switch self {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
    }
}

private struct GeneralPane: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject private var updater = Updater.shared
    @State private var showPrivacy = false
    @AppStorage(Appearance.key) private var appearance = Appearance.system.rawValue
    @AppStorage(MenuBar.showKey) private var menuBar = true
    @ObservedObject private var login = LoginItem.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Group_ {
                SettingRow(title: L("语言"), note: L("换语言后界面马上切换；系统菜单要重新打开 App 才会跟着换。")) {
                    Picker("", selection: Binding(get: { Loc.choice ?? "" }, set: { store.setLanguage($0.isEmpty ? nil : $0) })) {
                        Text(L("跟随系统")).tag("")
                        Divider()
                        ForEach(Loc.supported, id: \.self) { l in Text(Loc.nativeNames[l] ?? l).tag(l) }
                    }
                    .labelsHidden().fixedSize()
                }
            }
            Group_ {
                SettingRow(title: L("外观"), note: L("跟随系统时随 macOS 的浅色、深色自动切换；选浅色或深色就一直保持。")) {
                    Picker("", selection: $appearance) {
                        Text(L("跟随系统外观")).tag(Appearance.system.rawValue)
                        Divider()
                        Text(L("浅色")).tag(Appearance.light.rawValue)
                        Text(L("深色")).tag(Appearance.dark.rawValue)
                    }
                    .labelsHidden().fixedSize()
                    .onChange(of: appearance) { _, v in Appearance(rawValue: v)?.apply() }
                }
            }
            Group_ {
                SettingRow(title: L("在菜单栏显示"), note: L("关掉后，关窗口就会退出 Skill Mini，也不再开机启动。")) {
                    Toggle("", isOn: $menuBar).toggleStyle(SlideToggleStyle()).labelsHidden().accessibilityLabel(L("在菜单栏显示"))
                }
                T.line.frame(height: 1).padding(.horizontal, 16)
                SettingRow(title: L("开机时启动"), note: login.failed ? L("没打开。请到「系统设置 → 通用 → 登录项」里允许 Skill Mini。") : L("只出现在菜单栏，不弹窗口。")) {
                    if login.failed { Button(L("打开系统设置")) { login.openSystemSettings() }.key() }
                    Toggle("", isOn: Binding(get: { login.isOn }, set: { login.set($0) })).toggleStyle(SlideToggleStyle()).labelsHidden()
                        .disabled(!menuBar).accessibilityLabel(L("开机时启动"))
                }
            }
            Group_ {
                SettingRow(title: L("自动检查更新"), note: L("每天到 GitHub 看一次有没有新版本，有就提醒你，装不装由你决定。只发送版本号，不带任何个人数据。")) {
                    Toggle("", isOn: $updater.autoCheck).toggleStyle(SlideToggleStyle()).labelsHidden()
                        .disabled(!updater.configured)
                        .accessibilityLabel(L("自动检查更新"))
                }
                T.line.frame(height: 1).padding(.horizontal, 16)
                SettingRow(title: L("当前版本 %@", AppVersion.short),
                           note: updater.configured ? nil : L("这是自己从源码构建的版本，不会自动更新。点「检查更新」会打开下载页。")) {
                    Button(L("检查更新…")) { updater.checkNow() }.key()
                        .disabled(updater.configured && !updater.canCheck)
                }
            }
            Group_ {
                SettingRow(title: L("隐私"), note: L("只在本机运行，不上传你的 Skill 和对话记录。")) {
                    Button(L("查看隐私说明")) { showPrivacy = true }.key()
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(T.panel)
        .sheet(isPresented: $showPrivacy) { PrivacyView(firstRun: false) { showPrivacy = false } }
        .onReceive(NotificationCenter.default.publisher(for: .skillMiniCloseSheets)) { _ in showPrivacy = false }
        // 可能刚在系统设置里改过登录项
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in login.refresh() }
        .onAppear { login.refresh() }
    }
}

private struct AboutPane: View {
    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 16) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 72, height: 72)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Skill Mini").font(T.ui(20, .bold)).foregroundStyle(T.ink)
                    Text(L("版本 %@（%@）", AppVersion.short, AppVersion.build)).font(T.mono(11, .medium)).foregroundStyle(T.ink3)
                    Text(L("找出这台 Mac 上所有 AI 工具的 Skill，管理和体检。免费、开源，数据只在本机。"))
                        .font(T.ui(12)).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Group_ {
                link(L("官网"), "ai798lab.com/tools/skillmini", Links.site, "globe")
                T.line.frame(height: 1).padding(.horizontal, 16)
                link("GitHub", "ai798-Lab/SkillMini", Links.repo, "chevron.left.forwardslash.chevron.right")
                T.line.frame(height: 1).padding(.horizontal, 16)
                link(L("更新日志"), "CHANGELOG.md", Links.changelog, "list.bullet.rectangle")
                T.line.frame(height: 1).padding(.horizontal, 16)
                link(L("反馈问题或建议"), "GitHub Issues", Links.issues, "bubble.left")
            }
            HStack(spacing: 4) {
                Text(L("以 MIT 许可证开源")).foregroundStyle(T.ink3)
                Button(L("查看许可证")) { NSWorkspace.shared.open(Links.license) }.buttonStyle(.link)
                Spacer(minLength: 8)
                Text("© 2026 ai798 Lab").foregroundStyle(T.ink3)
            }
            .font(T.ui(11))
        }
        .padding(20)
        .background(T.panel)
    }

    func link(_ title: String, _ detail: String, _ url: URL, _ icon: String) -> some View {
        Button { NSWorkspace.shared.open(url) } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.system(size: 12, weight: .semibold)).foregroundStyle(T.org).frame(width: 18)
                Text(title).font(T.ui(13, .medium)).foregroundStyle(T.ink)
                Spacer(minLength: 8)
                Text(detail).font(T.mono(11, .medium)).foregroundStyle(T.ink3).lineLimit(1)
                Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)).foregroundStyle(T.ink3)
            }
            .padding(.horizontal, 16).frame(height: 40).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint(url.absoluteString)
    }
}

// MARK: - 隐私说明：第一次打开时弹出，设置里也能再看

enum Privacy {
    static let seenKey = "SkillMiniPrivacySeen"
    static var needsShowing: Bool {
        ProcessInfo.processInfo.environment["SKILLMINI_SHOW_PRIVACY"] != nil || !UserDefaults.standard.bool(forKey: seenKey)
    }
}

struct PrivacyView: View {
    let firstRun: Bool
    let done: () -> Void
    @ObservedObject private var updater = Updater.shared
    @State private var atLogin = true

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                Text(firstRun ? L("开始之前，先说清楚 Skill Mini 会做什么") : L("隐私说明"))
                    .font(T.ui(18, .bold)).foregroundStyle(T.ink).fixedSize(horizontal: false, vertical: true)
                Text(L("它只在你的电脑上运行，没有账号，也没有任何统计。"))
                    .font(T.ui(12)).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.bottom, 20)

            VStack(alignment: .leading, spacing: 16) {
                point(1, L("会读这些位置"),
                      L("~/.claude、~/.codex、~/.agents 里的 Skill 和开关设置，插件和项目里的 Skill 文件夹，其他 AI 工具存放 Skill 的文件夹，以及本机的对话记录。对话记录只用来数每个 Skill 被调用了几次，不保存对话内容。"))
                point(2, L("数据不上传"),
                      L("你的 Skill 和对话记录不会离开这台电脑。只有两种情况会联网：从 GitHub 安装 Skill，和检查更新。"))
                point(3, L("删除先进回收站"),
                      L("移走的 Skill 先放进 Skill Mini 自己的回收站，30 天内都能恢复。"))
                point(4, L("操作可以撤销"),
                      L("停用、启用、移走都能按 ⌘Z 撤销。改设置文件之前会先备份一份。"))
            }
            .padding(16)
            .background(TrayFace(radius: 12))

            if updater.configured {
                HStack(spacing: 12) {
                    Toggle("", isOn: $updater.autoCheck).toggleStyle(SlideToggleStyle()).labelsHidden()
                        .accessibilityLabel(L("自动检查更新"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("自动检查更新")).font(T.ui(13, .medium)).foregroundStyle(T.ink)
                        Text(L("每天到 GitHub 看一次有没有新版本，以后可以在设置里改。"))
                            .font(T.ui(11)).foregroundStyle(T.ink3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 16)
            }

            if firstRun {
                HStack(spacing: 12) {
                    Toggle("", isOn: $atLogin).toggleStyle(SlideToggleStyle()).labelsHidden()
                        .accessibilityLabel(L("开机时启动"))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("开机时启动")).font(T.ui(13, .medium)).foregroundStyle(T.ink)
                        Text(L("只出现在菜单栏，不弹窗口。")).font(T.ui(11)).foregroundStyle(T.ink3).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 12)
            }

            HStack {
                Spacer()
                Button(firstRun ? L("知道了，开始使用") : L("好的")) {
                    UserDefaults.standard.set(true, forKey: Privacy.seenKey)
                    if firstRun { LoginItem.shared.set(atLogin) }
                    done()
                }
                .key(.orange)
                .keyboardShortcut(.defaultAction)
            }
            .padding(.top, 20)
        }
        .padding(24)
        .frame(width: 520)
        .background(T.panel)
        .environment(\.layoutDirection, Loc.isRTL ? .rightToLeft : .leftToRight)
        .interactiveDismissDisabled(firstRun)
    }

    func point(_ n: Int, _ title: String, _ body: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(Fmt.pad(n)).font(T.mono(12, .bold)).foregroundStyle(T.org)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(T.ui(13, .semibold)).foregroundStyle(T.ink)
                Text(body).font(T.ui(12)).foregroundStyle(T.ink2).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - 菜单：关于 / 检查更新

struct AboutMenuItem: View {
    @Environment(\.openSettings) private var openSettings
    var body: some View {
        Button(L("关于 Skill Mini")) {
            UserDefaults.standard.set(SettingsTab.about.rawValue, forKey: "SkillMiniSettingsTab")
            NSApp.activate(ignoringOtherApps: true)
            openSettings()
        }
        Button(L("检查更新…")) { Updater.shared.checkNow() }
    }
}
