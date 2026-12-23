import XCTest
@testable import SkillMiniCore

/// 没统计过调用次数时，体检不能说谁「没用过」，也不能因此建议停用
final class UncountedUsageTests: XCTestCase {
    func skill(_ name: String, plugin: String? = nil, desc: String = "短描述", hash: String? = nil, broken: Bool = false) -> SkillItem {
        let p = "/claude/\(plugin ?? "me")/\(name)"
        return SkillItem(tool: .claude, source: plugin == nil ? .personal : .plugin, name: name, dirName: name, path: p, originalPath: p, realPath: p,
                         isSymlink: broken, symlinkBroken: broken, state: .enabled, plugin: plugin, project: nil, managedBy: nil,
                         description: desc, descBytes: desc.utf8.count, skillMdBytes: 10, hash: hash ?? p)
    }
    func card(_ name: String, _ type: String) -> IntroCard {
        IntroCard(name: name, sourceHash: "", type: type, origin: "第三方", oneLiner: "", problems: [], output: "", triggers: [], dependencies: "", note: "")
    }
    func run(_ usage: [String: SkillUsage]) -> HealthReport {
        let s = [skill("method"), skill("tool"), skill("mine"), skill("p1", plugin: "x@y"), skill("nodesc", desc: ""), skill("gone", broken: true)]
        let cards = ["method": card("method", "通用方法型"), "tool": card("tool", "外部工具接入型"), "mine": card("mine", "私有资产型")]
        return HealthCheck(skills: s, intros: cards, usage: usage, overlaps: [], ignored: []).run()
    }

    func testUncountedNeverClaimsUnused() {
        let r = run([:])
        // 和次数无关的两种照常提示：快捷方式失效、没有描述
        XCTAssertEqual(Set(r.of(.removable).map(\.title)), ["gone", "nodesc"])
        for f in r.findings { XCTAssertFalse(f.reason.contains("没调用过"), f.reason); XCTAssertFalse(f.reason.contains("从没"), f.reason) }
        XCTAssertTrue(r.of(.keep).contains { $0.title == "mine" })
    }

    func testCountedStillSuggestsUnused() {
        let r = run(["other": SkillUsage(claude: ToolUsage(total: 1, last90: 1), codex: ToolUsage())])
        XCTAssertEqual(r.of(.removable).count, 5)
    }

    func testDuplicateReasonSaysNotCounted() {
        let s = [skill("a", hash: "1"), skill("b", hash: "2")]
        func reason(_ u: [String: SkillUsage]) -> String {
            HealthCheck(skills: s, intros: [:], usage: u, overlaps: [OverlapGroup(title: "组", reason: "一样。", members: ["a", "b"])], ignored: []).run().of(.duplicate)[0].reason
        }
        XCTAssertTrue(reason([:]).contains("还没统计调用次数"))
        XCTAssertTrue(reason(["other": SkillUsage(claude: ToolUsage(total: 1, last90: 1), codex: ToolUsage())]).contains("没有调用记录"))
    }
}
