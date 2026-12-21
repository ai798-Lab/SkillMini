import Foundation

public enum Tool: String, Codable, CaseIterable, Sendable {
    case claude, codex
    public var label: String { self == .claude ? "Claude" : "Codex" }
}

/// skill 从哪来
public enum SkillSource: String, Codable, Sendable {
    case personal   // ~/.claude/skills、~/.codex/skills
    case agents     // ~/.agents/skills（Codex 读取）
    case plugin     // 插件自带
    case system     // Codex 内置 .system
    case project    // 项目级 <项目>/.claude/skills

    public var label: String {
        switch self {
        case .personal: return L("个人")
        case .agents: return L("个人（.agents 目录）")
        case .plugin: return L("插件")
        case .system: return L("内置")
        case .project: return L("项目")
        }
    }
}

/// 当前状态
public enum SkillState: String, Codable, Sendable {
    case enabled
    case disabled            // 官方开关已关（Claude skillOverrides / Codex skills.config）
    case pluginOff           // 所属插件整体关闭
}

public struct SkillItem: Identifiable, Hashable, Sendable {
    public var id: String { path }
    public var tool: Tool
    public var source: SkillSource
    public var name: String
    public var dirName: String
    /// 当前所在路径（停用后是停用区里的路径）
    public var path: String
    /// 停用前的原始路径（未停用时 == path）
    public var originalPath: String
    public var realPath: String
    public var isSymlink: Bool
    public var symlinkBroken: Bool
    public var state: SkillState
    public var plugin: String?
    public var project: String?
    public var managedBy: String?
    public var description: String
    public var descBytes: Int
    public var skillMdBytes: Int
    public var hash: String
    /// Claude skillOverrides 里的原值（on / name-only / user-invocable-only / off）
    public var overrideValue: String?

    public var isActive: Bool { state == .enabled }
    public var canDelete: Bool { source == .personal || source == .agents }
    public var canToggle: Bool { true }
    /// 插件 skill 只能整个插件一起开关
    public var togglesWholePlugin: Bool { source == .plugin }

    public init(tool: Tool, source: SkillSource, name: String, dirName: String, path: String,
                originalPath: String, realPath: String, isSymlink: Bool, symlinkBroken: Bool,
                state: SkillState, plugin: String?, project: String?, managedBy: String?,
                description: String, descBytes: Int, skillMdBytes: Int, hash: String) {
        self.tool = tool; self.source = source; self.name = name; self.dirName = dirName
        self.path = path; self.originalPath = originalPath; self.realPath = realPath
        self.isSymlink = isSymlink; self.symlinkBroken = symlinkBroken; self.state = state
        self.plugin = plugin; self.project = project; self.managedBy = managedBy
        self.description = description; self.descBytes = descBytes
        self.skillMdBytes = skillMdBytes; self.hash = hash
    }
}

/// 简介卡（来自 intros/<name>.md）
public struct IntroCard: Sendable, Hashable {
    public var name: String
    public var sourceHash: String
    public var type: String        // 私有资产型 / 通用方法型 / 外部工具接入型
    public var origin: String      // 自己写的 / 第三方 / arkcli 托管 / 插件自带 / 快捷方式
    public var oneLiner: String
    public var problems: [String]
    public var output: String
    public var triggers: [String]
    public var dependencies: String
    public var note: String
    public init(name: String, sourceHash: String, type: String, origin: String, oneLiner: String,
                problems: [String], output: String, triggers: [String], dependencies: String, note: String) {
        self.name = name; self.sourceHash = sourceHash; self.type = type; self.origin = origin
        self.oneLiner = oneLiner; self.problems = problems; self.output = output
        self.triggers = triggers; self.dependencies = dependencies; self.note = note
    }
}

public struct ToolUsage: Codable, Sendable, Hashable {
    public var total: Int = 0
    public var last90: Int = 0
    public var last: Date?
    public init(total: Int = 0, last90: Int = 0, last: Date? = nil) {
        self.total = total; self.last90 = last90; self.last = last
    }
}

public struct SkillUsage: Sendable, Hashable {
    public var claude = ToolUsage()
    public var codex = ToolUsage()
    public init(claude: ToolUsage = ToolUsage(), codex: ToolUsage = ToolUsage()) {
        self.claude = claude; self.codex = codex
    }
    public func forTool(_ t: Tool) -> ToolUsage { t == .claude ? claude : codex }
    public var last90: Int { claude.last90 + codex.last90 }
    public var total: Int { claude.total + codex.total }
    public var last: Date? { [claude.last, codex.last].compactMap { $0 }.max() }
}
