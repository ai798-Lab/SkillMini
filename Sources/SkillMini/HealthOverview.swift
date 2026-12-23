import SwiftUI
import SkillMiniCore

// 体检总览。版式见 design/ui/体检页改稿-0.3.1.html：
// 总分和为什么 → 三个工具各一张卡 → 先处理这几个 → 其他工具。

extension HealthGrade {
    var led: Color { self == .clean ? T.grn : (self == .maxed ? T.red : T.amb) }
}

extension AppStore {
    /// 一句话说清为什么是这个分（体检页和菜单栏弹层共用）
    var headline: String {
        let s = report.score
        if s.squeezedCount > 0 { return L("装得太多，AI 看不全：有 %@ 个 Skill 放不下，AI 不一定想得起它们。", s.squeezedCount) }
        if s.quotaDeduction > 0 { return L("AI 已经看不全你的 Skill：额度超了 %@%%。", (report.budgets.map(\.percent).max() ?? 100) - 100) }
        if s.duplicateDeduction > 0 { return plain(L("额度够用，但有⟦%@ 组⟧Skill 互相重复，AI 会在它们之间犹豫。", s.duplicateGroups)) }
        if s.longDeduction > 0 { return plain(L("额度够用，但有⟦%@ 个⟧描述太长，每次开对话都要多读一遍。", s.longCount + s.truncatedCount)) }
        return L("很清爽：AI 能看全你的每一个 Skill，没有重复，描述长度也合适。")
    }
    private func plain(_ t: String) -> String { t.replacingOccurrences(of: "⟦", with: "").replacingOccurrences(of: "⟧", with: "") }
}

private let lcdOrange = Color(hex: 0xFF8A3D)
private let lcdSoft = Color(hex: 0xA8A49B)

struct HealthOverview: View {
    @EnvironmentObject var store: AppStore

    struct Entry: Identifiable { var id: String { tool.rawValue }; let tool: Tool; let dup: Int, long: Int }

    /// 其他工具里有问题的；没问题的只报个数，不铺出来
    var others: (total: Int, todo: [Entry]) {
        let list = store.toolCounts.filter { !$0.key.isRated && $0.value.all > 0 }.keys
        let todo = list.map { t in
            let r = store.toolReports[t]
            return Entry(tool: t, dup: r?.of(.duplicate).count ?? 0, long: r?.of(.tooLong).count ?? 0)
        }
        .filter { $0.dup + $0.long > 0 }
        .sorted { ($1.dup + $1.long, $0.tool.label.lowercased()) < ($0.dup + $0.long, $1.tool.label.lowercased()) }
        return (list.count, todo)
    }

