import Foundation

/// 停用区 / 回收站里每一项旁边放的说明文件
public struct ParkedMeta: Codable, Sendable, Hashable {
    public var originalPath: String
    public var tool: Tool
    public var source: SkillSource
    public var project: String?
    public var name: String
    public var at: Date
    public init(originalPath: String, tool: Tool, source: SkillSource, project: String?, name: String, at: Date) {
        self.originalPath = originalPath; self.tool = tool; self.source = source
        self.project = project; self.name = name; self.at = at
    }
}

public struct TrashEntry: Identifiable, Sendable, Hashable {
    public var id: String { folder }
    public var folder: String       // 回收站/<id>
    public var itemPath: String     // 回收站/<id>/<dirName>
    public var meta: ParkedMetaBox
}

/// Hashable 包装（ParkedMeta 里有 Date，直接 Hashable 也行，这里图省事）
public struct ParkedMetaBox: Sendable, Hashable {
    public var originalPath: String
    public var tool: Tool
    public var source: SkillSource
    public var name: String
    public var at: Date
}

public final class Scanner: @unchecked Sendable {
    public let env: Env
    public init(env: Env) { self.env = env }

    public func scanAll() -> [SkillItem] {
        var out: [SkillItem] = []
        let managed = arkcliManaged()

        // 个人
        for c in FS.children(env.claudeSkills) {
            if let s = item(dir: env.claudeSkills + "/" + c, tool: .claude, source: .personal, managed: managed[c]) { out.append(s) }
        }
        for c in FS.children(env.codexSkills) {
            if let s = item(dir: env.codexSkills + "/" + c, tool: .codex, source: .personal, managed: nil) { out.append(s) }
        }
        for c in FS.children(env.codexSkills + "/.system") {
            if let s = item(dir: env.codexSkills + "/.system/" + c, tool: .codex, source: .system, managed: nil) { out.append(s) }
        }
        for c in FS.children(env.agentsSkills) {
            if let s = item(dir: env.agentsSkills + "/" + c, tool: .codex, source: .agents, managed: managed[c]) { out.append(s) }
        }
        // Claude 插件
        let enabled = PluginConfig.claudeEnabledPlugins(env: env)
        for (key, path) in claudePluginInstalls() {
            let on = enabled[key] ?? false
            for c in FS.children(path + "/skills") {
                if var s = item(dir: path + "/skills/" + c, tool: .claude, source: .plugin, managed: nil) {
                    s.plugin = key; s.state = on ? .enabled : .pluginOff
                    out.append(s)
                }
            }
        }
        // Codex 插件（config.toml 里登记过的）
        for (key, on) in PluginConfig.codexLoadedPlugins(env: env) {
            guard let dir = codexPluginDir(key) else { continue }
            for c in FS.children(dir + "/skills") {
                if var s = item(dir: dir + "/skills/" + c, tool: .codex, source: .plugin, managed: nil) {
                    s.plugin = key; s.state = on ? .enabled : .pluginOff
                    out.append(s)
                }
            }
        }
        // Codex 从云端装的插件：只显示和计数，不给开关
        for key in PluginConfig.codexRemotePlugins(env: env) {
            guard let dir = codexPluginDir(key) else { continue }
            for c in FS.children(dir + "/skills") {
                if var s = item(dir: dir + "/skills/" + c, tool: .codex, source: .plugin, managed: nil) {
                    s.plugin = key; s.readOnly = true
                    out.append(s)
                }
            }
        }
        for i in out.indices where out[i].tool == .codex { out[i].listed = !Self.namedOnly(out[i].path) }
        // Claude 项目级
        for p in discoverClaudeProjects() {
            let root = p + "/.claude/skills"
            for c in FS.children(root) {
                if var s = item(dir: root + "/" + c, tool: .claude, source: .project, managed: nil) {
                    s.project = p; out.append(s)
                }
            }
        }
        // 整个目录是快捷方式的：里面看着是普通文件夹，其实是别处的原文件
        for root in [env.claudeSkills, env.codexSkills, env.agentsSkills] where FS.isSymlink(root) {
            for i in out.indices where (out[i].path as NSString).deletingLastPathComponent == root { out[i].rootLinked = true }
        }
        // 官方停用开关
        let overrides = SkillToggles.claudeOverrides(env: env)
        let rules = SkillToggles.codexRules(env: env)
        for i in out.indices where out[i].source != .plugin {
            switch out[i].tool {
            case .claude:
                // 只认文件夹名：按 name 写的记录 Claude 不理会，不能显示成已停用
                if let v = overrides[out[i].dirName] {
                    out[i].overrideValue = v
                    if v == "off" || v == "user-invocable-only" { out[i].state = .disabled }
                }
            case .codex:
                if SkillToggles.codexDisabled(rules: rules, skillMd: out[i].path + "/SKILL.md", name: out[i].name) {
                    out[i].state = .disabled
                }
            default: break
            }
        }
        return out.sorted { a, b in
            if a.name.lowercased() != b.name.lowercased() { return a.name.lowercased() < b.name.lowercased() }
            return a.tool.rawValue < b.tool.rawValue
        }
    }

    public func scanTrash() -> [TrashEntry] {
        FS.children(env.trashRoot).compactMap { id in
            let folder = env.trashRoot + "/" + id
            guard let m = Self.readMeta(folder) else { return nil }
            let dirName = (m.originalPath as NSString).lastPathComponent
            return TrashEntry(folder: folder, itemPath: folder + "/" + dirName,
                              meta: ParkedMetaBox(originalPath: m.originalPath, tool: m.tool, source: m.source, name: m.name, at: m.at))
        }.sorted { $0.meta.at > $1.meta.at }
    }

