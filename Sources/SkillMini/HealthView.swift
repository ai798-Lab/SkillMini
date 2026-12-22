import SwiftUI
import SkillMiniCore

/// 扫描动效的时钟：从 0 走到结束（毫秒），各处读数按它接力亮起。走完后是 .infinity = 直接显示结果。
@MainActor
final class ScanClock: ObservableObject {
    @Published var elapsed: Double = .infinity
    private var task: Task<Void, Never>?

    func play(_ duration: Double) {
        task?.cancel()
        elapsed = 0
        let start = Date()
        task = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                let e = Date().timeIntervalSince(start) * 1000
                guard let self, !Task.isCancelled else { return }
                if e >= duration { self.elapsed = .infinity; return }
                self.elapsed = e
            }
        }
    }
    func finish() { task?.cancel(); elapsed = .infinity }

    /// 点亮间隔：慢起、中间快、慢收
    static func stag(_ i: Int, _ n: Int, _ total: Double) -> Double {
        total * (0.5 - 0.5 * cos(.pi * Double(i) / Double(max(n, 1))))
    }
}

extension FindingKind: Identifiable {
    public var id: String { rawValue }
    /// 体检页上的叫法（「可以删」这一栏默认动作其实是停用）
    var title: String {
        switch self {
        case .removable: return L("可以停用")
        case .duplicate: return L("互相重复")
        case .tooLong: return L("描述太长")
        case .keep: return L("建议保留")
        }
    }
    /// 数字后面的单位；带上数量，译文才能按单复数挑（如 1 Skill / 3 Skills）
    func unit(_ n: Int) -> String { self == .duplicate ? L("组", n) : L("个", n) }
    var hint: String {
        switch self {
        case .removable: return L("90 天没用过")
        case .duplicate: return L("留一个就够")
        case .tooLong: return L("超 1,024 字符")
        case .keep: return L("常用或私有")
        }
    }
}

/// 体检：先看总览，点进去看合并总分或单个工具
struct HealthView: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var rm
    var body: some View {
        Group {
            if store.healthScope == .overview { HealthOverview() } else { HealthDetail().id(store.healthScope) }
        }
        .transition(.opacity)
        .animation(rm ? nil : .easeOut(duration: 0.12), value: store.healthScope)
    }
}