    var body: some View {
        GeometryReader { geo in
            let narrow = geo.size.width < 940
            VStack(spacing: 0) {
                TopBar(title: L("体检"), subtitle: store.scanning ? L("正在扫描…") : (store.lastScanAt.map { L("扫描于 %@", Fmt.time($0)) } ?? L("还没扫描"))) {
                    GlobalKeys(compact: true)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        TotalPanel(narrow: narrow)
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Tool.rated, id: \.self) { ToolScoreCard(tool: $0, narrow: narrow) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        if !store.plan.items.isEmpty { priorities(narrow) }
                        let o = others
                        if o.total > 0 { otherTools(o.todo) }
                    }
                    .padding(.init(top: 16, leading: 20, bottom: 20, trailing: 20))
                }
            }
        }
        .sheet(item: $store.idleSheet) { p in AdoptSheet(kind: .removable, only: p.targets).environmentObject(store) }
    }

    // MARK: 先处理这几个

    func priorities(_ narrow: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(L("先处理这几个")).font(T.ui(13, .semibold)).foregroundStyle(T.ink)
                let now = store.report.score.total
                Text(store.plan.after > now ? L("点一下跳过去。按顺序处理完，总分能从 %@ 到 %@", now, store.plan.after) : L("点一下跳过去"))
                    .font(T.ui(12)).foregroundStyle(T.ink2)
            }
            .lineLimit(1).padding(.horizontal, 8).padding(.top, 2).padding(.bottom, 4)
            ForEach(Array(store.plan.items.enumerated()), id: \.element.id) { i, p in
                PriorityRow(p: p, index: i + 1, narrow: narrow) { store.start(p) }
            }
        }
        .padding(8).background(TrayFace())
    }

    // MARK: 其他工具：默认收成一行

    @ViewBuilder func otherTools(_ todo: [Entry]) -> some View {
        let open = store.healthOthersOpen && !todo.isEmpty
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                LED(color: todo.isEmpty ? T.grn : T.amb)
                Text(todo.isEmpty ? L("其他工具没有要处理的") : L("另有 %@ 个工具需要处理", todo.count))
                    .font(T.ui(13, .semibold)).foregroundStyle(T.ink).layoutPriority(1)
                if !open {
                    Text(todo.map { "\($0.tool.fullName) \($0.dup + $0.long)" }.joined(separator: Loc.listGap))
                        .font(T.ui(12)).foregroundStyle(T.ink2).truncationMode(.tail)
                }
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
            .lineLimit(1)
            .padding(.leading, 12).padding(.trailing, 6).frame(height: 40)
            if open {
                ForEach(todo) { OtherRow(entry: $0) }
                Text(L("其他工具只查重复和描述太长，不打分。没问题的不列在这里。"))
                    .font(T.ui(12)).foregroundStyle(T.ink3).padding(.horizontal, 12).padding(.vertical, 6)
            }
        }
        .padding(6).background(TrayFace())
    }
}

// MARK: - 总分：几分、为什么、和上次比

private struct TotalPanel: View {
    @EnvironmentObject var store: AppStore
    let narrow: Bool

    var score: HealthScore { store.report.score }
    var ready: Bool { !store.skills.isEmpty }

