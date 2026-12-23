import XCTest
@testable import SkillMiniCore

/// 体检总览：Antigravity 打分、先处理哪几个、和上次比
final class OverviewTests: XCTestCase {
    func skill(_ name: String, tool: Tool = .claude, desc: String, plugin: String? = nil, source: SkillSource = .personal, dir: String = "a") -> SkillItem {
        let p = "/\(tool.rawValue)/\(dir)/\(name)"
        // 同名的两份放在不同文件夹里（Claude 按文件夹名分开关）
        let folder = dir == "a" ? name : name + "-" + dir
        return SkillItem(tool: tool, source: plugin == nil ? source : .plugin, name: name, dirName: folder, path: p, originalPath: p, realPath: p,
                         isSymlink: false, symlinkBroken: false, state: .enabled, plugin: plugin, project: nil, managedBy: nil,
                         description: desc, descBytes: desc.count, skillMdBytes: desc.count, hash: p)
    }
    /// 每个描述用不同的字，免得被当成相似
    func text(_ i: Int, _ n: Int) -> String { String(repeating: Character(UnicodeScalar(0x4E00 + i)!), count: n) }
    func check(_ s: [SkillItem], usage: [String: SkillUsage] = [:], ignored: Set<String> = []) -> HealthCheck {
        HealthCheck(skills: s, intros: [:], usage: usage, overlaps: [], ignored: ignored)
    }
    func used(_ n: Int) -> SkillUsage { SkillUsage(claude: ToolUsage(total: n, last90: n), codex: ToolUsage(total: n, last90: n)) }

    // MARK: Antigravity

    func testAntigravityCountsSharedOnceAndStaysOutOfTotal() {
        var shared = skill("both", tool: .codex, desc: text(1, 100), source: .agents)
        shared.sharedWith = [.antigravity]
        var only = skill("only", tool: .codex, desc: text(2, 100), source: .agents); only.sharedWith = [.antigravity]
        let hc = check([shared, only, skill("both", tool: .antigravity, desc: text(1, 100))])
        let r = hc.report(for: .antigravity)
        XCTAssertTrue(r.scored)
        XCTAssertEqual(r.report.budgets[0].activeCount, 2)
        XCTAssertTrue(r.report.budgets[0].inTokens)
        XCTAssertEqual(r.report.score.total, 100)
        XCTAssertFalse(hc.run().budgets.contains { $0.tool == .antigravity })
    }

    func testAntigravityOverBudgetEvictsLargestFirst() {
        // 21 个各约 1,000 token，加一个约 5,000 的：先挤掉最大的，再挤一个
        let list = (0..<21).map { skill("s\($0)", tool: .antigravity, desc: text($0, 990)) } + [skill("big", tool: .antigravity, desc: text(99, 5000))]
        let r = check(list).report(for: .antigravity).report
        XCTAssertGreaterThan(r.budgets[0].usedChars, 20_000)
        XCTAssertEqual(r.score.squeezedCount, 2)
        XCTAssertGreaterThan(r.score.quotaDeduction, 0)
        XCTAssertEqual(r.score.longCount, 1)
    }

    func testTokenEstimate() {
        let s = skill("ab", desc: "中文 abcd")     // 名称 2 + 路径 12 + 描述里 5 个非中文 = 19 → 5；中文 2
        XCTAssertEqual(HealthCheck.listingTokens(s), 7)
    }

    // MARK: 先处理哪几个

    func testPrioritiesSortedByGainAndIdleNeedsUsage() {
        var s = (0..<10).map { skill("idle\($0)", desc: text($0, 900)) }
        s += (0..<10).map { skill("busy\($0)", desc: text(50 + $0, 700)) }
        let u = Dictionary(uniqueKeysWithValues: (0..<10).map { ("busy\($0)", used(9)) })
        let plan = check(s, usage: u).priorities()
        XCTAssertEqual(plan.items.first?.kind, .idle)
        XCTAssertEqual(plan.items.first?.skillIDs.count, 10)
        XCTAssertEqual(plan.after, 100)
        XCTAssertEqual(plan.items.first?.gain, 100 - check(s, usage: u).run().score.total)
        // 没统计过调用次数，就不能说谁没用过
        XCTAssertFalse(check(s).priorities().items.contains { $0.kind == .idle || $0.kind == .heavy })
        XCTAssertTrue(check(s).idle(.claude).isEmpty)
    }