struct HealthDetail: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.accessibilityReduceMotion) private var rm
    @State private var kind: FindingKind = .removable
    @State private var adopting: FindingKind?
    @State private var expanded: String?
    @State private var clock = ScanClock()
    @State private var showRank = false
    @State private var swap = 0

    var body: some View {
        GeometryReader { geo in
            // 窄：排行收进标题栏；紧凑：液晶屏三栏收窄、胶囊变细
            let narrow = geo.size.width < 940
            let compact = geo.size.width < 1060
            VStack(spacing: 0) {
                TopBar(title: title, subtitle: subtitle(narrow)) {
                    Button { store.healthScope = .overview } label: {
                        HStack(spacing: 6) { Image(systemName: "chevron.backward").font(.system(size: 10, weight: .bold)); Text(L("体检")) }
                    }
                    .key().keyboardShortcut(.cancelAction)
                    if narrow, store.shownScored {
                        Button { showRank.toggle() } label: {
                            HStack(spacing: 8) { Image(systemName: "chart.bar.fill").font(.system(size: 10)); Text(L("调用排行")) }
                        }
                        .key()
                        .popover(isPresented: $showRank, arrowEdge: .bottom) {
                            RankPanel(clock: clock).environmentObject(store).frame(width: 332, height: 420).padding(8).background(T.panel)
                        }
                    }
                    GlobalKeys(compact: narrow)
                }
                VStack(spacing: 16) {
                    if store.shownScored { HeroPanel(clock: clock, narrow: compact) } else { NoScorePanel() }
                    cats(compact)
                    HStack(alignment: .top, spacing: 16) {
                        findingList(narrow)
                        if !narrow, store.shownScored { RankPanel(clock: clock).frame(width: 332) }
                    }
                    .frame(maxHeight: .infinity)
                }
                .padding(.init(top: 16, leading: 20, bottom: 20, trailing: 20))
            }
        }
        .sheet(item: $adopting) { k in AdoptSheet(kind: k).environmentObject(store) }
        .onAppear { if !store.shownScored { kind = .duplicate }; playScan() }
        .onChange(of: store.scanSerial) { playScan() }
        .onChange(of: rm) { if rm { clock.finish() } }
    }

    /// 不打分的工具只有这两类
    var kinds: [FindingKind] { store.shownScored ? FindingKind.allCases : [.duplicate, .tooLong] }
    var title: String {
        if case .tool(let t) = store.healthScope { return L("%@ 体检", t.fullName) }
        return L("合并总分")
    }

    func subtitle(_ narrow: Bool) -> String {
        var s = store.scanning ? L("正在扫描…") : (store.lastScanAt.map { L("扫描于 %@", Fmt.time($0)) } ?? L("还没扫描"))
        if !narrow, store.shownScored, let e = store.earliestLog.values.min() { s += L(" · 调用记录自 %@", Fmt.isoDay(e)) }
        return s
    }

    func playScan() {
        guard !rm else { clock.finish(); return }
        let pegged = store.shown.budgets.contains { Double($0.usedChars) / Double(max($0.budgetChars, 1)) >= 2.2 }
        clock.play(pegged ? 4400 : (store.shown.score.grade == .maxed ? 3400 : 2700))
    }

    // MARK: 四颗分类键帽

    func cats(_ narrow: Bool) -> some View {
        HStack(spacing: 16) {
            ForEach(kinds, id: \.self) { k in
                let n = store.shown.of(k).count
                let led: Color? = n == 0 ? nil : (k == .removable ? T.red : (k == .keep ? T.grn : T.amb))
                Button {
                    guard kind != k else { return }
                    kind = k; expanded = nil; swap += 1
                } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack { Text(k.title).font(T.ui(12, .semibold)).foregroundStyle(T.ink2).lineLimit(1); Spacer(); LED(color: led) }
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(Fmt.pad(n)).font(T.mono(34, .bold)).tracking(-1.5).monospacedDigit().foregroundStyle(T.ink)
                            Text(k.unit(n)).font(T.ui(12, .semibold)).foregroundStyle(T.ink3)
                        }
                        .frame(height: 38).padding(.top, 2)
                        Spacer(minLength: 0)
                        Text(k.hint).font(T.ui(11, .medium)).foregroundStyle(T.ink3).lineLimit(1).minimumScaleFactor(0.8).help(k.hint)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 12)
                    .frame(maxWidth: .infinity).frame(height: 88)
                }
                .buttonStyle(CatKeyStyle(on: kind == k))
                .accessibilityLabel(L("%@，%@ %@", k.title, n, k.unit(n)))
                .accessibilityAddTraits(kind == k ? .isSelected : [])
            }
        }
    }

    // MARK: 建议清单

    func findingList(_ narrow: Bool) -> some View {
        let list = store.shown.of(kind)
        let nameW: CGFloat = narrow ? 180 : 196
        return VStack(spacing: 0) {
            HStack(spacing: 12) {
                MonoLabel("#").frame(width: 24, alignment: .leading)
                MonoLabel(L("名称")).frame(width: nameW, alignment: .leading)
                MonoLabel(L("为什么")).frame(maxWidth: .infinity, alignment: .leading)
                MonoLabel(store.shownScored ? L("近 90 天调用") : "").lineLimit(1).minimumScaleFactor(0.6).frame(width: 72, alignment: .trailing).help(L("近 90 天调用"))
                MonoLabel(store.shownScored ? L("启用") : "").minimumScaleFactor(0.6).frame(width: 44, alignment: .trailing).help(L("启用"))
            }
            .padding(.horizontal, 12).frame(height: 28)

            Group {
                if list.isEmpty {
                    Text(emptyText).font(T.ui(13)).foregroundStyle(T.ink3).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(Array(list.enumerated()), id: \.element.id) { i, f in
                                FindingRow(f: f, index: i + 1, nameW: nameW, open: expanded == f.id) {
                                    withAnimation(rm ? nil : .easeOut(duration: 0.18)) { expanded = expanded == f.id ? nil : f.id }
                                }
                            }
                        }
                        .padding(.bottom, 4).padding(.top, 1)
                    }
                    .scrollIndicators(.automatic)
                }
            }
            .id(swap)
            .transition(rm ? .identity : .asymmetric(insertion: .opacity, removal: .identity))
            .animation(rm ? nil : .easeOut(duration: 0.16), value: swap)

            HStack(spacing: 12) {
                Text(actionText).font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(2).minimumScaleFactor(0.85).help(actionText)
                if !store.ignored.isEmpty {
                    Button(L("恢复已忽略的 %@ 条", store.ignored.count)) { store.clearIgnored() }
                        .buttonStyle(.plain).font(T.ui(12, .medium)).foregroundStyle(T.orgDeep).underline()
                }
                Spacer(minLength: 8)
                if kind != .keep, !list.isEmpty {
                    Button(L("忽略这一类")) { store.ignoreAll(kind) }.key().help(L("这一栏的建议以后不再提示，可以在这里恢复"))
                }
                primaryAction(list)
            }
            .padding(.init(top: 8, leading: 8, bottom: 2, trailing: 8))
        }
        .padding(8)
        .background(TrayFace())
    }

    @ViewBuilder func primaryAction(_ list: [Finding]) -> some View {
        switch kind {
        case .removable, .duplicate:
            let n = Set(list.filter { $0.action != .none }.flatMap(\.targets)).count
            if n > 0 {
                Button(kind == .removable ? L("停用这 %@ 个…", n) : L("处理这 %@ 组…", list.filter { $0.action != .none }.count)) { adopting = kind }.key(.orange)
            }
        case .tooLong:
            if let s = list.first.flatMap({ store.item($0.skillIDs[0]) }) {
                Button(L("打开第一个去改短")) { store.openSkillMd(s) }.key(.orange)
            }
        case .keep: EmptyView()
        }
    }

    var actionText: String {
        switch kind {
        case .removable: return L("停用只改配置，不动文件，可以一键撤销")
        case .duplicate: return store.shownScored ? L("每组只留一个，其余停用") : L("内容相同的只留一份，多余的移到回收站；内容不同的要你自己挑")
        case .tooLong: return L("描述要手动改短，Skill Mini 不替你改")
        case .keep: return L("这些建议保留，不用处理")
        }
    }
    var emptyText: String {
        if store.scanning && store.skills.isEmpty { return L("正在扫描…") }
        switch kind {
        case .removable: return L("没有该停用的，装的都在用。")
        case .duplicate: return L("没有发现重复。")
        case .tooLong: return L("所有描述长度都合适。")
        case .keep: return L("还没有需要特别保留的。")
        }
    }
}

/// 大键帽：选中后保持按下
struct CatKeyStyle: ButtonStyle {
    let on: Bool
    @Environment(\.accessibilityReduceMotion) private var rm
    func makeBody(configuration: Configuration) -> some View {
        let down = on || configuration.isPressed
        configuration.label
            .background(CapFace(radius: T.rCap, pressed: down, ring: on))
            .offset(y: down && !rm ? 2 : 0)
            .animation(rm ? nil : .easeOut(duration: 0.1), value: down)
            .contentShape(Rectangle())
    }
}

// MARK: - 总览：合并总分 + 每个工具一张卡

struct HealthOverview: View {
    @EnvironmentObject var store: AppStore

    struct Entry: Identifiable { var id: String { tool.rawValue }; let tool: Tool; let dup: Int, long: Int }

