import Foundation

/// 安装：GitHub / 本地文件夹 / .zip / .skill。先「准备」（拉到临时目录 + 预检），用户确认后再「安装」。
public struct InstallCandidate: Identifiable, Sendable, Hashable {
    public var id: String { path }
    public var path: String          // 临时目录里的 skill 文件夹
    public var dirName: String
    public var name: String
    public var description: String
    public var hash: String
    public var checks: [String]      // 预检提示（人话）
    public var blocking: [Tool: String] // 某个目标装不了的原因
    public var duplicate = false        // 已经装过同一个或同名的（界面显示「重复」标签用，不再靠匹配文字）
}

public struct PreparedInstall: Sendable {
    public var label: String
    public var tempRoot: String?
    public var candidates: [InstallCandidate]
}

public final class Installer: @unchecked Sendable {
    public let env: Env
    public init(env: Env) { self.env = env }

    /// Codex 新装的 skill 放官方用户目录 ~/.agents/skills
    public func targetRoot(_ t: Tool) -> String { t == .claude ? env.claudeSkills : env.agentsSkills }

    // MARK: 准备

    public func prepare(input raw: String, installed: [SkillItem]) throws -> PreparedInstall {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let expanded = (input as NSString).expandingTildeInPath
        let tmp = NSTemporaryDirectory() + "skillmini-\(UUID().uuidString)"
        if FS.exists(expanded) {
            let lower = expanded.lowercased()
            if lower.hasSuffix(".zip") || lower.hasSuffix(".skill") {
                try FS.mkdirp(tmp)
                try run("/usr/bin/ditto", ["-x", "-k", expanded, tmp], timeout: 60)
                return PreparedInstall(label: (expanded as NSString).lastPathComponent, tempRoot: tmp,
                                       candidates: try candidates(under: tmp, installed: installed))
            }
            guard FS.isDir(expanded) else { throw SkillError.message(L("只支持文件夹、.zip、.skill")) }
            return PreparedInstall(label: (expanded as NSString).lastPathComponent, tempRoot: nil,
                                   candidates: try candidates(under: expanded, installed: installed))
        }
        guard let spec = Self.parseRepoSpec(input) else {
            throw SkillError.message(L("没认出来：请填 GitHub 地址（owner/repo 或完整链接），或选择本地文件夹 / zip"))
        }
        var args = ["-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=30", "clone", "--depth", "1"]
        if let b = spec.branch { args += ["--branch", b, "--single-branch"] }
        args += ["--", "https://github.com/\(spec.owner)/\(spec.repo).git", tmp]
        do { try run("/usr/bin/git", args, timeout: 90) }
        catch { try? FileManager.default.removeItem(atPath: tmp); throw SkillError.message(L("没下载下来：地址不对、仓库是私有的，或者网络不通。检查地址后再试")) }
        let root = spec.subpath.isEmpty ? tmp : tmp + "/" + spec.subpath
        return PreparedInstall(label: "\(spec.owner)/\(spec.repo)", tempRoot: tmp,
                               candidates: try candidates(under: root, installed: installed))
    }

    func candidates(under root: String, installed: [SkillItem]) throws -> [InstallCandidate] {
        let dirs = Self.findSkillDirs(under: root)
        guard !dirs.isEmpty else { throw SkillError.message(L("这里面没有 SKILL.md，不是一个 Skill。换一个文件夹试试")) }
        return dirs.map { dir in
            let data = FileManager.default.contents(atPath: dir + "/SKILL.md") ?? Data()
            let fm = Frontmatter.parse(String(decoding: data, as: UTF8.self))
            let dirName = (dir as NSString).lastPathComponent
            let name = fm.name ?? dirName
            let desc = fm.description ?? ""
            let hash = Frontmatter.sha16(data)
            var checks: [String] = []
            var dup = false
            var blocking: [Tool: String] = [:]
            if !Self.isSafeSource(dir) { for t in Tool.allCases { blocking[t] = L("文件夹里有快捷方式（符号链接），为安全起见不安装") } }
            if desc.isEmpty { checks.append(L("没有描述：装上后 AI 不知道什么时候用它")) }
            if desc.count > HealthCheck.claudePerEntryCap { checks.append(L("描述 %@ 字符，超过 Claude 单条 1,536 上限，会被截断", desc.count)) }
            else if desc.count > HealthCheck.longThreshold { checks.append(L("描述 %@ 字符，偏长，会多占清单额度", desc.count)) }
            for t in Tool.allCases {
                if FS.lexists(targetRoot(t) + "/" + dirName) { blocking[t] = blocking[t] ?? L("已经有同名文件夹「%@」", dirName) }
                let same = installed.filter { $0.tool == t && $0.hash == hash }
                if same.first != nil || installed.contains(where: { $0.tool == t && $0.name == name }) { dup = true }
                if let s = same.first { checks.append(L("%@ 里已经装了一模一样的「%@」", t.label, s.name)) }
                else if let s = installed.first(where: { $0.tool == t && $0.name == name }) {
                    checks.append(L("%@ 里已有同名 Skill（%@），内容不同，装了会重复", t.label, s.source.label))
                }
            }
            return InstallCandidate(path: dir, dirName: dirName, name: name, description: desc, hash: hash,
                                    checks: checks, blocking: blocking, duplicate: dup)
        }
    }

