import Foundation

/// 人工整理的「功能重叠」组（data/overlaps.json）
public struct OverlapGroup: Codable, Sendable, Hashable {
    public var title: String
    public var reason: String
    public var members: [String]     // skill name 或目录名
}

public enum FindingKind: String, CaseIterable, Sendable {
    case removable, duplicate, tooLong, keep
    public var label: String {
        switch self {
        case .removable: return L("可以停用")
        case .duplicate: return L("互相重复")
        case .tooLong: return L("描述太长")
        case .keep: return L("建议保留")
        }
    }
}

public enum SuggestedAction: String, Sendable {
    case delete, disable, none
    public var label: String {
        switch self { case .delete: return L("移到回收站"); case .disable: return L("停用"); case .none: return "" }
    }
}

public struct Finding: Identifiable, Sendable, Hashable {
    /// 稳定 key，用于「忽略」
    public var id: String
    public var kind: FindingKind
    public var title: String
    public var reason: String
    /// 这条建议涉及的 skill（重复组里是整组）
    public var skillIDs: [String]
    /// 建议动手的 skill 和动作（重复组里是除保留项以外的那些）
    public var targets: [String]
    public var action: SuggestedAction
    public var warning: String?
}

/// 清单里的一个位置：一个启用中的 skill，以及它的描述放不放得进额度
public struct ListingSlot: Sendable, Hashable, Identifiable {
    public var id: String
    public var name: String
    public var fits: Bool
}

public struct BudgetInfo: Sendable, Hashable {
    public var tool: Tool
    public var usedChars: Int
    public var budgetChars: Int
    public var budgetNote: String
    public var activeCount: Int
    /// true：两个数是 token（Codex、Antigravity），不是字符
    public var inTokens = false
    public var percent: Int { Int((Double(usedChars) / Double(max(budgetChars, 1)) * 100).rounded()) }
}

/// 总分等级：和冷启动「Skill 健康度测试」同一套（docs/冷启动-健康度测试方案.md 第五节）
public enum HealthGrade: String, Sendable, CaseIterable {
    case clean, crowded, overloaded, maxed
    public var label: String {
        switch self {
        case .clean: return L("清爽")
        case .crowded: return L("有点挤")
        case .overloaded: return L("超载")
        case .maxed: return L("爆仓")
        }
    }
    public var range: ClosedRange<Int> {
        switch self {
        case .clean: return 90...100
        case .crowded: return 70...89
        case .overloaded: return 50...69
        case .maxed: return 0...49
        }
    }
    public static func of(_ score: Int) -> HealthGrade {
        score >= 90 ? .clean : score >= 70 ? .crowded : score >= 50 ? .overloaded : .maxed
    }
}

/// 总分：满分 100，只扣分。额度 55、重复 25、描述太长 20。
public struct HealthScore: Sendable, Hashable {
    public static let quotaWeight = 55, duplicateWeight = 25, longWeight = 20

    public var quotaDeduction: Int
    public var duplicateDeduction: Int
    public var longDeduction: Int
    /// 明细里用的原始数
    public var duplicateGroups: Int
    public var longCount: Int          // 超 1,024 但没超 1,536
    public var truncatedCount: Int     // 超 1,536
    /// 估算：按调用次数从多到少往清单里放，放不下的条数（各工具相加）
    public var squeezedCount: Int

    public var total: Int { max(0, 100 - quotaDeduction - duplicateDeduction - longDeduction) }
    public var grade: HealthGrade { .of(total) }

    public init(quotaDeduction: Int = 0, duplicateDeduction: Int = 0, longDeduction: Int = 0,
                duplicateGroups: Int = 0, longCount: Int = 0, truncatedCount: Int = 0, squeezedCount: Int = 0) {
        self.quotaDeduction = quotaDeduction; self.duplicateDeduction = duplicateDeduction
        self.longDeduction = longDeduction; self.duplicateGroups = duplicateGroups
        self.longCount = longCount; self.truncatedCount = truncatedCount; self.squeezedCount = squeezedCount
    }