    /// 其他工具里有问题的；没问题的只报个数，不铺出来
    var others: (total: Int, todo: [Entry]) {
        let list = store.toolCounts.filter { !$0.key.isScored && $0.value.all > 0 }.keys
        let todo = list.map { t in
            let r = store.toolReports[t]
            return Entry(tool: t, dup: r?.of(.duplicate).count ?? 0, long: r?.of(.tooLong).count ?? 0)
        }
        .filter { $0.dup + $0.long > 0 }
        .sorted { ($1.dup + $1.long, $0.tool.label.lowercased()) < ($0.dup + $0.long, $1.tool.label.lowercased()) }
        return (list.count, todo)
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBar(title: L("体检"), subtitle: store.scanning ? L("正在扫描…") : (store.lastScanAt.map { L("扫描于 %@", Fmt.time($0)) } ?? L("还没扫描"))) {
                GlobalKeys(compact: true)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    score(L("合并总分"), [.claude, .codex], "Claude Code + Codex", store.report, .combined, big: true)
                    HStack(spacing: 12) {
                        ForEach(Tool.scored, id: \.self) { t in
                            score(L("分项"), [t], t.fullName, store.toolReports[t], .tool(t))
                        }
                    }
                    let o = others
                    if o.total > 0 { otherTools(o.total, o.todo).padding(.top, 8) }
                }
                .padding(.init(top: 16, leading: 20, bottom: 20, trailing: 20))
            }
        }
    }

    /// 其他工具默认收成一行，只说有几个要处理
    @ViewBuilder func otherTools(_ total: Int, _ todo: [Entry]) -> some View {
        let open = store.healthOthersOpen && !todo.isEmpty
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                LED(color: todo.isEmpty ? T.grn : T.amb)
                Text(todo.isEmpty ? L("其他工具没有要处理的") : L("另有 %@ 个工具需要处理", todo.count))
                    .font(T.ui(13, .semibold)).foregroundStyle(T.ink).lineLimit(1)
                Spacer(minLength: 8)
                if !todo.isEmpty {
                    Button { store.healthOthersOpen.toggle() } label: {
                        HStack(spacing: 6) {
                            Text(open ? L("收起") : L("展开"))
                            Image(systemName: open ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .bold))
                        }
                    }
                    .key(height: 28)
                }
            }
            .padding(.leading, 12).padding(.trailing, 6).frame(height: 40)
            if open {
                ForEach(todo) { OtherRow(entry: $0) }
                Text(L("其他工具只查重复和描述太长，不打分。没问题的不列在这里。"))
                    .font(T.ui(12)).foregroundStyle(T.ink3).padding(.horizontal, 12).padding(.vertical, 6)
            }
        }
        .padding(6).background(TrayFace())
    }

    func score(_ tag: String, _ tools: [Tool], _ name: String, _ r: HealthReport?, _ to: AppStore.HealthScope, big: Bool = false) -> some View {
        let s = r?.score ?? HealthScore()
        let has = !store.scanning || !store.skills.isEmpty
        let led: Color = s.grade == .clean ? T.grn : (s.grade == .maxed ? T.red : T.amb)
        let installed = store.skills.contains { tools.contains($0.tool) }
        return CardKey(height: big ? 184 : 136, action: { store.healthScope = to }) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    ForEach(tools, id: \.self) { ToolIcon(tool: $0, size: 20) }
                    Text(name).font(T.ui(12, .semibold)).foregroundStyle(T.lcdInk).lineLimit(1)
                    Spacer(minLength: 4)
                    LCDTag(tag)
                }
                if has, installed {
                    HStack(alignment: .bottom, spacing: 10) {
                        DotMatrix(text: s.total >= 100 ? "100" : Fmt.pad(s.total), dot: big ? 10 : 6)
                        LED(color: led)
                        Text(s.grade.label).font(T.ui(big ? 20 : 13, .bold)).foregroundStyle(Color(hex: 0xFF8A3D)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .padding(.top, 12)
                } else {
                    Text(has ? L("还没有 Skill") : L("正在扫描…")).font(T.ui(13)).foregroundStyle(T.lcdDim).padding(.top, 12)
                }
                Spacer(minLength: 8)
                foot([(L("可以停用"), r?.of(.removable).count ?? 0), (L("重复"), r?.of(.duplicate).count ?? 0), (L("太长"), r?.of(.tooLong).count ?? 0)])
            }
        }
        .accessibilityLabel("\(name)，\(L("健康总分 %@ 分，%@", s.total, s.grade.label))")
    }

    func foot(_ items: [(String, Int)]) -> some View {
        HStack(spacing: 12) {
            ForEach(items, id: \.0) { k, n in
                HStack(spacing: 4) { Text(k).foregroundStyle(T.lcdDim); Text("\(n)").fontWeight(.bold).foregroundStyle(n > 0 ? T.lcdInk : T.lcdDim) }
            }
        }
        .font(T.mono(11, .medium)).lineLimit(1).minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8)
        .overlay(alignment: .top) { Line().stroke(Color(hex: 0x2A2826), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1) }
    }
}

