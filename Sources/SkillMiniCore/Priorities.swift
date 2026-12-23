import Foundation

/// 体检总览里「先处理这几个」的一条
public struct Priority: Identifiable, Sendable, Hashable {
    public enum Kind: String, Sendable { case idle, heavy, duplicate, long }
    public var id: String
    public var kind: Kind
    public var tool: Tool
    /// 涉及的 Skill
    public var skillIDs: [String]
    /// 动手时要操作的（插件只能整个开关，留一个代表）
    public var targets: [String]
    /// 插件名、Skill 名
    public var name: String
    /// 处理后清单里能腾出多少：Codex 是 token，其他是字符
    public var chars: Int
    public var uses: Int
    /// 没用过、但在用着的插件里，没法单独停的个数
    public var stuck = 0
    /// 重复、太长：对应体检里的哪一条
    public var finding: Finding?
    /// 按列出的顺序处理到这一条，总分再涨几分
    public var gain: Int
}

public struct PriorityPlan: Sendable, Hashable {
    public var items: [Priority] = []
    /// 列出来的全部处理完，总分大概多少
    public var after = 0
    public init(items: [Priority] = [], after: Int = 0) { self.items = items; self.after = after }
}

extension HealthCheck {
    /// 有没有统计过调用次数；没统计过就不能说谁「没用过」
    public var hasUsage: Bool { !usage.isEmpty }

    /// 清单里近 90 天一次都没调用的（项目里的不算，它不占全局清单）
    public func idle(_ tool: Tool) -> [SkillItem] {
        guard hasUsage, tool.isScored else { return [] }
        return skills.filter { $0.tool == tool && $0.isActive && $0.source != .project && use($0).last90 == 0 }
    }

    /// 每次挑接着处理涨分最多的一条；前面几条已经顺带解决的不再列
    public func priorities(limit: Int = 4) -> PriorityPlan {
        var raw = self
        raw.ignored = []
        let findings = raw.run().findings
        let active = skills.filter(\.isActive)
        let dups = findings.filter { $0.kind == .duplicate }

        // 原文件和它的快捷方式算一份
        let realOf = Dictionary(skills.map { ($0.id, $0.realPath) }, uniquingKeysWith: { a, _ in a })
        // 停用一批、改短一批之后的总分。不重跑整套体检，只重算三项扣分
        func total(_ off: Set<String>, _ short: Set<String>) -> Int {
            let left = active.filter { !off.contains($0.id) }
            func len(_ s: SkillItem) -> Int { short.contains(s.id) ? min(300, s.description.count) : s.description.count }
            let budgets: [(used: Int, budget: Int)] = Tool.scored.filter { t in skills.contains { $0.tool == t } }.map { t in
                (listingUsed(t, left.filter { $0.tool == t && $0.source != .project }, short: short), budget(t))
            }
            let lens = left.filter(readsDescription).map(len)
            return HealthScore.compute(
                budgets: budgets,
                duplicateGroups: dups.filter { Set($0.skillIDs.filter { !off.contains($0) }.map { realOf[$0] ?? $0 }).count > 1 }.count,
                longCount: lens.filter { $0 > Self.longThreshold && $0 <= Self.claudePerEntryCap }.count,
                truncatedCount: lens.filter { $0 > Self.claudePerEntryCap }.count).total
        }
        let now = total([], [])
        func cost(_ list: [SkillItem]) -> Int { list.reduce(0) { $0 + listingCost($1) } }

        var out: [Priority] = []
        var over = Set<Tool>()
        for t in Tool.scored {
            let mine = active.filter { $0.tool == t && $0.source != .project }
            if listingUsed(t, mine) > budget(t) { over.insert(t) }
            guard hasUsage else { continue }
            // 能单独开关的最小单位：一个插件，或一个 Skill
            let units = Dictionary(grouping: mine.filter(\.canToggle)) { $0.plugin.map { "plugin|" + $0 } ?? $0.id }.values
            let unused = units.filter { $0.allSatisfy { use($0).last90 == 0 } }.sorted { $0[0].name < $1[0].name }
            let all = unused.flatMap { $0 }
            if all.count > 1 {
                out.append(Priority(id: "idle|\(t.rawValue)", kind: .idle, tool: t, skillIDs: all.map(\.id), targets: unused.map { $0[0].id },
                                    name: "", chars: cost(all), uses: 0, stuck: idle(t).filter(\.canToggle).count - all.count, gain: 0))
            }
            // 占得多、用得少的插件
            for g in units where g[0].plugin != nil && cost(g) * 4 >= budget(t) {
                let n = g.reduce(0) { $0 + use($1).last90 }
                guard n > 0, n <= 5, let key = g[0].plugin else { continue }
                out.append(Priority(id: "heavy|\(t.rawValue)|\(key)", kind: .heavy, tool: t, skillIDs: g.map(\.id), targets: [g[0].id],
                                    name: String(key.split(separator: "@").first ?? ""), chars: cost(g), uses: n, gain: 0))
            }
        }
        let byID = Dictionary(skills.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for f in findings where !ignored.contains(f.id) && (f.kind == .duplicate || f.kind == .tooLong) {
            let hit = f.targets.compactMap { byID[$0] }
            guard let first = hit.first else { continue }
            let long = f.kind == .tooLong
            out.append(Priority(id: f.id, kind: long ? .long : .duplicate, tool: first.tool, skillIDs: f.skillIDs, targets: f.targets, name: first.name,
                                chars: long ? cost(hit) - hit.reduce(0) { $0 + listingCost($1, descriptionLimit: 300) } : cost(hit), uses: 0, finding: f, gain: 0))
        }
        func effect(_ p: Priority) -> (Set<String>, Set<String>) {
            p.kind == .long ? ([], Set(p.targets)) : (Set(p.kind == .duplicate ? p.targets : p.skillIDs), [])
        }
        // 每次挑「接着处理它涨得最多」的一条，涨分按这个顺序累计，几行加起来正好等于总数
        var picked: [Priority] = [], off = Set<String>(), short = Set<String>(), reached = now
        while picked.count < limit {
            var best: (index: Int, next: Int)?
            for (i, p) in out.enumerated() {
                let e = effect(p), next = total(off.union(e.0), short.union(e.1))
                // 不涨分但能给超额的工具腾地方的，也值得列
                let frees = (p.kind == .idle || p.kind == .heavy) && over.contains(p.tool) && !e.0.isSubset(of: off)
                guard next > reached || frees else { continue }
                if let b = best {
                    let o = out[b.index]
                    guard (next, p.chars, o.id) > (b.next, o.chars, p.id) else { continue }
                }
                best = (i, next)
            }
            guard let b = best else { break }
            var p = out.remove(at: b.index)
            p.gain = b.next - reached
            let e = effect(p)
            picked.append(p); off.formUnion(e.0); short.formUnion(e.1); reached = b.next
        }
        return PriorityPlan(items: picked, after: reached)
    }
}