    var body: some View {
        CardKey(action: { store.healthScope = .combined }) {
            if ready {
                VStack(spacing: 0) {
                    HStack(alignment: .top, spacing: 0) {
                        scoreCol.frame(width: narrow ? 216 : 264, alignment: .topLeading)
                        T.lcdLine.frame(width: 1)
                        whyCol.frame(maxWidth: .infinity, alignment: .topLeading)
                        if !narrow {
                            T.lcdLine.frame(width: 1)
                            changeCol.frame(width: 236, alignment: .topLeading)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    if narrow { T.lcdLine.frame(height: 1); changeRow }
                }
            } else {
                Text(store.scanning ? L("正在扫描…") : L("这台电脑上还没有装 Skill。点右上角「安装」装第一个。"))
                    .font(T.ui(13)).foregroundStyle(T.lcdText).padding(20).frame(maxWidth: .infinity, minHeight: 120, alignment: .leading)
            }
        }
        .accessibilityLabel(L("健康总分 %@ 分，%@", score.total, score.grade.label))
    }

    var scoreCol: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Tool.scored, id: \.self) { ToolIcon(tool: $0, size: 18) }
                Text(L("总分")).foregroundStyle(T.lcdInk)
                // 放不下就不写，左边两个图标已经说明了
                ViewThatFits(in: .horizontal) { Text(L("按这两个工具算")); Text(L("按这两个工具算")).font(T.ui(10, .medium)); Text(verbatim: "") }
            }
            .font(T.ui(12, .medium)).foregroundStyle(lcdSoft).lineLimit(1)
            HStack(alignment: .bottom, spacing: 10) {
                DotMatrix(text: score.total >= 100 ? "100" : Fmt.pad(score.total), dot: score.total >= 100 ? (narrow ? 5.5 : 7) : (narrow ? 8 : 9.5))
                LED(color: score.grade.led)
                Text(score.grade.label).font(T.ui(narrow ? 18 : 22, .bold)).foregroundStyle(lcdOrange).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(.top, 14)
            GradeScale(score: score.total).padding(.top, 18)
        }
        .padding(.horizontal, narrow ? 16 : 20).padding(.vertical, 16)
    }

    var whyCol: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("为什么是 %@ 分", score.total)).font(T.ui(12, .medium)).foregroundStyle(lcdSoft)
            Text(store.headline).font(T.ui(14)).lineSpacing(3).foregroundStyle(T.lcdInk).fixedSize(horizontal: false, vertical: true).padding(.top, 8).padding(.bottom, 14)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 11) {
                row(L("装得太多"), score.quotaDeduction, HealthScore.quotaWeight, quotaWhy)
                row(L("互相重复"), score.duplicateDeduction, HealthScore.duplicateWeight, L("%@ 组，每组扣 5 分", score.duplicateGroups))
                row(L("描述太长"), score.longDeduction, HealthScore.longWeight, longWhy)
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
    }

    func row(_ name: String, _ n: Int, _ max: Int, _ why: String) -> some View {
        GridRow {
            Text(name).font(T.ui(12)).foregroundStyle(T.lcdText).lineLimit(1).minimumScaleFactor(0.8)
            Text(n > 0 ? "−\(n)" : "0").font(T.mono(15, .bold)).foregroundStyle(n > 0 ? T.lcdInk : lcdSoft)
            Meter(share: Double(n) / Double(max)).frame(width: 64, height: 6)
            Text(n > 0 ? why : L("没有扣分")).font(T.ui(12)).foregroundStyle(n > 0 ? T.lcdText : lcdSoft)
                .lineLimit(2).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    var quotaWhy: String {
        store.report.budgets.filter { $0.activeCount > 0 }.map { L("%@ 用了 %@%%", $0.tool.fullName, $0.percent) }.joined(separator: L("，"))
    }
    var longWhy: String {
        let all = score.longCount + score.truncatedCount
        return score.truncatedCount > 0 ? L("%@ 个超过 1,024 字符，其中 %@ 个会被截断", all, score.truncatedCount) : L("%@ 个超过 1,024 字符，每个扣 2 分", all)
    }

    // MARK: 和上次比

    var changes: [(String, String)] {
        guard let p = store.previous else { return [] }
        let now = HealthSnapshot(score: score, skills: store.skills)
        return [(L("总分"), "\(p.score) → \(now.score)"), (L("停用或移走"), "\(now.stopped(since: p))"),
                (L("新装"), "\(now.added(since: p))"), (L("放不下"), "\(p.squeezed) → \(now.squeezed)")]
    }
    var changeTitle: String { store.previous.map { L("和 %@ 比", Calendar.current.isDateInToday($0.date) ? Fmt.time($0.date) : Fmt.day($0.date)) } ?? L("和上次比") }
    var firstTime: some View {
        Text(L("这是第一次记录。以后分数有变化，这里会显示涨跌、多装和停用了几个。")).font(T.ui(12)).lineSpacing(4).foregroundStyle(T.lcdText)
            .fixedSize(horizontal: false, vertical: true)
    }

    var changeCol: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(changeTitle).font(T.ui(12, .medium)).foregroundStyle(lcdSoft).padding(.bottom, 8)
            if store.previous == nil { firstTime } else {
                ForEach(changes, id: \.0) { k, v in
                    HStack { Text(k).font(T.ui(12)).foregroundStyle(T.lcdText); Spacer(minLength: 8); number(v) }
                        .lineLimit(1).frame(height: 28)
                        .overlay(alignment: .bottom) { Line().stroke(Color(hex: 0x2A2826), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1) }
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 16)
    }

    var changeRow: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text(changeTitle).font(T.ui(12, .medium)).foregroundStyle(lcdSoft).lineLimit(1).fixedSize()
            if store.previous == nil { firstTime } else {
                ForEach(changes, id: \.0) { k, v in
                    HStack(spacing: 6) { Text(k).font(T.ui(12)).foregroundStyle(T.lcdText).minimumScaleFactor(0.7); number(v) }.lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
    }
    func number(_ v: String) -> some View {
        Text(v).font(T.mono(13, .bold)).foregroundStyle(T.lcdInk).fixedSize().environment(\.layoutDirection, .leftToRight)
    }
}

/// 四个档位的刻度，指针停在现在的分数上
private struct GradeScale: View {
    let score: Int
    var body: some View {
        let grades: [HealthGrade] = [.maxed, .overloaded, .crowded, .clean]
        GeometryReader { g in
            let unit = (g.size.width - 6) / 101
            // 四档名字都写得下就全写，有一档写不下就只写当前这一档
            let fits = { (size: CGFloat) in grades.allSatisfy {
                ($0.label as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: .semibold)]).width <= unit * CGFloat($0.range.count)
            } }
            let all = fits(11) || fits(9.5), size: CGFloat = fits(11) || !all ? 11 : 9.5
            HStack(alignment: .top, spacing: 2) {
                ForEach(grades, id: \.self) { k in
                    let on = HealthGrade.of(score) == k
                    VStack(alignment: .leading, spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(on ? lcdOrange : Color(hex: 0x2B2927)).frame(height: 6)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(all || on ? k.label : "").font(T.ui(size, on ? .semibold : .medium)).fixedSize()
                                .foregroundStyle(on ? T.lcdInk : lcdSoft).frame(height: 14, alignment: .leading)
                            Text("\(k.range.lowerBound)+").font(T.mono(10, .medium)).foregroundStyle(lcdSoft)
                        }
                        .lineLimit(1)
                    }
                    .frame(width: unit * CGFloat(k.range.count), alignment: .leading)
                }
            }
            Rectangle().fill(.white).frame(width: 2, height: 18).offset(x: min(CGFloat(score) * unit + CGFloat(grades.firstIndex(of: .of(score)) ?? 0) * 2, g.size.width - 2), y: -6)
        }
        .frame(height: 44)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// 细条：填到 share（0~1）
private struct Meter: View {
    let share: Double
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Color(hex: 0x2B2927))
                if share > 0 { Capsule().fill(lcdOrange).frame(width: max(6, g.size.width * min(share, 1))) }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// 占用条：白线是额度，超出的部分标红
private struct UsageBar: View {
    let percent: Int
    var body: some View {
        GeometryReader { g in
            let over = percent > 100
            let full = over ? Double(max(300, percent)) : 100, w = g.size.width
            let limit = w * 100 / full, end = w * Double(percent) / full
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x2B2927))
                RoundedRectangle(cornerRadius: 3).fill(lcdOrange).frame(width: over ? limit : end)
                if over {
                    Rectangle().fill(T.red).frame(width: end - limit).offset(x: limit)
                    Rectangle().fill(.white).frame(width: 2, height: 14).offset(x: limit - 1)
                }
            }
            .frame(height: 8)
        }
        .frame(height: 8)
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