    /// 纯算法，方便单测和冷启动脚本对照。
    /// - budgets: 只传「装了 skill 的工具」，两个都装了取平均
    public static func compute(budgets: [(used: Int, budget: Int)], duplicateGroups: Int,
                               longCount: Int, truncatedCount: Int, squeezedCount: Int = 0) -> HealthScore {
        // 额度：不超不扣；超出部分按比例扣，超出一倍扣满
        let parts = budgets.map { b -> Double in
            let over = Double(b.used) / Double(max(b.budget, 1)) - 1
            return min(max(over, 0), 1) * Double(quotaWeight)
        }
        let quota = parts.isEmpty ? 0 : Int((parts.reduce(0, +) / Double(parts.count)).rounded())
        return HealthScore(
            quotaDeduction: quota,
            duplicateDeduction: min(duplicateGroups * 5, duplicateWeight),
            longDeduction: min(longCount * 2 + truncatedCount * 4, longWeight),
            duplicateGroups: duplicateGroups, longCount: longCount, truncatedCount: truncatedCount,
            squeezedCount: squeezedCount)
    }
}

public struct HealthReport: Sendable {
    public var findings: [Finding]
    public var budgets: [BudgetInfo]
    public var score: HealthScore
    public init(findings: [Finding], budgets: [BudgetInfo], score: HealthScore = HealthScore()) {
        self.findings = findings; self.budgets = budgets; self.score = score
    }
    public func of(_ k: FindingKind) -> [Finding] { findings.filter { $0.kind == k } }
}

public struct HealthCheck {
    public var skills: [SkillItem]
    public var intros: [String: IntroCard]
    public var usage: [String: SkillUsage]
    public var overlaps: [OverlapGroup]
    public var ignored: Set<String>
    public var claudeBudgetChars: Int
    public var codex: CodexListing

    /// Claude Code 单条描述截断上限（官方文档：description + when_to_use 合计 1,536 字符）
    public static let claudePerEntryCap = 1536
    public static let longThreshold = 1024
    /// Antigravity：所有自定义内容（Skill、子 Agent、工作流、MCP 工具）共用 20,000 token，
    /// Skill 的名称、路径和描述都计入；超出时先挤掉最大的。https://antigravity.google/docs/skills（2026-12-22 核对）
    public static let antigravityBudgetTokens = 20_000

    /// 本机全部 Skill（含其他工具的），用来看哪些原文件被别处的快捷方式用着；不给就只看 skills
    public var everything: [SkillItem]?

    public init(skills: [SkillItem], intros: [String: IntroCard], usage: [String: SkillUsage],
                overlaps: [OverlapGroup], ignored: Set<String>, claudeBudgetChars: Int = 8000, codex: CodexListing = CodexListing()) {
        self.skills = skills; self.intros = intros; self.usage = usage; self.overlaps = overlaps
        self.ignored = ignored; self.claudeBudgetChars = claudeBudgetChars; self.codex = codex
    }

    public func intro(_ s: SkillItem) -> IntroCard? { intros[s.name] ?? intros[s.dirName] }
    public func use(_ s: SkillItem) -> ToolUsage {
        (usage[s.name] ?? usage[s.dirName] ?? usage[s.name.split(separator: ":").last.map(String.init) ?? ""] ?? SkillUsage()).forTool(s.tool)
    }

