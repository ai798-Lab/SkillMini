import XCTest
@testable import SkillMiniCore

/// Claude 的 skillOverrides 按「文件夹名」认 Skill，不看 SKILL.md 里的 name。
/// 2026-12-23 用 Claude Code 2.1.260、2.1.354 实测：写 name 不生效，写文件夹名生效。
final class ClaudeToggleTests: XCTestCase {
    var home: String!
    var env: Env!

    override func setUpWithError() throws {
        home = NSTemporaryDirectory() + "skillmini-toggle-\(UUID().uuidString)"
        env = Env(home: home)
    }
    override func tearDownWithError() throws { try? FileManager.default.removeItem(atPath: home) }

    func mk(_ root: String, _ dir: String, name: String, body: String = "body") throws {
        let d = root + "/.claude/skills/" + dir
        try FileManager.default.createDirectory(atPath: d, withIntermediateDirectories: true)
        try "---\nname: \(name)\ndescription: short\n---\n\(body)\n".write(toFile: d + "/SKILL.md", atomically: true, encoding: .utf8)
    }
    func overrides(_ json: String) throws {
        try FileManager.default.createDirectory(atPath: home + "/.claude", withIntermediateDirectories: true)
        try json.write(toFile: env.claudeSettings, atomically: true, encoding: .utf8)
    }
    /// 让扫描器从会话记录里发现这个项目
    func project(_ rel: String) throws -> String {
        let p = home + "/" + rel
        try FileManager.default.createDirectory(atPath: p, withIntermediateDirectories: true)
        let log = home + "/.claude/projects/" + rel
        try FileManager.default.createDirectory(atPath: log, withIntermediateDirectories: true)
        try "{\"cwd\":\"\(p)\"}\n".write(toFile: log + "/a.jsonl", atomically: true, encoding: .utf8)
        return p
    }
    func scan() -> [SkillItem] { Scanner(env: env).scanAll().filter { $0.tool == .claude } }
    func check(usage: [String: SkillUsage] = [:], overlaps: [OverlapGroup] = []) -> HealthCheck {
        HealthCheck(skills: scan(), intros: [:], usage: usage, overlaps: overlaps, ignored: [])
    }

    func testDisableRestKeepsTheSuggestedOne() throws {
        try mk(home, "twin-a", name: "twin", body: "v1")
        try mk(home, "twin-b", name: "twin", body: "v2")
        let f = try XCTUnwrap(check().run().of(.duplicate).first)
        XCTAssertEqual(f.action, .disable)
        XCTAssertEqual(f.targets.count, 1)
        let items = scan().filter { f.targets.contains($0.id) }
        let a = Actions(env: env)
        let (batch, errors) = a.runBatch(title: "t", items: items) { try a.disable($0) }
        XCTAssertEqual(errors, [])
        XCTAssertEqual(scan().filter { !$0.isActive }.map(\.id), f.targets)
        XCTAssertEqual(SkillToggles.claudeOverrides(env: env), [items[0].dirName: "off"])
        try a.undo(batch)
        XCTAssertTrue(scan().allSatisfy(\.isActive))
    }

    func testToggleWritesFolderName() throws {
        try mk(home, "solo-dir", name: "solo-name")
        let a = Actions(env: env)
        _ = try a.disable(scan()[0])
        XCTAssertEqual(SkillToggles.claudeOverrides(env: env), ["solo-dir": "off"])
        _ = try a.enable(scan()[0])
        XCTAssertEqual(SkillToggles.claudeOverrides(env: env), [:])
    }

    /// 旧版按 name 写下的记录在 Claude 里不起作用，界面不能再显示成已停用
    func testOverrideUnderFrontmatterNameIsNotDisabled() throws {
        try mk(home, "solo-dir", name: "solo-name")
        try overrides("{\"skillOverrides\":{\"solo-name\":\"off\"}}")
        XCTAssertEqual(scan().map(\.state), [.enabled])
    }

    /// 个人和项目里的文件夹同名：一个开关管两份，不能给「停用其余」
    func testSameFolderNameOffersNoDisable() throws {
        let p = try project("proj")
        try mk(home, "shared", name: "shared", body: "v1")
        try mk(p, "shared", name: "shared", body: "v2")
        XCTAssertEqual(scan().count, 2)
        for f in check().run().of(.duplicate) { XCTAssertEqual(f.action, .none); XCTAssertEqual(f.targets, []) }
        XCTAssertEqual(check().run().of(.duplicate).count, 1)
        // 内容完全一样时也一样
        try mk(p, "shared", name: "shared", body: "v1")
        let same = try XCTUnwrap(check().run().of(.duplicate).first)
        XCTAssertEqual(same.action, .none)
        XCTAssertEqual(same.targets, [])
    }

    /// 三份里只有一份能单独停：只停那一份
    func testMixedGroupOnlyTargetsSeparableOnes() throws {
        let p = try project("proj")
        try mk(home, "a", name: "twin", body: "v1")
        try mk(home, "b", name: "twin", body: "v2")
        try mk(p, "a", name: "twin", body: "v3")
        let f = try XCTUnwrap(check(usage: [:]).run().of(.duplicate).first)
        let targets = scan().filter { f.targets.contains($0.id) }
        let rest = scan().filter { !f.targets.contains($0.id) }
        XCTAssertFalse(targets.isEmpty)
        XCTAssertTrue(Set(targets.map(\.dirName)).isDisjoint(with: rest.map(\.dirName)))
    }
}
