import Foundation

/// 所有路径都从 home 推导，测试时可指向沙盒目录。
public struct Env: Sendable {
    public var home: String
    public init(home: String = NSHomeDirectory()) { self.home = home }

    public var claudeSkills: String { home + "/.claude/skills" }
    public var claudeSettings: String { home + "/.claude/settings.json" }
    public var claudeInstalledPlugins: String { home + "/.claude/plugins/installed_plugins.json" }
    public var claudeProjects: String { home + "/.claude/projects" }
    public var codexSkills: String { home + "/.codex/skills" }
    public var codexConfig: String { home + "/.codex/config.toml" }
    public var codexModelsCache: String { home + "/.codex/models_cache.json" }
    public var codexPluginCache: String { home + "/.codex/plugins/cache" }
    public var codexSessions: [String] { [home + "/.codex/sessions", home + "/.codex/archived_sessions"] }
    public var agentsSkills: String { home + "/.agents/skills" }

    /// Skill Mini 自己的数据目录
    public var appSupport: String { home + "/Library/Application Support/SkillMini" }
    public var disabledRoot: String { appSupport + "/停用区" }
    public var trashRoot: String { appSupport + "/回收站" }
    public var stateFile: String { appSupport + "/state.json" }
    public var operationLog: String { appSupport + "/operations.json" }
    public var backups: String { appSupport + "/配置备份" }
    public var usageCache: String { appSupport + "/usage.json" }

    public var healthHistory: String { appSupport + "/health-history.json" }

    public var library: String { home + "/Library/Application Support" }
    /// 应用安装位置；沙盒 home 只看沙盒里的，不碰真机
    public var applicationDirs: [String] {
        home == NSHomeDirectory() ? ["/Applications", home + "/Applications"] : [home + "/Applications"]
    }
    public var customFolders: String { appSupport + "/custom-folders.json" }
    public var includedFile: String { appSupport + "/included-locations.json" }
    public var discoveryCache: String { appSupport + "/discovery.json" }

    public func personalRoot(_ tool: Tool) -> String { tool == .claude ? claudeSkills : codexSkills }
}

public enum FS {
    public static var fm: FileManager { FileManager.default }
    public static func exists(_ p: String) -> Bool { fm.fileExists(atPath: p) }
    public static func isDir(_ p: String) -> Bool {
        var d: ObjCBool = false
        return fm.fileExists(atPath: p, isDirectory: &d) && d.boolValue
    }
    public static func isSymlink(_ p: String) -> Bool {
        var st = stat()
        return lstat(p, &st) == 0 && (st.st_mode & S_IFMT) == S_IFLNK
    }
    /// lstat 层面是否存在（断链也算存在）
    public static func lexists(_ p: String) -> Bool {
        var st = stat()
        return lstat(p, &st) == 0
    }
    public static func children(_ dir: String) -> [String] {
        ((try? fm.contentsOfDirectory(atPath: dir)) ?? []).filter { !$0.hasPrefix(".") }.sorted()
    }
    public static func mkdirp(_ p: String) throws {
        try fm.createDirectory(atPath: p, withIntermediateDirectories: true)
    }
    public static func read(_ p: String) -> String? { try? String(contentsOfFile: p, encoding: .utf8) }
}