// MARK: - 每个工具一张卡

private struct ToolScoreCard: View {
    @EnvironmentObject var store: AppStore
    let tool: Tool
    let narrow: Bool

    var body: some View {
        let r = store.toolReports[tool]
        let s = r?.score ?? HealthScore()
        let b = r?.budgets.first
        CardKey(action: { store.healthScope = .tool(tool) }) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    ToolIcon(tool: tool, size: 22)
                    Text(tool.fullName).font(T.ui(13, .semibold)).foregroundStyle(T.lcdInk)
                    Spacer(minLength: 4)
                    HStack(spacing: 4) { Text(L("详情")); Image(systemName: "chevron.forward").font(.system(size: 8, weight: .bold)) }
                        .font(T.ui(12, .medium)).foregroundStyle(lcdSoft)
                }
                .lineLimit(1)
                if let b, b.activeCount > 0 {
                    HStack(alignment: .bottom, spacing: 8) {
                        DotMatrix(text: s.total >= 100 ? "100" : Fmt.pad(s.total), dot: 5.5)
                        LED(color: s.grade.led)
                        Text(s.grade.label).font(T.ui(14, .bold)).foregroundStyle(lcdOrange).lineLimit(1).minimumScaleFactor(0.6)
                        Spacer(minLength: 4)
                        if !narrow { deductions(s) }
                    }
                    VStack(spacing: 6) {
                        HStack(spacing: 8) {
                            // 数字优先：标签放不下就整个不写，不留半截字
                            if !narrow { ViewThatFits(in: .horizontal) { Text(L("清单占的位置")); Text(L("清单占的位置")).font(T.ui(10)); Text(verbatim: "") } }
                            Spacer(minLength: 0)
                            Text(b.inTokens ? L("约 %@ / %@ token", b.usedChars.formatted(), b.budgetChars.formatted())
                                 : L("%@ / %@ 字符", b.usedChars.formatted(), b.budgetChars.formatted())).minimumScaleFactor(0.7).layoutPriority(1)
                            Text("\(b.percent)%").font(T.mono(12, .bold)).foregroundStyle(T.lcdInk).fixedSize()
                        }
                        .font(T.ui(12)).foregroundStyle(T.lcdText).lineLimit(1)
                        UsageBar(percent: b.percent)
                    }
                    numbers(b, r)
                    Text(note).font(T.ui(11)).foregroundStyle(lcdSoft).lineLimit(narrow ? 4 : 3).fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(store.scanning && store.skills.isEmpty ? L("正在扫描…") : L("还没有 Skill")).font(T.ui(13)).foregroundStyle(lcdSoft)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, narrow ? 12 : 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .accessibilityLabel(L("%@，%@", tool.fullName, L("健康总分 %@ 分，%@", s.total, s.grade.label)))
    }

