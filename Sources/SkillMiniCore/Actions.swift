import Foundation

/// 一个可撤销的原子操作
public enum SkillOperation: Codable, Sendable, Hashable {
    /// 把 original 处的 skill 挪进回收站 folder/<dirName>
    case trash(original: String, folder: String, meta: ParkedMeta)
    /// 从回收站 folder 挪回 original
    case restore(original: String, folder: String, meta: ParkedMeta)
    /// Claude skillOverrides 某个文件夹名（旧记录里可能是 Skill 名）：from/to 为 nil 表示没有这条
    case claudeOverride(name: String, from: String?, to: String?)
    /// Codex [[skills.config]] 针对某个 SKILL.md：nil 表示没有规则
    case codexSkill(skillMd: String, from: Bool?, to: Bool?)
    /// 插件整体开关
    case plugin(tool: Tool, key: String, from: Bool, to: Bool)
}

public struct OperationBatch: Codable, Sendable, Identifiable, Hashable {
    public var id: UUID
    public var title: String
    public var at: Date
    public var ops: [SkillOperation]
    public var undone: Bool
}

/// 停用 / 启用（官方开关）、删除（进 Skill Mini 回收站）、恢复、撤销。
/// 除「清空回收站」外从不真正删除文件。快捷方式只挪动链接本身，不碰真身。
public final class Actions: @unchecked Sendable {
    public let env: Env
    public init(env: Env) { self.env = env }

    // MARK: - 停用 / 启用

    public func disable(_ s: SkillItem) throws -> SkillOperation {
        try setEnabled(s, false)
    }

    public func enable(_ s: SkillItem) throws -> SkillOperation {
        try setEnabled(s, true)
    }

    func setEnabled(_ s: SkillItem, _ on: Bool) throws -> SkillOperation {
        guard s.canToggle else { throw SkillError.message(L("%@ 没有单个 Skill 的开关，Skill Mini 没有动它", s.tool.label)) }
        if s.source == .plugin {
            guard let key = s.plugin else { throw SkillError.message(L("找不到这个 Skill 所属的插件，可能已经被卸载了。重新扫描一次再试")) }
            return try setPlugin(tool: s.tool, key: key, enabled: on)
        }
        switch s.tool {
        case .claude:
            // Claude 按文件夹名认，不看 SKILL.md 里的 name（两者可以不同）
            let before = SkillToggles.claudeOverrides(env: env)[s.dirName]
            let after: String? = on ? nil : "off"
            try SkillToggles.setClaudeOverride(env: env, name: s.dirName, value: after)
            return .claudeOverride(name: s.dirName, from: before, to: after)
        case .codex:
            let md = s.path + "/SKILL.md"
            let before = SkillToggles.codexRules(env: env).last { $0.path == md }?.enabled
            let after: Bool? = on ? nil : false
            try SkillToggles.setCodexSkill(env: env, skillMd: md, enabled: after)
            // 如果还有按 name 的停用规则，删掉 path 规则也不够，显式写 true
            if on, SkillToggles.codexDisabled(rules: SkillToggles.codexRules(env: env), skillMd: md, name: s.name) {
                try SkillToggles.setCodexSkill(env: env, skillMd: md, enabled: true)
                return .codexSkill(skillMd: md, from: before, to: true)
            }
            return .codexSkill(skillMd: md, from: before, to: after)
        default:
            throw SkillError.message(L("%@ 没有单个 Skill 的开关，Skill Mini 没有动它", s.tool.label))
        }
    }

    // MARK: - 删除 / 恢复

