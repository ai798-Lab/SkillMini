import XCTest
@testable import SkillMiniCore

/// 总分算法：和 docs/冷启动-健康度测试方案.md 第五节逐条对照
final class ScoreTests: XCTestCase {

    func skill(_ name: String, tool: Tool = .claude, desc: Int = 100, source: SkillSource = .personal, salt: String = "") -> SkillItem {
        let d = String(repeating: "x", count: desc)
        return SkillItem(tool: tool, source: source, name: name, dirName: name, path: "/\(tool.rawValue)/\(source.rawValue)/\(name)\(salt)",
                         originalPath: "/\(tool.rawValue)/\(name)", realPath: "/\(tool.rawValue)/\(name)\(salt)", isSymlink: false,
                         symlinkBroken: false, state: .enabled, plugin: nil, project: nil, managedBy: nil,
                         description: d, descBytes: desc, skillMdBytes: desc + 50, hash: name + salt + "\(desc)")
    }

    func testGrades() {
        XCTAssertEqual(HealthGrade.of(100), .clean)
        XCTAssertEqual(HealthGrade.of(90), .clean)
        XCTAssertEqual(HealthGrade.of(89), .crowded)
        XCTAssertEqual(HealthGrade.of(70), .crowded)
        XCTAssertEqual(HealthGrade.of(69), .overloaded)
        XCTAssertEqual(HealthGrade.of(50), .overloaded)
        XCTAssertEqual(HealthGrade.of(49), .maxed)
        XCTAssertEqual(HealthGrade.of(0), .maxed)
        XCTAssertEqual(HealthGrade.maxed.label, "爆仓")
    }

    func testQuotaNotOverNoDeduction() {
        let s = HealthScore.compute(budgets: [(8000, 8000), (100, 8000)], duplicateGroups: 0, longCount: 0, truncatedCount: 0)
        XCTAssertEqual(s.quotaDeduction, 0)
        XCTAssertEqual(s.total, 100)
        XCTAssertEqual(s.grade, .clean)
    }

    func testQuotaProportionalAndCapped() {
        // 超出 50% → 扣一半
        XCTAssertEqual(HealthScore.compute(budgets: [(12000, 8000)], duplicateGroups: 0, longCount: 0, truncatedCount: 0).quotaDeduction, 28)
        // 超出一倍 → 扣满
        XCTAssertEqual(HealthScore.compute(budgets: [(16000, 8000)], duplicateGroups: 0, longCount: 0, truncatedCount: 0).quotaDeduction, 55)
        // 超出三倍 → 还是扣满
        XCTAssertEqual(HealthScore.compute(budgets: [(40000, 8000)], duplicateGroups: 0, longCount: 0, truncatedCount: 0).quotaDeduction, 55)
    }

    func testQuotaAveragesTwoTools() {
        // 一个没超、一个超一倍 → 平均扣 27.5，四舍五入 28
        XCTAssertEqual(HealthScore.compute(budgets: [(4000, 8000), (16000, 8000)], duplicateGroups: 0, longCount: 0, truncatedCount: 0).quotaDeduction, 28)
        // 没装任何工具 → 不扣
        XCTAssertEqual(HealthScore.compute(budgets: [], duplicateGroups: 0, longCount: 0, truncatedCount: 0).quotaDeduction, 0)
    }

    /// 设计稿里的示例：Claude 190%、Codex 284%，6 组重复，2 条偏长 → 额度 −52、重复 −25、描述 −4 = 19 分「爆仓」
    func testMockupExample() {
        let s = HealthScore.compute(budgets: [(15200, 8000), (22720, 8000)], duplicateGroups: 6, longCount: 2, truncatedCount: 0)
        XCTAssertEqual(s.quotaDeduction, 52)
        XCTAssertEqual(s.duplicateDeduction, 25)
        XCTAssertEqual(s.longDeduction, 4)
        XCTAssertEqual(s.total, 19)
        XCTAssertEqual(s.grade, .maxed)
    }

    func testDuplicateFivePerGroupCapped() {
        func d(_ n: Int) -> Int { HealthScore.compute(budgets: [], duplicateGroups: n, longCount: 0, truncatedCount: 0).duplicateDeduction }
        XCTAssertEqual(d(0), 0); XCTAssertEqual(d(1), 5); XCTAssertEqual(d(4), 20); XCTAssertEqual(d(5), 25); XCTAssertEqual(d(9), 25)
    }

    func testLongTwoOrFourCapped() {
        func l(_ a: Int, _ b: Int) -> Int { HealthScore.compute(budgets: [], duplicateGroups: 0, longCount: a, truncatedCount: b).longDeduction }
        XCTAssertEqual(l(1, 0), 2); XCTAssertEqual(l(0, 1), 4); XCTAssertEqual(l(3, 2), 14); XCTAssertEqual(l(10, 10), 20)
    }