/// 其他工具里要处理的一行，点进去看是哪几条
private struct OtherRow: View {
    @EnvironmentObject var store: AppStore
    let entry: HealthOverview.Entry
    @State private var hover = false
    var body: some View {
        Button { store.healthScope = .tool(entry.tool) } label: {
            HStack(spacing: 10) {
                ToolIcon(tool: entry.tool, size: 20, custom: store.isCustom(entry.tool))
                Text(entry.tool.fullName).font(T.ui(13, .medium)).foregroundStyle(T.ink).lineLimit(1)
                Spacer(minLength: 8)
                HStack(spacing: 12) {
                    if entry.dup > 0 { Text(L("重复 %@", entry.dup)) }
                    if entry.long > 0 { Text(L("太长 %@", entry.long)) }
                }
                .font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(T.ink3)
            }
            .padding(.horizontal, 12).frame(height: 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(T.ink.opacity(hover ? 0.07 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

/// 能点的液晶卡
private struct CardKey<Content: View>: View {
    let height: CGFloat
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var rm
    var body: some View {
        Button(action: action) {
            LCDPanel {
                content.padding(.horizontal, 14).padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
            }
            .overlay(RoundedRectangle(cornerRadius: T.rPanel).strokeBorder(T.org, lineWidth: 2).opacity(hover ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(rm ? nil : .easeOut(duration: 0.12), value: hover)
    }
}

/// 不打分的工具：说清为什么没有分数
struct NoScorePanel: View {
    @EnvironmentObject var store: AppStore
    var body: some View {
        if case .tool(let t) = store.healthScope {
            LCDPanel {
                HStack(spacing: 16) {
                    ToolIcon(tool: t, size: 40, custom: store.isCustom(t))
                    VStack(alignment: .leading, spacing: 6) {
                        Text(L("不打分")).font(T.ui(20, .bold)).foregroundStyle(Color(hex: 0xFF8A3D))
                        Text(L("%@ 没有公开 Skill 清单能放多少，也没有调用记录，所以不算总分，也不判断哪些没用过。这里只列你自己装的 Skill 里重复和描述太长的。", t.fullName))
                            .font(T.ui(13)).lineSpacing(3).foregroundStyle(T.lcdText).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    Button(L("查看它的 Skill")) { store.go(.all, filter: .tool(t)) }.key()
                }
                .padding(20).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - 顶部液晶屏：总分 / 现状 / 额度

struct HeroPanel: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var clock: ScanClock
    let narrow: Bool
    @State private var detail: Int?

    var score: HealthScore { store.shown.score }

    var body: some View {
        LCDPanel {
            HStack(spacing: 0) {
                scoreCol.frame(width: narrow ? 192 : 216, alignment: .leading)
                T.lcdLine.frame(width: 1)
                statusCol.frame(width: narrow ? 250 : 304, alignment: .leading)
                T.lcdLine.frame(width: 1)
                fieldCol.frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 208)
            .overlay(sweep)
        }
    }

    // 扫描时扫过一道橙光
    @ViewBuilder var sweep: some View {
        if clock.elapsed < 1100 {
            GeometryReader { g in
                let t = clock.elapsed / 1100, e = t * t * (3 - 2 * t)
                LinearGradient(colors: [.clear, Color(hex: 0xFF8A3D, a: 0.16), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: 120).offset(x: -140 + (g.size.width + 280) * e)
            }
            .allowsHitTesting(false)
        }
    }

    var shownScore: Int {
        let final = score.total
        guard clock.elapsed < 810 else { return final }
        let t = Double(min(18, Int(clock.elapsed / 45))) / 18
        return Int((100 - Double(100 - final) * (1 - pow(1 - t, 3))).rounded())
    }

    var scoreCol: some View {
        let v = shownScore
        let text = v >= 100 ? "100" : Fmt.pad(v)
        let g = score.grade
        let led: Color = g == .clean ? T.grn : (g == .maxed ? T.red : T.amb)
        // 「爆仓」时红灯闪 3 下后常亮
        let dim = g == .maxed && clock.elapsed < 3300 && Int(clock.elapsed / 550) % 2 == 1
        return VStack(alignment: .leading, spacing: 0) {
            MonoLabel(L("总分"), color: T.lcdDim, tracking: 1.6)
            DotMatrix(text: text, dot: text.count > 2 ? (narrow ? 6 : 8) : (narrow ? 9 : 11))
                .padding(.top, 16)
            HStack(spacing: 8) {
                LED(color: led).opacity(dim ? 0.18 : 1)
                // 中日文字少，字距拉开像仪表铭牌；其他语言单词长，字距收小并允许缩字，保证放得进分数栏
                Text(g.label).font(T.ui(24, .bold)).tracking(["zh-Hans", "zh-Hant", "ja", "ko"].contains(Loc.lang) ? 5 : T.trk(0.5))
                    .foregroundStyle(Color(hex: 0xFF8A3D))
                    .shadow(color: Color(hex: 0xFF8A3D, a: 0.45), radius: 7).lineLimit(1).minimumScaleFactor(0.55)
            }
            .padding(.top, 12)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("健康总分 %@ 分，%@", score.total, g.label))
    }

    var statusCol: some View {
        VStack(alignment: .leading, spacing: 0) {
            MonoLabel(L("现在怎么样"), color: T.lcdDim, tracking: 1.6)
            Text(conclusion).font(T.ui(13)).lineSpacing(4).foregroundStyle(T.lcdText)
                .fixedSize(horizontal: false, vertical: true).padding(.top, 12)
            Spacer(minLength: 8)
            dedRow
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
    }

    /// 一句话结论：现在什么状态、后果、先做什么
    var conclusion: AttributedString {
        let s = score
        let idle = store.shown.of(.removable).count
        var out = AttributedString("")
        func plain(_ t: String) { out += AttributedString(t) }
        func mark(_ t: String) {
            var a = AttributedString(t)
            a.foregroundColor = .white
            a.backgroundColor = Color(hex: 0xE8452C, a: 0.28)
            out += a
        }
        // 整句翻译，⟦ ⟧ 里的部分高亮
        func marked(_ t: String) {
            var rest = Substring(t)
            while let a = rest.range(of: "⟦") {
                plain(String(rest[..<a.lowerBound]))
                rest = rest[a.upperBound...]
                guard let b = rest.range(of: "⟧") else { break }
                mark(String(rest[..<b.lowerBound]))
                rest = rest[b.upperBound...]
            }
            plain(String(rest))
        }
        func space() { if !out.characters.isEmpty { plain(Loc.sentenceGap) } }
        if store.skills.isEmpty {
            plain(store.scanning ? L("正在扫描本机的 Skill…") : L("这台电脑上还没有装 Skill。点右上角「安装」装第一个。"))
            return out
        }
        if s.quotaDeduction > 0 {
            let r = store.shown.budgets.map { Double($0.usedChars) / Double(max($0.budgetChars, 1)) }.max() ?? 1
            let pct = Int(((r - 1) * 100).rounded())
            if s.squeezedCount > 0 {
                marked(r >= 2 ? L("AI 已经看不全你的 Skill：额度超了一倍多，约⟦%@ 个⟧描述被挤掉。", s.squeezedCount)
                              : L("AI 已经看不全你的 Skill：额度超了 %@%%，约⟦%@ 个⟧描述被挤掉。", pct, s.squeezedCount))
            } else {
                plain(r >= 2 ? L("AI 已经看不全你的 Skill：额度超了一倍多。") : L("AI 已经看不全你的 Skill：额度超了 %@%%。", pct))
            }
        } else if s.duplicateDeduction > 0 {
            marked(L("额度够用，但有⟦%@ 组⟧Skill 互相重复，AI 会在它们之间犹豫。", s.duplicateGroups))
        } else if s.longDeduction > 0 {
            marked(L("额度够用，但有⟦%@ 个⟧描述太长，每次开对话都要多读一遍。", s.longCount + s.truncatedCount))
        } else {
            plain(L("很清爽：AI 能看全你的每一个 Skill，没有重复，描述长度也合适。"))
        }
        if idle > 0, store.shownProjected.total > s.total {
            let p = store.shownProjected
            space()
            plain(p.grade != s.grade ? L("先停用下面 %@ 个，能回到「%@」。", idle, p.grade.label) : L("先停用下面 %@ 个，能涨到 %@ 分。", idle, p.total))
        } else if s.duplicateDeduction > 0, s.quotaDeduction > 0 {
            space()
            plain(L("先看「互相重复」，每组留一个。"))
        }
        return out
    }

    // 三项扣分：点一下看是怎么算的
    var dedRow: some View {
        let groups: [(String, Int, Int, String)] = [
            (L("额度"), score.quotaDeduction, HealthScore.quotaWeight, quotaWhy),
            (L("重复"), score.duplicateDeduction, HealthScore.duplicateWeight,
             L("每组重复扣 5 分，扣满 25 分为止。现在有 %@ 组（忽略掉的也算，问题还在）。", score.duplicateGroups)),
            (L("描述太长"), score.longDeduction, HealthScore.longWeight,
             L("超 1,024 字符每条扣 2 分，超 1,536（会被截断）每条扣 4 分，扣满 20 分为止。现在偏长 %@ 条，会被截断 %@ 条。", score.longCount, score.truncatedCount)),
        ]
        // 外语里三项扣分名字更长：先试带满分的一行，放不下就去掉满分，再不行就竖着排
        func row(_ showMax: Bool, vertical: Bool = false) -> some View {
            let items = ForEach(Array(groups.enumerated()), id: \.offset) { gi, g in
                Button { detail = detail == gi ? nil : gi } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(g.0).font(T.ui(12)).foregroundStyle(Color(hex: 0xBDB8AF))
                        Text("−\(g.1)").font(T.mono(12, .bold)).foregroundStyle(g.1 > 0 ? .white : T.lcdDim)
                        if showMax { Text("/\(g.2)").font(T.mono(10, .medium)).foregroundStyle(T.lcdDim) }
                    }
                    .lineLimit(1).fixedSize().contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(g.3)
                .tipPopover(isPresented: Binding(get: { detail == gi }, set: { if !$0 { detail = nil } }), arrowEdge: .bottom) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(L("%@：扣 %@ 分（满 %@）", g.0, g.1, g.2)).font(T.ui(13, .semibold))
                        Text(g.3).font(T.ui(13)).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(16).frame(width: 300)
                }
                .accessibilityLabel(L("%@扣 %@ 分，满分 %@", g.0, g.1, g.2))
            }
            return Group {
                if vertical { VStack(alignment: .leading, spacing: 4) { items } }
                else { HStack(alignment: .firstTextBaseline, spacing: narrow ? 8 : 16) { items } }
            }
        }
        return ViewThatFits(in: .horizontal) {
            row(!narrow)
            row(false)
            row(false, vertical: true)
        }
    }

    var quotaWhy: String {
        let parts = store.shown.budgets.filter { $0.activeCount > 0 }.map { b in
            L("%@ 用了 %@%%", b.tool.label, Int((Double(b.usedChars) / Double(max(b.budgetChars, 1)) * 100).rounded()))
        }
        return L("用量不超额度不扣；超出部分按比例扣，超出一倍扣满 55 分。两个工具都装了的取平均。") + (parts.isEmpty ? "" : L("现在 %@。", parts.joined(separator: L("，"))))
    }

    // MARK: 全景屏：一颗灯 = 一个 skill，按 AI 读清单的顺序排；白线后面的是被挤掉的

    struct Lamp: Identifiable {
        enum Kind { case ok, out, dup, long, off, cut }
        let id: String
        let name: String
        let kind: Kind
        var say: String {
            switch kind {
            case .ok: return L("AI 看得全")
            case .out: return L("描述被挤掉了，AI 不一定想得起它")
            case .dup: return L("和别的 Skill 互相重复")
            case .long: return L("描述太长")
            case .off: return L("已停用")
            case .cut: return L("额度到这里用完，后面的被挤掉")
            }
        }
    }

    func lamps(_ tool: Tool) -> [Lamp] {
        let dup = Set(store.shown.of(.duplicate).flatMap(\.skillIDs))
        let len = Dictionary(store.skills.map { ($0.id, $0.description.count) }, uniquingKeysWith: { a, _ in a })
        var out: [Lamp] = []
        var cut = false
        for s in store.listings[tool] ?? [] {
            if !s.fits, !cut { out.append(Lamp(id: "cut-\(tool.rawValue)", name: "", kind: .cut)); cut = true }
            let k: Lamp.Kind = !s.fits ? .out : (dup.contains(s.id) ? .dup : ((len[s.id] ?? 0) > HealthCheck.longThreshold ? .long : .ok))
            out.append(Lamp(id: s.id, name: s.name, kind: k))
        }
        for s in store.skills where s.tool == tool && !s.isActive { out.append(Lamp(id: s.id, name: s.name, kind: .off)) }
        return out
    }

    /// 灯的大小跟着个数走：装得多就缩小，保证两个工具都放得进这块屏
    static func fit(counts: [Int], w: CGFloat, h: CGFloat) -> (s: CGFloat, gap: CGFloat, per: Int) {
        let steps: [(CGFloat, CGFloat)] = [(12, 4), (10, 4), (8, 3), (6, 2), (4, 2), (3, 1)]
        for (s, gap) in steps {
            let per = max(1, Int((w + gap) / (s + gap)))
            let need = counts.reduce(CGFloat(0)) { $0 + CGFloat(($1 + per - 1) / per) * (s + gap) - gap }
            if need <= h { return (s, gap, per) }
        }
        let (s, gap) = steps.last!
        return (s, gap, max(1, Int((w + gap) / (s + gap))))
    }

    var fieldCol: some View {
        let sets: [(BudgetInfo, [Lamp])] = store.shown.budgets.map { ($0, lamps($0.tool)) }.filter { !$0.1.isEmpty }
        let total = sets.reduce(0) { $0 + $1.1.count }
        return VStack(alignment: .leading, spacing: 0) {
            MonoLabel(L("AI 看得到的 Skill"), color: T.lcdDim)
            if sets.isEmpty {
                Text(store.scanning ? L("正在扫描…") : L("还没有 Skill")).font(T.ui(13)).foregroundStyle(T.lcdDim).padding(.top, 12)
                Spacer(minLength: 0)
            } else {
                GeometryReader { g in
                    let fixed = CGFloat(sets.count) * 24 + CGFloat(sets.count - 1) * 12 + (narrow ? 0 : 24)
                    let m = Self.fit(counts: sets.map { $0.1.count }, w: g.size.width, h: g.size.height - fixed)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(sets.enumerated()), id: \.offset) { si, set in
                            let base = sets.prefix(si).reduce(0) { $0 + $1.1.count }
                            fieldHead(set.0, out: set.1.filter { $0.kind == .out }.count).padding(.top, si == 0 ? 0 : 12)
                            VStack(alignment: .leading, spacing: m.gap) {
                                ForEach(0..<((set.1.count + m.per - 1) / m.per), id: \.self) { r in
                                    HStack(spacing: m.gap) {
                                        ForEach(Array(set.1[(r * m.per)..<min(set.1.count, (r + 1) * m.per)].enumerated()), id: \.element.id) { c, lamp in
                                            let on = clock.elapsed >= 950 + ScanClock.stag(base + r * m.per + c, total, 800)
                                            LampView(lamp: lamp, size: m.s, on: on) { store.show(lamp.id) }
                                        }
                                    }
                                }
                            }
                            .environment(\.layoutDirection, .leftToRight)   // 灯阵顺序在从右往左的语言里也不镜像
                            .padding(.top, 8)
                        }
                        Spacer(minLength: 0)
                        if !narrow { legend }
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
    }

    func fieldHead(_ b: BudgetInfo, out: Int) -> some View {
        let pct = Int((Double(b.usedChars) / Double(max(b.budgetChars, 1)) * 100).rounded())
        return HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(b.tool.fullName).font(T.ui(11, .semibold)).foregroundStyle(T.lcdInk)
            Text(narrow ? "\(pct)%" : L("%@ 个 · 用了 %@ / %@", b.activeCount, Fmt.k(b.usedChars), Fmt.k(b.budgetChars)))
                .font(T.mono(10, .medium)).foregroundStyle(T.lcdDim)
            if out > 0 {
                Text(L("%@ 个被挤掉", out)).font(T.ui(10, .bold)).foregroundStyle(T.red)
            } else if !narrow, pct < 100 {
                Text(L("还有 %@%% 空位", 100 - pct)).font(T.ui(10, .medium)).foregroundStyle(T.lcdDim)
            }
        }
        .lineLimit(1).frame(height: 16)
        .help(L("%@：启用 %@ 个，清单用了 %@ / 约 %@ 字符（%@%%）。%@。额度是估算值。", b.tool.label, b.activeCount, b.usedChars.formatted(), b.budgetChars.formatted(), pct, b.budgetNote))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("%@ 清单额度用了 %@%%，%@ 个被挤掉", b.tool.label, pct, out))
    }

    var legend: some View {
        let items: [(Lamp.Kind, String)] = [(.ok, L("看得全")), (.out, L("被挤掉")), (.dup, L("互相重复")), (.long, L("描述太长")), (.off, L("已停用"))]
        return HStack(spacing: 12) {
            ForEach(items, id: \.1) { k, t in
                HStack(spacing: 4) {
                    LampView.face(k, size: 10).frame(width: 10, height: 10)
                    Text(t).font(T.ui(11)).foregroundStyle(T.lcdDim).fixedSize()
                }
            }
        }
        .lineLimit(1).frame(height: 16)
        .accessibilityHidden(true)
    }
}

/// 全景屏上的一颗灯；点一下跳到那个 skill
struct LampView: View {
    let lamp: HeroPanel.Lamp
    let size: CGFloat
    let on: Bool
    let tap: () -> Void
    @State private var hover = false

    static let white = Color(hex: 0xE9E5DD)

    @ViewBuilder static func face(_ k: HeroPanel.Lamp.Kind, size s: CGFloat) -> some View {
        let r = RoundedRectangle(cornerRadius: max(1, s * 0.25), style: .continuous)
        switch k {
        case .ok: r.fill(white).shadow(color: white.opacity(0.35), radius: s * 0.3)
        case .dup: r.fill(T.amb).shadow(color: T.amb.opacity(0.55), radius: s * 0.35)
        case .long: r.fill(white).overlay(r.strokeBorder(T.amb, lineWidth: max(1.5, s * 0.25)))
        case .out: r.fill(T.red.opacity(0.4)).overlay(r.strokeBorder(T.red.opacity(0.9), lineWidth: 1))
        case .off: r.strokeBorder(Color(hex: 0x4A4844), lineWidth: 1)
        case .cut: Capsule().fill(.white).frame(width: 2).shadow(color: .white.opacity(0.8), radius: 3)
        }
    }

    // 数字、灯阵、进度条在从右往左的语言里也保持从左往右，不然数字会倒过来
    var body: some View { ltrBody.environment(\.layoutDirection, .leftToRight) }
    @ViewBuilder var ltrBody: some View {
        if lamp.kind == .cut {
            Self.face(.cut, size: size).frame(width: size, height: size + 4).padding(.vertical, -2)
                .opacity(on ? 1 : 0).help(lamp.say).accessibilityHidden(true)
        } else {
            Button(action: tap) {
                Group {
                    if on { Self.face(lamp.kind, size: size) }
                    else { RoundedRectangle(cornerRadius: max(1, size * 0.25), style: .continuous).fill(T.lcdOff) }
                }
                .frame(width: size, height: size)
                .scaleEffect(hover ? 1.35 : 1)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .onHover { hover = $0 }
            .zIndex(hover ? 1 : 0)
            .help(L("%@：%@。点一下查看", lamp.name, lamp.say))
            .accessibilityLabel(L("%@，%@", lamp.name, lamp.say))
        }
    }
}

// MARK: - 调用排行

struct RankPanel: View {
    @EnvironmentObject var store: AppStore
    @ObservedObject var clock: ScanClock
    @Environment(\.accessibilityReduceMotion) private var rm

    var body: some View {
        let all = store.usage.map { ($0.key, $0.value.last90) }.filter { $0.1 > 0 }.sorted { ($0.1, $1.0) > ($1.1, $0.0) }
        let recorded = store.usage.values.filter { $0.total > 0 }.count
        let sum = store.usage.values.reduce(0) { $0 + $1.last90 }
        let grown = clock.elapsed >= 1490
        VStack(spacing: 0) {
            HStack {
                MonoLabel(L("调用排行"))
                Spacer()
                Text(L("90 天")).font(T.mono(10)).tracking(T.trk(0.5)).foregroundStyle(T.panel)
                    .padding(.horizontal, 8).frame(height: 20).background(T.ink, in: Capsule())
            }
            .padding(.bottom, 12)
            GeometryReader { g in
                let rows = Array(all.prefix(max(0, Int(g.size.height / 40))))
                let top = Double(rows.first?.1 ?? 1)
                if rows.isEmpty {
                    Text(store.usageGeneratedAt == nil ? L("还没统计调用次数") : L("近 90 天没有调用记录"))
                        .font(T.ui(12)).foregroundStyle(T.ink3).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.0) { i, r in
                            VStack(spacing: 2) {
                                HStack(spacing: 8) {
                                    Text(r.0).font(T.mono(12)).foregroundStyle(T.ink).lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 4)
                                    Text(Fmt.pad(i + 1)).font(T.mono(12, .medium)).foregroundStyle(T.ink3)
                                }
                                .frame(height: 14)
                                RankBar(share: Double(r.1) / top, value: r.1, top: i == 0, grown: grown)
                                    .animation(rm ? nil : .timingCurve(0.2, 0.9, 0.3, 1.1, duration: 0.8).delay(Double(i) * 0.055), value: grown)
                            }
                            .frame(height: 40, alignment: .top)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(L("第 %@ 名 %@，%@ 次", i + 1, r.0, r.1))
                        }
                    }
                }
            }
            HStack(spacing: 8) {
                Text(L("%@ 个有记录", recorded)).font(T.mono(10, .medium)).foregroundStyle(T.ink3)
                InfoTip(text: usageNote)
                Button(store.countingUsage ? L("统计中…") : L("重新统计")) { store.recountUsage() }
                    .buttonStyle(.plain).font(T.ui(11, .medium)).foregroundStyle(T.orgDeep).underline().disabled(store.countingUsage)
                Spacer(minLength: 4)
                Text(L("共 %@ 次", sum.formatted(), sum)).font(T.mono(10, .medium)).foregroundStyle(T.ink3)
            }
            .lineLimit(1)
            .padding(.top, 8)
            .overlay(alignment: .top) {
                Line().stroke(T.ink4, style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1)
            }
        }
        .padding(.init(top: 16, leading: 16, bottom: 12, trailing: 16))
        .background(CapFace(radius: T.rPanel))
    }

    var usageNote: String {
        var s = ""
        if let g = store.usageGeneratedAt {
            let since = Tool.scored.compactMap { t in store.earliestLog[t].map { L("%@ 记录最早到 %@", t.label, Fmt.day($0)) } }.joined(separator: L("，"))
            s = L("调用次数统计于 %@。%@；更早的记录已被清理，统计不到，实际次数可能更多。", Fmt.day(g), since)
        } else { s = L("还没统计调用次数。") }
        return s + L("Claude 按真正调用 Skill 工具的次数算；Codex 没有专门的调用记录，按 AI 读取 SKILL.md 的次数算，一些插件会在每轮自动读取，次数会偏高。只读本机记录，不上传。")
    }
}

struct Line: Shape {
    func path(in r: CGRect) -> Path { var p = Path(); p.move(to: CGPoint(x: 0, y: r.midY)); p.addLine(to: CGPoint(x: r.maxX, y: r.midY)); return p }
}

/// 排行条：第一名实心橙，其余斜纹；条尾一颗数值药丸
struct RankBar: View {
    let share: Double
    let value: Int
    let top: Bool
    let grown: Bool
    // 数字、灯阵、进度条在从右往左的语言里也保持从左往右，不然数字会倒过来
    var body: some View { ltrBody.environment(\.layoutDirection, .leftToRight) }
    @ViewBuilder var ltrBody: some View {
        GeometryReader { g in
            let w = grown ? max(52, g.size.width * share) : 52
            ZStack(alignment: .trailing) {
                if top {
                    Capsule().fill(LinearGradient(colors: [Color(hex: 0xFF9A55), Color(hex: 0xF0621A)], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center), lineWidth: 1))
                        .shadow(color: Color(hex: 0xF2651D, a: 0.35), radius: 4, y: 3)
                } else {
                    Stripes().clipShape(Capsule())
                }
                Text("\(value)").font(T.mono(11, .bold)).monospacedDigit()
                    .foregroundStyle(top ? Color.white : T.ink)
                    .padding(.horizontal, 8).frame(height: 14)
                    .background(top ? AnyShapeStyle(Color(hex: 0x141414)) : AnyShapeStyle(T.cap), in: Capsule())
                    .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                    .padding(.trailing, 4)
            }
            .frame(width: w, height: 18)
        }
        .frame(height: 18)
        .background(WellFace(radius: 9))
    }
}

private struct Stripes: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(T.orgLit.opacity(0.38)))
            var x: CGFloat = -size.height
            while x < size.width + size.height {
                var p = Path()
                p.move(to: CGPoint(x: x, y: size.height)); p.addLine(to: CGPoint(x: x + size.height, y: 0))
                ctx.stroke(p, with: .color(T.orgLit), lineWidth: 3)
                x += 8.5
            }
        }
    }
}

// MARK: - 建议行

struct FindingRow: View {
    @EnvironmentObject var store: AppStore
    let f: Finding
    let index: Int
    let nameW: CGFloat
    let open: Bool
    let toggleOpen: () -> Void
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var rm

    var single: SkillItem? { f.skillIDs.count == 1 ? store.item(f.skillIDs[0]) : nil }
    var members: [SkillItem] { f.skillIDs.compactMap(store.item) }

    var body: some View {
        let calls = members.map { store.use($0).last90 }.max() ?? 0
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(Fmt.pad(index)).font(T.mono(11, .medium)).foregroundStyle(T.ink3).frame(width: 24, alignment: .leading)
                Text(f.title).font(T.mono(13)).tracking(-0.1).foregroundStyle(T.ink).lineLimit(1).truncationMode(.middle)
                    .frame(width: nameW, alignment: .leading).help(f.title)
                Text(f.reason).font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Group { if store.shownScored { Readout(value: calls) } else { Color.clear.frame(height: 1) } }.frame(width: 72, alignment: .trailing)
                Group {
                    if let s = single, s.canToggle {
                        Toggle(L("启用 %@", s.name), isOn: Binding(get: { s.isActive }, set: { _ in store.toggle(s) }))
                            .toggleStyle(SlideToggleStyle()).labelsHidden().disabled(s.symlinkBroken)
                    } else {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(T.ink3)
                            .rotationEffect(.degrees(open ? 180 : 0)).frame(width: 24, height: 24)
                    }
                }
                .frame(width: 44, alignment: .trailing)
            }
            .frame(height: 44)
            .contentShape(Rectangle())
            .onTapGesture(perform: toggleOpen)

            if open { detail.padding(.bottom, 12).padding(.leading, 36) }
        }
        .padding(.horizontal, 12)
        .background(StripFace(selected: open, hovering: hover))
        .offset(y: hover && !open && !rm ? -1 : 0)
        .onHover { hover = $0 }
        .animation(rm ? nil : .easeOut(duration: 0.14), value: hover)
        .padding(.horizontal, 2)
        .accessibilityElement(children: .contain)
    }

    var detail: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(f.reason).font(T.ui(13)).foregroundStyle(T.ink).fixedSize(horizontal: false, vertical: true)
            if let w = f.warning { HintLine(text: w, led: T.amb) }
            if let s = single {
                HStack(spacing: 8) {
                    SkillBadges(s: s)
                    Text(store.intro(s)?.oneLiner ?? s.description).font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(members) { s in
                        let keep = !f.targets.contains(s.id)
                        HStack(spacing: 8) {
                            LED(color: keep ? T.grn : nil)
                            Text(s.name).font(T.mono(12)).foregroundStyle(T.ink).lineLimit(1)
                            SkillBadges(s: s)
                            Spacer(minLength: 8)
                            Text(keep ? L("建议保留") : L("建议%@", f.action.label)).font(T.ui(11, .medium)).foregroundStyle(keep ? T.ink : T.ink3)
                            if s.tool.isScored { Readout(value: store.use(s).last90) }
                            Button(L("查看详情")) { store.show(s.id) }.key(height: 24)
                        }
                        .padding(.horizontal, 8).frame(height: 36)
                    }
                }
                .background(WellFace(radius: 8))
            }
            HStack(spacing: 8) {
                if f.action != .none, !f.targets.isEmpty {
                    if f.action == .delete {
                        Button { store.askDelete(f.targets.compactMap(store.item)) } label: {
                            HStack(spacing: 8) { LED(color: T.red); Text(f.targets.count > 1 ? L("把其余 %@ 个移到回收站…", f.targets.count) : L("移到回收站…")) }
                        }.key()
                    } else if single == nil {
                        Button(L("停用其余 %@ 个", f.targets.count)) { store.apply(.disable, ids: f.targets) }.key(.dark)
                    }
                }
                if let s = single {
                    Button(L("查看详情")) { store.show(s.id) }.key()
                    if f.kind == .tooLong { Button(L("打开 SKILL.md")) { store.openSkillMd(s) }.key() }
                }
                if f.kind != .keep { Button(L("忽略这条")) { store.ignore(f) }.key().help(L("以后不再提示这条")) }
                Spacer()
            }
            .padding(.top, 4)
        }
        .padding(.trailing, 4)
    }
}

// MARK: - 「逐个确认」弹窗

struct AdoptSheet: View {
    @EnvironmentObject var store: AppStore
    @Environment(\.dismiss) var dismiss
    let kind: FindingKind
    @State private var picked: Set<String> = []
    @State private var confirm = false

    struct Row: Identifiable { var id: String { skill.id }; let skill: SkillItem; let action: SuggestedAction; let why: String }

    var rows: [Row] {
        var seen = Set<String>()
        var out: [Row] = []
        for f in store.shown.of(kind) where f.action != .none {
            for id in f.targets where !seen.contains(id) {
                if let s = store.item(id), s.isActive || s.symlinkBroken {
                    seen.insert(id); out.append(Row(skill: s, action: f.action, why: f.title))
                }
            }
        }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(kind == .duplicate ? L("每组留哪个，其余怎么处理？") : L("要停用哪些？")).font(T.ui(17, .bold)).foregroundStyle(T.ink)
            Text(rows.allSatisfy { $0.action == .delete }
                 ? L("勾选的会移到回收站，30 天内可以恢复。做完可以按 ⌘Z 撤销。")
                 : L("勾选的会被停用，文件不动。快捷方式失效的会移到回收站，30 天内可以恢复。做完可以按 ⌘Z 撤销。"))
                .font(T.ui(13)).foregroundStyle(T.ink2).lineSpacing(3).padding(.top, 4).padding(.bottom, 16)
            HStack(spacing: 8) {
                Button(L("全选")) { picked = Set(rows.map(\.id)) }.key(height: 24)
                Button(L("全不选")) { picked = [] }.key(height: 24)
                Spacer()
                Text(L("已选 %@ / %@", picked.count, rows.count)).font(T.mono(11, .medium)).foregroundStyle(T.ink3)
            }
            .padding(.bottom, 8)
            ScrollView {
                LazyVStack(spacing: 4) {
                    ForEach(rows) { r in
                        Toggle(isOn: Binding(get: { picked.contains(r.id) }, set: { if $0 { picked.insert(r.id) } else { picked.remove(r.id) } })) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 8) { Text(r.skill.name).font(T.mono(13)).foregroundStyle(T.ink).lineLimit(1); SkillBadges(s: r.skill) }
                                    Text(store.intro(r.skill)?.oneLiner ?? r.skill.description).font(T.ui(12)).foregroundStyle(T.ink2).lineLimit(1)
                                }
                                Spacer(minLength: 8)
                                if r.skill.tool.isScored { Readout(value: store.use(r.skill).last90) }
                                Chip(r.action.label, r.action == .delete ? .red : .plain)
                            }
                        }
                        .toggleStyle(CheckToggleStyle())
                        .padding(.horizontal, 12).frame(minHeight: 52)
                        .background(StripFace())
                        .padding(.horizontal, 2)
                    }
                }
                .padding(.vertical, 2)
            }
            .padding(8)
            .background(TrayFace())
            HStack(spacing: 8) {
                Spacer()
                Button(L("取消")) { dismiss() }.key(height: 36).keyboardShortcut(.cancelAction)
                Button(rows.contains(where: { picked.contains($0.id) && $0.action == .delete }) ? L("处理 %@ 个", picked.count) : L("停用 %@ 个", picked.count)) {
                    if rows.contains(where: { picked.contains($0.id) && $0.action == .delete }) { confirm = true } else { run() }
                }
                .key(.orange, height: 36)
                .keyboardShortcut(.defaultAction)
                .disabled(picked.isEmpty)
            }
            .padding(.top, 16)
        }
        .padding(24)
        .frame(width: 720, height: 560)
        .background(T.panel)
        .onAppear { picked = Set(rows.map(\.id)) }
        .alert(L("其中有要移到回收站的"), isPresented: $confirm) {
            Button(L("取消"), role: .cancel) {}
            Button(L("移到回收站"), role: .destructive) { run() }
        } message: { Text(rows.allSatisfy { !picked.contains($0.id) || $0.action == .delete } ? L("它们会放进回收站，30 天内可以恢复。") : L("它们会放进回收站，30 天内可以恢复；其余勾选的只是停用。")) }
    }

    func run() {
        let chosen = rows.filter { picked.contains($0.id) }
        let items = chosen.map(\.skill)
        let acts = Dictionary(uniqueKeysWithValues: chosen.map { ($0.id, $0.action) })
        let moved = chosen.filter { $0.action == .delete }.count
        let done = moved == 0 ? L("已停用 %@ 个。新开对话后生效", items.count)
            : (moved == items.count ? L("已把 %@ 个 Skill 移到回收站，30 天内可以恢复", moved)
               : L("已停用 %@ 个，%@ 个移到回收站。新开对话后生效", items.count - moved, moved))
        store.perform(.handle, items, done: done) { a, s in
            acts[s.id] == .delete ? try a.delete(s) : try a.disable(s)
        }
        dismiss()
    }
}