    public func delete(_ s: SkillItem) throws -> SkillOperation {
        guard s.canDelete else {
            throw SkillError.message(s.source == .plugin ? L("插件里的 Skill 不能单独移走，可以停用整个插件")
                                     : s.canToggle ? L("「%@」不能移到回收站，只能停用", s.name)
                                     : L("「%@」是 %@ 自带或同步来的，只能查看", s.name, s.tool.label))
        }
        // 扫描之后目录可能换成了快捷方式，动手前再看一眼（恢复不受限，旧版移走的还能放回去）
        guard !FS.isSymlink((s.path as NSString).deletingLastPathComponent) else {
            throw SkillError.message(L("「%@」不能移到回收站，只能停用", s.name))
        }
        guard isAllowedSkillPath(s.path) else { throw SkillError.message(L("为了安全，Skill Mini 不动这个位置的文件：%@", s.path)) }
        let f = DateFormatter(); f.dateFormat = "yyyyMMdd-HHmmss"
        let folder = env.trashRoot + "/" + f.string(from: Date()) + "-" + String(UUID().uuidString.prefix(6))
        let meta = ParkedMeta(originalPath: s.path, tool: s.tool, source: s.source, project: s.project, name: s.name, at: Date())
        try doTrash(original: s.path, folder: folder, meta: meta)
        // 删了的 skill 不再需要停用规则，但保留也无害；为了撤销简单，这里不动配置
        return .trash(original: s.path, folder: folder, meta: meta)
    }

    public func restore(_ t: TrashEntry) throws -> SkillOperation {
        guard let meta = Scanner.readMeta(t.folder) else { throw SkillError.message(L("回收站里这一条的记录坏了，没法自动恢复")) }
        try doRestore(original: meta.originalPath, folder: t.folder)
        return .restore(original: meta.originalPath, folder: t.folder, meta: meta)
    }

    /// 彻底删除（不可撤销）
    public func purge(_ t: TrashEntry) throws {
        guard t.folder.hasPrefix(env.trashRoot + "/") else { throw SkillError.message(L("这个位置不对劲，Skill Mini 没有动它。重新扫描一次再试")) }
        try FileManager.default.removeItem(atPath: t.folder)
    }

    @discardableResult
    public func purgeExpired(days: Int = 30, now: Date = Date()) -> Int {
        var n = 0
        for t in Scanner(env: env).scanTrash() where now.timeIntervalSince(t.meta.at) > Double(days) * 86400 {
            if (try? purge(t)) != nil { n += 1 }
        }
        return n
    }