    func deductions(_ s: HealthScore) -> some View {
        let list = [(L("装得太多"), s.quotaDeduction), (L("重复"), s.duplicateDeduction), (L("太长"), s.longDeduction)].filter { $0.1 > 0 }
        return VStack(alignment: .trailing, spacing: 1) {
            if list.isEmpty { Text(L("没有扣分")) }
            ForEach(list, id: \.0) { Text("\($0.0) −\($0.1)") }
        }
        .font(T.ui(11)).foregroundStyle(lcdSoft).lineLimit(1).minimumScaleFactor(0.7)
    }

    func numbers(_ b: BudgetInfo, _ r: HealthReport?) -> some View {
        let idle: String? = !tool.isScored ? nil : (store.usage.isEmpty ? nil : "\(store.idleCounts[tool] ?? 0)")
        let cells: [(String, String?)] = [(tool.isScored ? L("启用中") : L("已装"), "\(b.activeCount)"), (L("放不下"), "\(r?.score.squeezedCount ?? 0)"),
                                          (L("没用过"), idle), (L("重复"), "\(r?.score.duplicateGroups ?? 0)")]
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .leading), count: narrow ? 2 : 4), alignment: .leading, spacing: 6) {
            ForEach(cells, id: \.0) { k, v in
                VStack(alignment: .leading, spacing: 1) {
                    Group {
                        if let v { Text(v).font(T.mono(15, .bold)).foregroundStyle(T.lcdInk) }
                        else { Text(tool.isScored ? L("没统计") : L("查不到")).font(T.ui(12)).foregroundStyle(lcdSoft) }
                    }
                    .frame(height: 20)
                    Text(k).font(T.ui(11)).foregroundStyle(lcdSoft)
                }
                .lineLimit(1).minimumScaleFactor(0.65)
            }
        }
        .padding(.top, 9)
        .overlay(alignment: .top) { Line().stroke(Color(hex: 0x2A2826), style: StrokeStyle(lineWidth: 1, dash: [3, 3])).frame(height: 1) }
    }

    var note: String {
        guard tool.isScored else {
            let base = L("它没留下调用记录，看不出哪些没用过。")
            let app = ToolIcon.appImage(tool) == nil ? L("应用程序里没找到 %@。", tool.fullName) : ""
            return app.isEmpty ? base : base + Loc.sentenceGap + app
        }
        if store.usage.isEmpty { return L("还没统计调用次数。") }
        // 记录不满 90 天的，说清从哪天算起
        if let e = store.earliestLog[tool], Date().timeIntervalSince(e) < 90 * 86400 { return L("没用过：从 %@有记录起算", Fmt.day(e)) }
        return L("没用过：近 90 天一次都没调用")
    }
}