    // MARK: 安装

    /// 返回成功装上的目标路径（用于撤销：撤销 = 删进回收站）
    public func install(_ c: InstallCandidate, to tools: [Tool]) -> (installed: [String], errors: [String]) {
        var ok: [String] = [], errs: [String] = []
        for t in tools {
            if let why = c.blocking[t] { errs.append(L("%@：%@", t.label, why)); continue }
            let root = targetRoot(t)
            let dst = root + "/" + c.dirName
            do {
                try FS.mkdirp(root)
                guard (root as NSString).resolvingSymlinksInPath == root || FS.isDir(root) else {
                    throw SkillError.message(L("要装到的位置不对劲，Skill Mini 没有动它"))
                }
                try FileManager.default.copyItem(atPath: c.path, toPath: dst)
                ok.append(dst)
            } catch { errs.append(L("%@：%@", t.label, error.localizedDescription)) }
        }
        return (ok, errs)
    }

    public func cleanup(_ p: PreparedInstall) {
        if let t = p.tempRoot, t.hasPrefix(NSTemporaryDirectory()) { try? FileManager.default.removeItem(atPath: t) }
    }

    // MARK: 工具

    func run(_ exe: String, _ args: [String], timeout: TimeInterval) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: exe)
        p.arguments = args
        p.environment = ProcessInfo.processInfo.environment.merging(["GIT_TERMINAL_PROMPT": "0"]) { $1 }
        p.standardOutput = FileHandle.nullDevice
        p.standardError = FileHandle.nullDevice
        try p.run()
        let killer = DispatchWorkItem { if p.isRunning { p.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: killer)
        p.waitUntilExit()
        killer.cancel()
        guard p.terminationStatus == 0 else { throw SkillError.message(L("这一步没成功（%@）。压缩包可能不完整，或者网络中断了，重新试一次", exe)) }
    }

    static func findSkillDirs(under root: String) -> [String] {
        let fm = FileManager.default
        if fm.fileExists(atPath: root + "/SKILL.md") { return [root] }
        var found: [String] = []
        guard let en = fm.enumerator(at: URL(fileURLWithPath: root), includingPropertiesForKeys: nil,
                                     options: [.skipsHiddenFiles]) else { return [] }
        for case let url as URL in en {
            if en.level > 4 { en.skipDescendants(); continue }
            if url.lastPathComponent == "__MACOSX" { en.skipDescendants(); continue }
            if url.lastPathComponent == "SKILL.md" {
                found.append(url.deletingLastPathComponent().path)
                en.skipDescendants()
            }
        }
        return found.sorted()
    }

    static func isSafeSource(_ path: String) -> Bool {
        if FS.isSymlink(path) { return false }
        guard let en = FileManager.default.enumerator(at: URL(fileURLWithPath: path), includingPropertiesForKeys: [.isSymbolicLinkKey]) else { return false }
        for case let url as URL in en where (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) == true {
            return false
        }
        return true
    }

    /// owner/repo、owner/repo/子路径、完整 GitHub 链接（含 /tree/<分支>/子路径）
    public static func parseRepoSpec(_ raw: String) -> (owner: String, repo: String, subpath: String, branch: String?)? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        for prefix in ["https://github.com/", "http://github.com/", "github.com/", "git@github.com:"] where s.lowercased().hasPrefix(prefix) {
            s = String(s.dropFirst(prefix.count)); break
        }
        if s.hasSuffix(".git") { s = String(s.dropLast(4)) }
        if s.hasSuffix("/") { s = String(s.dropLast()) }
        var branch: String?
        if let r = s.range(of: "/tree/") {
            let parts = s[r.upperBound...].split(separator: "/", maxSplits: 1)
            guard let b = parts.first, !b.hasPrefix("-"), !b.contains("..") else { return nil }
            branch = String(b)
            s = String(s[..<r.lowerBound]) + (parts.count > 1 ? "/" + parts[1] : "")
        }
        let comps = s.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        guard comps.count >= 2 else { return nil }
        let ok = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_.-")
        func valid(_ v: String) -> Bool { !v.isEmpty && v != "." && v != ".." && v.unicodeScalars.allSatisfy { ok.contains($0) } }
        guard valid(comps[0]), valid(comps[1]) else { return nil }
        let rest = comps.dropFirst(2)
        guard rest.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." }) else { return nil }
        return (comps[0], comps[1], rest.joined(separator: "/"), branch)
    }
}
