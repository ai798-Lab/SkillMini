import SwiftUI
import SkillMiniCore

struct AllSkillsView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var rm
    @State private var sort: SortKey = .usage
    @FocusState private var searching: Bool
    @FocusState private var listFocus: Bool

    enum SortKey: String, CaseIterable, Identifiable { case usage, name, length; var id: String { rawValue }
        var label: String { switch self { case .usage: return L("调用次数"); case .name: return L("名称"); case .length: return L("描述长度") } }
        var byLabel: String { switch self { case .usage: return L("按调用次数"); case .name: return L("按名称"); case .length: return L("按描述长度") } }
    }

    struct Section: Identifiable { let id: String; let title: String; let items: [SkillItem] }

    var filtered: [SkillItem] {
        let q = store.search.trimmingCharacters(in: .whitespaces)
        var list = store.skills.filter { s in
            switch store.filter {
            case .all: break
            case .claude: if s.tool != .claude { return false }
            case .codex: if s.tool != .codex { return false }
            case .off: if s.isActive { return false }
            }
            guard !q.isEmpty else { return true }
            let card = store.intro(s)
            return [s.name, s.description, card?.oneLiner ?? "", card?.problems.joined() ?? ""]
                .contains { $0.localizedCaseInsensitiveContains(q) }
        }
        switch sort {
        case .name: list.sort { $0.name.lowercased() < $1.name.lowercased() }
        case .usage: list.sort { (store.use($0).last90, store.use($0).total, $1.name.lowercased()) > (store.use($1).last90, store.use($1).total, $0.name.lowercased()) }
        case .length: list.sort { $0.description.count > $1.description.count }
        }
        return list
    }

    func keepSelectionVisible() {
        let list = sections.flatMap(\.items)
        if !list.contains(where: { $0.id == store.selection }) { store.selection = list.first?.id }
    }

    var sections: [Section] {
        let list = filtered
        let defs: [(String, String, (SkillItem) -> Bool)] = [
            ("personal", L("个人"), { $0.source == .personal || $0.source == .agents }),
            ("plugin", L("插件"), { $0.source == .plugin }),
            ("system", L("内置"), { $0.source == .system }),
            ("project", L("项目"), { $0.source == .project }),
        ]
        return defs.compactMap { d in
            let items = list.filter(d.2)
            return items.isEmpty ? nil : Section(id: d.0, title: d.1, items: items)
        }
    }

    var body: some View {
        let secs = sections
        let flat = secs.flatMap(\.items)
        let off = store.skills.filter { !$0.isActive }.count
        GeometryReader { geo in
        let avail = geo.size.width - 40
        let listW: CGFloat = avail >= 1000 ? 416 : max(360, (avail * 0.4).rounded())
        VStack(spacing: 0) {
            TopBar(title: title, subtitle: L("%@ 个 · 启用 %@", store.skills.count, store.skills.count - off)) {
                searchField.frame(width: avail >= 1000 ? 260 : 220)
                GlobalKeys(compact: true)
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 12) {
                    HStack(spacing: 8) {
                        SegKeys(options: [(AppStore.ListFilter.all, L("全部")), (.claude, "Claude"), (.codex, "Codex"), (.off, L("已停用 %@", off))],
                                selection: $store.filter)
                        Spacer(minLength: 4)
                        Menu {
                            Picker(L("排序"), selection: $sort) { ForEach(SortKey.allCases) { Text($0.byLabel).tag($0) } }.pickerStyle(.inline)
                        } label: {
                            if avail >= 1000 { Text(L("排序：%@", sort.label)) } else { Image(systemName: "arrow.up.arrow.down") }
                        }
                        .menuStyle(.borderlessButton).font(T.ui(12, .medium)).fixedSize()
                        .help(L("排序方式：%@", sort.byLabel)).accessibilityLabel(L("排序方式"))
                    }
                    list(secs, flat)
                }
                .frame(width: listW)

                Group {
                    if let id = store.selection, let s = store.item(id) {
                        SkillDetailView(s: s, compact: avail - listW - 16 < 560)
                    } else {
                        VStack(spacing: 12) {
                            SideIcon(name: "all", size: 56)
                            Text(L("在左边选一个 Skill 查看简介")).font(T.ui(13)).foregroundStyle(T.ink3)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(TrayFace())
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.init(top: 16, leading: 20, bottom: 20, trailing: 20))
        }
        }
        .background {
            // ⌘F 聚焦搜索框
            Button("") { store.tab = .all; searching = true }.keyboardShortcut("f").opacity(0).accessibilityHidden(true)
        }
        .onAppear { if store.selection == nil || store.item(store.selection!) == nil { store.selection = flat.first?.id } }
    }

    var title: String {
        switch store.filter {
        case .claude: return "Claude Code"
        case .codex: return "Codex"
        default: return L("全部 Skill")
        }
    }

    var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(T.ink3)
            TextField(L("搜索名字、简介或用途"), text: $store.search)
                .textFieldStyle(.plain).font(T.ui(13)).foregroundStyle(T.ink).focused($searching)
            if store.search.isEmpty {
                Text("⌘F").font(T.mono(11, .medium)).foregroundStyle(T.ink3)
            } else {
                Button { store.search = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(T.ink3) }
                    .buttonStyle(.plain).accessibilityLabel(L("清空搜索"))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 32)
        .background(WellFace(radius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(T.org, lineWidth: searching ? 1.5 : 0))
    }

    func list(_ secs: [Section], _ flat: [SkillItem]) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 4) {
                    if flat.isEmpty {
                        Text(store.scanning ? L("正在扫描…") : L("没找到。换个词，或把筛选切回「全部」")).font(T.ui(13)).foregroundStyle(T.ink3)
                            .frame(maxWidth: .infinity).padding(.top, 80)
                    }
                    ForEach(secs) { sec in
                        HStack {
                            MonoLabel(sec.title); Spacer(); MonoLabel("\(sec.items.count)")
                        }
                        .padding(.horizontal, 8).frame(height: 28)
                        ForEach(sec.items) { s in
                            SkillRow(s: s, selected: store.selection == s.id) { store.selection = s.id; listFocus = true }
                                .id(s.id)
                        }
                    }
                }
                .padding(.bottom, 4)
                // 换筛选时清单淡入，不硬切
                .id(store.filter)
                .transition(rm ? .identity : .asymmetric(insertion: .opacity, removal: .identity))
            }
            .animation(rm ? nil : .easeOut(duration: 0.12), value: store.filter)
            .focusable()
            .focusEffectDisabled()
            .focused($listFocus)
            .onKeyPress(.downArrow) { move(1, flat, proxy); return .handled }
            .onKeyPress(.upArrow) { move(-1, flat, proxy); return .handled }
            .onChange(of: store.selection) { _, id in if let id { withAnimation(rm ? nil : .easeOut(duration: 0.15)) { proxy.scrollTo(id) } } }
            // 筛选或搜索后，选中项不在列表里时改选第一条，右边详情不会停在一条看不见的 skill 上
            .onChange(of: store.filter) { keepSelectionVisible() }
            .onChange(of: store.search) { keepSelectionVisible() }
        }
        .padding(8)
        .background(TrayFace())
    }

    func move(_ d: Int, _ flat: [SkillItem], _ proxy: ScrollViewProxy) {
        guard !flat.isEmpty else { return }
        let i = flat.firstIndex { $0.id == store.selection } ?? (d > 0 ? -1 : flat.count)
        store.selection = flat[min(max(i + d, 0), flat.count - 1)].id
    }
}

