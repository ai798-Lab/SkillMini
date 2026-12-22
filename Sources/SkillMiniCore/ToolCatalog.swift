import Foundation

/// 一个认识的 AI 工具，以及它把 skill 放在哪。路径相对 home；`*` 匹配一层目录。
public struct KnownTool: Sendable {
    public struct Root: Sendable {
        public var path: String
        public var source: SkillSource
    }
    public var id: String
    public var name: String
    /// 对应的 App 文件名（取图标用，按顺序找第一个装了的）
    public var apps: [String]
    /// 归它名下的目录：兜底搜索时，在这些目录下找到的都算它的
    public var homes: [String]
    public var roots: [Root]
    /// 非中文界面里显示的名字
    public var latin: String?
    /// 官方文档或社区适配表写明会读 ~/.agents/skills
    public var readsShared: Bool

    init(_ id: String, _ name: String, apps: [String] = [], homes: [String], personal: [String] = [],
         bundled: [String] = [], synced: [String] = [], shared: Bool = false, latin: String? = nil) {
        self.latin = latin
        self.id = id; self.name = name; self.apps = apps; self.homes = homes; self.readsShared = shared
        roots = personal.map { Root(path: $0, source: .personal) } + bundled.map { Root(path: $0, source: .bundled) }
            + synced.map { Root(path: $0, source: .synced) }
    }
}

/// 目录表。Claude Code 和 Codex 的扫描在 Scanner 里（有插件、开关等专门规则），这里只登记名字和归属。
/// 来源：反重力 https://antigravity.google/docs/skills ；其余见 vercel-labs/skills 的 docs/agents.md 和本机实测（2026-12-22）。
public enum ToolCatalog {
    static let lib = "Library/Application Support/"

