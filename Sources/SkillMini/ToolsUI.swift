import SwiftUI
import AppKit
import SkillMiniCore

// MARK: - 工具图标：专属卡带 / 本机 App 图标 / 空白标签卡带

struct ToolIcon: View {
    let tool: Tool
    var size: CGFloat = 24
    var playTick = 0
    var custom = false

    private static var apps: [Tool: NSImage?] = [:]
    /// 装了 App 就用它自己的图标
    static func appImage(_ t: Tool) -> NSImage? {
        if let hit = apps[t] { return hit }
        var img: NSImage?
        if t.isFolder { img = NSWorkspace.shared.icon(for: .folder) }
        else {
            let names = ToolCatalog.byID[t.rawValue]?.apps ?? (t.rawValue.hasPrefix("other:") ? [t.label + ".app"] : [])
            for dir in Env().applicationDirs { for n in names where img == nil && FS.isDir(dir + "/" + n) {
                img = NSWorkspace.shared.icon(forFile: dir + "/" + n)
            } }
        }
        apps[t] = img
        return img
    }
    /// 空白标签上手写的字：认识的写名字头两个字母，认不出的写问号
    var mono: String {
        if custom { return "+" }
        guard tool.isKnown, let c = tool.label.first else { return "?" }
        return c.isASCII ? String(tool.label.prefix(2)) : String(c)
    }

