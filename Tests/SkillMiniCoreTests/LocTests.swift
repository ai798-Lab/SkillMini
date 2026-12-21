import XCTest
@testable import SkillMiniCore

final class LocTests: XCTestCase {
    func testPluralRules() {
        XCTAssertEqual(Loc.plural(1, "en"), "one"); XCTAssertEqual(Loc.plural(0, "en"), "other")
        XCTAssertEqual(Loc.plural(0, "fr"), "one"); XCTAssertEqual(Loc.plural(2, "fr"), "other")
        XCTAssertEqual(Loc.plural(21, "ru"), "one"); XCTAssertEqual(Loc.plural(22, "ru"), "few")
        XCTAssertEqual(Loc.plural(12, "ru"), "many"); XCTAssertEqual(Loc.plural(5, "ru"), "many")
        XCTAssertEqual(Loc.plural(0, "ar"), "zero"); XCTAssertEqual(Loc.plural(2, "ar"), "two")
        XCTAssertEqual(Loc.plural(105, "ar"), "few"); XCTAssertEqual(Loc.plural(111, "ar"), "many")
        XCTAssertEqual(Loc.plural(100, "ar"), "other"); XCTAssertEqual(Loc.plural(3, "ja"), "other")
    }

    func testResolveLanguage() {
        XCTAssertEqual(Loc.resolve(nil, preferred: ["zh-Hans-CN"]), "zh-Hans")
        XCTAssertEqual(Loc.resolve(nil, preferred: ["zh-HK"]), "zh-Hant")
        XCTAssertEqual(Loc.resolve(nil, preferred: ["zh-Hant-TW"]), "zh-Hant")
        XCTAssertEqual(Loc.resolve(nil, preferred: ["pt-PT"]), "pt-BR")
        XCTAssertEqual(Loc.resolve(nil, preferred: ["es-MX"]), "es")
        XCTAssertEqual(Loc.resolve(nil, preferred: ["sw", "de-AT"]), "de")
        XCTAssertEqual(Loc.resolve(nil, preferred: ["sw"]), "en")
        XCTAssertEqual(Loc.resolve("ja", preferred: ["en"]), "ja")
    }

    func testSourceFallbackFormats() {
        // 没加载译文时显示中文原文，参数照样填进去
        XCTAssertEqual(L("已停用 %@ 个。新开对话后生效", 3), "已停用 3 个。新开对话后生效")
        XCTAssertEqual(L("额度超了 %@%%", 12), "额度超了 12%")
    }

    /// 每个译文文件：键齐全、占位符个数一致（与 tools/l10n/check.py 同口径的最低保障）
    func testTranslationFilesComplete() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let loc = root.appendingPathComponent("loc")
        guard let src = try? JSONSerialization.jsonObject(with: Data(contentsOf: loc.appendingPathComponent("_source.json"))) as? [String: Any] else { return }
        func count(_ s: String) -> Int {
            let t = s.replacingOccurrences(of: "%%", with: "")
            return t.components(separatedBy: "%@").count - 1 + (try! NSRegularExpression(pattern: "%\\d+\\$@")).numberOfMatches(in: t, range: NSRange(t.startIndex..., in: t))
        }
        for l in Loc.supported where l != "zh-Hans" {
            let url = loc.appendingPathComponent("\(l).json")
            guard let d = try? Data(contentsOf: url) else { continue }   // 还没交付的语言先跳过
            let t = try XCTUnwrap(JSONSerialization.jsonObject(with: d) as? [String: String], l)
            for k in src.keys {
                let v = try XCTUnwrap(t[k], "\(l) 缺：\(k)")
                XCTAssertEqual(count(k), count(v), "\(l) 占位符：\(k) ⇒ \(v)")
            }
        }
    }
}
