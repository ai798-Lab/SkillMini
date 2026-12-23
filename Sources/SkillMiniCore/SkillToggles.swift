import Foundation

/// 单个 skill 的官方停用开关：
/// - Claude Code：~/.claude/settings.json 的 "skillOverrides": { "<文件夹名>": "off" }，不是 SKILL.md 里的 name
///   （Claude Code 2.1.260、2.1.354 实测）
/// - Codex：~/.codex/config.toml 的 [[skills.config]] path = "<SKILL.md 绝对路径>" enabled = false
public enum SkillToggles {

    // MARK: Claude skillOverrides

    public static func claudeOverrides(env: Env) -> [String: String] {
        guard let d = FileManager.default.contents(atPath: env.claudeSettings),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let o = j["skillOverrides"] as? [String: Any] else { return [:] }
        var out: [String: String] = [:]
        for (k, v) in o { if let s = v as? String { out[k] = s } }
        return out
    }

    /// value == nil 表示删掉这条（恢复默认）
    public static func setClaudeOverride(env: Env, name: String, value: String?) throws {
        let path = env.claudeSettings
        let text = FS.read(path) ?? "{}\n"
        guard let root = try? JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
            throw SkillError.message(L("Claude 的 settings.json 不是有效 JSON，已放弃修改"))
        }
        if FS.exists(path) { try PluginConfig.backup(env: env, path: path) }
        var overrides = (root["skillOverrides"] as? [String: Any]) ?? [:]
        if let value { overrides[name] = value } else { overrides.removeValue(forKey: name) }

