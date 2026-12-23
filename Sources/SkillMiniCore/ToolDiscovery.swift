import Foundation

public enum IgnoreReason: String, Codable, Sendable, CaseIterable {
    case cache, backup, marketplace, template, temporary, package, internalFiles
    public var label: String {
        switch self {
        case .cache: return L("缓存")
        case .backup: return L("备份")
        case .marketplace: return L("插件商店的货架")
        case .template: return L("模板和示例")
        case .temporary: return L("临时文件")
        case .package: return L("程序依赖包")
        case .internalFiles: return L("工具内部文件")
        }
    }
}

/// 找到但没算进去的位置
public struct IgnoredLocation: Codable, Sendable, Hashable, Identifiable {
    public var id: String { path }
    public var path: String
    public var tool: Tool
    public var reason: IgnoreReason
    public var count: Int
}

public struct DiscoveryResult: Sendable {
    /// Claude Code、Codex 以外的 skill（那两个仍由 Scanner.scanAll 负责）
    public var items: [SkillItem] = []
    public var ignored: [IgnoredLocation] = []
    /// 没有权限、没查成的位置
    public var unreadable: [String] = []
    /// 兜底搜索是否跑完；false = 只有快查结果
    public var complete = false
}

/// 找出 Claude Code、Codex 以外所有工具的 skill。只读，不写任何工具的目录。
/// quick()：按目录表和上次记下的位置查，启动时用；sweep()：再搜一遍主目录隐藏目录、应用支持、应用安装包，放后台跑。
public final class ToolDiscovery: @unchecked Sendable {
    let env: Env
    let scanner: Scanner
    var writesCache = true      // 真机对数时关掉
    private var installRecords: [String: [String]?] = [:]
    public init(env: Env) { self.env = env; scanner = Scanner(env: env) }

    struct Found: Codable, Hashable {
        var path: String; var source: SkillSource
        var only: [String]? = nil       // 只算这几个子目录（插件的多个版本并排放时，只取装着的）
    }
    struct Cache: Codable { var version = 1; var roots: [Found]; var ignored: [IgnoredLocation]; var unreadable: [String] }

    // MARK: - 快查

    public func quick() -> DiscoveryResult {
        let c = loadCache()
        var r = DiscoveryResult()
        r.items = items(in: catalogRoots() + (c?.roots ?? []))
        r.ignored = c?.ignored ?? []
        r.unreadable = c?.unreadable ?? []
        return r
    }

    // MARK: - 兜底

