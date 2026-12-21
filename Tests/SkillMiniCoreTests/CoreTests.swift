import XCTest
@testable import SkillMiniCore

/// 全部在临时假 home 里跑，不碰真实 skill
final class CoreTests: XCTestCase {
    var home: String!
    var env: Env!
    let fm = FileManager.default

    override func setUpWithError() throws {
        home = NSTemporaryDirectory() + "skillmini-test-\(UUID().uuidString)"
        env = Env(home: home)
        try mk(".claude/skills/alpha", desc: "Alpha skill 用来测试")
        try mk("src/beta-real", desc: "Beta 真身", at: home + "/src/beta-real", name: "beta")
        try fm.createSymbolicLink(atPath: home + "/.claude/skills/beta", withDestinationPath: home + "/src/beta-real")
        try mk(".codex/skills/gamma", desc: "Gamma codex skill")
        try mk(".codex/skills/dup", desc: "Same content skill for dup check")
        try mk(".agents/skills/dup", desc: "Same content skill for dup check")
        try mk(".codex/skills/.system/sys1", desc: "System skill")
        // Claude 插件
        let pluginPath = home + "/.claude/plugins/cache/mk/plug/1.0"
        try mk("", desc: "Plugin skill one", at: pluginPath + "/skills/pskill")
        try write(".claude/plugins/installed_plugins.json", """
        {"version":2,"plugins":{"plug@mk":[{"scope":"user","installPath":"\(pluginPath)"}]}}
        """)
        try write(".claude/settings.json", """
        {
          "model": "opus",
          "enabledPlugins": {
            "plug@mk": true
          },
          "permissions": {"allow": ["Bash(ls:*)"]}
        }
        """)
        try write(".codex/config.toml", """
        model = "gpt-5"

        [projects."/x"]
        trust_level = "trusted"

        [plugins."cp@market"]
        enabled = true
        """)
        try mk("", desc: "Codex plugin skill", at: home + "/.codex/plugins/cache/market/cp/2.0/skills/cps")
    }

    override func tearDownWithError() throws { try? fm.removeItem(atPath: home) }