struct SkillRow: View {
    @EnvironmentObject var store: AppStore
    let s: SkillItem
    let selected: Bool
    let select: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var rm

    var body: some View {
        let card = store.intro(s)
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    // 名字优先；标签放不下就不显示（外语标签更长，别把名字挤没了），详情页里还看得到
                    Text(s.name).font(T.mono(13)).tracking(-0.1).foregroundStyle(T.ink).lineLimit(1).truncationMode(.middle)
                        .frame(minWidth: min(CGFloat(s.name.count) * 8, 120), alignment: .leading)
                        .layoutPriority(1)
                    ViewThatFits(in: .horizontal) { HStack(spacing: 8) { tags(card) }; Color.clear.frame(width: 0, height: 0) }
                }
                Text(card?.oneLiner ?? (s.description.isEmpty ? L("（没有描述）") : s.description))
                    .font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Readout(value: store.use(s).last90)
            Toggle(L("启用 %@", s.name), isOn: Binding(get: { s.isActive }, set: { _ in store.toggle(s) }))
                .toggleStyle(SlideToggleStyle()).labelsHidden().disabled(s.symlinkBroken)
        }
        .padding(.horizontal, 12)
        .frame(height: 52)
        .background(StripFace(selected: selected, hovering: hover))
        .opacity(s.isActive ? 1 : 0.55)
        .offset(y: hover && !selected && !rm ? -1 : 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .onHover { hover = $0 }
        .animation(rm ? nil : .easeOut(duration: 0.14), value: hover)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    @ViewBuilder func tags(_ card: IntroCard?) -> some View {
        let kinds = Set(store.report.findings.filter { $0.targets.contains(s.id) || ($0.kind == .duplicate && $0.skillIDs.contains(s.id)) }.map(\.kind))
        if s.symlinkBroken { Chip(L("已失效"), .red) }
        else if kinds.contains(.duplicate) { Chip(L("重复"), .amber) }
        else if kinds.contains(.removable) { Chip(L("建议停用"), .red) }
        else if s.source == .plugin { Chip(L("插件 · 整体开关")) }
        else if s.source == .system { Chip(L("%@ 内置", s.tool.label)) }
        else if card?.origin == "自己写的" { Chip(L("自己写的"), .orange) }
        else if let m = s.managedBy { Chip(L("由 %@ 安装", m)) }
    }
}