    var body: some View {
        Group {
            if tool == .claude { SideIcon(name: "cc", size: size, playTick: playTick) }
            else if tool == .codex { SideIcon(name: "cx", size: size, playTick: playTick) }
            else if tool == .antigravity { SideIcon(name: "ag", size: size, playTick: playTick) }
            else if !custom, let img = Self.appImage(tool) {
                Image(nsImage: img).resizable().interpolation(.high).frame(width: size, height: size)
            } else {
                SideIcon(name: custom ? "gen-dash" : "gen", size: size, playTick: playTick)
                    .overlay {
                        Text(mono).font(.system(size: size * 0.165, weight: .bold, design: .monospaced)).foregroundStyle(Color(hex: 0x3B3833))
                            .position(x: size * 27.5 / 64, y: size * 24.6 / 64)
                    }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// 一叠小图标：最多 4 个，多的写 +n
struct ToolStack: View {
    @EnvironmentObject var store: AppStore
    let tools: [Tool]
    var body: some View {
        HStack(spacing: 2) {
            ForEach(tools.prefix(tools.count > 4 ? 3 : 4), id: \.self) { ToolIcon(tool: $0, size: 18, custom: store.isCustom($0)) }
            if tools.count > 4 {
                Text("+\(tools.count - 3)").font(T.mono(10, .medium)).foregroundStyle(T.ink2)
                    .padding(.horizontal, 4).frame(height: 16).background(WellFace(radius: 4))
            }
        }
        .fixedSize()
        .help(tools.map(\.fullName).joined(separator: Loc.listGap))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tools.map(\.fullName).joined(separator: Loc.listGap))
    }
}

extension AppStore {
    func isCustom(_ t: Tool) -> Bool { !t.isKnown && customFolders.contains { "other:" + $0.name == t.rawValue } }
    func count(_ t: Tool) -> Int {
        let c = toolCounts[t] ?? ToolCount()
        switch scope { case .own: return c.own; case .bundled: return c.bundled; case .all: return c.all }
    }
}

// MARK: - 侧栏里的工具列表

struct ToolSideList: View {
    @EnvironmentObject var store: AppStore
    let sel: String
    let ns: Namespace.ID
    @State private var more = false // 每次打开都从收起开始，不一上来铺满
    @State private var query = ""

    static let pinned: [Tool] = [.claude, .codex, .antigravity]
    static let shownCount = 5

    var rest: [Tool] {
        store.toolCounts.filter { !Self.pinned.contains($0.key) && $0.value.all > 0 }.map(\.key)
            .sorted { (store.count($0), $1.label.lowercased()) > (store.count($1), $0.label.lowercased()) }
    }

    var body: some View {
        let list = rest
        let q = query.trimmingCharacters(in: .whitespaces)
        let match = { (t: Tool) in q.isEmpty || t.fullName.localizedCaseInsensitiveContains(q) }
        // 收起时也保证选中的那个看得见
        let visible = more ? list.filter(match) : list.enumerated().filter { $0.offset < Self.shownCount || sel == $0.element.rawValue }.map(\.element)
        VStack(alignment: .leading, spacing: 0) {
            HStack { MonoLabel(L("工具"), tracking: 1.6); Spacer(); MonoLabel(L("共 %@ 个", store.toolTotal)) }
                .padding(.init(top: 16, leading: 12, bottom: 8, trailing: 12))
            if more {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 10, weight: .semibold)).foregroundStyle(T.ink3)
                    TextField(L("筛选工具"), text: $query).textFieldStyle(.plain).font(T.ui(12)).foregroundStyle(T.ink)
                }
                .padding(.horizontal, 8).frame(height: 26).background(WellFace(radius: 7)).padding(.horizontal, 4).padding(.bottom, 4)
            }
            ForEach(Self.pinned.filter { !more || match($0) }, id: \.self) { item($0) }
            if !visible.isEmpty { MonoLabel(L("其他工具"), tracking: 1.6).padding(.init(top: 12, leading: 12, bottom: 6, trailing: 12)) }
            ForEach(visible, id: \.self) { item($0) }
            if list.count > Self.shownCount {
                Button { more.toggle(); query = "" } label: {
                    HStack(spacing: 8) {
                        Image(systemName: more ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .bold)).frame(width: 24)
                        Text(more ? L("收起") : L("更多 %@ 个工具", list.count - visible.count)).font(T.ui(12, .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(T.ink3).padding(.horizontal, 10).frame(height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    func item(_ t: Tool) -> some View {
        let c = store.toolCounts[t] ?? AppStore.ToolCount()
        return SideItem(icon: "", tool: t, title: t.fullName, count: store.count(t), on: sel == t.rawValue,
                        locked: c.own == 0 && c.bundled > 0, inferred: !t.isKnown && !store.isCustom(t), ns: ns) { store.go(.all, filter: .tool(t)) }
    }
}

// MARK: - 后台查找的进度

struct SweepMeter: View {
    @EnvironmentObject var store: AppStore
    var short = false
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.mini).tint(Color(hex: 0xFF8A3D)).environment(\.colorScheme, .dark)
            Text(store.sweptFolders > 0 && !short ? L("还在找 · 已看 %@ 个文件夹", store.sweptFolders.formatted(), store.sweptFolders) : L("还在找…"))
                .font(T.mono(11, .medium)).monospacedDigit().foregroundStyle(Color(hex: 0xFF8A3D)).lineLimit(1)
        }
        .padding(.horizontal, 10).frame(height: 30)
        .background(RoundedRectangle(cornerRadius: 8).fill(T.lcd))
        .fixedSize()
        .help(L("在后台补查目录表里没有的位置，可以照常使用。"))
    }
}

// MARK: - 已忽略的位置

struct IgnoredSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var reason: IgnoreReason?

    var body: some View {
        // 已经算进来的留在最上面，方便改回去
        let list = store.ignoredPlaces.filter { reason == nil || $0.reason == reason }
            .sorted { (store.included.contains($0.path) ? 1 : 0, $0.count, $1.path) > (store.included.contains($1.path) ? 1 : 0, $1.count, $0.path) }
        let total = store.ignoredPlaces.reduce(0) { $0 + $1.count }
        VStack(alignment: .leading, spacing: 0) {
            Text(L("已忽略的位置")).font(T.ui(17, .bold)).foregroundStyle(T.ink)
            Text(L("这些地方也有 SKILL.md，但看起来不是正在用的 Skill，所以没算进来。觉得哪一处在用，点「算进来」。"))
                .font(T.ui(13)).foregroundStyle(T.ink2).lineSpacing(3).fixedSize(horizontal: false, vertical: true).padding(.top, 4).padding(.bottom, 12)
            FlowLayout(spacing: 8) {
                tab(nil, L("全部"), total)
                ForEach(IgnoreReason.allCases, id: \.self) { r in
                    let n = store.ignoredPlaces.filter { $0.reason == r }.reduce(0) { $0 + $1.count }
                    if n > 0 { tab(r, r.label, n) }
                }
            }
            .padding(.bottom, 12)
            VStack(spacing: 0) {
                if list.isEmpty {
                    Text(store.sweeping ? L("还在找…") : L("没有被忽略的位置")).font(T.ui(13)).foregroundStyle(T.ink3).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(list) { row($0) }
                        }
                        .padding(.vertical, 1)
                    }
                }
            }
            .padding(8).background(TrayFace())
            if !(DeepSearch.on && DeepSearch.granted) {
                HintLine(text: L("文稿、桌面、下载、iCloud 云盘没有查。想查得更全，到「设置 › 查找」打开深度查找。")).padding(.top, 12)
            }
            if !store.unreadablePlaces.isEmpty {
                HintLine(text: L("有 %@ 个文件夹没有权限，没查成。", store.unreadablePlaces.count), led: T.amb).padding(.top, 8)
                    .help(store.unreadablePlaces.prefix(20).map(Fmt.home).joined(separator: "\n"))
            }
            HStack { Spacer(); Button(L("好的")) { dismiss() }.key(.orange, height: 36).keyboardShortcut(.defaultAction) }.padding(.top, 16)
        }
        .padding(24)
        .frame(width: 760, height: 600)
        .background(T.panel)
    }

    func tab(_ r: IgnoreReason?, _ name: String, _ n: Int) -> some View {
        Button { reason = r } label: {
            HStack(spacing: 6) { Text(name); Text(n.formatted()).font(T.mono(11, .medium)).foregroundStyle(reason == r ? T.panel.opacity(0.8) : T.ink3) }
        }
        .key(reason == r ? .dark : .plain, height: 26)
        .accessibilityAddTraits(reason == r ? .isSelected : [])
    }

    func row(_ g: IgnoredLocation) -> some View {
        let on = store.included.contains(g.path)
        return HStack(spacing: 12) {
            ToolIcon(tool: g.tool, size: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(Fmt.home(g.path)).font(T.mono(12, .medium)).foregroundStyle(T.ink).lineLimit(1).truncationMode(.middle).help(g.path)
                Text("\(g.tool.fullName) · \(g.reason.label)").font(T.ui(11)).foregroundStyle(T.ink3).lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(g.count.formatted()).font(T.mono(12, .bold)).foregroundStyle(T.ink2)
            Button { NSWorkspace.shared.open(URL(fileURLWithPath: g.path)) } label: { Image(systemName: "folder").font(.system(size: 11)) }
                .key(height: 26, square: true).help(L("在 Finder 中显示")).accessibilityLabel(L("在 Finder 中显示"))
            Button(on ? L("改回忽略") : L("算进来")) { store.setIncluded(g.path, !on) }.key(height: 26)
        }
        .padding(.horizontal, 12).frame(height: 48)
        .background(StripFace(selected: on))
        .padding(.horizontal, 2)
    }
}

// MARK: - 设置 › 查找

/// 深度查找：默认关。打开后还要用户自己在系统设置里给「完全磁盘访问」
enum DeepSearch {
    static let key = "SkillMiniDeepSearch"
    static var on: Bool { UserDefaults.standard.bool(forKey: key) }
    /// 系统没有查询接口：能打开这个受保护的文件就说明已授权（只试打开，不读内容）
    static var granted: Bool {
        let fd = open(NSHomeDirectory() + "/Library/Application Support/com.apple.TCC/TCC.db", O_RDONLY)
        guard fd >= 0 else { return false }
        close(fd)
        return true
    }
}

struct FinderPane: View {
    @EnvironmentObject var store: AppStore
    @AppStorage(DeepSearch.key) private var deep = false
    @State private var granted = DeepSearch.granted
    @State private var adding: CustomFolder?
    private let tick = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    head(L("深度查找"), L("也去文稿、桌面、下载、iCloud 云盘里找 Skill。只读文件名和 SKILL.md，不上传、不改动。"))
                    Toggle("", isOn: $deep).toggleStyle(SlideToggleStyle()).labelsHidden().accessibilityLabel(L("深度查找"))
                }
                .padding(16)
                if deep {
                    T.line.frame(height: 1).padding(.horizontal, 16)
                    if granted {
                        HintLine(text: L("已授权。每次重新扫描都会查这些文件夹。"), led: T.grn).padding(16)
                    } else {
                        VStack(alignment: .leading, spacing: 12) {
                            HintLine(text: L("还差一步：这些文件夹受 macOS 保护，要你在系统设置里允许。点下面的按钮，在列表里打开 Skill Mini，再重新打开 App。"), led: T.amb)
                            Button(L("打开系统设置…")) {
                                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!)
                            }.key(.orange)
                        }
                        .padding(16)
                    }
                }
            }
            .background(TrayFace(radius: 12))

            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    head(L("手动添加的文件夹"), L("没找到的 Skill 文件夹可以自己加。里面每个子文件夹要有一个 SKILL.md。"))
                    Button(L("添加文件夹…")) { pick() }.key()
                }
                .padding(16)
                ForEach(store.customFolders, id: \.path) { f in
                    T.line.frame(height: 1).padding(.horizontal, 16)
                    HStack(spacing: 12) {
                        ToolIcon(tool: .other(f.name), size: 24, custom: true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(f.name).font(T.ui(13, .medium)).foregroundStyle(T.ink).lineLimit(1)
                            Text(Fmt.home(f.path)).font(T.mono(11, .medium)).foregroundStyle(T.ink3).lineLimit(1).truncationMode(.middle)
                        }
                        Spacer(minLength: 8)
                        Button { store.removeFolder(f) } label: { Image(systemName: "xmark").font(.system(size: 9, weight: .bold)) }
                            .key(height: 24, square: true).help(L("不再查这个文件夹，文件不动")).accessibilityLabel(L("不再查这个文件夹，文件不动"))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10)
                }
            }
            .background(TrayFace(radius: 12))

            HStack(spacing: 16) {
                head(L("已忽略的位置"), L("缓存、备份、商店货架这类位置里的 SKILL.md 默认不算。"))
                Button(L("查看 %@ 份…", store.ignoredPlaces.reduce(0) { $0 + $1.count })) { store.showIgnored = true; NSApp.windows.first { $0.toolbar?.identifier == "main" }?.makeKeyAndOrderFront(nil) }
                    .key().disabled(store.ignoredPlaces.isEmpty)
            }
            .padding(16).background(TrayFace(radius: 12))
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(T.panel)
        .onReceive(tick) { _ in
            let g = DeepSearch.granted
            if g != granted { granted = g; if g, deep { store.refresh(animated: true) } }
        }
        .onChange(of: deep) { if !deep || granted { store.refresh(animated: true) } }
        .sheet(item: $adding) { f in AddFolderSheet(folder: f).environmentObject(store) }
    }

    func head(_ t: String, _ note: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(t).font(T.ui(13, .medium)).foregroundStyle(T.ink)
            Text(note).font(T.ui(11)).foregroundStyle(T.ink3).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func pick() {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.showsHiddenFiles = true
        p.prompt = L("选择")
        guard p.runModal() == .OK, let u = p.url else { return }
        adding = CustomFolder(path: u.path, name: u.lastPathComponent)
    }
}