    func mk(_ rel: String, desc: String, at abs: String? = nil, name nm: String? = nil) throws {
        let dir = abs ?? home + "/" + rel
        try fm.createDirectory(atPath: dir, withIntermediateDirectories: true)
        let name = nm ?? (dir as NSString).lastPathComponent
        try "---\nname: \(name)\ndescription: \(desc)\n---\n# body\n".write(toFile: dir + "/SKILL.md", atomically: true, encoding: .utf8)
    }
    func write(_ rel: String, _ s: String) throws {
        let p = home + "/" + rel
        try fm.createDirectory(atPath: (p as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try s.write(toFile: p, atomically: true, encoding: .utf8)
    }
    func scan() -> [SkillItem] { Scanner(env: env).scanAll() }
    func item(_ name: String, _ tool: Tool, _ src: SkillSource? = nil) -> SkillItem {
        let s = scan(); if let x = s.first(where: { $0.name == name && $0.tool == tool && (src == nil || $0.source == src!) }) { return x }; fatalError("DEBUG \(name) \(s.map { "\($0.name)/\($0.tool)/\($0.source)" })")
    }

    func testScanFindsAllSources() {
        let s = scan()
        XCTAssertEqual(s.count, 8)
        let beta = s.first { $0.name == "beta" }!
        XCTAssertTrue(beta.isSymlink)
        XCTAssertEqual(beta.realPath, home + "/src/beta-real")
        XCTAssertEqual(s.first { $0.name == "sys1" }?.source, .system)
        XCTAssertEqual(s.first { $0.name == "pskill" }?.plugin, "plug@mk")
        XCTAssertEqual(s.first { $0.name == "cps" }?.state, .enabled)
    }

    func testClaudeDisableEnableUndoKeepsOtherSettings() throws {
        let a = Actions(env: env)
        let op = try a.disable(item("alpha", .claude))
        XCTAssertEqual(item("alpha", .claude).state, .disabled)
        let text = FS.read(env.claudeSettings)!
        XCTAssertTrue(text.contains("\"skillOverrides\""))
        XCTAssertTrue(text.contains("\"model\": \"opus\""))
        XCTAssertTrue(text.contains("Bash(ls:*)"))
        let b = a.record(title: "t", ops: [op])
        try a.undo(b)
        XCTAssertEqual(item("alpha", .claude).state, .enabled)
        XCTAssertNil(SkillToggles.claudeOverrides(env: env)["alpha"])
        // 再停用、再启用（覆盖 skillOverrides 已存在的分支）
        _ = try a.disable(item("alpha", .claude))
        _ = try a.disable(item("beta", .claude))
        XCTAssertEqual(SkillToggles.claudeOverrides(env: env), ["alpha": "off", "beta": "off"])
        _ = try a.enable(item("alpha", .claude))
        XCTAssertEqual(SkillToggles.claudeOverrides(env: env), ["beta": "off"])
        XCTAssertNotNil(try JSONSerialization.jsonObject(with: Data(FS.read(env.claudeSettings)!.utf8)))
    }

    func testCodexDisableEnable() throws {
        let a = Actions(env: env)
        _ = try a.disable(item("gamma", .codex))
        XCTAssertEqual(item("gamma", .codex).state, .disabled)
        var toml = FS.read(env.codexConfig)!
        XCTAssertTrue(toml.contains("[[skills.config]]"))
        XCTAssertTrue(toml.contains("path = \"\(home!)/.codex/skills/gamma/SKILL.md\""))
        XCTAssertTrue(toml.contains("trust_level = \"trusted\""))
        _ = try a.disable(item("sys1", .codex))
        XCTAssertEqual(item("sys1", .codex).state, .disabled)
        _ = try a.enable(item("gamma", .codex))
        XCTAssertEqual(item("gamma", .codex).state, .enabled)
        toml = FS.read(env.codexConfig)!
        XCTAssertFalse(toml.contains("gamma/SKILL.md"))
        XCTAssertTrue(toml.contains("sys1/SKILL.md"))
        XCTAssertTrue(toml.contains("[plugins.\"cp@market\"]"))
    }

    func testDeleteSymlinkOnlyMovesLinkAndRestores() throws {
        let a = Actions(env: env)
        let beta = item("beta", .claude)
        let op = try a.delete(beta)
        XCTAssertFalse(FS.lexists(home + "/.claude/skills/beta"))
        XCTAssertTrue(FS.exists(home + "/src/beta-real/SKILL.md"), "真身不能动")
        let trash = Scanner(env: env).scanTrash()
        XCTAssertEqual(trash.count, 1)
        XCTAssertTrue(FS.isSymlink(trash[0].itemPath))
        // 撤销
        try a.undo(a.record(title: "t", ops: [op]))
        XCTAssertTrue(FS.isSymlink(home + "/.claude/skills/beta"))
        XCTAssertEqual(Scanner(env: env).scanTrash().count, 0)
        // 删除 → 从回收站恢复
        _ = try a.delete(item("alpha", .claude))
        let t = Scanner(env: env).scanTrash()[0]
        _ = try a.restore(t)
        XCTAssertTrue(FS.exists(home + "/.claude/skills/alpha/SKILL.md"))
    }

    func testCannotDeletePluginOrSystem() {
        let a = Actions(env: env)
        XCTAssertThrowsError(try a.delete(item("pskill", .claude)))
        XCTAssertThrowsError(try a.delete(item("sys1", .codex)))
        XCTAssertFalse(a.isAllowedSkillPath(home + "/.claude/skills"))
        XCTAssertFalse(a.isAllowedSkillPath(home + "/Documents/foo"))
    }

    func testPluginToggleAndUndo() throws {
        let a = Actions(env: env)
        let op = try a.disable(item("pskill", .claude))
        XCTAssertEqual(item("pskill", .claude).state, .pluginOff)
        try a.undo(a.record(title: "t", ops: [op]))
        XCTAssertEqual(item("pskill", .claude).state, .enabled)
        _ = try a.disable(item("cps", .codex))
        XCTAssertEqual(item("cps", .codex).state, .pluginOff)
        XCTAssertTrue(FS.read(env.codexConfig)!.contains("[plugins.\"cp@market\"]\nenabled = false"))
    }

    func testBatchUndo() throws {
        let a = Actions(env: env)
        let items = [item("alpha", .claude), item("gamma", .codex), item("dup", .codex, .personal)]
        let (b, errs) = a.runBatch(title: "批量", items: items) { try a.disable($0) }
        XCTAssertTrue(errs.isEmpty)
        XCTAssertEqual(scan().filter { $0.state == .disabled }.count, 3)
        try a.undo(b)
        XCTAssertEqual(scan().filter { $0.state == .disabled }.count, 0)
        XCTAssertEqual(a.loadLog().last?.undone, true)
    }

    func testPurgeExpired() throws {
        let a = Actions(env: env)
        _ = try a.delete(item("alpha", .claude))
        XCTAssertEqual(a.purgeExpired(days: 30), 0)
        XCTAssertEqual(a.purgeExpired(days: 30, now: Date().addingTimeInterval(31 * 86400)), 1)
        XCTAssertEqual(Scanner(env: env).scanTrash().count, 0)
    }

    func testHealthCheckFindsIdenticalCodexCopies() {
        let report = HealthCheck(skills: scan(), intros: [:], usage: [:], overlaps: [], ignored: []).run()
        let dups = report.of(.duplicate)
        XCTAssertEqual(dups.count, 1)
        XCTAssertEqual(dups[0].skillIDs.count, 2)
        XCTAssertEqual(dups[0].targets.count, 1)
    }

    func testFrontmatterBlockScalar() {
        let t = "---\nname: x\ndescription: |\n  第一行\n  第二行\nmetadata:\n  version: 1\n---\nbody"
        let r = Frontmatter.parse(t)
        XCTAssertEqual(r.name, "x")
        XCTAssertEqual(r.description, "第一行 第二行")
        XCTAssertEqual(Frontmatter.parse("---\nname: y\ndescription: \"引号: 里面\"\n---\n").description, "引号: 里面")
    }

    func testInstallerFolderAndZip() throws {
        try mk("", desc: "New skill", at: home + "/incoming/newskill")
        let ins = Installer(env: env)
        let p = try ins.prepare(input: home + "/incoming/newskill", installed: scan())
        XCTAssertEqual(p.candidates.count, 1)
        let r = ins.install(p.candidates[0], to: [.claude, .codex])
        XCTAssertEqual(r.installed.count, 2)
        XCTAssertTrue(FS.exists(env.agentsSkills + "/newskill/SKILL.md"))
        // 再装一次：被同名拦下
        let p2 = try ins.prepare(input: home + "/incoming/newskill", installed: scan())
        XCTAssertNotNil(p2.candidates[0].blocking[.claude])
        XCTAssertTrue(p2.candidates[0].checks.contains { $0.contains("一模一样") })
        // zip
        try mk("", desc: "Zipped", at: home + "/z/zipped")
        let zip = home + "/z.skill"
        let pr = Process(); pr.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        pr.arguments = ["-c", "-k", "--keepParent", home + "/z/zipped", zip]; try pr.run(); pr.waitUntilExit()
        let pz = try ins.prepare(input: zip, installed: scan())
        XCTAssertEqual(pz.candidates.first?.name, "zipped")
        ins.cleanup(pz)
    }

    func testRepoSpec() {
        XCTAssertEqual(Installer.parseRepoSpec("anthropics/skills")?.repo, "skills")
        let s = Installer.parseRepoSpec("https://github.com/a/b/tree/main/skills/x")!
        XCTAssertEqual(s.branch, "main"); XCTAssertEqual(s.subpath, "skills/x")
        XCTAssertNil(Installer.parseRepoSpec("not a repo"))
        XCTAssertNil(Installer.parseRepoSpec("a/../b"))
    }
}