    public func run() -> HealthReport {
        let active = skills.filter { $0.isActive }
        var findings: [Finding] = []
        var grouped = Set<String>()        // 已进重复组的 skill
        var removableIDs = Set<String>()

        // ---------- 互相重复 ----------
        // a. 同一工具里内容完全相同的多份
        let byToolHash = Dictionary(grouping: active.filter { !$0.hash.isEmpty }) { "\($0.tool.rawValue)|\($0.hash)" }
        for (_, g) in byToolHash where g.count > 1 {
            // 原文件和指向它的快捷方式：Claude（官方文档）和 Codex（0.169.1 实测）都只加载一次，不算重复
            let copies = Set(g.map(\.realPath)).count
            guard copies > 1 else { continue }
            // 别处快捷方式用着的原文件优先留；留不下的只停用，不移走
            let needed = g.filter(usedByLinks)
            var keep = original(pickKeeper(g), in: g)
            if keep.canDelete, !needed.isEmpty { keep = original(pickKeeper(needed), in: g) }
            let others = g.filter { $0.realPath != keep.realPath }
            let movable = others.allSatisfy { $0.canDelete && !usedByLinks($0) }
            findings.append(Finding(
                id: "dup-same|" + g.map(\.id).sorted().joined(separator: ","), kind: .duplicate,
                title: L("「%@」在 %@ 里装了 %@ 份一模一样的", keep.name, keep.tool.label, copies),
                reason: movable
                    ? L("内容完全相同，%@ 会把它们都加载，白占清单额度。建议保留%@，其余的删掉。", keep.tool.label, where_(keep))
                    : L("内容完全相同，%@ 会把它们都加载，白占清单额度。建议保留%@，其余的停用。", keep.tool.label, where_(keep)),
                skillIDs: g.map(\.id), targets: others.map(\.id),
                action: movable ? .delete : .disable, warning: managedWarning(others)))
            g.forEach { grouped.insert($0.id) }
        }
        // b. 同一工具里同名不同内容
        let byToolName = Dictionary(grouping: active) { "\($0.tool.rawValue)|\($0.name.lowercased())" }
        for (_, g) in byToolName where g.count > 1 && Set(g.map(\.hash)).count > 1 {
            if g.allSatisfy({ grouped.contains($0.id) }) { continue }
            // Codex 把插件里的 Skill 显示成「插件:名字」，不同插件之间不算重名
            if g[0].tool == .codex, g.allSatisfy({ $0.plugin != nil }), Set(g.map(\.plugin)).count == g.count { continue }
            let keep = original(pickKeeper(g), in: g)
            let others = g.filter { $0.realPath != keep.realPath }
            findings.append(Finding(
                id: "dup-name|" + g.map(\.id).sorted().joined(separator: ","), kind: .duplicate,
                title: L("「%@」在 %@ 里有 %@ 个不同版本", keep.name, keep.tool.label, Set(g.map(\.realPath)).count),
                reason: L("名字一样但内容不同，AI 可能调到旧版本。建议保留%@（%@），停用其余的。", where_(keep), usageText(keep)),
                skillIDs: g.map(\.id), targets: others.map(\.id), action: .disable, warning: managedWarning(others)))
            g.forEach { grouped.insert($0.id) }
        }
        // c. 人工整理的功能重叠组
        for og in overlaps {
            for tool in Tool.scored {
                let members = active.filter { s in s.tool == tool && (og.members.contains(s.name) || og.members.contains(s.dirName)) }
                let copies = Set(members.map(\.realPath)).count
                guard copies > 1 else { continue }
                let keep = original(pickKeeper(members), in: members)
                let others = members.filter { $0.realPath != keep.realPath }
                findings.append(Finding(
                    id: "dup-overlap|\(tool.rawValue)|" + og.title, kind: .duplicate,
                    title: L("%@（%@，%@ 个）", og.title, tool.label, copies),
                    reason: og.reason + L(" 建议留「%@」（%@），其余停用。", keep.name, usageText(keep)),
                    skillIDs: members.map(\.id), targets: others.map(\.id), action: .disable, warning: managedWarning(others)))
                members.forEach { grouped.insert($0.id) }
            }
        }
        // d. 描述高度相似（自动发现）：只取「互为最像」且相似度 ≥ 60% 的一对，不做传递合并
        for tool in Tool.scored {
            let pool = active.filter { $0.tool == tool && !grouped.contains($0.id) && $0.description.count > 40 }
            let toks = pool.map { Self.tokens($0.description) }
            var best: [Int: (Double, Int)] = [:]
            for i in pool.indices { for j in pool.indices where j != i {
                if pool[i].name == pool[j].name { continue }
                let sim = Self.jaccard(toks[i], toks[j])
                if sim > (best[i]?.0 ?? 0) { best[i] = (sim, j) }
            } }
            var done = Set<Int>()
            for (i, (sim, j)) in best where sim >= 0.6 && best[j]?.1 == i && !done.contains(i) {
                done.insert(i); done.insert(j)
                // 同一个插件里的两个 skill 没法单独处理，不提示
                if let p = pool[i].plugin, p == pool[j].plugin { continue }
                let members = [pool[i], pool[j]]
                let keep = pickKeeper(members)
                let other = members.first { $0.id != keep.id }!
                findings.append(Finding(
                    id: "dup-sim|" + members.map(\.id).sorted().joined(separator: ","), kind: .duplicate,
                    title: members.map(\.name).joined(separator: " / "),
                    reason: L("两个描述的用词重合约 %@%%，可能是同一件事的两个版本。建议留「%@」（%@），停用另一个；如果它们其实各管各的，点忽略。", Int((sim * 100).rounded()), keep.name, usageText(keep)),
                    skillIDs: members.map(\.id), targets: [other.id], action: .disable, warning: managedWarning([other])))
                members.forEach { grouped.insert($0.id) }
            }
        }

        // ---------- 可以删 ----------
        for s in skills {
            if s.symlinkBroken {
                findings.append(Finding(id: "rm-broken|\(s.id)", kind: .removable, title: s.name,
                    reason: L("这是个快捷方式，指向的文件夹已经不存在了，留着没用。"),
                    skillIDs: [s.id], targets: [s.id], action: s.canDelete ? .delete : .none, warning: nil))
                removableIDs.insert(s.id)
                continue
            }
            guard s.isActive, !grouped.contains(s.id), s.source != .plugin else { continue }
            let u = use(s)
            let type = intro(s)?.type ?? ""
            let action: SuggestedAction = .disable
            // 没统计过次数就不知道谁没用过，不拿这个当理由
            if hasUsage && u.last90 == 0 && (type == "通用方法型" || type == "外部工具接入型") {
                let neverText = u.total == 0 ? L("记录里从没调用过。") : L("近 90 天没调用过（历史共 %@ 次）。", u.total)
                let why = type == "通用方法型"
                    ? L("它主要是教 AI「怎么想、按什么流程做」，AI 越强越用不上。")
                    : L("它是某个外部工具的使用说明，你最近没在用这个工具。")
                findings.append(Finding(id: "rm-unused|\(s.id)", kind: .removable, title: s.name,
                    reason: [neverText, why, L("先停用，需要时一键恢复。")].joined(separator: Loc.sentenceGap),
                    skillIDs: [s.id], targets: [s.id], action: action, warning: managedWarning([s])))
                removableIDs.insert(s.id)
            } else if s.description.isEmpty && s.source != .plugin {
                findings.append(Finding(id: "rm-nodesc|\(s.id)", kind: .removable, title: s.name,
                    reason: L("SKILL.md 里没有描述，AI 不知道什么时候该用它，等于装了用不上。要么补描述，要么停用。"),
                    skillIDs: [s.id], targets: [s.id], action: .disable, warning: nil))
                removableIDs.insert(s.id)
            }
        }

        // 插件：只能整个开关，所以按插件判断（同样要先统计过次数）
        let pluginGroups = Dictionary(grouping: active.filter { $0.source == .plugin && $0.plugin != nil }) { "\($0.tool.rawValue)|\($0.plugin!)" }
        for (_, g) in pluginGroups where hasUsage {
            guard g.allSatisfy({ $0.canToggle && use($0).last90 == 0 }), let first = g.first, let key = first.plugin else { continue }
            let total = g.reduce(0) { $0 + use($1).total }
            findings.append(Finding(id: "rm-plugin|\(first.tool.rawValue)|\(key)", kind: .removable,
                title: L("插件「%@」（%@，%@ 个 Skill）", String(key.split(separator: "@").first ?? ""), first.tool.label, g.count),
                reason: total > 0
                    ? L("插件里的 %@ 个 Skill 近 90 天都没调用过（历史共 %@ 次）。插件只能整个开关，停用后它们一起停用，随时可以再启用。", g.count, total)
                    : L("插件里的 %@ 个 Skill 近 90 天都没调用过。插件只能整个开关，停用后它们一起停用，随时可以再启用。", g.count),
                skillIDs: g.map(\.id), targets: [first.id], action: .disable, warning: nil))
            g.forEach { removableIDs.insert($0.id) }
        }

        // ---------- 描述太长 ----------
        for s in active where readsDescription(s) {
            let n = s.description.count
            guard n > Self.longThreshold else { continue }
            let cut = n > Self.claudePerEntryCap && s.tool == .claude
            findings.append(Finding(id: "long|\(s.id)", kind: .tooLong, title: s.name,
                reason: cut
                    ? L("描述有 %@ 字符，超过 Claude Code 单条 1,536 字符的上限，后半段会被截掉。每次开对话都要先读一遍，建议压到 300 字以内，细节挪进正文。", n)
                    : L("描述有 %@ 字符，偏长。每次开对话都要先读一遍，建议压到 300 字以内，细节挪进正文。", n),
                skillIDs: [s.id], targets: [s.id], action: .none, warning: nil))
        }

        // ---------- 建议保留 ----------
        for s in active where !removableIDs.contains(s.id) && !grouped.contains(s.id) {
            let u = use(s)
            let card = intro(s)
            var why: [String] = []
            if card?.type == "私有资产型" { why.append(L("提供只有你才有的东西（你的数据、流程或品牌规范）")) }
            if u.last90 >= 3 { why.append(L("近 90 天调用 %@ 次", u.last90)) }
            if card?.origin == "自己写的" && card?.type != "私有资产型" { why.append(L("是你自己写的")) }
            guard !why.isEmpty else { continue }
            let caveat = (hasUsage && u.total == 0 && card?.type == "私有资产型") ? L("（不过记录里从没调用过，确认一下还需不需要）") : ""
            findings.append(Finding(id: "keep|\(s.id)", kind: .keep, title: s.name,
                reason: L("%@。", why.joined(separator: L("、"))) + caveat,
                skillIDs: [s.id], targets: [], action: .none, warning: nil))
        }

        findings = findings.compactMap { withoutSharedSwitches($0, active: active) }
        let visible = findings.filter { !ignored.contains($0.id) }
        let bs = budgets(active)
        return HealthReport(findings: visible.sorted { $0.title.lowercased() < $1.title.lowercased() }, budgets: bs,
                            score: score(active: active, findings: findings, budgets: bs))
    }