extension CustomFolder: Identifiable { public var id: String { path } }

private struct AddFolderSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State var folder: CustomFolder

    var body: some View {
        let found = FS.children(folder.path).filter { FS.exists(folder.path + "/" + $0 + "/SKILL.md") }
        let name = folder.name.trimmingCharacters(in: .whitespaces)
        VStack(alignment: .leading, spacing: 12) {
            Text(L("添加文件夹")).font(T.ui(17, .bold)).foregroundStyle(T.ink)
            Text(Fmt.home(folder.path)).font(T.mono(12, .medium)).foregroundStyle(T.ink2).lineLimit(2).truncationMode(.middle)
            HStack(spacing: 8) {
                Text(L("叫它什么")).font(T.ui(13)).foregroundStyle(T.ink2)
                TextField("", text: $folder.name).textFieldStyle(.plain).font(T.ui(13)).foregroundStyle(T.ink)
                    .padding(.horizontal, 10).frame(height: 30).background(WellFace(radius: 8))
            }
            if found.isEmpty { HintLine(text: L("这里面没有找到 Skill。要选的是「装着各个 Skill 文件夹」的那一层。"), led: T.amb) }
            else { HintLine(text: L("找到 %@ 个 Skill：%@", found.count, found.prefix(3).joined(separator: Loc.listGap) + (found.count > 3 ? "…" : "")), led: T.grn) }
            HStack(spacing: 8) {
                Spacer()
                Button(L("取消")) { dismiss() }.key().keyboardShortcut(.cancelAction)
                Button(L("添加")) { store.addFolder(CustomFolder(path: folder.path, name: name)); dismiss() }
                    .key(.orange).keyboardShortcut(.defaultAction).disabled(found.isEmpty || name.isEmpty)
            }
            .padding(.top, 4)
        }
        .padding(24).frame(width: 440).background(T.panel)
    }
}