    static func readMeta(_ folder: String) -> ParkedMeta? {
        guard let d = FileManager.default.contents(atPath: folder + "/meta.json") else { return nil }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(ParkedMeta.self, from: d)
    }

    // MARK: - 单个目录 → SkillItem

    func item(dir: String, tool: Tool, source: SkillSource, managed: String?) -> SkillItem? {
        let link = FS.isSymlink(dir)
        let manifest = dir + "/SKILL.md"
        let dirName = (dir as NSString).lastPathComponent
        let real = (dir as NSString).resolvingSymlinksInPath
        if link && !FS.exists(dir) {
            // 断掉的快捷方式：也列出来，方便清理
            return SkillItem(tool: tool, source: source, name: dirName, dirName: dirName, path: dir, originalPath: dir,
                             realPath: real, isSymlink: true, symlinkBroken: true, state: .enabled, plugin: nil,
                             project: nil, managedBy: managed, description: "", descBytes: 0, skillMdBytes: 0, hash: "")
        }
        guard FS.isDir(dir), let data = FileManager.default.contents(atPath: manifest) else { return nil }
        let text = String(decoding: data, as: UTF8.self)
        let fm = Frontmatter.parse(text)
        let desc = fm.description ?? ""
        return SkillItem(tool: tool, source: source, name: fm.name ?? dirName, dirName: dirName,
                         path: dir, originalPath: dir, realPath: real, isSymlink: link, symlinkBroken: false,
                         state: .enabled, plugin: nil, project: nil, managedBy: managed,
                         description: desc, descBytes: desc.utf8.count, skillMdBytes: data.count,
                         hash: Frontmatter.sha16(data))
    }

    /// Codex 的 agents/openai.yaml 里写了 allow_implicit_invocation: false
    static func namedOnly(_ dir: String) -> Bool {
        guard let t = FS.read(dir + "/agents/openai.yaml") else { return false }
        return t.range(of: #"(?m)^\s*allow_implicit_invocation:\s*false\b"#, options: .regularExpression) != nil
    }

    // MARK: - arkcli 等外部工具托管清单

    func arkcliManaged() -> [String: String] {
        var out: [String: String] = [:]
        for root in [env.claudeSkills, env.agentsSkills] {
            let p = root + "/.arkcli-managed-skills.json"
            guard let d = FileManager.default.contents(atPath: p),
                  let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { continue }
            let owner = (j["owner"] as? String) ?? "arkcli"
            for k in ((j["skills"] as? [String: Any]) ?? [:]).keys { out[k] = owner }
        }
        return out
    }

    // MARK: - 插件路径

    func claudePluginInstalls() -> [(String, String)] {
        guard let d = FileManager.default.contents(atPath: env.claudeInstalledPlugins),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
              let plugins = j["plugins"] as? [String: Any] else { return [] }
        var out: [(String, String)] = []
        for (key, v) in plugins.sorted(by: { $0.key < $1.key }) {
            guard let arr = v as? [[String: Any]] else { continue }
            // 同一插件多条安装记录时取最后一条
            if let path = arr.last?["installPath"] as? String { out.append((key, path)) }
        }
        return out
    }

    func codexPluginDir(_ key: String) -> String? {
        let parts = key.split(separator: "@", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        let base = env.codexPluginCache + "/" + parts[1] + "/" + parts[0]
        let versions = FS.children(base)
        let fm = FileManager.default
        let newest = versions.max { a, b in
            let ma = (try? fm.attributesOfItem(atPath: base + "/" + a)[.modificationDate] as? Date) ?? .distantPast
            let mb = (try? fm.attributesOfItem(atPath: base + "/" + b)[.modificationDate] as? Date) ?? .distantPast
            return ma < mb
        }
        return newest.map { base + "/" + $0 }
    }

    // MARK: - Claude 项目发现（从会话记录读真实 cwd）

    public func discoverClaudeProjects() -> [String] {
        var found = Set<String>()
        for name in FS.children(env.claudeProjects) {
            guard let cwd = Self.cwdFromSessions(env.claudeProjects + "/" + name),
                  cwd != env.home, FS.isDir(cwd + "/.claude/skills") else { continue }
            found.insert(cwd)
        }
        return found.sorted()
    }

    static func cwdFromSessions(_ dir: String) -> String? {
        let fm = FileManager.default
        let files = FS.children(dir).filter { $0.hasSuffix(".jsonl") }
        let dated = files.map { f -> (String, Date) in
            let p = dir + "/" + f
            return (p, (try? fm.attributesOfItem(atPath: p)[.modificationDate] as? Date) ?? .distantPast)
        }.sorted { $0.1 > $1.1 }
        for (p, _) in dated.prefix(3) {
            guard let h = FileHandle(forReadingAtPath: p), let data = try? h.read(upToCount: 65536) else { continue }
            try? h.close()
            let text = String(decoding: data, as: UTF8.self)
            if let r = text.range(of: #""cwd":"([^"]+)""#, options: .regularExpression) {
                let m = String(text[r]).dropFirst(7).dropLast(1)
                if !m.isEmpty { return String(m) }
            }
        }
        return nil
    }
}
