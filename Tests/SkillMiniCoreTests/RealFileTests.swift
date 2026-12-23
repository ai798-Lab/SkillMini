import XCTest
@testable import SkillMiniCore

/// 用快捷方式把一处的 Skill 连到各个工具时，不能把唯一的原文件移走。
/// Claude Code（官方文档）和 Codex（0.169.1 实测）都按原文件去重：原文件加快捷方式只加载一次，不是重复。
final class RealFileTests: XCTestCase {
    var home: String!
    var env: Env!
    let fm = FileManager.default
    override func setUpWithError() throws {
        home = NSTemporaryDirectory() + "skillmini-real-\(UUID().uuidString)"
        env = Env(home: home)
    }
    override func tearDownWithError() throws { try? fm.removeItem(atPath: home) }

    func mk(_ rel: String, _ body: String = "body") throws {
        let d = home + "/" + rel, n = (rel as NSString).lastPathComponent
        try fm.createDirectory(atPath: d, withIntermediateDirectories: true)
        try "---\nname: \(n)\ndescription: short\n---\n\(body)\n".write(toFile: d + "/SKILL.md", atomically: true, encoding: .utf8)
    }
    func link(_ rel: String, to target: String) throws {
        try fm.createDirectory(atPath: ((home + "/" + rel) as NSString).deletingLastPathComponent, withIntermediateDirectories: true)
        try fm.createSymbolicLink(atPath: home + "/" + rel, withDestinationPath: home + "/" + target)
    }
    func scan() -> [SkillItem] { Scanner(env: env).scanAll() }
    func check(_ skills: [SkillItem], others: [SkillItem] = []) -> HealthCheck {
        var hc = HealthCheck(skills: skills, intros: [:], usage: [:], overlaps: [], ignored: [])
        hc.everything = skills + others
        return hc
    }
    func dups(_ hc: HealthCheck) -> [Finding] { hc.run().of(.duplicate) }

    func testLinkPlusOriginalIsNotADuplicate() throws {
        try mk(".agents/skills/a"); try link(".codex/skills/a", to: ".agents/skills/a")
        try mk(".claude/skills/b"); try link(".claude/skills/b-link", to: ".claude/skills/b")
        XCTAssertEqual(scan().count, 4)
        XCTAssertEqual(dups(check(scan())), [])
        XCTAssertEqual(check(scan()).run().score.duplicateDeduction, 0)
    }

    func testWholeFolderLinkIsNotADuplicateAndCannotBeMoved() throws {
        try mk(".agents/skills/a"); try link(".codex/skills", to: ".agents/skills")
        XCTAssertEqual(dups(check(scan())), [])
        let via = try XCTUnwrap(scan().first { $0.path.contains(".codex") })
        XCTAssertFalse(via.canDelete); XCTAssertTrue(via.canToggle)
        XCTAssertThrowsError(try Actions(env: env).delete(via))
        XCTAssertTrue(FS.exists(home + "/.agents/skills/a/SKILL.md"))
    }

    func testLinkedClaudeFolderKeepsOriginalButStillToggles() throws {
        try mk("dotfiles/skills/a"); try link(".claude/skills", to: "dotfiles/skills")
        let s = try XCTUnwrap(scan().first), a = Actions(env: env)
        XCTAssertFalse(s.canDelete)
        var stale = s; stale.rootLinked = false           // 扫描之后目录才换成快捷方式
        XCTAssertThrowsError(try a.delete(stale))
        XCTAssertTrue(FS.exists(home + "/dotfiles/skills/a/SKILL.md"))
        _ = try a.disable(s)
        XCTAssertEqual(scan().first?.state, .disabled)
    }

    /// 旧版已经移走的，仍要能恢复回快捷方式目录
    func testOldTrashStillRestoresIntoLinkedFolder() throws {
        try mk("dotfiles/skills/a"); try fm.createDirectory(atPath: home + "/.claude", withIntermediateDirectories: true)
        try link(".claude/skills", to: "dotfiles/skills")
        let p = env.claudeSkills + "/a", a = Actions(env: env)
        try a.doTrash(original: p, folder: env.trashRoot + "/t", meta: ParkedMeta(originalPath: p, tool: .claude, source: .personal, project: nil, name: "a", at: Date()))
        XCTAssertFalse(FS.exists(p))
        _ = try a.restore(try XCTUnwrap(Scanner(env: env).scanTrash().first))
        XCTAssertTrue(FS.exists(home + "/dotfiles/skills/a/SKILL.md"))
    }

