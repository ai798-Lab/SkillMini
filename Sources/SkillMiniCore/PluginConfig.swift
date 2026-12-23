import Foundation

/// 插件开关：Claude 的 settings.json enabledPlugins、Codex 的 config.toml [plugins."x"] enabled。
/// 写入策略：先备份，再做「定点替换」，尽量不改动文件其余部分的格式。
public enum PluginConfig {

    public static func claudeEnabledPlugins(env: Env) -> [String: Bool] {
        guard let d = FileManager.default.contents(atPath: env.claudeSettings),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let ep = j["enabledPlugins"] as? [String: Any] else { return [:] }
        var out: [String: Bool] = [:]
        for (k, v) in ep { out[k] = (v as? Bool) ?? false }
        return out
    }

    public static func codexPlugins(env: Env) -> [(String, Bool)] {
        guard let text = FS.read(env.codexConfig) else { return [] }
        var out: [(String, Bool)] = []
        var current: String?
        for raw in text.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                current = nil
                if let r = line.range(of: #"^\[plugins\."([^"]+)"\]$"#, options: .regularExpression) {
                    current = String(line[r]).replacingOccurrences(of: "[plugins.\"", with: "").replacingOccurrences(of: "\"]", with: "")
                    out.append((current!, true))   // 默认视为开启，下面若有 enabled 再覆盖
                }
            } else if let cur = current, line.hasPrefix("enabled") {
                let v = line.split(separator: "=", maxSplits: 1).last?.trimmingCharacters(in: .whitespaces) ?? "true"
                if let idx = out.lastIndex(where: { $0.0 == cur }) { out[idx].1 = (v == "true") }
            }
        }
        return out
    }

    /// 桌面版从云端装的插件：不写进 config.toml，以缓存文件夹为准，卸载后 Codex 会自己清掉。
    /// 开关存在账号里，本机读不到也改不了。
    static let codexRemoteStore = "openai-curated-remote"
    static func codexRemotePlugins(env: Env) -> [String] {
        FS.children(env.codexPluginCache + "/" + codexRemoteStore).map { $0 + "@" + codexRemoteStore }
    }

    /// 真正会载入的 config.toml 插件：有云端插件时，Codex 不再载入旧商店的那批，这两个自带插件也让位给云端版
    static func codexLoadedPlugins(env: Env) -> [(String, Bool)] {
        let remote = Set(codexRemotePlugins(env: env)), all = codexPlugins(env: env)
        guard !remote.isEmpty else { return all }
        let replaced = ["sites", "visualize"].filter { remote.contains($0 + "@" + codexRemoteStore) }.map { $0 + "@openai-bundled" }
        return all.filter { !$0.0.hasSuffix("@openai-curated") && !$0.0.hasSuffix("@" + codexRemoteStore) && !replaced.contains($0.0) }
    }

    // MARK: - 写入

    public static func setClaudePlugin(env: Env, key: String, enabled: Bool) throws {
        let path = env.claudeSettings
        guard var text = FS.read(path) else { throw SkillError.message(L("找不到 Claude 的 settings.json")) }
        try backup(env: env, path: path)
        let escaped = NSRegularExpression.escapedPattern(for: key)
        let pattern = "(\"\(escaped)\"\\s*:\\s*)(true|false)"
        if let re = try? NSRegularExpression(pattern: pattern),
           re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil {
            text = re.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text),
                                               withTemplate: "$1\(enabled)")
        } else {
            // 没有这条：走 JSON 重写
            guard var j = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any] else {
                throw SkillError.message(L("settings.json 不是有效 JSON"))
            }
            var ep = (j["enabledPlugins"] as? [String: Any]) ?? [:]
            ep[key] = enabled
            j["enabledPlugins"] = ep
            let d = try JSONSerialization.data(withJSONObject: j, options: [.prettyPrinted, .withoutEscapingSlashes])
            text = String(decoding: d, as: UTF8.self)
        }
        // 写入前校验仍是合法 JSON
        guard (try? JSONSerialization.jsonObject(with: Data(text.utf8))) != nil else {
            throw SkillError.message(L("改写后 settings.json 校验失败，已放弃写入"))
        }
        try text.write(toFile: path, atomically: true, encoding: .utf8)
    }

    public static func setCodexPlugin(env: Env, key: String, enabled: Bool) throws {
        let path = env.codexConfig
        guard let text = FS.read(path) else { throw SkillError.message(L("找不到 Codex 的 config.toml")) }
        try backup(env: env, path: path)
        var lines = text.components(separatedBy: "\n")
        let header = "[plugins.\"\(key)\"]"
        guard let h = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == header }) else {
            throw SkillError.message(L("config.toml 里没有这个插件"))
        }
        var i = h + 1
        var replaced = false
        while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("[") {
            if lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("enabled") {
                lines[i] = "enabled = \(enabled)"; replaced = true; break
            }
            i += 1
        }
        if !replaced { lines.insert("enabled = \(enabled)", at: h + 1) }
        try lines.joined(separator: "\n").write(toFile: path, atomically: true, encoding: .utf8)
    }

    static func backup(env: Env, path: String) throws {
        try FS.mkdirp(env.backups)
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let dst = env.backups + "/" + (path as NSString).lastPathComponent + "." + f.string(from: Date())
        if !FS.exists(dst) { try? FileManager.default.copyItem(atPath: path, toPath: dst) }
    }
}

public enum SkillError: Error, LocalizedError {
    case message(String)
    public var errorDescription: String? { if case .message(let m) = self { return m }; return nil }
}
