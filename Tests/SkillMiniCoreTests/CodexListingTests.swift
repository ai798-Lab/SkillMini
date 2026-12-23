import XCTest
@testable import SkillMiniCore

/// Codex 清单：新旧版本、用户设置、额度、云端插件
final class CodexListingTests: XCTestCase {
    var home = "", env = Env(home: "")
    override func setUp() { home = NSTemporaryDirectory() + "codex-" + UUID().uuidString; env = Env(home: home) }
    override func tearDown() { try? FileManager.default.removeItem(atPath: home) }

    func write(_ path: String, _ text: String) {
        let p = home + "/" + path
        try! FS.mkdirp((p as NSString).deletingLastPathComponent)
        try! text.write(toFile: p, atomically: true, encoding: .utf8)
    }
    func skill(_ dir: String, _ name: String, _ desc: String = "做点事") { write(dir + "/SKILL.md", "---\nname: \(name)\ndescription: \(desc)\n---\n正文") }
    func cache(_ version: String) {
        write(".codex/models_cache.json", #"{"client_version":"\#(version)","models":[{"slug":"first","context_window":100000},{"slug":"big","context_window":272000}]}"#)
    }
    func session(_ day: String, _ version: String, _ hour: String = "10") {
        write(".codex/sessions/2026/12/\(day)/rollout-2026-12-\(day)T\(hour)-00-00-x.jsonl", "{\"type\":\"session_meta\",\"payload\":{\"cli_version\":\"\(version)\"}}\n{\"cli_version\":\"0.1.0\"}\n")
    }
    let remote = ".codex/plugins/cache/openai-curated-remote/"

    // MARK: 规则

    func testNothingReadableUsesNewRuleAndSmallBudget() {
        XCTAssertEqual(CodexListing.read(env: env), CodexListing(describes: false, budgetTokens: 2000))
        write(".codex/models_cache.json", "不是 JSON")
        XCTAssertEqual(CodexListing.read(env: env), CodexListing(describes: false, budgetTokens: 2000))
    }
    func testNewVersionHidesDescriptions() {
        cache("0.179.0"); write(".codex/config.toml", "model = \"big\" # 注释\n")
        XCTAssertEqual(CodexListing.read(env: env), CodexListing(describes: false, budgetTokens: 5440))
    }
    func testOldVersionShowsDescriptions() {
        cache("0.179.0"); session("21", "0.175.0")
        XCTAssertEqual(CodexListing.read(env: env, now: dec23), CodexListing(describes: true, budgetTokens: 2000))   // 没写模型：用第一个，100,000 × 2%
        XCTAssertEqual(CodexListing.isBefore0176("0.176.0"), false)
        XCTAssertEqual(CodexListing.isBefore0176("0.179.0-alpha.5.1"), false)
        XCTAssertEqual(CodexListing.isBefore0176("1.0.0"), false)
        XCTAssertNil(CodexListing.isBefore0176("dev"))
    }
    let dec23 = ISO8601DateFormatter().date(from: "2026-12-23T04:00:00Z")!
    func testVersionIsHighestOfRecentSessionsNotCache() {
        // 终端旧版会改写缓存，桌面新版用户不能因此变回旧规则
        cache("0.169.1"); XCTAssertFalse(CodexListing.read(env: env, now: dec23).describes)
        // 只有旧版：旧规则
        session("22", "0.169.1", "18"); XCTAssertTrue(CodexListing.read(env: env, now: dec23).describes)
        // 7 天外的新版不影响
        session("14", "0.179.0"); XCTAssertTrue(CodexListing.read(env: env, now: dec23).describes)
        // 同一天新旧交替，最后一次是旧版：按新版
        session("22", "0.179.0-alpha.5.1", "09"); XCTAssertFalse(CodexListing.read(env: env, now: dec23).describes)
    }
    func testNoRecentSessionUsesLastOne() {
        session("02", "0.179.0"); session("03", "0.99.0")   // 按数字比：99 < 176
        XCTAssertTrue(CodexListing.read(env: env, now: dec23).describes)
        session("04", "0.176.0"); XCTAssertFalse(CodexListing.read(env: env, now: dec23).describes)
        session("05", "dev"); XCTAssertFalse(CodexListing.read(env: env, now: dec23).describes)   // 看不懂的跳过
    }
    func testChangedDescriptionRuleIsNotCompared() {
        func snap(_ n: Int, _ d: Bool) -> HealthSnapshot {
            HealthSnapshot(score: HealthScore.compute(budgets: [], duplicateGroups: n, longCount: 0, truncatedCount: 0), skills: [], codexDescribes: d)
        }
        XCTAssertNil(HealthHistory.record(snap(1, true), env: env))
        XCTAssertNil(HealthHistory.record(snap(0, false), env: env))
        XCTAssertEqual(HealthHistory.record(snap(2, false), env: env)?.score, 100)
    }
    func testShortcutCountsOnce() {
        let a = item("a", "x"); var b = a
        b.path = "/d/a"; b.originalPath = "/d/a"; b.isSymlink = true
        let one = check([a], CodexListing()), two = check([b, a], CodexListing())
        XCTAssertEqual(two.run().budgets.first { $0.tool == .codex }!.usedChars, one.run().budgets.first { $0.tool == .codex }!.usedChars)
        XCTAssertEqual(two.listing(tool: .codex).map(\.id), [a.id])
    }
    func testUserSettingsWin() {
        cache("0.179.0")
        write(".codex/config.toml", "model = \"big\"\n[features]\nomit_skill_descriptions = false\n[skills]\nmax_context_tokens = 3_000\n[[skills.config]]\nmax_context_tokens = 1\n")
        XCTAssertEqual(CodexListing.read(env: env), CodexListing(describes: true, budgetTokens: 3000))
        write(".codex/config.toml", "skills.max_context_tokens = 99999\nfeatures.omit_skill_descriptions = true\n")
        XCTAssertEqual(CodexListing.read(env: env), CodexListing(describes: false, budgetTokens: 10_000))
        write(".codex/config.toml", "model = \"没见过\"\n")
        XCTAssertEqual(CodexListing.read(env: env).budgetTokens, 2000)
    }

    // MARK: 打分

    func item(_ name: String, _ desc: String) -> SkillItem {
        SkillItem(tool: .codex, source: .personal, name: name, dirName: name, path: "/c/" + name, originalPath: "/c/" + name, realPath: "/c/" + name,
                  isSymlink: false, symlinkBroken: false, state: .enabled, plugin: nil, project: nil, managedBy: nil,
                  description: desc, descBytes: desc.utf8.count, skillMdBytes: 0, hash: name)
    }
    func check(_ s: [SkillItem], _ c: CodexListing) -> HealthCheck {
        HealthCheck(skills: s, intros: [:], usage: [:], overlaps: [], ignored: [], codex: c)
    }
    func testLongDescriptionOnlyCountsWhenShown() {
        let s = [item("long", String(repeating: "长", count: 1600))]
        let new = check(s, CodexListing()).run(), old = check(s, CodexListing(describes: true)).run()
        XCTAssertEqual(new.score.total, 100); XCTAssertTrue(new.of(.tooLong).isEmpty)
        XCTAssertEqual(old.score.longDeduction, 4); XCTAssertEqual(old.of(.tooLong).count, 1)
        XCTAssertTrue(new.budgets.first { $0.tool == .codex }!.inTokens)
        XCTAssertLessThan(new.budgets.first { $0.tool == .codex }!.usedChars, 120)
        XCTAssertGreaterThan(old.budgets.first { $0.tool == .codex }!.usedChars, 768)          // 1,024 个汉字 = 3,072 字节
    }
    func testDescriptionsShrinkBeforeSkillsDrop() {
        // 描述撑爆额度，但名字和位置放得下：扣分，不算「放不下」
        let s = (0..<20).map { item("s\($0)", String(repeating: Character(UnicodeScalar(0x4E00 + $0)!), count: 900)) }
        let a = check(s, CodexListing(describes: true)).run()
        XCTAssertGreaterThan(a.score.quotaDeduction, 0); XCTAssertEqual(a.score.squeezedCount, 0)
        // 连名字都放不下，才整条挤掉
        let b = check(s, CodexListing(budgetTokens: 150)).run()
        XCTAssertGreaterThan(b.score.squeezedCount, 0); XCTAssertLessThan(b.score.squeezedCount, 20)
    }
    func testPlanMatchesRescanWithDescriptions() {
        var s = (0..<10).map { item("s\($0)", String(repeating: Character(UnicodeScalar(0x4E00 + $0)!), count: 700)) }
        s.append(item("long", String(repeating: "长", count: 1500)))
        let hc = check(s, CodexListing(describes: true)), plan = hc.priorities(limit: 9)
        XCTAssertEqual(plan.items.map(\.kind), [.long])
        var next = hc; next.skills = s.map { var x = $0; if x.name == "long" { x.description = String(x.description.prefix(300)) }; return x }
        XCTAssertEqual(next.run().score.total, plan.after)
    }

    // MARK: 云端插件

    func testRemotePluginsAreCountedReadOnlyAndReplaceOldStore() {
        write(".codex/config.toml", "[plugins.\"figma@openai-curated\"]\nenabled = true\n[plugins.\"visualize@openai-bundled\"]\nenabled = true\n[plugins.\"pdf@openai-primary-runtime\"]\nenabled = true\n")
        skill(".codex/plugins/cache/openai-curated/figma/1/skills/old-figma", "old-figma")
        skill(".codex/plugins/cache/openai-bundled/visualize/1/skills/visualize", "visualize")
        skill(".codex/plugins/cache/openai-primary-runtime/pdf/1/skills/pdf", "pdf")
        func names() -> Set<String> { Set(Scanner(env: env).scanAll().map { "\($0.name)|\($0.plugin ?? "")" }) }
        XCTAssertEqual(names(), ["old-figma|figma@openai-curated", "visualize|visualize@openai-bundled", "pdf|pdf@openai-primary-runtime"])

        skill(remote + "figma/28/skills/figma-use", "figma-use"); skill(remote + "visualize/2/skills/visualize", "visualize")
        XCTAssertEqual(names(), ["figma-use|figma@openai-curated-remote", "visualize|visualize@openai-curated-remote", "pdf|pdf@openai-primary-runtime"])
        let all = Scanner(env: env).scanAll(), f = all.first { $0.name == "figma-use" }!
        XCTAssertTrue(f.isActive); XCTAssertFalse(f.canToggle); XCTAssertFalse(f.canDelete)
        XCTAssertTrue(all.first { $0.name == "pdf" }!.canToggle)
        XCTAssertThrowsError(try Actions(env: env).setEnabled(f, false))
    }
    func testNeverSuggestsStoppingRemotePlugin() {
        skill(remote + "p/1/skills/a", "same", "第一份"); skill(".codex/skills/same", "same", "第二份"); skill(remote + "p/1/skills/b", "idle", "闲着")
        skill(remote + "q/1/skills/c", "twin", "云端"); skill(remote + "r/1/skills/d", "twin", "云端")
        skill(remote + "q/1/skills/index", "index", "甲插件的目录"); skill(remote + "r/1/skills/index", "index", "乙插件的目录")   // 不同插件的同名 Skill 不算重名
        let s = Scanner(env: env).scanAll(), byID = Dictionary(uniqueKeysWithValues: s.map { ($0.id, $0) })
        let hc = HealthCheck(skills: s, intros: [:], usage: ["别的": SkillUsage(claude: ToolUsage(total: 1, last90: 1), codex: ToolUsage())], overlaps: [], ignored: [])
        let r = hc.run()
        XCTAssertEqual(r.of(.duplicate).count, 2)
        for f in r.findings where f.action != .none { XCTAssertTrue(f.targets.allSatisfy { byID[$0]!.canToggle }, f.id) }
        XCTAssertFalse(r.of(.removable).contains { $0.id.hasPrefix("rm-plugin") })
        XCTAssertTrue(hc.priorities().items.allSatisfy { $0.targets.allSatisfy { byID[$0]!.canToggle } })
    }
    func testNamedOnlySkillTakesNoRoom() {
        skill(".codex/skills/quiet", "quiet"); skill(".codex/skills/loud", "loud")
        write(".codex/skills/quiet/agents/openai.yaml", "policy:\n  allow_implicit_invocation: false\n")
        let s = Scanner(env: env).scanAll()
        XCTAssertEqual(s.first { $0.name == "quiet" }?.listed, false)
        XCTAssertEqual(HealthCheck(skills: s, intros: [:], usage: [:], overlaps: [], ignored: []).listing(tool: .codex).map(\.name), ["loud"])
    }

    // MARK: 和上次比

    func testOldRuleScoresAreNotCompared() {
        write("Library/Application Support/SkillMini/health-history.json", #"[{"date":"2026-12-20T00:00:00Z","score":36,"squeezed":9,"active":["x"],"off":[]}]"#)
        XCTAssertNil(HealthHistory.record(HealthSnapshot(score: 70, squeezed: 0, active: ["x"], off: []), env: env))
        XCTAssertEqual(HealthHistory.record(HealthSnapshot(score: 75, squeezed: 0, active: ["x"], off: []), env: env)?.score, 70)
        XCTAssertEqual(HealthHistory.load(env: env).count, 3)
    }
}
