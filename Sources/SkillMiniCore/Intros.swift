import Foundation

public enum Intros {
    public static func fileName(for name: String) -> String {
        name.replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ":", with: "_") + ".md"
    }

    /// 读取目录下全部简介卡，按 name 建索引
    public static func load(dir: String) -> [String: IntroCard] {
        var out: [String: IntroCard] = [:]
        for f in FS.children(dir) where f.hasSuffix(".md") && f != "简介写法.md" {
            if let text = FS.read(dir + "/" + f), let c = parse(text) { out[c.name] = c }
        }
        return out
    }

    public static func parse(_ raw: String) -> IntroCard? {
        let lines = raw.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return nil }
        var meta: [String: String] = [:]
        var i = 1
        while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces) != "---" {
            let parts = lines[i].split(separator: ":", maxSplits: 1)
            if parts.count == 2 {
                meta[parts[0].trimmingCharacters(in: .whitespaces)] =
                    parts[1].trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            }
            i += 1
        }
        var sections: [String: [String]] = [:]
        var current: String?
        for l in lines.dropFirst(i + 1) {
            if l.hasPrefix("## ") {
                current = String(l.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                sections[current!] = []
            } else if let c = current {
                sections[c, default: []].append(l)
            }
        }
        func text(_ k: String) -> String {
            (sections[k] ?? []).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func list(_ k: String) -> [String] {
            (sections[k] ?? []).map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .map { $0.hasPrefix("- ") ? String($0.dropFirst(2)) : $0 }
        }
        guard let name = meta["name"], !name.isEmpty else { return nil }
        return IntroCard(name: name, sourceHash: meta["sourceHash"] ?? "", type: meta["type"] ?? "",
                         origin: meta["origin"] ?? "", oneLiner: text("一句话"), problems: list("解决什么问题"),
                         output: text("产出什么"), triggers: list("怎么叫它"), dependencies: text("依赖"),
                         note: text("备注"))
    }
}
