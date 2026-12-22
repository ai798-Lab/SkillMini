import XCTest
@testable import SkillMiniCore

/// 全部在临时假 home 里跑；最后一条只读真机对数，设了环境变量才跑
final class DiscoveryTests: XCTestCase {
    var home: String!
    var env: Env!
    let fm = FileManager.default
    let lib = "Library/Application Support/"

    override func setUpWithError() throws {
        home = NSTemporaryDirectory() + "skillmini-disc-\(UUID().uuidString)"
        env = Env(home: home)
        try fm.createDirectory(atPath: home, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws {
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: home + "/.locked")
        try? fm.removeItem(atPath: home)
    }
    func mk(_ rel: String, desc: String = "测试用", body: String = "# body") throws {
        let dir = home + "/" + rel
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        try "---\nname: \((dir as NSString).lastPathComponent)\ndescription: \(desc)\n---\n\(body)\n".write(toFile: dir + "/SKILL.md", atomically: true, encoding: .utf8)
    }
    func sweep() -> DiscoveryResult { ToolDiscovery(env: env).sweep() }

    func testAntigravityAllThreeRoots() throws {
        try mk(".gemini/config/skills/a"); try mk(".gemini/antigravity/skills/b"); try mk(".gemini/antigravity-cli/skills/c")
        try mk(".gemini/skills/g")
        let r = ToolDiscovery(env: env).quick()
        XCTAssertEqual(Set(r.items.filter { $0.tool == .antigravity }.map(\.name)), ["a", "b", "c"])
        XCTAssertEqual(r.items.first { $0.name == "g" }?.tool.label, "Gemini CLI")
        let a = r.items.first { $0.name == "a" }!
        XCTAssertTrue(a.canDelete); XCTAssertFalse(a.canToggle)
        XCTAssertThrowsError(try Actions(env: env).disable(a))
        XCTAssertFalse(FS.exists(env.claudeSettings)); XCTAssertFalse(FS.exists(env.codexConfig))
    }

    func testUnknownToolsAreNamedFromPath() throws {
        try mk(".brandnew/skills/one"); try mk(".config/foo/skills/two"); try mk(lib + "Acme/x/y/.skills/three")
        try mk("Applications/Zed Two.app/Contents/Resources/skills/four"); try mk("Applications/ZCode.app/Contents/skills/five")
        let r = sweep()
        XCTAssertTrue(r.complete)
        func t(_ n: String) -> SkillItem { r.items.first { $0.name == n }! }
        XCTAssertEqual(t("one").tool.label, "brandnew"); XCTAssertTrue(t("one").canDelete)
        XCTAssertEqual(t("two").tool.label, "foo"); XCTAssertTrue(t("two").canDelete)
        XCTAssertEqual(t("three").tool.label, "Acme"); XCTAssertFalse(t("three").canDelete)
        XCTAssertEqual(t("four").tool.label, "Zed Two"); XCTAssertFalse(t("four").canDelete)
        XCTAssertEqual(t("five").tool.rawValue, "zcode")
    }

    func testDesktopSamples() throws {
        try mk(lib + "kimi-desktop/daimon-share/daimon/skills/k")
        try mk(lib + "ZOPC/mcode-data/.builtin-skills/z")
        try mk(lib + "autoclaw/embedded-gateway-runtime/9f/gateway/openclaw/skills/au")
        try mk(lib + "QClaw/openclaw/node_modules/openclaw/skills/q")
        try mk(lib + "QClaw/openclaw/node_modules/dotenv/skills/dep")
        try mk(lib + "Claude/local-agent-mode-sessions/skills-plugin/u1/u2/skills/cd")
        let r = sweep()
        XCTAssertEqual(Set(r.items.map(\.name)), ["k", "z", "au", "q", "cd"])      // 依赖包里的 dep 不算
        XCTAssertEqual(r.items.first { $0.name == "cd" }?.source, .synced)
        for s in r.items {
            XCTAssertFalse(s.canDelete, s.name); XCTAssertFalse(s.canToggle, s.name)
            XCTAssertThrowsError(try Actions(env: env).delete(s))
            var forged = s; forged.source = .personal; forged.readOnly = false      // 即使标错来源，按路径也拦得住
            XCTAssertThrowsError(try Actions(env: env).delete(forged))
            XCTAssertTrue(FS.exists(s.path))
        }
    }

    func testIgnoredLocationsAreReported() throws {
        try mk(".claude/skills-backup/old"); try mk(".workbuddy/plugins/marketplaces/m/skills/shop"); try mk(".foo/cache/skills/c")
        try mk(".cloudbase-mcp/web-template/.claude/skills/t"); try mk(".codex/memories/skills/m"); try mk(lib + "SkillMini/回收站/1/gone")
        let r = sweep()
        XCTAssertEqual(r.items.count, 0)
        XCTAssertEqual(Set(r.ignored.map(\.reason)), [.backup, .marketplace, .cache, .template, .internalFiles])
        XCTAssertFalse(r.ignored.contains { $0.path.contains("SkillMini") })
    }

    func testOfficialToolsNotDuplicated() throws {
        try mk(".claude/skills/a"); try mk(".codex/skills/b"); try mk(".agents/skills/c")
        XCTAssertEqual(sweep().items.count, 0)
        XCTAssertEqual(Scanner(env: env).scanAll().count, 3)
    }

    func testCacheMakesNextQuickComplete() throws {
        try mk(".brandnew/deep/er/skills/one")
        XCTAssertEqual(ToolDiscovery(env: env).quick().items.count, 0)
        _ = sweep()
        XCTAssertEqual(ToolDiscovery(env: env).quick().items.map(\.name), ["one"])
        try fm.removeItem(atPath: home + "/.brandnew")
        XCTAssertEqual(ToolDiscovery(env: env).quick().items.count, 0)
    }

    func testDeleteRestoreUndoOnOtherTool() throws {
        try mk(".cursor/skills/x")
        let a = Actions(env: env), s = sweep().items[0]
        let op = try a.delete(s)
        XCTAssertFalse(FS.exists(s.path))
        XCTAssertEqual(Scanner(env: env).scanTrash().first?.meta.tool.label, "Cursor")
        try a.undo(a.record(title: "t", ops: [op]))
        XCTAssertTrue(FS.exists(s.path + "/SKILL.md"))
    }

    func testLinkedRootListedOnceAndUntouchable() throws {
        try mk(".agents/skills/shared"); try mk("real/r")
        try fm.createDirectory(atPath: home + "/.zcode", withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: home + "/.zcode/skills", withDestinationPath: home + "/.agents/skills")
        try fm.createDirectory(atPath: home + "/.grok", withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: home + "/.grok/skills", withDestinationPath: home + "/real")
        let r = sweep()
        XCTAssertEqual(r.items.map(\.name), ["r"])
        XCTAssertFalse(r.items[0].canDelete)
        XCTAssertFalse(Actions(env: env).isAllowedSkillPath(home + "/.grok/skills/r"))
    }

    func testSharedReadersAndDependents() throws {
        try mk(".agents/skills/s"); try mk(".gemini/config/skills/g"); try mk(".kimi-code/skills/k"); try mk(".trae/skills/t")
        try fm.createDirectory(atPath: env.claudeSkills, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: env.claudeSkills + "/s", withDestinationPath: env.agentsSkills + "/s")
        let all = ToolDiscovery(env: env).markShared(Scanner(env: env).scanAll())
        let s = all.first { $0.source == .agents }!
        XCTAssertTrue(s.sharedWith.contains(.antigravity)); XCTAssertTrue(s.sharedWith.contains(Tool(rawValue: "kimi-code")))
        XCTAssertFalse(s.sharedWith.contains(Tool(rawValue: "trae")))
        XCTAssertEqual(ToolDiscovery.dependents(of: s, in: all).map(\.tool), [.claude])
    }

    func testMergeCopies() throws {
        for t in [".cursor", ".trae", ".kiro"] { try mk(t + "/skills/same") }
        try mk(".qwen/skills/same", body: "不同")
        try "x".write(toFile: home + "/.kiro/skills/same/extra.txt", atomically: true, encoding: .utf8)
        let g = SkillGroup.merge(sweep().items)
        XCTAssertEqual(g.map(\.copies.count).sorted(), [1, 3])
        let big = g.first { $0.copies.count == 3 }!
        XCTAssertEqual(big.tools.count, 3)
        func at(_ t: String) -> SkillItem { big.copies.first { $0.path.contains(t) }! }
        XCTAssertTrue(SkillGroup.sameFiles(at(".cursor"), at(".trae")))
        XCTAssertFalse(SkillGroup.sameFiles(at(".cursor"), at(".kiro")))
    }

    func testMergeKeepsVersionsOfOneToolInOneRow() throws {
        try mk(".vscode/extensions/e-1.9.0/skills/dup", body: "旧"); try mk(".vscode/extensions/e-1.10.0/skills/dup", body: "新")
        try mk(".cursor/skills/dup", body: "新"); try mk(".kiro/skills/dup", body: "我自己改的")
        let g = SkillGroup.merge(sweep().items)
        XCTAssertEqual(g.map(\.copies.count).sorted(), [1, 3])       // 用户自己改过的单独一行
        XCTAssertTrue(g.first { $0.copies.count == 3 }!.hasVariants)
        XCTAssertFalse(g.first { $0.copies.count == 1 }!.hasVariants)
    }

    func testInstalledPluginsUnderCacheAreListed() throws {
        // 有安装记录：以记录为准
        let wb = ".workbuddy/plugins/"
        try mk(wb + "cache/m/skill-marketplace-x/1.9.0/skills/w"); try mk(wb + "cache/m/skill-marketplace-x/1.10.0/skills/w")
        try #"{"version":2,"plugins":{"x@m":[{"installPath":"\#(home!)/.workbuddy/plugins/cache/m/skill-marketplace-x/1.9.0"}]}}"#
            .write(toFile: home + "/" + wb + "installed_plugins.json", atomically: true, encoding: .utf8)
        // 没有记录：取最新版本，嵌得深也要找到
        try mk(".zcode/cli/plugins/cache/o/design/0.9.0/skills/a/z"); try mk(".zcode/cli/plugins/cache/o/design/0.10.0/skills/a/z")
        let r = sweep()
        XCTAssertEqual(r.items.map { $0.path.replacingOccurrences(of: home + "/", with: "") },
                       [wb + "cache/m/skill-marketplace-x/1.9.0/skills/w", ".zcode/cli/plugins/cache/o/design/0.10.0/skills/a/z"])
        XCTAssertEqual(r.ignored.map(\.reason), [.cache, .cache])
        XCTAssertTrue(r.items.allSatisfy { !$0.canDelete })
    }

    func testPluginRootThatIsItselfASkill() throws {
        let p = ".workbuddy/plugins/cache/m/doc/"
        for v in ["5.9.0", "5.13.0"] { try mk(p + v); try mk(p + v + "/skills/sub") }
        let r = sweep()
        XCTAssertEqual(Set(r.items.map { $0.path.replacingOccurrences(of: home + "/" + p, with: "") }), ["5.13.0", "5.13.0/skills/sub"])
        XCTAssertEqual(r.ignored.map(\.count), [1, 1])
    }

    func testPackagesReportedNotListed() throws {
        try mk(".npm-global/lib/node_modules/p/skills/a"); try mk(".local/share/uv/lib/site-packages/k/skills/b"); try mk(".local/share/novel/skills/c")
        let r = sweep()
        XCTAssertEqual(r.items.map(\.tool), [.other("novel")])
        XCTAssertEqual(r.ignored.map(\.reason), [.package, .package])
    }

    func testShelvesAndExamplesIgnoredButLookalikesKept() throws {
        try mk("Applications/Q.app/Contents/Resources/plugins-example/p/skills/a"); try mk("Applications/Q.app/Contents/Resources/skills-market/b")
        try mk("Applications/The Unarchiver.app/Contents/Resources/skills/c")
        let r = sweep()
        XCTAssertEqual(r.items.map(\.name), ["c"])
        XCTAssertEqual(Set(r.ignored.map(\.reason)), [.template, .marketplace])
    }

    func testReportWithoutScoreForOtherTools() throws {
        try mk(".cursor/skills/long", desc: String(repeating: "长", count: 1100)); try mk(".cursor/skills/idle"); try mk(".claude/skills/c")
        let all = Scanner(env: env).scanAll() + sweep().items
        let hc = HealthCheck(skills: all, intros: [:], usage: [:], overlaps: [], ignored: [])
        let r = hc.report(for: Tool(rawValue: "cursor"))
        XCTAssertFalse(r.scored); XCTAssertEqual(r.report.findings.map(\.kind), [.tooLong])
        XCTAssertTrue(hc.report(for: .claude).scored)
        XCTAssertEqual(hc.report(for: .claude).report.budgets.map(\.tool), [.claude])
    }

    func testIncludeIgnoredLocationAndBack() throws {
        try mk(".foo/cache/skills/c")
        let d = ToolDiscovery(env: env), path = d.sweep().ignored[0].path
        try IncludedLocations.save([path], env: env)
        XCTAssertEqual(d.quick().items.map(\.name), ["c"]); XCTAssertFalse(d.quick().items[0].canDelete)
        try IncludedLocations.save([], env: env)
        XCTAssertEqual(d.quick().items.count, 0)
    }

    func testDeepSearchIsOptInAndReadOnly() throws {
        try mk("Documents/p/my-skills/d"); try mk("Documents/p/node_modules/x/skills/n")
        XCTAssertEqual(sweep().items.count, 0)
        var seen = 0
        let r = ToolDiscovery(env: env).sweep(deep: true, progress: { seen = $0 })
        XCTAssertEqual(r.items.map(\.name), ["d"]); XCTAssertEqual(r.items[0].tool, .folder("Documents"))
        XCTAssertFalse(r.items[0].canDelete); XCTAssertFalse(r.items[0].canToggle); XCTAssertTrue(r.items[0].isOwn)
        XCTAssertGreaterThan(seen, 0)
    }

    func testBundledProblemsAreNotReported() throws {
        let long = String(repeating: "长", count: 1100)
        try mk(".cursor/skills-cursor/b", desc: long); try mk(".trae/builtin/x/skills/s"); try mk(".trae/builtin/y/skills/s")
        let hc = HealthCheck(skills: sweep().items, intros: [:], usage: [:], overlaps: [], ignored: [])
        XCTAssertEqual(hc.report(for: Tool(rawValue: "cursor")).report.findings.count, 0)
        XCTAssertEqual(hc.report(for: Tool(rawValue: "trae")).report.findings.count, 0)
    }

    /// 内容相同的多余份可以移走，但别的工具靠快捷方式用着的那份不行
    func testDuplicateInUseElsewhereIsNotATarget() throws {
        try mk(".gemini/config/skills/s"); try mk(".gemini/antigravity/skills/s")
        func targets() -> [String] {
            let hc = HealthCheck(skills: sweep().items, intros: [:], usage: [:], overlaps: [], ignored: [])
            return hc.report(for: .antigravity).report.findings.flatMap(\.targets)
        }
        let before = targets()
        XCTAssertEqual(before.count, 1)
        guard before.count == 1 else { return }
        let extra = try XCTUnwrap(sweep().items.first { $0.id == before[0] })
        try fm.createDirectory(atPath: home + "/.trae/skills", withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: home + "/.trae/skills/s", withDestinationPath: extra.path)
        XCTAssertEqual(targets(), [])
    }

    func testCustomFolder() throws {
        try mk("Work/mine/w")
        try CustomFolders.save([CustomFolder(path: home + "/Work/mine", name: "我的")], env: env)
        let s = sweep().items
        XCTAssertEqual(s.map(\.tool.label), ["我的"])
        _ = try Actions(env: env).delete(s[0])
        XCTAssertFalse(FS.exists(home + "/Work/mine/w"))
    }

    func testUnreadableIsReported() throws {
        try mk(".locked/skills/x")
        try fm.setAttributes([.posixPermissions: 0], ofItemAtPath: home + "/.locked")
        XCTAssertEqual(sweep().unreadable, [home + "/.locked"])
    }

    func testOldStoredToolValuesStillDecode() throws {
        let d = Data(#"["claude","codex"]"#.utf8)
        XCTAssertEqual(try JSONDecoder().decode([Tool].self, from: d), [.claude, .codex])
        XCTAssertEqual(String(decoding: try JSONEncoder().encode([Tool.codex]), as: UTF8.self), #"["codex"]"#)
    }

    /// 真机对数（只读，不写缓存）：SKILLMINI_REAL=1 swift test --filter testRealMachine
    func testRealMachine() throws {
        guard ProcessInfo.processInfo.environment["SKILLMINI_REAL"] == "1" else { throw XCTSkip("只在对数时跑") }
        let d = ToolDiscovery(env: Env()); d.writesCache = false
        var t = Date(); let q = d.quick(); print("快查 \(q.items.count) 个 \(Date().timeIntervalSince(t))s")
        t = Date(); let r = d.sweep(); print("兜底 \(r.items.count) 个 \(Date().timeIntervalSince(t))s 忽略 \(r.ignored.count) 处 无权限 \(r.unreadable)")
        let e = JSONEncoder()
        try e.encode(r.items.map { [$0.tool.label, $0.source.rawValue, $0.canDelete ? "可删" : "只读", $0.path] }).write(to: URL(fileURLWithPath: "/tmp/disc-items.json"))
        try e.encode(r.ignored).write(to: URL(fileURLWithPath: "/tmp/disc-ignored.json"))
        print("合并后 \(SkillGroup.merge(Scanner(env: Env()).scanAll() + r.items).count) 条")
    }
}