    /// deep：连同文稿、桌面、下载、iCloud 云盘一起找（调用方先确认有「完全磁盘访问」）
    /// progress：已看过的文件夹数，在后台线程回调
    public func sweep(deep: Bool = false, progress: ((Int) -> Void)? = nil, isCancelled: () -> Bool = { false }) -> DiscoveryResult {
        var r = DiscoveryResult()
        var roots: [Found] = []
        let known = catalogRoots()
        var skip = Set(known.map(\.path) + [env.claudeSkills, env.codexSkills, env.codexSkills + "/.system", env.agentsSkills])
        // Claude Code、Codex 已经列出来的（插件等），不能又报成「没算进去」
        for s in scanner.scanAll() { for p in [s.originalPath, s.realPath] { skip.insert((p as NSString).deletingLastPathComponent) } }
        installRecords = [:]

        var stack: [(String, Int)] = []
        for e in Self.list(env.home) ?? [] where e.isDir && e.name.hasPrefix(".") && !Self.skipHome.contains(e.name) {
            stack.append((env.home + "/" + e.name, 16))
        }
        for e in Self.list(env.library) ?? [] where e.isDir && !Self.skipLibrary.contains(e.name) && !e.name.hasPrefix("com.apple.") {
            stack.append((env.library + "/" + e.name, 16))
        }
        for d in env.applicationDirs { for e in Self.list(d) ?? [] where e.isDir {
            stack.append((d + "/" + e.name, 16))
        } }

        if deep { for (dir, _) in ToolCatalog.deepFolders where FS.isDir(env.home + "/" + dir) {
            stack.append((env.home + "/" + dir, 10))
        } }

        // 按起点分给 4 路同时搜，只读目录名；归类放在后面单线程做
        let starts = stack, lock = NSLock()
        var next = 0, seen = 0, hits: [(String, [String])] = []
        DispatchQueue.concurrentPerform(iterations: 4) { _ in
            while true {
                lock.lock(); let i = next; next += 1; lock.unlock()
                guard i < starts.count, !isCancelled() else { return }
                let (h, u) = walk(starts[i].0, depth: starts[i].1, isCancelled: isCancelled) { n in
                    lock.lock(); seen += n; let t = seen; lock.unlock(); progress?(t)
                }
                lock.lock(); hits += h; r.unreadable += u; lock.unlock()
            }
        }
        if isCancelled() { return DiscoveryResult() }

        for (dir, names) in hits where !skip.contains(dir) {
            let tool = ToolCatalog.owner(of: dir, env: env)
            // 插件根目录自己就是一个 skill：子目录是版本号，逐个判断
            if !tool.isScored, Self.isPluginDir(dir) {
                let on = names.filter { ignoreReason(dir + "/" + $0 + "/_", tool: tool) == nil }
                if !on.isEmpty { roots.append(Found(path: dir, source: .bundled, only: on)) }
                if on.count < names.count { r.ignored.append(IgnoredLocation(path: dir, tool: tool, reason: .cache, count: names.count - on.count)) }
            } else if let why = ignoreReason(dir, tool: tool) {
                r.ignored.append(IgnoredLocation(path: dir, tool: tool, reason: why, count: names.count))
            } else if tool.isFolder {
                roots.append(Found(path: dir, source: .folder))
            } else {
                roots.append(Found(path: dir, source: ToolCatalog.isPersonalRoot(dir, home: env.home) ? .personal : .bundled))
            }
        }
        roots.sort { $0.path < $1.path }
        r.ignored.sort { $0.path < $1.path }
        r.unreadable.sort()
        r.items = items(in: known + roots)
        r.complete = true
        saveCache(Cache(roots: roots, ignored: r.ignored, unreadable: r.unreadable))
        return r
    }

    /// 从一个起点往下找，返回「哪个目录下有哪些 skill」和没权限的目录
    private func walk(_ start: String, depth: Int, isCancelled: () -> Bool, tick: (Int) -> Void) -> ([(String, [String])], [String]) {
        var hits: [(String, [String])] = [], denied: [String] = [], stack = [(start, depth)], n = 0
        defer { tick(n) }
        let deep = ToolCatalog.owner(of: start, env: env).isFolder
        while let (dir, depth) = stack.popLast() {
            if isCancelled() { break }
            n += 1
            if n == 500 { tick(n); n = 0 }
            if dir == env.appSupport { continue }                  // 自己的回收站和备份不算
            guard let entries = Self.list(dir) else {
                if errno == EACCES || errno == EPERM { denied.append(dir) }
                continue
            }
            let looksLikeRoot = (dir as NSString).lastPathComponent.lowercased().contains("skills")
            let plugin = Self.isPluginDir(dir)
            var names: [String] = []
            for e in entries where e.isDir || (e.isLink && looksLikeRoot) {
                if Self.skipAlways.contains(e.name) || (deep && e.name == "node_modules") || e.name.hasSuffix(".framework") || e.name.hasSuffix(".lproj") { continue }
                let p = dir + "/" + e.name
                let hit = access(p + "/SKILL.md", F_OK) == 0
                if hit { names.append(e.name) }
                if e.isDir && depth > 0 && (!hit || plugin) { stack.append((p, depth - 1)) }
            }
            if !names.isEmpty { hits.append((dir, names)) }
        }
        return (hits, denied)
    }

    /// 形如 …/plugins/cache/<商店>/<插件>，下一层是版本号
    static func isPluginDir(_ dir: String) -> Bool {
        let c = dir.split(separator: "/")
        return c.count > 4 && c[c.count - 3] == "cache" && c[c.count - 4] == "plugins"
    }