    /// 真有两份时，留下别处用着的那份原文件，移走没人用的那份
    func testKeepsTheOriginalOthersLinkTo() throws {
        try mk(".agents/skills/a"); try mk(".codex/skills/a"); try link(".claude/skills/a", to: ".agents/skills/a")
        let f = try XCTUnwrap(dups(check(scan())).first)
        XCTAssertEqual(f.action, .delete)
        XCTAssertEqual(f.targets, [env.codexSkills + "/a"])
    }

    /// 只在「其他工具」里有快捷方式时也一样；单看一个工具的体检也一样
    func testSeesLinksFromOtherTools() throws {
        try mk(".agents/skills/a"); try mk(".codex/skills/a"); try link(".cursor/skills/a", to: ".agents/skills/a")
        let hc = check(scan(), others: ToolDiscovery(env: env).quick().items)
        XCTAssertEqual(dups(hc).first?.targets, [env.codexSkills + "/a"])
        XCTAssertEqual(hc.report(for: .codex).report.of(.duplicate).first?.targets, [env.codexSkills + "/a"])
    }

    /// 两份都有人用：谁也不移走，只建议停用
    func testBothInUseOnlyDisables() throws {
        try mk(".agents/skills/a"); try mk(".codex/skills/a")
        try link(".claude/skills/a", to: ".agents/skills/a"); try link(".claude/skills/a2", to: ".codex/skills/a")
        let f = try XCTUnwrap(dups(check(scan())).first { $0.title.contains("Codex") })
        XCTAssertEqual(f.action, .disable); XCTAssertEqual(f.targets.count, 1)
    }

    /// 处理完重复组后，剩下的「原文件＋快捷方式」不再算重复，预计分数要对得上
    func testPredictedScoreIgnoresLinks() throws {
        try mk(".agents/skills/a"); try link(".codex/skills/a", to: ".agents/skills/a"); try mk(".codex/skills/copy")
        let text = try String(contentsOfFile: home + "/.agents/skills/a/SKILL.md", encoding: .utf8)
        try text.write(toFile: home + "/.codex/skills/copy/SKILL.md", atomically: true, encoding: .utf8)
        let hc = check(scan())
        XCTAssertEqual(dups(hc).first?.targets, [env.codexSkills + "/copy"])
        XCTAssertEqual(hc.priorities().after, 100)
    }

    /// 其他工具：同一个工具里的快捷方式也算「在用」
    func testOtherToolsSameToolLink() throws {
        try mk(".cursor/skills/z"); try link(".cursor/skills/a", to: ".cursor/skills/z"); try mk(".cursor/skills/m")
        let text = try String(contentsOfFile: home + "/.cursor/skills/z/SKILL.md", encoding: .utf8)
        try text.write(toFile: home + "/.cursor/skills/m/SKILL.md", atomically: true, encoding: .utf8)
        let r = check(ToolDiscovery(env: env).quick().items).report(for: Tool(rawValue: "cursor")).report
        XCTAssertFalse(r.of(.duplicate).flatMap(\.targets).contains(home + "/.cursor/skills/z"))
    }

    func testBrokenByMoving() throws {
        try mk(".agents/skills/a"); try link(".codex/skills/a", to: ".agents/skills/a"); try link(".claude/skills/a", to: ".agents/skills/a")
        let all = scan(), real = all.filter { $0.source == .agents }
        XCTAssertEqual(ToolDiscovery.brokenByMoving(real, in: all).count, 2)
        XCTAssertEqual(ToolDiscovery.brokenByMoving(all, in: all).count, 0)
        XCTAssertEqual(ToolDiscovery.brokenByMoving(all.filter(\.isSymlink), in: all).count, 0)
    }
}