    // MARK: - 按工具

    /// 单个工具的体检。Claude Code、Codex 打分；Antigravity 公开了额度，也打分，但没有调用记录；
    /// 其他工具不知道额度规则、也数不到调用次数，
    /// 只列重复和过长，不打分，也不说「没用过」。
    public func report(for tool: Tool) -> (report: HealthReport, scored: Bool) {
        var one = self
        one.skills = skills.filter { $0.tool == tool }
        if tool.isScored {
            var r = one.run()
            r.budgets = r.budgets.filter { $0.tool == tool }
            return (r, true)
        }
        // 别的工具也在用的那份不能当「多余的」移走
        let all = skills
        let inUse = { (s: SkillItem) in !s.sharedWith.isEmpty || !ToolDiscovery.dependents(of: s, in: all).isEmpty }
        var r = HealthReport(findings: one.basics(inUse: inUse), budgets: [])
        guard tool == .antigravity else { return (r, false) }
        one.ignored = []
        let list = antigravityList()
        let costs = list.map(Self.listingTokens).sorted(by: >)
        var used = costs.reduce(0, +), squeezed = 0
        r.budgets = [BudgetInfo(tool: tool, usedChars: used, budgetChars: Self.antigravityBudgetTokens, budgetNote: "", activeCount: list.count, inTokens: true)]
        for c in costs where used > Self.antigravityBudgetTokens { used -= c; squeezed += 1 }
        r.score = HealthScore.compute(
            budgets: list.isEmpty ? [] : [(r.budgets[0].usedChars, Self.antigravityBudgetTokens)],
            duplicateGroups: one.basics(inUse: inUse).filter { $0.kind == .duplicate }.count,
            longCount: list.filter { $0.description.count > Self.longThreshold }.count, truncatedCount: 0, squeezedCount: squeezed)
        return (r, true)
    }