    // MARK: - 共享目录

    /// 本机装了哪些会读 ~/.agents/skills 的工具（Codex 除外，它是这些 skill 的主工具）
    public func sharedReaders() -> [Tool] {
        ToolCatalog.all.filter { k in
            k.readsShared && k.id != Tool.codex.rawValue
                && (k.homes.contains { FS.isDir(env.home + "/" + $0) } || k.apps.contains { a in env.applicationDirs.contains { FS.isDir($0 + "/" + a) } })
        }.map { Tool(rawValue: $0.id) }
    }

    /// 给 scanAll 的结果补上「还有谁共用」
    public func markShared(_ list: [SkillItem]) -> [SkillItem] {
        let readers = sharedReaders()
        return list.map { s in
            guard s.source == .agents else { return s }
            var x = s; x.sharedWith = readers; return x
        }
    }

    /// 移走 s 会连带影响谁：别处指向它的快捷方式会断
    public static func dependents(of s: SkillItem, in all: [SkillItem]) -> [SkillItem] {
        guard !s.isSymlink else { return [] }
        return all.filter { $0.id != s.id && $0.realPath == s.realPath }
    }

    /// 移走这一批之后会失效的快捷方式（本身也在这一批里的不算）
    public static func brokenByMoving(_ list: [SkillItem], in all: [SkillItem]) -> [SkillItem] {
        let gone = Set(list.map(\.id)), reals = Set(list.filter { !$0.isSymlink }.map(\.realPath))
        return all.filter { !gone.contains($0.id) && !$0.symlinkBroken && reals.contains($0.realPath) }
    }

    // MARK: - 内部

    func catalogRoots() -> [Found] {
        var out: [Found] = []
        for k in ToolCatalog.all { for r in k.roots {
            for p in Self.expand(r.path, base: env.home) { out.append(Found(path: p, source: r.source)) }
        } }
        return out
    }

    func items(in roots: [Found]) -> [SkillItem] {
        var out: [SkillItem] = []
        var seen = Set<String>()
        let official = [env.claudeSkills, env.codexSkills, env.agentsSkills].map { ($0 as NSString).resolvingSymlinksInPath }
        let custom = CustomFolders.load(env: env)
        // 用户点了「算进来」的位置：仍按原来的归属列出，只看不动
        let included = IncludedLocations.load(env: env).sorted().map { Found(path: $0, source: .bundled) }
        let list = (roots + included).map { ($0, ToolCatalog.owner(of: $0.path, env: env)) }
            + custom.map { (Found(path: $0.path, source: .personal), Tool.other($0.name)) }
        for (root, tool) in list {
            let real = (root.path as NSString).resolvingSymlinksInPath
            // 整个目录就是另一处的快捷方式：内容已经列过，不重复列
            guard !official.contains(real), seen.insert(real).inserted else { continue }
            let link = FS.isSymlink(root.path)
            for c in FS.children(root.path) where root.only?.contains(c) ?? true {
                guard var s = scanner.item(dir: root.path + "/" + c, tool: tool, source: root.source, managed: nil) else { continue }
                // 断掉的快捷方式只在个人目录里提示，应用自己的不管
                if s.symlinkBroken && root.source != .personal { continue }
                s.readOnly = link || root.source != .personal
                out.append(s)
            }
        }
        return out.sorted { ($0.name.lowercased(), $0.path) < ($1.name.lowercased(), $1.path) }
    }