    func doTrash(original: String, folder: String, meta: ParkedMeta) throws {
        guard isAllowedSkillPath(original) else { throw SkillError.message(L("为了安全，Skill Mini 不动这个位置的文件：%@", original)) }
        guard FS.lexists(original) else { throw SkillError.message(L("找不到 %@", original)) }
        try FS.mkdirp(folder)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.prettyPrinted]
        try enc.encode(meta).write(to: URL(fileURLWithPath: folder + "/meta.json"))
        let dst = folder + "/" + (original as NSString).lastPathComponent
        do { try FileManager.default.moveItem(atPath: original, toPath: dst) }
        catch { try? FileManager.default.removeItem(atPath: folder); throw error }
    }

    func doRestore(original: String, folder: String) throws {
        guard folder.hasPrefix(env.trashRoot + "/") else { throw SkillError.message(L("回收站里这一条的位置不对劲，Skill Mini 没有动它")) }
        guard isAllowedSkillPath(original) else { throw SkillError.message(L("为了安全，Skill Mini 不往这个位置恢复：%@", original)) }
        let item = folder + "/" + (original as NSString).lastPathComponent
        guard FS.lexists(item) else { throw SkillError.message(L("回收站里找不到这个 Skill")) }
        if FS.lexists(original) { throw SkillError.message(L("原来的位置已经有一个同名 Skill。先把那个停用或移走，再恢复这个")) }
        try FS.mkdirp((original as NSString).deletingLastPathComponent)
        try FileManager.default.moveItem(atPath: item, toPath: original)
        try? FileManager.default.removeItem(atPath: folder)
    }

    // MARK: - 批量 + 撤销

    public func runBatch(title: String, items: [SkillItem], _ act: (SkillItem) throws -> SkillOperation) -> (OperationBatch, [String]) {
        var ops: [SkillOperation] = []
        var errors: [String] = []
        var donePlugins = Set<String>()
        for s in items {
            if s.source == .plugin, let k = s.plugin {
                if donePlugins.contains(k) { continue }
                donePlugins.insert(k)
            }
            do { ops.append(try act(s)) } catch { errors.append(L("%@：%@", s.name, error.localizedDescription)) }
        }
        let b = OperationBatch(id: UUID(), title: title, at: Date(), ops: ops, undone: false)
        if !ops.isEmpty { appendLog(b) }
        return (b, errors)
    }

    @discardableResult
    public func record(title: String, ops: [SkillOperation]) -> OperationBatch {
        let b = OperationBatch(id: UUID(), title: title, at: Date(), ops: ops, undone: false)
        appendLog(b)
        return b
    }

    public func undo(_ b: OperationBatch) throws {
        var errors: [String] = []
        for op in b.ops.reversed() {
            do {
                switch op {
                case let .trash(original, folder, _):
                    try doRestore(original: original, folder: folder)
                case let .restore(original, folder, meta):
                    try doTrash(original: original, folder: folder, meta: meta)
                case let .claudeOverride(name, from, _):
                    try SkillToggles.setClaudeOverride(env: env, name: name, value: from)
                case let .codexSkill(md, from, _):
                    try SkillToggles.setCodexSkill(env: env, skillMd: md, enabled: from)
                case let .plugin(tool, key, from, _):
                    _ = try setPlugin(tool: tool, key: key, enabled: from)
                }
            } catch { errors.append(error.localizedDescription) }
        }
        markUndone(b.id)
        if !errors.isEmpty { throw SkillError.message(L("有几个没撤销成功：") + errors.joined(separator: L("；"))) }
    }

    public func loadLog() -> [OperationBatch] {
        guard let d = FileManager.default.contents(atPath: env.operationLog) else { return [] }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        return (try? dec.decode([OperationBatch].self, from: d)) ?? []
    }

    // MARK: - 内部

    func setPlugin(tool: Tool, key: String, enabled: Bool) throws -> SkillOperation {
        guard tool.isScored else { throw SkillError.message(L("%@ 没有单个 Skill 的开关，Skill Mini 没有动它", tool.label)) }
        let before: Bool
        if tool == .claude {
            before = PluginConfig.claudeEnabledPlugins(env: env)[key] ?? false
            try PluginConfig.setClaudePlugin(env: env, key: key, enabled: enabled)
        } else {
            before = PluginConfig.codexPlugins(env: env).first { $0.0 == key }?.1 ?? true
            try PluginConfig.setCodexPlugin(env: env, key: key, enabled: enabled)
        }
        return .plugin(tool: tool, key: key, from: before, to: enabled)
    }

    /// 只允许动 skills 根目录的直接子项
    public func isAllowedSkillPath(_ p: String) -> Bool {
        let parent = (p as NSString).deletingLastPathComponent
        let name = (p as NSString).lastPathComponent
        guard !name.isEmpty, name != ".", name != "..", !name.hasPrefix(".") else { return false }
        if [env.claudeSkills, env.codexSkills, env.agentsSkills].contains(parent) { return true }
        if parent.hasSuffix("/.claude/skills") { return true }
        // 其他工具：目录本身必须是真文件夹，防止顺着快捷方式动到别处
        guard !FS.isSymlink(parent) else { return false }
        return ToolCatalog.isPersonalRoot(parent, home: env.home) || CustomFolders.load(env: env).contains { $0.path == parent }
    }

    func appendLog(_ b: OperationBatch) {
        var log = loadLog()
        log.append(b)
        if log.count > 50 { log.removeFirst(log.count - 50) }
        saveLog(log)
    }

    func markUndone(_ id: UUID) {
        var log = loadLog()
        if let i = log.firstIndex(where: { $0.id == id }) { log[i].undone = true }
        saveLog(log)
    }

    func saveLog(_ log: [OperationBatch]) {
        try? FS.mkdirp(env.appSupport)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601; enc.outputFormatting = [.prettyPrinted]
        try? enc.encode(log).write(to: URL(fileURLWithPath: env.operationLog))
    }
}
