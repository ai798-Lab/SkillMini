import Foundation

/// Codex 给 AI 看的 Skill 清单怎么算：带不带描述、最多放多少 token。
/// 依据：https://learn.chatgpt.com/docs/build-skills 和 Codex 0.179.0 源码 ext/skills/src/render.rs（2026-12-23 核对）
public struct CodexListing: Sendable, Equatable {
    /// 0.176.0 起默认只列名字和位置；更早的版本，或用户把 omit_skill_descriptions 设成 false，才带描述
    public var describes: Bool
    public var budgetTokens: Int
    public init(describes: Bool = false, budgetTokens: Int = CodexListing.unknownWindowTokens) {
        self.describes = describes; self.budgetTokens = budgetTokens
    }

    /// 不知道模型上下文多大时，Codex 按 8,000 字符算，约 2,000 token
    public static let unknownWindowTokens = 2_000
    static let maxConfiguredTokens = 10_000
    static let contextPercent = 2
    /// 带描述时，每条最多取这么多字符
    static let descriptionCap = 1_024
    /// 清单开头的固定说明，按 0.179.0 的真实清单量的
    static let headerBytes = 355

    /// 只读本机文件：config.toml、Codex 自己缓存的模型列表、最近几天会话记录开头的版本号。哪一项读不到就用默认值
    public static func read(env: Env, now: Date = Date()) -> CodexListing {
        let config = settings(FS.read(env.codexConfig) ?? "")
        let cache = FileManager.default.contents(atPath: env.codexModelsCache)
            .flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
        var out = CodexListing()

        if let omit = config["features.omit_skill_descriptions"] { out.describes = omit == "false" }
        else if let old = onlyUsedBefore0176(env: env, now: now) { out.describes = old }

        if let n = config["skills.max_context_tokens"].flatMap(Int.init), n > 0 {
            out.budgetTokens = min(n, maxConfiguredTokens)
        } else {
            let models = cache["models"] as? [[String: Any]] ?? []
            let model = config["model"].flatMap { name in models.first { $0["slug"] as? String == name } }
                ?? (config["model"] == nil ? models.first : nil)
            let window = config["model_context_window"].flatMap(Int.init) ?? (model?["context_window"] as? Int)
            if let window, window > 0 { out.budgetTokens = max(1, window * contextPercent / 100) }
        }
        return out
    }

    /// 同一台电脑可能新旧两个版本（终端和桌面版）轮着用，所以取最近 7 天会话里最高的版本，分数才不会来回跳；
    /// 7 天内没有会话，就看最近一次的。models_cache.json 会被两个版本轮流改写，不能用来判断。
    static let recentDays = 7

    /// 近期是不是只用过 0.176.0 以前的版本；读不到返回 nil。
    /// 只取每份会话记录开头那行里的版本号，不看对话内容。遇到新版就停，不用读完。
    static func onlyUsedBefore0176(env: Env, now: Date = Date()) -> Bool? {
        func newest(_ dir: String) -> [String] { FS.children(dir).sorted(by: >) }
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: now.addingTimeInterval(-Double(recentDays) * 86_400))
        let cutoff = String(format: "%04d/%02d/%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        let root = env.codexSessions[0]
        var found: Bool?
        for y in newest(root) { for m in newest(root + "/" + y) { for d in newest(root + "/" + y + "/" + m) {
            let day = y + "/" + m + "/" + d, recent = day >= cutoff
            if !recent, found != nil { return found }
            for file in newest(root + "/" + day) where file.hasSuffix(".jsonl") {
                guard let v = sessionVersion(root + "/" + day + "/" + file), let old = isBefore0176(v) else { continue }
                if !old || !recent { return old }
                found = true
            }
        } } }
        return found
    }

    static func sessionVersion(_ file: String) -> String? {
        guard let h = FileHandle(forReadingAtPath: file) else { return nil }
        defer { try? h.close() }
        guard let head = try? h.read(upToCount: 16_384) else { return nil }
        let line = String(decoding: head.prefix { $0 != 0x0A }, as: UTF8.self)
        guard let r = line.range(of: #""cli_version"\s*:\s*"[^"]+""#, options: .regularExpression) else { return nil }
        return line[r].dropLast().split(separator: "\"").last.map(String.init)
    }

    /// 看不懂的版本号返回 nil
    static func isBefore0176(_ v: String) -> Bool? {
        let n = v.split(whereSeparator: { !$0.isNumber }).prefix(2).compactMap { Int($0) }
        guard n.count == 2 else { return nil }
        return (n[0], n[1]) < (0, 176)
    }

    /// 只取这里用得到的几项简单设置，键写成「段名.键名」
    static func settings(_ toml: String) -> [String: String] {
        var out: [String: String] = [:], section = ""
        for raw in toml.components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("[") {
                section = line.hasPrefix("[[") ? "[[" : String(line.dropFirst().prefix { $0 != "]" }).trimmingCharacters(in: .whitespaces)
                continue
            }
            guard !line.hasPrefix("#"), section != "[[", let eq = line.firstIndex(of: "=") else { continue }
            let key = line[..<eq].trimmingCharacters(in: .whitespaces)
            var value = line[line.index(after: eq)...].trimmingCharacters(in: .whitespaces)
            if let q = value.first, q == "\"" || q == "'" { value = String(value.dropFirst().prefix { $0 != q }) }
            else { value = value.prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "_", with: "") }
            out[section.isEmpty ? key : section + "." + key] = value
        }
        return out
    }
}