    /// Antigravity 读得到的：它自己目录里的，加上共享目录里的；重名的只算一份
    func antigravityList() -> [SkillItem] {
        var seen = Set<String>()
        return (skills.filter { $0.tool == .antigravity && $0.isActive } + skills.filter { $0.sharedWith.contains(.antigravity) })
            .filter { !$0.symlinkBroken && seen.insert($0.name.lowercased()).inserted }
    }

    /// 估算 token：中日韩文字一字一个，其余 4 个字符一个
    static func listingTokens(_ s: SkillItem) -> Int {
        let t = s.name + s.path + s.description
        let wide = t.unicodeScalars.filter { $0.value >= 0x2E80 }.count
        return wide + (t.unicodeScalars.count - wide + 3) / 4
    }

    func basics(inUse: (SkillItem) -> Bool) -> [Finding] {
        // 工具自带的用户动不了，不拿来提示
        let active = skills.filter { $0.isActive && !$0.symlinkBroken }
        var out: [Finding] = []
        for (_, g) in Dictionary(grouping: active, by: { $0.name.lowercased() }) where Set(g.map(\.realPath)).count > 1 && g.contains(where: \.canDelete) {
            let same = Set(g.map(\.hash)).count == 1
            let keep = g.first { !$0.canDelete } ?? g.min { $0.path < $1.path }!
            // 内容不同时说不准哪份是新的，只提醒，不替用户挑
            let others = same ? g.filter { $0.id != keep.id && $0.canDelete && !inUse($0) } : []
            out.append(Finding(
                id: (same ? "dup-same|" : "dup-name|") + g.map(\.id).sorted().joined(separator: ","), kind: .duplicate,
                title: keep.name,
                reason: (same ? L("有 %@ 份一模一样的。", g.count) : L("有 %@ 个不同版本。", g.count)) + Loc.sentenceGap
                    + (same ? L("说明文件完全相同，留一份就够。") : L("名字一样但内容不同，AI 可能调到旧版本。打开看看留哪一份。")),
                skillIDs: g.map(\.id), targets: others.map(\.id), action: others.isEmpty ? .none : .delete, warning: nil))
        }
        for s in active where s.canDelete && s.description.count > Self.longThreshold {
            out.append(Finding(id: "long|\(s.id)", kind: .tooLong, title: s.name,
                reason: L("描述有 %@ 字符，偏长。每次开对话都要先读一遍，建议压到 300 字以内，细节挪进正文。", s.description.count),
                skillIDs: [s.id], targets: [s.id], action: .none, warning: nil))
        }
        return out.filter { !ignored.contains($0.id) }.sorted { $0.title.lowercased() < $1.title.lowercased() }
    }