    func testHeavyPluginAndStuckIdle() {
        let s = (0..<6).map { skill("p\($0)", desc: text($0, 900), plugin: "fig@x") } + [skill("a", desc: text(20, 2000)), skill("b", desc: text(21, 900))]
            + [skill("z1", desc: text(22, 200)), skill("z2", desc: text(23, 200))]
        let plan = check(s, usage: ["p0": used(4), "a": used(50), "b": used(50)]).priorities()
        let heavy = plan.items.first { $0.kind == .heavy }
        XCTAssertEqual(heavy?.name, "fig"); XCTAssertEqual(heavy?.uses, 4); XCTAssertEqual(heavy?.targets.count, 1)
        let idle = plan.items.first { $0.kind == .idle }
        XCTAssertEqual(idle?.skillIDs.count, 2); XCTAssertEqual(idle?.stuck, 5)
    }

    func testPlanMatchesRealRescan() {
        // 预估「处理完能到几分」要和真停用后重新体检的结果一致
        var s = (0..<14).map { skill("idle\($0)", desc: text($0, 800)) } + [skill("busy", desc: text(60, 1200)), skill("busy", desc: text(61, 300), dir: "b")]
        s += (0..<4).map { skill("c\($0)", tool: .codex, desc: text(70 + $0, 100)) }
        let u = ["busy": used(9), "c0": used(9), "c1": used(9), "c2": used(9), "c3": used(9)]
        let hc = check(s, usage: u), plan = hc.priorities(limit: 9)
        let off = Set(plan.items.filter { $0.kind != .long }.flatMap { $0.kind == .duplicate ? $0.targets : $0.skillIDs })
        let short = Set(plan.items.filter { $0.kind == .long }.flatMap(\.targets))
        var next = hc
        next.skills = s.map { var x = $0; if off.contains(x.id) { x.state = .disabled }; if short.contains(x.id) { x.description = String(x.description.prefix(300)) }; return x }
        XCTAssertEqual(next.run().score.total, plan.after)
        // 每行的涨分加起来，要正好等于标题里写的总变化
        XCTAssertEqual(hc.run().score.total + plan.items.reduce(0) { $0 + $1.gain }, plan.after)
    }

    func testIgnoredFindingIsNotSuggested() {
        let s = [skill("same", desc: text(1, 50)), skill("same", desc: text(2, 50), dir: "b")]
        let plan = check(s).priorities()
        XCTAssertEqual(plan.items.map(\.kind), [.duplicate]); XCTAssertEqual(plan.items[0].gain, 5)
        XCTAssertTrue(check(s, ignored: [plan.items[0].id]).priorities().items.isEmpty)
    }

    func testCleanSetupHasNothingToDo() {
        XCTAssertTrue(check([skill("a", desc: text(1, 80))], usage: ["a": used(3)]).priorities().items.isEmpty)
    }

    // MARK: 和上次比

    func testHistory() throws {
        let home = NSTemporaryDirectory() + UUID().uuidString
        defer { try? FileManager.default.removeItem(atPath: home) }
        let env = Env(home: home)
        let a = HealthSnapshot(score: 21, squeezed: 9, active: ["x", "y", "z"], off: [])
        let b = HealthSnapshot(score: 26, squeezed: 7, active: ["x", "n"], off: ["y"])
        XCTAssertNil(HealthHistory.record(a, env: env))
        XCTAssertNil(HealthHistory.record(a, env: env))                       // 没变化：还是没有可比的
        XCTAssertEqual(HealthHistory.record(b, env: env)?.score, 21)
        XCTAssertEqual(HealthHistory.record(b, env: env)?.score, 21)          // 重扫没变化：仍和上一次不同的比
        XCTAssertEqual(HealthHistory.load(env: env).count, 2)
        XCTAssertEqual(b.added(since: a), 1); XCTAssertEqual(b.stopped(since: a), 2)
        for i in 0..<80 { HealthHistory.record(HealthSnapshot(score: i, squeezed: 0, active: [], off: []), env: env) }
        XCTAssertEqual(HealthHistory.load(env: env).count, 60)
    }
}