        let newText: String
        if let span = objectSpan(in: text, key: "skillOverrides") {
            let indent = lineIndent(of: text, at: span.lowerBound)
            let rendered = renderFlatObject(overrides, indent: indent)
            newText = text.replacingCharacters(in: span, with: rendered)
        } else if overrides.isEmpty {
            return
        } else if let brace = text.firstIndex(of: "{") {
            let rendered = renderFlatObject(overrides, indent: "  ")
            let rest = text[text.index(after: brace)...].trimmingCharacters(in: .whitespacesAndNewlines)
            let sep = rest.hasPrefix("}") ? "" : ","
            newText = String(text[...brace]) + "\n  \"skillOverrides\": " + rendered + sep
                + String(text[text.index(after: brace)...])
        } else {
            throw SkillError.message(L("settings.json 格式异常"))
        }
        guard (try? JSONSerialization.jsonObject(with: Data(newText.utf8))) != nil else {
            throw SkillError.message(L("改写后 settings.json 校验失败，已放弃写入"))
        }
        try FS.mkdirp((path as NSString).deletingLastPathComponent)
        try newText.write(toFile: path, atomically: true, encoding: .utf8)
    }

    /// 找到 "key": { ... } 里 { ... } 的范围（skill 名里没有大括号，简单配对即可）
    static func objectSpan(in text: String, key: String) -> Range<String.Index>? {
        guard let k = text.range(of: "\"\(key)\""),
              let open = text[k.upperBound...].firstIndex(of: "{") else { return nil }
        // key 和 { 之间只能有冒号和空白
        let between = text[k.upperBound..<open].trimmingCharacters(in: .whitespacesAndNewlines)
        guard between == ":" else { return nil }
        var depth = 0
        var inString = false
        var prev: Character = " "
        var i = open
        while i < text.endIndex {
            let c = text[i]
            if c == "\"" && prev != "\\" { inString.toggle() }
            if !inString {
                if c == "{" { depth += 1 }
                if c == "}" { depth -= 1; if depth == 0 { return open..<text.index(after: i) } }
            }
            prev = c
            i = text.index(after: i)
        }
        return nil
    }

    static func lineIndent(of text: String, at idx: String.Index) -> String {
        let lineStart = text[..<idx].lastIndex(of: "\n").map { text.index(after: $0) } ?? text.startIndex
        return String(text[lineStart...].prefix { $0 == " " || $0 == "\t" })
    }

    static func renderFlatObject(_ o: [String: Any], indent: String) -> String {
        if o.isEmpty { return "{}" }
        let inner = indent + "  "
        let rows = o.keys.sorted().map { k -> String in
            let v = (o[k] as? String) ?? "on"
            return "\(inner)\(jsonString(k)): \(jsonString(v))"
        }
        return "{\n" + rows.joined(separator: ",\n") + "\n\(indent)}"
    }

    static func jsonString(_ s: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [s], options: [.withoutEscapingSlashes])) ?? Data("[\"\"]".utf8)
        let arr = String(decoding: d, as: UTF8.self)
        return String(arr.dropFirst().dropLast())
    }

    // MARK: Codex [[skills.config]]

    public struct CodexSkillRule: Equatable, Sendable {
        public var path: String?
        public var name: String?
        public var enabled: Bool
    }

    public static func codexRules(env: Env) -> [CodexSkillRule] {
        guard let text = FS.read(env.codexConfig) else { return [] }
        return parseCodexRules(text).map { $0.rule }
    }

    static func parseCodexRules(_ text: String) -> [(rule: CodexSkillRule, lines: Range<Int>)] {
        let lines = text.components(separatedBy: "\n")
        var out: [(CodexSkillRule, Range<Int>)] = []
        var i = 0
        while i < lines.count {
            if lines[i].trimmingCharacters(in: .whitespaces) == "[[skills.config]]" {
                var j = i + 1
                var rule = CodexSkillRule(path: nil, name: nil, enabled: true)
                while j < lines.count, !lines[j].trimmingCharacters(in: .whitespaces).hasPrefix("[") {
                    let l = lines[j].trimmingCharacters(in: .whitespaces)
                    if let v = tomlValue(l, key: "path") { rule.path = v }
                    if let v = tomlValue(l, key: "name") { rule.name = v }
                    if let v = tomlValue(l, key: "enabled") { rule.enabled = (v == "true") }
                    j += 1
                }
                // 吃掉块后的空行
                var end = j
                while end > i + 1, lines[end - 1].trimmingCharacters(in: .whitespaces).isEmpty { end -= 1 }
                out.append((rule, i..<end))
                i = j
            } else { i += 1 }
        }
        return out
    }

    static func tomlValue(_ line: String, key: String) -> String? {
        guard line.hasPrefix(key) else { return nil }
        let parts = line.split(separator: "=", maxSplits: 1)
        guard parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces) == key else { return nil }
        var v = parts[1].trimmingCharacters(in: .whitespaces)
        if let hash = v.range(of: " #") { v = String(v[..<hash.lowerBound]).trimmingCharacters(in: .whitespaces) }
        if v.hasPrefix("\"") && v.hasSuffix("\"") && v.count >= 2 {
            v = String(v.dropFirst().dropLast()).replacingOccurrences(of: "\\\\", with: "\\").replacingOccurrences(of: "\\\"", with: "\"")
        }
        return v
    }

    /// 某个 SKILL.md 在 Codex 里是否被停用（按 path 或 name 匹配，后写的生效）
    public static func codexDisabled(rules: [CodexSkillRule], skillMd: String, name: String) -> Bool {
        var enabled = true
        for r in rules where r.path == skillMd || r.name == name { enabled = r.enabled }
        return !enabled
    }

    /// enabled == nil：删掉针对这个 path 的规则
    public static func setCodexSkill(env: Env, skillMd: String, enabled: Bool?) throws {
        let path = env.codexConfig
        let text = FS.read(path) ?? ""
        if FS.exists(path) { try PluginConfig.backup(env: env, path: path) }
        var lines = text.components(separatedBy: "\n")
        // 先删掉所有针对这个 path 的旧规则（倒序删）
        for (rule, range) in parseCodexRules(text).reversed() where rule.path == skillMd {
            lines.removeSubrange(range)
        }
        if let enabled {
            while let last = lines.last, last.trimmingCharacters(in: .whitespaces).isEmpty { lines.removeLast() }
            let escaped = skillMd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            lines += ["", "[[skills.config]]", "path = \"\(escaped)\"", "enabled = \(enabled)"]
        }
        var out = lines.joined(separator: "\n")
        if !out.hasSuffix("\n") { out += "\n" }
        try FS.mkdirp((path as NSString).deletingLastPathComponent)
        try out.write(toFile: path, atomically: true, encoding: .utf8)
    }
}