// MARK: - 右侧详情

struct SkillDetailView: View {
    @EnvironmentObject var store: AppStore
    let s: SkillItem
    var compact = false
    @State private var showRaw = false

    var body: some View {
        let card = store.intro(s)
        let u = store.use(s)
        VStack(spacing: 12) {
            LCDPanel {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 0) {
                            Text(s.tool == .claude ? "Claude Code" : "Codex").font(T.ui(11, .semibold)).foregroundStyle(Color(hex: 0xFF8A3D))
                            MonoLabel(" · \(s.source.label)", color: T.lcdDim, tracking: 1.6)
                        }
                        Text(s.name).font(T.mono(24, .bold)).tracking(-0.4).foregroundStyle(.white)
                            .lineLimit(1).minimumScaleFactor(0.55).textSelection(.enabled).padding(.top, 12)
                        FlowLayout(spacing: 8) {
                            if let c = card { LCDTag(Loc.cardLabel(c.type)); LCDTag(Loc.cardLabel(c.origin)) }
                            if !compact { LCDTag(L("描述 %@ 字符", s.description.count.formatted(), s.description.count)) }
                            if s.state != .enabled { LCDTag(s.state == .disabled ? L("已停用") : L("插件已关")) }
                        }
                        .frame(height: 20, alignment: .top).clipped()
                        .padding(.top, 8)
                        Text(card?.oneLiner ?? (s.description.isEmpty ? L("（没有描述）") : s.description))
                            .font(T.ui(13)).lineSpacing(3).foregroundStyle(T.lcdText).lineLimit(2).padding(.top, 12)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    T.lcdLine.frame(width: 1)
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            MonoLabel(L("调用次数"), color: T.lcdDim, tracking: 1.6)
                            if s.tool == .codex { InfoTip(text: L("Codex 没有专门的调用记录，按 AI 读取 SKILL.md 的次数算，可能偏高。"), color: T.lcdDim) }
                        }
                        let big = u.last90 >= 10_000 ? Fmt.k(u.last90) : "\(u.last90)"
                        let on = u.last90 == 0 ? Color(hex: 0x6A665F) : Color(hex: 0xFF8A3D)
                        let unit = Text(L("次\n90 天")).font(T.mono(10)).tracking(T.trk(1)).lineSpacing(3).foregroundStyle(T.lcdDim).fixedSize()
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .bottom, spacing: 12) {
                                DotMatrix(text: big, dot: u.last90 >= (compact ? 100 : 1000) ? 5 : 7, on: on); unit
                            }
                            HStack(alignment: .bottom, spacing: 8) { DotMatrix(text: big, dot: 5, on: on); unit }
                            HStack(alignment: .bottom, spacing: 6) { DotMatrix(text: big, dot: 4, on: on); unit }
                        }
                        .padding(.top, 12)
                        Spacer(minLength: 8)
                        HStack(spacing: 8) {
                            splitCell(L("累计"), "\(u.total)")
                            splitCell(L("最近"), u.last.map(Fmt.ago) ?? "—")
                        }
                    }
                    .padding(.horizontal, 20).padding(.vertical, 16)
                    .frame(width: compact ? 176 : 270, alignment: .leading)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(L("近 90 天调用 %@ 次，累计 %@ 次", u.last90, u.total))
                }
                .frame(height: 176)
            }

            ScrollView {
                paper(card)
                    .padding(.horizontal, 20).padding(.vertical, 16)
            }
            .background(CapFace(radius: T.rPanel))

            HStack(spacing: 8) {
                Toggle(L("启用"), isOn: Binding(get: { s.isActive }, set: { _ in store.toggle(s) }))
                    .toggleStyle(SlideToggleStyle()).labelsHidden().disabled(s.symlinkBroken)
                Text(stateText).font(T.ui(13, .semibold)).foregroundStyle(T.ink).lineLimit(1).minimumScaleFactor(0.8).fixedSize(horizontal: true, vertical: false).padding(.leading, 4)
                Spacer(minLength: 8)
                Button(compact ? "Finder" : L("在 Finder 中显示")) { store.reveal(s) }.key().disabled(s.symlinkBroken).help(L("在 Finder 中显示"))
                Button(compact ? "SKILL.md" : L("打开 SKILL.md")) { store.openSkillMd(s) }.key().disabled(s.symlinkBroken).help(L("打开 SKILL.md"))
                if s.canDelete {
                    Button { store.askDelete([s]) } label: { HStack(spacing: 8) { LED(color: T.red); Text(compact ? L("移走…") : L("移到回收站…")) } }.key().help(L("移到回收站，30 天内可以恢复"))
                }
            }
        }
        .id(s.id)
    }

    var stateText: String {
        switch s.state {
        case .enabled: return s.togglesWholePlugin ? L("已启用（整个插件）") : L("已启用")
        case .disabled: return L("已停用")
        case .pluginOff: return L("插件已停用")
        }
    }

    func splitCell(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).foregroundStyle(T.lcdDim).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Text(v).fontWeight(.semibold).foregroundStyle(T.lcdInk).fixedSize()
        }
        .font(T.mono(11, .medium)).lineLimit(1)
        .padding(.top, 8)
        .overlay(alignment: .top) { Line().stroke(Color(hex: 0x2A2826), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1) }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder func paper(_ card: IntroCard?) -> some View {
        let n = s.description.count
        VStack(alignment: .leading, spacing: 16) {
            // 提示
            if s.togglesWholePlugin { HintLine(text: L("插件里的 Skill 不能单独开关，只能整个插件「%@」一起开关。", s.plugin ?? "")) }
            if let m = s.managedBy { HintLine(text: L("这个 Skill 是 %@ 装进来的。移到回收站后，%@ 下次升级可能又把它装回来；不想用它，停用更稳。", m, m), led: T.amb) }
            if s.state == .disabled {
                HintLine(text: L("已停用。只是在 %@ 的设置里关掉了，文件还在原处。", s.tool.label))
                    .help(s.tool == .claude ? L("写在 ~/.claude/settings.json 的 skillOverrides 里") : L("写在 ~/.codex/config.toml 的 skills.config 里"))
            }
            if s.symlinkBroken { HintLine(text: L("这是个快捷方式，指向的文件夹已经不存在了。"), led: T.red) }
            if card != nil, store.introStale(s) { HintLine(text: L("这个 Skill 的内容在写简介之后改过，简介可能过期了。"), led: T.amb) }

            if let c = card {
                Grid(alignment: .topLeading, horizontalSpacing: 24, verticalSpacing: 16) {
                    GridRow {
                        block("01", L("解决什么问题")) { bullets(c.problems) }
                        VStack(alignment: .leading, spacing: 16) {
                            block("02", L("产出什么")) { body13(c.output) }
                            block("03", L("怎么叫它")) { says(c.triggers) }
                        }
                    }
                    GridRow {
                        block("04", L("需要什么")) { Text(c.dependencies).font(T.ui(13)).lineSpacing(4).foregroundStyle(T.ink2).fixedSize(horizontal: false, vertical: true) }
                        lengthBlock(n)
                    }
                    if !c.note.isEmpty { GridRow { block("06", L("备注")) { body13(c.note) }.gridCellColumns(2) } }
                }
            } else {
                HintLine(text: L("这个 Skill 还没有简介，下面是它自带的描述。"))
                lengthBlock(n)
            }

            Line().stroke(T.ink4, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
            Grid(alignment: .topLeading, horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    fact(L("位置"), Fmt.home(s.path)).gridCellColumns(2)
                    fact(L("文件大小"), Fmt.bytes(s.skillMdBytes))
                    fact(L("来源"), s.source.label)
                }
                if s.isSymlink || s.project != nil {
                    GridRow {
                        if s.isSymlink { fact(L("原文件"), Fmt.home(s.realPath)).gridCellColumns(2) }
                        if let p = s.project { fact(L("项目"), Fmt.home(p)).gridCellColumns(2) }
                    }
                }
            }
            DisclosureGroup(isExpanded: $showRaw) {
                Text(s.description.isEmpty ? L("（没有）") : s.description)
                    .font(T.ui(12)).lineSpacing(3).foregroundStyle(T.ink2).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
            } label: { MonoLabel(L("原始描述")) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    func block<C: View>(_ no: String, _ title: String, @ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { MonoLabel(no, color: T.orgDeep.mix(T.orgLit, 0)); MonoLabel(title).lineLimit(2).fixedSize(horizontal: false, vertical: true) }
            c()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    func body13(_ t: String) -> some View {
        Text(t).font(T.ui(13)).lineSpacing(4).foregroundStyle(T.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }
    func bullets(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(items, id: \.self) { t in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").foregroundStyle(T.ink3)
                    Text(t).fixedSize(horizontal: false, vertical: true)
                }
                .font(T.ui(13)).lineSpacing(4).foregroundStyle(T.ink)
            }
        }
    }
    func says(_ items: [String]) -> some View {
        FlowLayout(spacing: 8) {
            ForEach(items, id: \.self) { t in
                (Text(L("「")).foregroundStyle(T.ink3) + Text(t.trimmingCharacters(in: CharacterSet(charactersIn: "「」“”\"'『』"))).foregroundStyle(T.ink) + Text(L("」")).foregroundStyle(T.ink3))
                    .font(T.ui(12)).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(WellFace(radius: 6))
            }
        }
    }
    func lengthBlock(_ n: Int) -> some View {
        let over = n > HealthCheck.claudePerEntryCap, long = n > HealthCheck.longThreshold
        return block("05", compact ? L("描述 %@/1,024", n.formatted()) : L("描述长度 · %@ / 1,024", n.formatted())) {
            VStack(spacing: 4) {
                // 24 格，每格 64 字符，第 16 格 = 1,024，第 24 格 = 1,536
                SegBar(count: 24, filled: min(24, Int((Double(n) / 64).rounded(.up))), fill: over ? T.red : (long ? T.amb : T.grn))
                // 1,024 在第 16 格（2/3 处）
                GeometryReader { g in
                    Text("0").position(x: 4, y: 7)
                    Text(compact ? "1,024" : L("1,024 偏长")).fixedSize().position(x: g.size.width * 2 / 3, y: 7)
                    Text("1,536").fixedSize().position(x: g.size.width - 16, y: 7)
                }
                .frame(height: 14)
                .font(T.mono(10, .medium)).foregroundStyle(T.ink3)
                if over { HintLine(text: L("超过 1,536 字符，后半段会被 Claude Code 截掉。"), led: T.red).frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }
    func fact(_ k: String, _ v: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            MonoLabel(k, tracking: 1.2)
            Text(v).font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1).truncationMode(.middle).textSelection(.enabled).help(v)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 自动换行的横排
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        arrange(proposal.width ?? .infinity, subviews).size
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (i, p) in arrange(bounds.width, subviews).points.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        var pts: [CGPoint] = []
        for v in subviews {
            let s = v.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + s.width > width { x = 0; y += rowH + spacing; rowH = 0 }
            pts.append(CGPoint(x: x, y: y))
            x += s.width + spacing; rowH = max(rowH, s.height); maxX = max(maxX, x - spacing)
        }
        return (CGSize(width: maxX, height: y + rowH), pts)
    }
}