// MARK: - 先处理这几个：一行

extension Priority {
    /// 处理它的好处：能涨分就写涨几分，不然写腾出多少
    var result: String {
        gain > 0 ? L("涨 %@ 分", gain) : tool == .codex ? L("腾出约 %@ token", chars.formatted()) : L("腾出 %@ 字符", chars.formatted())
    }
}

private struct PriorityRow: View {
    let p: Priority
    let index: Int
    let narrow: Bool
    let action: () -> Void
    @State private var hover = false

    var title: String {
        switch p.kind {
        case .idle: return L("%@ 里 %@ 个没用过的", p.tool.fullName, p.skillIDs.count)
        case .heavy: return L("插件「%@」（%@ 个 Skill）", p.name, p.skillIDs.count)
        case .duplicate, .long: return p.name
        }
    }
    var why: String {
        switch p.kind {
        case .idle:
            let a = p.tool == .codex ? L("一共占约 %@ token。", p.chars.formatted()) : L("一共占 %@ 字符。", p.chars.formatted())
            return p.stuck > 0 ? a + Loc.sentenceGap + L("另外 %@ 个在用着的插件里，没法单独停。", p.stuck) : a
        case .heavy: return p.tool == .codex ? L("占了约 %@ token，90 天只用过 %@ 次", p.chars.formatted(), p.uses)
            : L("占了 %@ 字符，90 天只用过 %@ 次", p.chars.formatted(), p.uses)
        case .duplicate: return (p.finding?.title ?? "") + Loc.sentenceGap + (p.finding?.reason ?? "")
        case .long: return p.finding?.reason ?? ""
        }
    }
    var result: String { p.result }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Text("\(index)").font(T.mono(11)).foregroundStyle(T.ink3).frame(width: 18, alignment: .leading)
                ToolIcon(tool: p.tool, size: 22)
                Text(title).font(T.ui(13, .semibold)).foregroundStyle(T.ink).truncationMode(.middle).frame(width: narrow ? 200 : 236, alignment: .leading)
                Text(why).font(T.ui(12)).foregroundStyle(T.ink2).frame(maxWidth: .infinity, alignment: .leading)
                Text(result).font(T.ui(13, .semibold)).foregroundStyle(T.ink).fixedSize()
                Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(T.ink3)
            }
            .lineLimit(1)
            .padding(.horizontal, 12).frame(height: 38)
            .background(StripFace(hovering: hover))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(T.org, lineWidth: 2).opacity(hover ? 1 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .help(L("%@：%@", title, why))
        .accessibilityLabel(L("%@：%@", title, why) + " " + result)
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
                Image(systemName: "chevron.forward").font(.system(size: 9, weight: .bold)).foregroundStyle(T.ink3)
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
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var rm
    var body: some View {
        Button(action: action) {
            LCDPanel { content }
                .overlay(RoundedRectangle(cornerRadius: T.rPanel).strokeBorder(T.org, lineWidth: 2).opacity(hover ? 1 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
        .animation(rm ? nil : .easeOut(duration: 0.12), value: hover)
    }
}