    // MARK: - 总分

    /// 总分按「全部发现」算，不受「忽略」影响：忽略只是不再提示，问题本身还在。
    func score(active: [SkillItem], findings: [Finding], budgets: [BudgetInfo]) -> HealthScore {
        let installed = budgets.filter { b in skills.contains { $0.tool == b.tool } }
        let lens = active.filter(readsDescription).map { $0.description.count }
        var squeezed = 0
        for b in installed where b.usedChars > b.budgetChars {
            squeezed += listing(active: active, budget: b).filter { !$0.fits }.count
        }
        return HealthScore.compute(
            budgets: installed.map { ($0.usedChars, $0.budgetChars) },
            duplicateGroups: findings.filter { $0.kind == .duplicate }.count,
            longCount: lens.filter { $0 > Self.longThreshold && $0 <= Self.claudePerEntryCap }.count,
            truncatedCount: lens.filter { $0 > Self.claudePerEntryCap }.count,
            squeezedCount: squeezed)
    }

    /// AI 读清单的顺序：调用多的先进清单，放得下的排前面，放不下（被挤掉）的排后面。
    /// 界面上的「全景屏」和总分里的「被挤掉」用的是同一份结果。
    public func listing(tool: Tool) -> [ListingSlot] {
        let active = skills.filter { $0.isActive }
        guard let b = budgets(active).first(where: { $0.tool == tool }) else { return [] }
        return listing(active: active, budget: b)
    }

    func listing(active: [SkillItem], budget b: BudgetInfo) -> [ListingSlot] {
        var list = active.filter { $0.tool == b.tool && $0.source != .project && $0.listed }
        list = loadedOnce(b.tool, list)
        // Codex 不看调用次数：自带的在前，其余按名字
        if b.tool == .codex { list.sort { ($0.source == .system ? 0 : 1, $0.name) < ($1.source == .system ? 0 : 1, $1.name) } }
        else { list.sort { (use($0).last90, use($0).total, $1.name) > (use($1).last90, use($1).total, $0.name) } }
        var room = b.budgetChars - listingOverhead(b.tool, list)
        var inside: [ListingSlot] = [], outside: [ListingSlot] = []
        for s in list {
            // Codex 放不下时先缩短描述，连名字和位置都放不下才整条挤掉
            let cost = listingCost(s, descriptionLimit: b.tool == .codex ? 0 : nil)
            if cost <= room { room -= cost; inside.append(ListingSlot(id: s.id, name: s.name, fits: true)) }
            else { outside.append(ListingSlot(id: s.id, name: s.name, fits: false)) }
        }
        return inside + outside
    }

    /// 一条 skill 在清单里占多少字符
    /// Claude 按字符，Codex 按 token。descriptionLimit：假设描述改短到这么多字符
    func listingCost(_ s: SkillItem, descriptionLimit: Int? = nil) -> Int {
        let limit = descriptionLimit ?? .max
        guard s.tool == .codex else { return s.name.count + min(s.description.count, limit, Self.claudePerEntryCap) + 4 }
        guard s.listed else { return 0 }
        // 真实的一行：「- 插件:名字: 描述 (file: r1/文件夹/SKILL.md)」
        let plugin = s.plugin.map { String($0.prefix { $0 != "@" }) + ":" } ?? ""
        let name = s.name.hasPrefix(plugin) ? s.name : plugin + s.name
        var bytes = name.utf8.count + s.dirName.utf8.count + 25
        let shown = codex.describes ? min(limit, CodexListing.descriptionCap) : 0
        if shown > 0, !s.description.isEmpty { bytes += s.description.prefix(shown).utf8.count + 1 }
        return (bytes + 3) / 4
    }

