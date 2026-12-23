import Foundation

/// AI 工具。数量不固定：认识的查 ToolCatalog，不认识的 id 是 "other:<名字>"。
/// 存盘时仍是一个字符串（"claude" / "codex"），和旧版回收站、撤销记录兼容。
public struct Tool: RawRepresentable, Codable, Hashable, Sendable {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let claude = Tool(rawValue: "claude")
    public static let codex = Tool(rawValue: "codex")
    public static let antigravity = Tool(rawValue: "antigravity")
    public static func other(_ name: String) -> Tool { Tool(rawValue: "other:" + name) }

    /// 知道额度规则、有官方开关、能统计调用次数的工具；只有它们打总分
    public static let scored: [Tool] = [.claude, .codex]
    public var isScored: Bool { Self.scored.contains(self) }
    /// 体检页会给分的：除了上面两个，还有公开了额度的 Antigravity（没有调用记录，不进合并总分）
    public static let rated: [Tool] = scored + [.antigravity]
    public var isRated: Bool { Self.rated.contains(self) }
    /// 深度查找在文稿、桌面等文件夹里找到的，不属于哪个工具
    public static func folder(_ name: String) -> Tool { Tool(rawValue: "folder:" + name) }
    public var isFolder: Bool { rawValue.hasPrefix("folder:") }
    public var isKnown: Bool { ToolCatalog.byID[rawValue] != nil || isFolder }

    public var label: String {
        switch self {
        case .claude: return "Claude"
        case .codex: return "Codex"
        default:
            if rawValue == "claude-desktop" { return L("Claude 桌面版") }
            // 国内产品在非中文界面里显示拼音或英文名
            if let k = ToolCatalog.byID[rawValue] { return Loc.lang.hasPrefix("zh") ? k.name : k.latin ?? k.name }
            switch rawValue {
            case "folder:Documents": return L("文稿文件夹")
            case "folder:Desktop": return L("桌面文件夹")
            case "folder:Downloads": return L("下载文件夹")
            case "folder:iCloud": return L("iCloud 云盘")
            default: break
            }
            return rawValue.hasPrefix("other:") ? String(rawValue.dropFirst(6)) : rawValue
        }
    }
    public var fullName: String { self == .claude ? "Claude Code" : label }
}

/// skill 从哪来
public enum SkillSource: String, Codable, Sendable {
    case personal   // ~/.claude/skills、~/.codex/skills
    case agents     // ~/.agents/skills（Codex 读取）
    case plugin     // 插件自带
    case system     // Codex 内置 .system
    case project    // 项目级 <项目>/.claude/skills
    case bundled    // 应用或工具自带
    case synced     // 账号同步到本机的
    case folder     // 深度查找在文稿、桌面等处找到的，只看不动

    public var label: String {
        switch self {
        case .personal: return L("个人")
        case .agents: return L("个人（.agents 目录）")
        case .plugin: return L("插件")
        case .system: return L("内置")
        case .project: return L("项目")
        case .bundled: return L("自带")
        case .synced: return L("账号同步")
        case .folder: return L("文件夹")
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

    /// 所在目录不归 Skill Mini 管（例如整个目录是指向别处的快捷方式），只看不动
    public var readOnly = false
    /// Claude / Codex 的整个 Skill 目录是指向别处的快捷方式：开关照常能用，但移走会动到别处的原文件，所以不给移
    public var rootLinked = false
    /// false：Skill 自己声明不让 AI 主动调用（Codex 的 allow_implicit_invocation），不进清单，只能点名用
    public var listed = true
    /// 除 tool 以外，还有哪些工具也读这个目录（共享目录 ~/.agents/skills）
    public var sharedWith: [Tool] = []

    public var isActive: Bool { state == .enabled }
    /// 「我装的」：自己装的、插件里的、项目里的；工具自带和账号同步来的不算
    public var isOwn: Bool { source != .bundled && source != .synced && source != .system }
    public var canDelete: Bool { !readOnly && !rootLinked && (source == .personal || source == .agents) }
    /// 只有 Claude Code 和 Codex 有官方开关
    public var canToggle: Bool { !readOnly && tool.isScored && ![.bundled, .synced, .folder].contains(source) }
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
    public func forTool(_ t: Tool) -> ToolUsage { t == .claude ? claude : t == .codex ? codex : ToolUsage() }
    public var last90: Int { claude.last90 + codex.last90 }
    public var total: Int { claude.total + codex.total }
    public var last: Date? { [claude.last, codex.last].compactMap { $0 }.max() }
}