    public static let all: [KnownTool] = [
        KnownTool("claude", "Claude", apps: [], homes: [".claude"]),
        KnownTool("codex", "Codex", apps: ["Codex.app", "ChatGPT.app"], homes: [".codex", lib + "Codex"], shared: true),
        KnownTool("antigravity", "Antigravity", apps: ["Antigravity.app"],
                  homes: [".gemini/config", ".gemini/antigravity", ".gemini/antigravity-cli", ".antigravity", lib + "Antigravity"],
                  personal: [".gemini/config/skills", ".gemini/antigravity/skills", ".gemini/antigravity-cli/skills"],
                  bundled: [".gemini/config/plugins/*/skills"], shared: true),
        KnownTool("gemini-cli", "Gemini CLI", homes: [".gemini"], personal: [".gemini/skills"], shared: true),
        KnownTool("claude-desktop", "Claude 桌面版", apps: ["Claude.app"], homes: [lib + "Claude", lib + "Claude-3p"],
                  synced: [lib + "Claude/local-agent-mode-sessions/skills-plugin/*/*/skills",
                           lib + "Claude-3p/local-agent-mode-sessions/skills-plugin/*/*/skills",
                           lib + "Claude/local-agent-mode-sessions/*/*/rpm/*/skills"]),
        KnownTool("cursor", "Cursor", apps: ["Cursor.app"], homes: [".cursor", lib + "Cursor"],
                  personal: [".cursor/skills"], bundled: [".cursor/skills-cursor"], shared: true),
        KnownTool("trae", "Trae", apps: ["Trae.app"], homes: [".trae", lib + "Trae"],
                  personal: [".trae/skills"], bundled: [".trae/builtin/*/skills", ".trae/builtin/*/*/skills"]),
        KnownTool("trae-cn", "Trae CN", apps: ["Trae CN.app", "TRAE SOLO CN.app"], homes: [".trae-cn", lib + "Trae CN"],
                  personal: [".trae-cn/skills"],
                  bundled: [".trae-cn/builtin_skills", ".trae-cn/builtin/*/skills", ".trae-cn/builtin/*/*/skills"]),
        KnownTool("kimi-code", "Kimi Code", apps: ["Kimi Code.app"], homes: [".kimi-code", ".kimi"],
                  personal: [".kimi-code/skills", ".kimi/skills"], bundled: [".kimi-code/plugins/managed/*/skills"], shared: true),
        KnownTool("kimi-desktop", "Kimi", apps: ["Kimi.app"], homes: [lib + "kimi-desktop"],
                  bundled: [lib + "kimi-desktop/daimon-share/daimon/skills",
                            lib + "kimi-desktop/daimon-share/daimon/plugin-packages/*/skills"]),
        KnownTool("zcode", "ZCode", apps: ["ZCode.app"], homes: [".zcode", lib + "ZCode"], personal: [".zcode/skills"], shared: true),
        KnownTool("kiro", "Kiro", apps: ["Kiro.app"], homes: [".kiro", lib + "Kiro"], personal: [".kiro/skills"], shared: true),
        KnownTool("qwen-code", "Qwen Code", homes: [".qwen"], personal: [".qwen/skills"], shared: true),
        KnownTool("qianwen", "千问", apps: ["Qianwen.app", "千问.app"], homes: [lib + "Qianwen"], bundled: [lib + "Qianwen/qwen-agent/*/skills"], latin: "Qianwen"),
        KnownTool("copilot", "GitHub Copilot", homes: [".copilot"], personal: [".copilot/skills"], shared: true),
        KnownTool("vscode", "VS Code", apps: ["Visual Studio Code.app"], homes: [".vscode", lib + "Code"]),
        KnownTool("opencode", "OpenCode", apps: ["OpenCode.app"], homes: [".config/opencode", ".opencode"],
                  personal: [".config/opencode/skills"], shared: true),
        KnownTool("windsurf", "Windsurf", apps: ["Windsurf.app"], homes: [".codeium/windsurf", ".windsurf"],
                  personal: [".codeium/windsurf/skills"], shared: true),
        KnownTool("codebuddy", "CodeBuddy", apps: ["CodeBuddy.app", "CodeBuddy CN.app"], homes: [".codebuddy", lib + "CodeBuddy"],
                  personal: [".codebuddy/skills"]),
        KnownTool("workbuddy", "WorkBuddy", apps: ["WorkBuddy.app"], homes: [".workbuddy", ".workbuddy-ai", lib + "WorkBuddy"],
                  personal: [".workbuddy/skills", ".workbuddy-ai/skills"], bundled: [".workbuddy/connectors/skills"]),
        KnownTool("qoder", "Qoder", apps: ["Qoder.app"], homes: [".qoder", lib + "Qoder"], personal: [".qoder/skills"], shared: true),
        KnownTool("qoderwork", "QoderWork", apps: ["QoderWork CN.app", "QoderWork.app"], homes: [".qoderworkcn", ".qoderwork", lib + "QoderWork CN"],
                  personal: [".qoderworkcn/skills", ".qoderwork/skills"]),
        KnownTool("minimax", "MiniMax Code", apps: ["MiniMax Code.app"], homes: [".minimax", ".mavis", lib + "MiniMax Code"],
                  personal: [".minimax/skills"], bundled: [".minimax/.builtin-skills", ".mavis/.builtin-skills"], shared: true),
        KnownTool("grok", "Grok", apps: ["Grok.app"], homes: [".grok"], personal: [".grok/skills"], bundled: [".grok/bundled/skills"], shared: true),
        KnownTool("openclaw", "OpenClaw", apps: ["OpenClaw.app"], homes: [".openclaw"], personal: [".openclaw/skills"]),
        KnownTool("autoclaw", "AutoClaw", apps: ["AutoClaw.app"], homes: [".openclaw-autoclaw", lib + "autoclaw"],
                  personal: [".openclaw-autoclaw/skills"],
                  bundled: [lib + "autoclaw/embedded-gateway-runtime/*/gateway/openclaw/skills"]),
        KnownTool("qclaw", "QClaw", apps: ["QClaw.app"], homes: [".qclaw", lib + "QClaw"], personal: [".qclaw/skills"],
                  bundled: [lib + "QClaw/openclaw/config/skills", lib + "QClaw/openclaw/node_modules/openclaw/skills"]),
        KnownTool("zopc", "ZOPC", apps: ["ZOPC.app"], homes: [lib + "ZOPC"], bundled: [lib + "ZOPC/mcode-data/.builtin-skills"]),
        KnownTool("doubao", "豆包", apps: ["Doubao.app", "豆包.app"], homes: ["Doubao", lib + "Doubao"],
                  bundled: [lib + "Doubao/Default/.doubao/agent_mode/workspace/.skills"], latin: "Doubao"),
        KnownTool("lark", "飞书", apps: ["Lark.app", "Feishu.app", "飞书.app"], homes: [lib + "LarkShell"],
                  bundled: [lib + "LarkShell/aha/users/*/doubao/.doubao/agent_mode/workspace/.skills"], latin: "Feishu"),
        KnownTool("dreamina", "即梦", apps: ["即梦 AI.app"], homes: [".dreamina_agent", ".dreamina_cli"], personal: [".dreamina_agent/skills"], latin: "Jimeng"),
        KnownTool("jianying", "剪映", apps: ["VideoFusion-macOS.app"], homes: [".jianying"], personal: [".jianying/skills"], latin: "Jianying"),
        KnownTool("cc-switch", "CC Switch", apps: ["CC Switch.app"], homes: [".cc-switch"], personal: [".cc-switch/skills"]),
    ]
    public static let byID: [String: KnownTool] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })

    /// 可以往回收站移的目录：表里登记的个人目录，或形如 ~/.xxx/skills、~/.config/xxx/skills 的
    static func isPersonalRoot(_ root: String, home: String) -> Bool {
        guard root.hasPrefix(home + "/") else { return false }
        let rel = String(root.dropFirst(home.count + 1))
        if let hit = all.lazy.flatMap(\.roots).first(where: { $0.path == rel }) { return hit.source == .personal }
        let c = rel.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard c.last == "skills", c.allSatisfy({ !$0.isEmpty && $0 != ".." && $0 != "." }) else { return false }
        if c.count == 2 { return c[0].hasPrefix(".") && ![".claude", ".codex", ".agents", ".Trash"].contains(c[0]) }
        return c.count == 3 && c[0] == ".config"
    }

    /// 深度查找的范围（相对主目录）：系统把它们当受保护位置，要「完全磁盘访问」
    public static let deepFolders = [("Documents", "Documents"), ("Desktop", "Desktop"), ("Downloads", "Downloads"), ("Library/Mobile Documents/com~apple~CloudDocs", "iCloud")]

    /// 一个绝对路径归哪个工具；认不出就从路径推断名字
    static func owner(of path: String, env: Env) -> Tool {
        for dir in env.applicationDirs where path.hasPrefix(dir + "/") {
            let parts = path.dropFirst(dir.count + 1).split(separator: "/").map(String.init)
            let app = parts.first { $0.hasSuffix(".app") } ?? parts.first ?? ""
            if let k = all.first(where: { $0.apps.contains(app) }) { return Tool(rawValue: k.id) }
            return .other(app.hasSuffix(".app") ? String(app.dropLast(4)) : app)
        }
        guard path.hasPrefix(env.home + "/") else { return .other((path as NSString).lastPathComponent) }
        let rel = String(path.dropFirst(env.home.count + 1))
        for (dir, name) in deepFolders where rel == dir || rel.hasPrefix(dir + "/") { return .folder(name) }
        var best: (Int, String)?
        for k in all { for h in k.homes where rel == h || rel.hasPrefix(h + "/") {
            if h.count > best?.0 ?? 0 { best = (h.count, k.id) }
        } }
        if let best { return Tool(rawValue: best.1) }
        var c = rel.split(separator: "/").map(String.init)
        if rel.hasPrefix(lib) { c.removeFirst(2) } else if c.first == ".config", c.count > 1 { c.removeFirst() }
        else if c.count > 2, c[0] == ".local", c[1] == "share" { c.removeFirst(2) }
        let n = c.first ?? rel
        return .other(n.hasPrefix(".") ? String(n.dropFirst()) : n)
    }
}

/// 用户在「已忽略的位置」里点了「算进来」的目录
public enum IncludedLocations {
    public static func load(env: Env) -> Set<String> {
        Set(FileManager.default.contents(atPath: env.includedFile).flatMap { try? JSONDecoder().decode([String].self, from: $0) } ?? [])
    }
    public static func save(_ s: Set<String>, env: Env) throws {
        try FS.mkdirp(env.appSupport)
        try JSONEncoder().encode(s.sorted()).write(to: URL(fileURLWithPath: env.includedFile), options: .atomic)
    }
}

/// 用户手动添加的文件夹
public struct CustomFolder: Codable, Sendable, Hashable {
    public var path: String
    public var name: String
    public init(path: String, name: String) { self.path = path; self.name = name }
}

public enum CustomFolders {
    public static func load(env: Env) -> [CustomFolder] {
        FileManager.default.contents(atPath: env.customFolders).flatMap { try? JSONDecoder().decode([CustomFolder].self, from: $0) } ?? []
    }
    public static func save(_ list: [CustomFolder], env: Env) throws {
        try FS.mkdirp(env.appSupport)
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted]
        try e.encode(list).write(to: URL(fileURLWithPath: env.customFolders), options: .atomic)
    }
}