    /// 除了每条 Skill，清单里还要占的：Codex 的开头说明，和每个所在文件夹的完整路径
    func listingOverhead(_ tool: Tool, _ list: [SkillItem]) -> Int {
        let shown = list.filter(\.listed)
        guard tool == .codex, !shown.isEmpty else { return 0 }
        let roots = Set(shown.map { ($0.path as NSString).deletingLastPathComponent })
        return (CodexListing.headerBytes + roots.reduce(0) { $0 + $1.utf8.count + 13 } + 3) / 4
    }

    /// 一批 Skill 在清单里一共占多少；short 里的按描述改短到 300 字符算
    func listingUsed(_ tool: Tool, _ list: [SkillItem], short: Set<String> = []) -> Int {
        let once = loadedOnce(tool, list)
        return once.reduce(listingOverhead(tool, once)) { $0 + listingCost($1, descriptionLimit: short.contains($1.id) ? 300 : nil) }
    }

    /// Codex 里原文件和指向它的快捷方式只加载一次，占用只算一份（留原文件）
    func loadedOnce(_ tool: Tool, _ list: [SkillItem]) -> [SkillItem] {
        guard tool == .codex else { return list }
        var seen = Set(list.filter { !$0.isSymlink }.map(\.realPath))
        return list.filter { !$0.isSymlink || seen.insert($0.realPath).inserted }
    }

    /// AI 开对话时会不会读到它的描述；读不到就不谈描述长短
    func readsDescription(_ s: SkillItem) -> Bool { s.tool != .codex || (codex.describes && s.listed) }

    /// 把「可以删」一栏的建议全部照做之后，大概能到多少分
    public func scoreAfterAdoptingRemovable() -> HealthScore {
        let report = run()
        let gone = Set(report.of(.removable).flatMap { $0.skillIDs })
        guard !gone.isEmpty else { return report.score }
        var next = self
        next.skills = skills.filter { !gone.contains($0.id) }
        return next.run().score
    }

    // MARK: - 额度

    func budgets(_ active: [SkillItem]) -> [BudgetInfo] {
        Tool.scored.map { t in
            let list = active.filter { $0.tool == t && $0.source != .project }
            let used = listingUsed(t, list)
            let note = t == .claude
                ? L("Claude Code 每次对话只留一小块地方放 Skill 清单；放不下时，调用最少的先被挤掉")
                : codex.describes
                    ? L("Codex 会给 AI 看每个 Skill 的名字、位置和描述；放不下时先缩短描述，再整条挤掉")
                    : L("Codex 只给 AI 看 Skill 的名字和位置，不带描述；放不下的，AI 看不到")
            return BudgetInfo(tool: t, usedChars: used, budgetChars: budget(t),
                              budgetNote: note, activeCount: list.count, inTokens: t == .codex)
        }
    }
    func budget(_ t: Tool) -> Int { t == .claude ? claudeBudgetChars : codex.budgetTokens }

    // MARK: - 工具函数

    /// Claude 的开关按文件夹名认：个人和项目（或两个项目）里文件夹同名时，一个开关管好几份。
    /// 停用建议里去掉会连累别人的；一个都不剩时，重复组只提醒，「可以停用」不再列出。
    func withoutSharedSwitches(_ f: Finding, active: [SkillItem]) -> Finding? {
        guard f.action == .disable, !f.targets.isEmpty else { return f }
        // 云端装的插件本机关不掉，不能建议停用
        let fixed = Set(active.filter { !$0.canToggle }.map(\.id))
        if f.targets.contains(where: fixed.contains) {
            var out = f
            out.targets = f.targets.filter { !fixed.contains($0) }
            guard out.targets.isEmpty else { return withoutSharedSwitches(out, active: active) }
            guard f.kind == .duplicate else { return nil }
            out.action = .none; out.warning = nil
            return out
        }
        let targets = Set(f.targets)
        let claude = active.filter { $0.tool == .claude && $0.source != .plugin }
        let othersFolders = Set(claude.filter { !targets.contains($0.id) }.map(\.dirName))
        let shared = Set(claude.filter { targets.contains($0.id) && othersFolders.contains($0.dirName) }.map(\.id))
        guard !shared.isEmpty else { return f }
        var out = f
        out.targets = f.targets.filter { !shared.contains($0) }
        guard out.targets.isEmpty else { return out }
        guard f.kind == .duplicate else { return nil }
        out.action = .none
        out.warning = nil
        out.reason = L("文件夹同名，Claude Code 的开关分不开，停一个就全停，所以这里不给「停用其余」。打开看看留哪一份。")
        return out
    }