    func testTotalNeverNegative() {
        let s = HealthScore.compute(budgets: [(99999, 100)], duplicateGroups: 99, longCount: 99, truncatedCount: 99)
        XCTAssertEqual(s.total, 0)
    }

    // ---------- 接到体检里 ----------

    func testReportScoreFromSkills() {
        // Claude：用量 = 2 × (1+1100+4) + 2 × (1+1536+4) = 5292 字符；额度设 4000 → 超 32.3% → 55×0.323 = 17.8
        // Codex 没装 → 不参与平均
        let skills = [skill("a", desc: 1100), skill("b", desc: 1100), skill("c", desc: 1600), skill("d", desc: 1700)]
        let r = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: [], claudeBudgetChars: 4000).run()
        XCTAssertEqual(r.score.quotaDeduction, 18)
        XCTAssertEqual(r.score.longCount, 2)
        XCTAssertEqual(r.score.truncatedCount, 2)
        XCTAssertEqual(r.score.longDeduction, 12)
        XCTAssertEqual(r.score.duplicateDeduction, 5)   // a/b 描述一样 → 一组重复
        XCTAssertEqual(r.score.total, 100 - 18 - 12 - 5)
        XCTAssertGreaterThan(r.score.squeezedCount, 0)
    }

    func testSecondToolAveragesIn() {
        let skills = [skill("a", desc: 1100), skill("b", desc: 1100), skill("c", desc: 1600), skill("d", desc: 1700),
                      skill("z", tool: .codex, desc: 50)]
        let r = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: [], claudeBudgetChars: 4000).run()
        XCTAssertEqual(r.score.quotaDeduction, 9)       // (17.8 + 0) / 2
    }

    func testIgnoreDoesNotRaiseScore() {
        let skills = [skill("same", salt: "1"), skill("same", salt: "2")]
        let a = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: []).run()
        XCTAssertEqual(a.of(.duplicate).count, 1)
        XCTAssertEqual(a.score.duplicateDeduction, 5)
        let b = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: Set(a.findings.map(\.id))).run()
        XCTAssertEqual(b.of(.duplicate).count, 0)
        XCTAssertEqual(b.score.duplicateDeduction, 5)
    }

    func testCleanSetupIsClean() {
        let r = HealthCheck(skills: [skill("one", desc: 120), skill("two", tool: .codex, desc: 80)],
                            intros: [:], usage: [:], overlaps: [], ignored: []).run()
        XCTAssertEqual(r.score.total, 100)
        XCTAssertEqual(r.score.grade, .clean)
        XCTAssertEqual(r.score.squeezedCount, 0)
    }

    func testAdoptingRemovableImprovesScore() {
        // 20 个没描述以外的通用方法型 skill 把额度撑爆；它们都没被用过 → 进「可以删」
        var skills: [SkillItem] = []
        var intros: [String: IntroCard] = [:]
        for i in 0..<20 {
            let n = "idle\(i)"
            skills.append(skill(n, desc: 600 + i))      // 长度各不相同，避免被判成重复
            intros[n] = IntroCard(name: n, sourceHash: "", type: "通用方法型", origin: "第三方", oneLiner: "",
                                  problems: [], output: "", triggers: [], dependencies: "", note: "")
        }
        // 描述互不相同，避免相似度合并
        skills = skills.enumerated().map { i, s in
            var s = s; s.description = String(repeating: Character(UnicodeScalar(UInt8(97 + i))), count: 600 + i); return s
        }
        let hc = HealthCheck(skills: skills, intros: intros, usage: ["busy": SkillUsage(claude: ToolUsage(total: 9, last90: 9), codex: ToolUsage())], overlaps: [], ignored: [])
        let before = hc.run()
        XCTAssertEqual(before.of(.removable).count, 20)
        XCTAssertGreaterThan(before.score.quotaDeduction, 0)
        let after = hc.scoreAfterAdoptingRemovable()
        XCTAssertEqual(after.total, 100)
    }

    /// 全景屏：放得下的排前面，被挤掉的排后面；个数和总分里的「被挤掉」一致
    func testListingOrderMatchesSqueezed() {
        let skills = (0..<10).map { skill("s\($0)", desc: 500) }           // 每条占 2 + 500 + 4 = 506
        let hc = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: [], claudeBudgetChars: 2000)
        let l = hc.listing(tool: .claude)
        XCTAssertEqual(l.count, 10)
        XCTAssertEqual(l.filter(\.fits).count, 3)
        XCTAssertEqual(l.prefix(3).map(\.fits), [true, true, true])
        XCTAssertFalse(l.dropFirst(3).contains { $0.fits })
        XCTAssertEqual(hc.run().score.squeezedCount, 7)
        XCTAssertTrue(hc.listing(tool: .codex).isEmpty)
    }

    func testListingAllFitWhenUnderBudget() {
        let skills = (0..<3).map { skill("s\($0)", desc: 100) }
        let hc = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: [], claudeBudgetChars: 8000)
        XCTAssertTrue(hc.listing(tool: .claude).allSatisfy(\.fits))
    }
}