    func ignoreReason(_ path: String, tool: Tool) -> IgnoreReason? {
        let base = path.hasPrefix(env.home + "/") ? String(path.dropFirst(env.home.count + 1)) : path
        var parts = base.split(separator: "/").map(String.init)
        if parts.contains("node_modules") || parts.contains("site-packages")
            || [".npm", ".bun", ".cache", ".cargo", ".pnpm-store"].contains(parts[0]) { return .package }
        // 插件的安装位置就叫 cache（Claude Code、ZCode、WorkBuddy 都这样）：装着的算数，换下来的旧版本才是缓存
        if !tool.isScored, let i = parts.indices.first(where: { parts[$0] == "cache" && $0 > 0 && parts[$0 - 1] == "plugins" }), parts.count > i + 3 {
            let head = String(path.dropLast(base.count))
            let plugin = head + parts[...(i + 2)].joined(separator: "/")
            guard isInstalled(path, version: parts[i + 3], pluginDir: plugin, record: head + parts[..<i].joined(separator: "/") + "/installed_plugins.json") else { return .cache }
            parts.removeSubrange(i...(i + 3))
        }
        for raw in parts.map({ $0.lowercased() }) {
            let c = raw.hasPrefix(".") ? String(raw.dropFirst()) : raw
            if c.contains("backup") || c.hasSuffix("-bak") || c.hasSuffix(".bak") || c.hasPrefix("archive") || c.hasSuffix("-archive") || c.hasSuffix("_archive") { return .backup }
            if c.contains("marketplace") || c.hasSuffix("-market") || c == "vendor_imports" { return .marketplace }
            if c == "plugin-cache" && !tool.isScored { continue }      // MiniMax Code、ZOPC 的插件安装位置
            if c == "cache" || c == "caches" || c.hasSuffix("-cache") || c.hasSuffix("_cache") { return .cache }
            if c.contains(".staging") || c.contains(".replacing") || c == "staging" || c == "tmp" || c == "temp" || c.hasSuffix("-temp") || c.contains(".installing.") { return .temporary }
            if c.contains("template") || c == "examples" || c.hasSuffix("-example") || c.hasSuffix("-examples") || c == "design_libraries" { return .template }
        }
        // 这两个工具有专门的扫描规则，规则之外的一律不混进来
        return tool.isScored || parts[0] == ".agents" ? .internalFiles : nil
    }

    /// 安装记录里写了的才算装着；没有记录文件的工具，取版本号最大的那份
    private func isInstalled(_ path: String, version: String, pluginDir: String, record: String) -> Bool {
        if installRecords[record] == nil {
            struct Entry: Decodable { var installPath: String? }
            struct File: Decodable { var plugins: [String: [Entry]] }
            let f = FileManager.default.contents(atPath: record).flatMap { try? JSONDecoder().decode(File.self, from: $0) }
            installRecords[record] = .some(f.map { $0.plugins.values.flatMap { $0 }.compactMap(\.installPath) })
        }
        if let list = installRecords[record] ?? nil { return list.contains { path.hasPrefix($0 + "/") } }
        let newest = (Self.list(pluginDir) ?? []).filter(\.isDir).map(\.name).max { $0.compare($1, options: .numeric) == .orderedAscending }
        return newest == version
    }

    static let skipHome: Set<String> = [".Trash", ".git", ".ssh", ".gnupg"]
    /// 系统数据：有的一读就弹授权，里面也不会有 skill
    static let skipLibrary: Set<String> = ["AddressBook", "CallHistoryDB", "CallHistoryTransactions", "CloudDocs", "FileProvider", "Knowledge", "MobileSync", "DifferentialPrivacy", "FaceTime", "Animoji", "SkillMini"]
    static let skipAlways: Set<String> = [".git", "Code Cache", "GPUCache", "IndexedDB", "Service Worker", "__pycache__", "DerivedData"]

    struct Entry { var name: String; var isDir: Bool; var isLink: Bool }

    /// readdir 直读，比 FileManager 快；失败返回 nil 并保留 errno
    static func list(_ dir: String) -> [Entry]? {
        errno = 0
        guard let d = opendir(dir) else { return nil }
        defer { closedir(d) }
        var out: [Entry] = []
        while let e = readdir(d) {
            let name = withUnsafePointer(to: &e.pointee.d_name) { $0.withMemoryRebound(to: CChar.self, capacity: Int(e.pointee.d_namlen) + 1) { String(cString: $0) } }
            if name == "." || name == ".." { continue }
            out.append(Entry(name: name, isDir: e.pointee.d_type == DT_DIR, isLink: e.pointee.d_type == DT_LNK))
        }
        return out
    }