    /// 指向这份原文件的快捷方式（含整个目录是快捷方式的）
    func links(to s: SkillItem) -> [SkillItem] { ToolDiscovery.dependents(of: s, in: everything ?? skills) }
    func usedByLinks(_ s: SkillItem) -> Bool { !links(to: s).isEmpty }
    /// 选中的是快捷方式、原文件也在组里时，换成原文件
    func original(_ s: SkillItem, in g: [SkillItem]) -> SkillItem {
        g.first { $0.realPath == s.realPath && !$0.isSymlink && !$0.rootLinked } ?? s
    }

    /// 一组里留哪个：用得多 > 外部托管/插件（删了会回来）> 私有资产 > 个人目录
    func pickKeeper(_ g: [SkillItem]) -> SkillItem {
        g.max { a, b in score(a) < score(b) } ?? g[0]
    }
    func score(_ s: SkillItem) -> Double {
        var x = Double(use(s).last90) * 100 + Double(use(s).total)
        if s.managedBy != nil { x += 50 }
        if s.source == .plugin || s.source == .system { x += 1000 }   // 插件/内置的不能单独删，优先留它
        if intro(s)?.type == "私有资产型" { x += 20 }
        switch s.source { case .personal: x += 3; case .plugin: x += 2; case .agents: x += 1; default: break }
        return x
    }

    func where_(_ s: SkillItem) -> String {
        switch s.source {
        case .personal: return L("%@ 里的那份", (s.path as NSString).deletingLastPathComponent.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
        case .agents: return L("%@ 里的那份", "~/.agents/skills")
        case .plugin: return L("插件「%@」里的那份", s.plugin ?? "")
        case .system: return L("内置的那份")
        case .project: return L("项目里的那份")
        case .bundled, .synced, .folder: return L("%@ 自带的那份", s.tool.label)
        }
    }

    func usageText(_ s: SkillItem) -> String {
        guard hasUsage else { return L("还没统计调用次数") }
        let u = use(s)
        return u.last90 > 0 ? L("近 90 天调用 %@ 次", u.last90) : (u.total > 0 ? L("历史共调用 %@ 次", u.total) : L("没有调用记录"))
    }

    func managedWarning(_ list: [SkillItem]) -> String? {
        if let p = list.first(where: { $0.source == .plugin })?.plugin {
            return L("「%@」在插件 %@ 里，停用它会把整个插件一起停用。", list.first { $0.source == .plugin }!.name, p)
        }
        let m = list.compactMap(\.managedBy)
        guard let owner = m.first else { return nil }
        return L("其中有 %@ 装进来的 Skill：移到回收站后，%@ 下次升级可能又装回来，停用更稳。", owner, owner)
    }

    static let stop: Set<String> = Set("the and for with use this that when from into your you are skill skills user users using used any not only also can will then its their what which".split(separator: " ").map(String.init))

    /// 英文按单词（≥3 字母），中文按相邻两字
    static func tokens(_ s: String) -> Set<String> {
        let lower = s.lowercased()
        var out = Set<String>()
        var word = ""
        var cjk: [Character] = []
        func flushWord() { if word.count >= 3, !stop.contains(word) { out.insert(word) }; word = "" }
        func flushCJK() { if cjk.count > 1 { for i in 0..<(cjk.count - 1) { out.insert(String(cjk[i...i+1])) } }; cjk = [] }
        for ch in lower {
            if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "-") {
                flushCJK()
                if word.isEmpty && !ch.isLetter { continue }
                word.append(ch)
            } else if let u = ch.unicodeScalars.first, (0x4E00...0x9FFF).contains(u.value) {
                flushWord(); cjk.append(ch)
            } else { flushWord(); flushCJK() }
        }
        flushWord(); flushCJK()
        return out
    }

    static func bigrams(_ s: String) -> Set<String> {
        let chars = Array(s.lowercased().filter { !$0.isWhitespace && !$0.isPunctuation })
        guard chars.count > 1 else { return [] }
        return Set((0..<(chars.count - 1)).map { String(chars[$0...($0 + 1)]) })
    }
    static func jaccard(_ a: Set<String>, _ b: Set<String>) -> Double {
        guard !a.isEmpty, !b.isEmpty else { return 0 }
        return Double(a.intersection(b).count) / Double(a.union(b).count)
    }
}