    static func expand(_ pattern: String, base: String) -> [String] {
        var cur = [base]
        for part in pattern.split(separator: "/").map(String.init) {
            cur = part == "*"
                ? cur.flatMap { d in (list(d) ?? []).filter(\.isDir).map { d + "/" + $0.name }.sorted() }
                : cur.map { $0 + "/" + part }
        }
        return cur.filter(FS.isDir)
    }

    func loadCache() -> Cache? {
        guard let d = FileManager.default.contents(atPath: env.discoveryCache),
              let c = try? JSONDecoder().decode(Cache.self, from: d), c.version == 1 else { return nil }
        return c
    }
    func saveCache(_ c: Cache) {
        guard writesCache else { return }
        try? FS.mkdirp(env.appSupport)
        try? JSONEncoder().encode(c).write(to: URL(fileURLWithPath: env.discoveryCache), options: .atomic)
    }
}

/// 列表里的一行：同名且 SKILL.md 相同的多份合成一条。
/// 同一个工具自己存了好几份的只读 skill（多个版本、多个内置角色各带一份）也收进同一条，内容不同时 hasVariants 为真。
public struct SkillGroup: Identifiable, Sendable, Hashable {
    public var id: String
    public var copies: [SkillItem]
    public var lead: SkillItem { copies[0] }
    /// 涉及的工具，按出现顺序去重
    public var tools: [Tool] {
        var seen = Set<Tool>()
        return copies.flatMap { [$0.tool] + $0.sharedWith }.filter { seen.insert($0).inserted }
    }
    /// 几份的 SKILL.md 不完全一样，界面上不能说「内容相同」
    public var hasVariants: Bool { Set(copies.map(\.hash)).count > 1 }

    public static func merge(_ items: [SkillItem]) -> [SkillGroup] {
        func rank(_ s: SkillItem) -> Int { (s.tool == .claude ? 0 : s.tool == .codex ? 1 : s.tool == .antigravity ? 2 : 3) + (s.canDelete ? 0 : 10) }
        func own(_ s: SkillItem) -> String { s.hash.isEmpty ? "path|" + s.path : s.name.lowercased() + "|" + s.hash }
        // 每个工具的同名只读 skill 选一份代表，其余跟着它走；能改能删的各算各的。路径最大的通常是最新版本
        var lead: [String: SkillItem] = [:]
        func slot(_ s: SkillItem) -> String? {
            (s.source == .bundled || s.source == .synced) && !s.hash.isEmpty ? s.tool.rawValue + "|" + s.name.lowercased() : nil
        }
        for s in items { if let k = slot(s), lead[k].map({ $0.path.compare(s.path, options: .numeric) == .orderedAscending }) ?? true { lead[k] = s } }
        return Dictionary(grouping: items) { s in own(slot(s).flatMap { lead[$0] } ?? s) }
            .map { k, v in SkillGroup(id: k, copies: v.sorted { (rank($0), $0.path) < (rank($1), $1.path) }) }
            .sorted { ($0.lead.name.lowercased(), $0.id) < ($1.lead.name.lowercased(), $1.id) }
    }

    /// 除 SKILL.md 外，其他文件的名字和大小是否也都一样（要读盘，详情页展开时再调）
    public static func sameFiles(_ a: SkillItem, _ b: SkillItem) -> Bool { listing(a.realPath) == listing(b.realPath) }
    static func listing(_ root: String) -> [String: Int] {
        var out: [String: Int] = [:]
        guard let en = FileManager.default.enumerator(atPath: root) else { return out }
        for case let rel as String in en where (rel as NSString).lastPathComponent != ".DS_Store" {
            guard let a = en.fileAttributes, a[.type] as? FileAttributeType != .typeDirectory else { continue }
            out[rel] = (a[.size] as? Int) ?? -1
        }
        return out
    }
}
