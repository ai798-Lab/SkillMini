import SwiftUI
import AppKit
import SkillMiniCore

@MainActor
final class AppStore: ObservableObject {
    let env = Env(home: ProcessInfo.processInfo.environment["SKILLMINI_HOME"] ?? NSHomeDirectory())
    lazy var scanner = Scanner(env: env)
    lazy var actions = Actions(env: env)
    lazy var installer = Installer(env: env)

    /// Claude Code、Codex 的 Skill：总分、开关、调用次数都只看这两个
    @Published var skills: [SkillItem] = []
    /// 其他工具的 Skill（只看位置、能移走的能移走）
    @Published var others: [SkillItem] = []
    @Published var trash: [TrashEntry] = []
    @Published var intros: [String: IntroCard] = [:]
    @Published var usage: [String: SkillUsage] = [:]
    @Published var usageGeneratedAt: Date?
    @Published var earliestLog: [Tool: Date] = [:]
    @Published var overlaps: [OverlapGroup] = []
    @Published var ignored: Set<String> = []
    @Published var report = HealthReport(findings: [], budgets: [])
    @Published var scanning = false
    @Published var countingUsage = false
    @Published var lastBatch: OperationBatch?
    @Published var toast: String? { didSet { toastFailed = false } }
    /// 这条提示是不是「没成功」：红灯，并且不自动收起
    @Published var toastFailed = false
    func fail(_ msg: String) { toast = msg; toastFailed = true }
    @Published var selection: String?          // 全部 skill 页选中的 id
    @Published var tab: MainTab = .health
    @Published var search = ""
    @Published var filter: ListFilter = .all
    @Published var scope: Scope = .own
    @Published var onlyOff = false
    @Published var showIgnored = false
    /// 体检页停在哪：总览 / 合并总分 / 某个工具
    @Published var healthScope: HealthScope = .overview
    /// 体检首页的「其他工具」是否展开；每次打开 App 都从收起开始
    @Published var healthOthersOpen = false
    /// 单个工具的体检
    @Published var toolReports: [Tool: HealthReport] = [:]
    @Published var toolProjected: [Tool: HealthScore] = [:]
    /// 总览里「先处理这几个」
    @Published var plan = PriorityPlan()
    /// 每个工具里近 90 天没用过的个数
    @Published var idleCounts: [Tool: Int] = [:]
    /// 拿来比较的上一次；nil = 第一次记录
    @Published var previous: HealthSnapshot?
    /// 从总览跳到某一条建议：明细页打开时直接展开它
    var focus: Finding?
    /// 每个工具各有几条（合并后）
    @Published var toolCounts: [Tool: ToolCount] = [:]
    /// 后台兜底查找
    @Published var sweeping = false
    @Published var sweptFolders = 0
    @Published var newIDs: Set<String> = []
    @Published var ignoredPlaces: [IgnoredLocation] = []
    @Published var unreadablePlaces: [String] = []
    @Published var included: Set<String> = []
    @Published var customFolders: [CustomFolder] = []
    /// 每扫描完一次加一，体检页据此重放扫描动效
    @Published var scanSerial = 0
    /// 全景屏：每个工具里 AI 读清单的顺序（放得下的在前，被挤掉的在后）
    @Published var listings: [Tool: [ListingSlot]] = [:]
    private var codex = CodexListing()
    func readsDescription(_ s: SkillItem) -> Bool { s.tool != .codex || (codex.describes && s.listed) }
    @Published var lastScanAt: Date?
    /// 把「可以停用」一栏全部照做之后的预估总分
    @Published var projected = HealthScore()
    @Published var showInstall = false
    /// 「没用过的」那一批的确认单（体检页和菜单栏弹层都能打开）
    @Published var idleSheet: Priority?
    /// 等用户确认的动作（弹窗统一挂在 RootView 上）
    @Published var pendingPlugin: SkillItem?
    @Published var pendingDelete: [SkillItem] = []

    enum ListFilter: Hashable { case all, tool(Tool) }
    /// 我装的 / 工具自带 / 全部
    enum Scope: Hashable { case own, bundled, all }
    enum HealthScope: Hashable { case overview, combined, tool(Tool) }
    struct ToolCount { var own = 0, bundled = 0; var all: Int { own + bundled } }

    /// 列表里的一行：同一个 Skill 的几份合在一起
    struct ListRow: Identifiable {
        var id: String { group.id }
        let group: SkillGroup
        let own: Bool
        let last90: Int, total: Int
        var lead: SkillItem { group.lead }
        func has(_ id: String?) -> Bool { id != nil && group.copies.contains { $0.id == id } }
    }
    private var rowCache: [ListFilter: [ListRow]] = [:]
    private var byID: [String: SkillItem] = [:]
    private var kindsByID: [String: Set<FindingKind>] = [:]
    private var baseHashes: Set<String> = []
    private var refreshAgain = false
    lazy var discovery = ToolDiscovery(env: env)

    enum MainTab: String, CaseIterable, Identifiable {
        case health, all, trash
        var id: String { rawValue }
    }

    /// 简介卡 / 重叠组 / 语言包所在目录：开发时可用环境变量 SKILLMINI_DATA_DIR 指向源码目录（直接改 Markdown 即时生效），否则用 App 自带的
    var dataRoot: String {
        if let dev = ProcessInfo.processInfo.environment["SKILLMINI_DATA_DIR"], FS.exists(dev + "/intros") { return dev }
        return Bundle.main.resourcePath.map { $0 + "/SkillMiniData" } ?? FileManager.default.currentDirectoryPath
    }

    /// 当前界面语言；变了整个界面重建一次
    @Published var lang = Loc.lang

    init() {
        Loc.load(dir: dataRoot + "/loc")
        lang = Loc.lang
        loadIgnored()
        included = IncludedLocations.load(env: env)
        customFolders = CustomFolders.load(env: env)
        reloadStatic()
        refresh(animated: true)
        actions.purgeExpired()
    }

    // MARK: - 数据

    func reloadStatic() {
        intros = Intros.load(dir: dataRoot + "/intros")
        if let d = FileManager.default.contents(atPath: dataRoot + "/data/overlaps.json"),
           let o = try? JSONDecoder().decode([OverlapGroup].self, from: d) { overlaps = o }
        loadUsage()
    }

    /// animated：只有启动和用户主动点「重新扫描」才重播扫描动效；停用/删除后的静默刷新不重播
    func refresh(animated: Bool = false) {
        guard !scanning else { refreshAgain = true; return }
        scanning = true
        let scanner = self.scanner, discovery = self.discovery
        Task.detached {
            let s = discovery.markShared(scanner.scanAll())
            let t = scanner.scanTrash()
            let d = discovery.quick()
            await MainActor.run {
                self.skills = s
                self.take(d)
                self.trash = t
                self.scanning = false
                self.lastScanAt = Date()
                self.recompute()
                if animated {
                    if !s.isEmpty { self.previous = HealthHistory.record(HealthSnapshot(score: self.report.score, skills: s, codexDescribes: self.codex.describes), env: self.env) }
                    self.scanSerial += 1; self.sweep()
                }
                if self.refreshAgain { self.refreshAgain = false; self.refresh() }
            }
        }
    }

    private func take(_ d: DiscoveryResult) {
        others = d.items
        ignoredPlaces = d.ignored
        unreadablePlaces = d.unreadable
    }

    /// 后台把隐藏目录、应用支持、应用包再搜一遍，补上目录表里没有的。不挡操作
    func sweep() {
        guard !sweeping else { return }
        sweeping = true
        sweptFolders = 0
        let discovery = self.discovery
        let deep = DeepSearch.on && DeepSearch.granted
        let before = Set(others.map(\.id)), toolsBefore = Set(others.map(\.tool))
        let firstTime = !FS.exists(env.discoveryCache)
        Task.detached(priority: .utility) {
            _ = discovery.sweep(deep: deep, progress: { n in
                Task { @MainActor in if n > self.sweptFolders { self.sweptFolders = n } }
            })
            // 搜的这十来秒里用户可能移走过东西，所以按搜到的位置重新列一次
            let d = discovery.quick()
            await MainActor.run {
                self.sweeping = false
                self.take(d)
                let fresh = d.items.filter { !before.contains($0.id) }
                self.newIDs = firstTime ? [] : Set(fresh.map(\.id))
                self.recompute()
                if !fresh.isEmpty, self.toast == nil {
                    let tools = Set(fresh.map(\.tool)).subtracting(toolsBefore).count
                    let n = SkillGroup.merge(fresh).count
                    self.toast = tools > 0 ? L("补查完成：新发现 %@ 个工具、%@ 个 Skill", tools, n) : L("补查完成：新发现 %@ 个 Skill", n)
                }
            }
        }
    }

    // MARK: - 列表

    var allItems: [SkillItem] { skills + others }
    /// 有 Skill 的工具总数
    var toolTotal: Int { toolCounts.filter { $0.value.all > 0 && !$0.key.isFolder }.count }

    func rows(_ f: ListFilter) -> [ListRow] {
        if let r = rowCache[f] { return r }
        var items = allItems
        if case .tool(let t) = f { items = items.filter { $0.tool == t || $0.sharedWith.contains(t) } }
        let out = SkillGroup.merge(items).map { merged -> ListRow in
            var g = merged
            // 看某个工具时，先显示它自己的那一份
            if case .tool(let t) = f { g.copies = g.copies.filter { $0.tool == t } + g.copies.filter { $0.tool != t } }
            var seen = Set<Tool>(), n = 0, all = 0
            for s in g.copies where s.tool.isScored && seen.insert(s.tool).inserted { let u = use(s); n += u.last90; all += u.total }
            return ListRow(group: g, own: g.copies.contains(where: \.isOwn), last90: n, total: all)
        }
        rowCache[f] = out
        return out
    }
    /// 搜索：名字、描述、简介卡里有这几个字就算
    func matches(_ r: ListRow, _ q: String) -> Bool {
        let s = r.lead, card = intro(s)
        return [s.name, s.description, card?.oneLiner ?? "", card?.problems.joined() ?? ""].contains { $0.localizedCaseInsensitiveContains(q) }
    }
    func kinds(_ s: SkillItem) -> Set<FindingKind> { kindsByID[s.id] ?? [] }

    // MARK: - 体检页当前显示的那一份

    var shown: HealthReport {
        if case .tool(let t) = healthScope { return toolReports[t] ?? HealthReport(findings: [], budgets: []) }
        return report
    }
    var shownProjected: HealthScore {
        if case .tool(let t) = healthScope { return toolProjected[t] ?? HealthScore() }
        return projected
    }
    /// 当前这一页打不打分
    var shownScored: Bool { if case .tool(let t) = healthScope { return t.isScored }; return true }

    // MARK: - 查找范围

    func setIncluded(_ path: String, _ on: Bool) {
        if on { included.insert(path) } else { included.remove(path) }
        do { try IncludedLocations.save(included, env: env) } catch { fail(error.localizedDescription) }
        refresh()
    }
    func addFolder(_ f: CustomFolder) {
        customFolders.removeAll { $0.path == f.path }
        customFolders.append(f)
        saveFolders()
    }
    func removeFolder(_ f: CustomFolder) { customFolders.removeAll { $0 == f }; saveFolders() }
    private func saveFolders() {
        do { try CustomFolders.save(customFolders, env: env) } catch { fail(error.localizedDescription) }
        refresh()
    }

    func recompute() {
        var hc = HealthCheck(skills: skills, intros: intros, usage: usage, overlaps: overlaps, ignored: ignored,
                             claudeBudgetChars: claudeBudget(), codex: CodexListing.read(env: env))
        hc.everything = allItems
        codex = hc.codex
        report = hc.run()
        projected = hc.scoreAfterAdoptingRemovable()
        listings = Dictionary(uniqueKeysWithValues: Tool.scored.map { ($0, hc.listing(tool: $0)) })
        plan = hc.priorities()
        idleCounts = Dictionary(uniqueKeysWithValues: Tool.scored.map { ($0, hc.idle($0).count) })

        let all = allItems
        byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        baseHashes = Set(skills.map(\.hash).filter { !$0.isEmpty })
        rowCache = [:]
        kindsByID = [:]
        for f in report.findings { for id in f.kind == .duplicate ? f.skillIDs : f.targets { kindsByID[id, default: []].insert(f.kind) } }

        var every = hc
        every.skills = all
        let tools = Set(all.map(\.tool)).union(all.flatMap(\.sharedWith))
        toolReports = [:]; toolProjected = [:]
        for t in tools.union(Tool.rated) {
            // Claude、Codex 只按它们自己的扫描结果算，和合并总分同一口径
            let base = t.isScored ? hc : every
            toolReports[t] = base.report(for: t).report
            if t.isScored { var one = hc; one.skills = skills.filter { $0.tool == t }; toolProjected[t] = one.scoreAfterAdoptingRemovable() }
        }
        toolCounts = Dictionary(uniqueKeysWithValues: tools.map { t in
            let r = rows(.tool(t)), own = r.filter(\.own).count
            return (t, ToolCount(own: own, bundled: r.count - own))
        })
    }

    /// Claude 清单额度估算：200K 上下文 × 1% ≈ 2,000 token ≈ 8,000 字符；
    /// 若用户设了 SLASH_COMMAND_TOOL_CHAR_BUDGET 就用它
    func claudeBudget() -> Int {
        if let d = FileManager.default.contents(atPath: env.claudeSettings),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            if let e = j["env"] as? [String: Any], let v = e["SLASH_COMMAND_TOOL_CHAR_BUDGET"] as? String, let n = Int(v) { return n }
            if let f = j["skillListingBudgetFraction"] as? Double { return Int(f * 200_000 * 4) }
        }
        return 8000
    }

    func intro(_ s: SkillItem) -> IntroCard? {
        guard let c = intros[s.name] ?? intros[s.dirName] else { return nil }
        // 别的工具里同名的不一定是同一个：内容对得上才用这张卡
        guard !s.tool.isScored || s.source == .bundled else { return c }
        return !s.hash.isEmpty && (s.hash == c.sourceHash || baseHashes.contains(s.hash)) ? c : nil
    }
    func introStale(_ s: SkillItem) -> Bool {
        guard let c = intro(s), !c.sourceHash.isEmpty, !s.hash.isEmpty else { return false }
        // 有任何一个同名副本和卡片指纹一致就不算过期
        return !skills.contains { ($0.name == s.name || $0.dirName == s.dirName) && $0.hash == c.sourceHash }
    }

    func use(_ s: SkillItem) -> ToolUsage {
        let key = [s.name, s.dirName, String(s.name.split(separator: ":").last ?? "")].first { usage[$0] != nil }
        return key.flatMap { usage[$0]?.forTool(s.tool) } ?? ToolUsage()
    }
    func item(_ id: String) -> SkillItem? { byID[id] }

    // MARK: - 调用次数

    /// 给界面显示的近 90 天次数；没统计过时是 nil
    func shownCalls(_ n: Int) -> Int? { usage.isEmpty ? nil : n }

    var usageFile: String { env.usageCache }

    func loadUsage() {
        let candidates = [usageFile, dataRoot + "/data/usage.json"]
        guard let path = candidates.first(where: { FS.exists($0) }),
              let d = FileManager.default.contents(atPath: path),
              let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return }
        let iso = ISO8601DateFormatter()
        let isoFrac = ISO8601DateFormatter(); isoFrac.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func date(_ v: Any?) -> Date? {
            guard let s = v as? String else { return nil }
            return iso.date(from: s) ?? isoFrac.date(from: s)
        }
        func tu(_ v: Any?) -> ToolUsage {
            guard let m = v as? [String: Any] else { return ToolUsage() }
            return ToolUsage(total: m["total"] as? Int ?? 0, last90: m["last90"] as? Int ?? 0, last: date(m["last"]))
        }
        var out: [String: SkillUsage] = [:]
        for (k, v) in (j["skills"] as? [String: Any]) ?? [:] {
            let m = v as? [String: Any] ?? [:]
            out[k] = SkillUsage(claude: tu(m["claude"]), codex: tu(m["codex"]))
        }
        usage = out
        usageGeneratedAt = date(j["generatedAt"])
        if let e = j["earliestLog"] as? [String: Any] {
            earliestLog = [:]
            if let c = date(e["claude"]) { earliestLog[.claude] = c }
            if let c = date(e["codex"]) { earliestLog[.codex] = c }
        }
    }

    /// 重新数一遍调用次数（调用 App 自带的 usage.py，只读本机对话记录）
    func recountUsage() {
        guard !countingUsage else { return }
        let script = [dataRoot + "/tools/usage.py", Bundle.main.resourcePath.map { $0 + "/SkillMiniData/tools/usage.py" } ?? ""]
            .first { FS.exists($0) }
        guard let script else { fail(L("统计功能缺了文件，重新安装 Skill Mini 可以修好")); return }
        countingUsage = true
        toast = L("正在统计调用次数，要读一遍本机的对话记录，大约几分钟…")
        let out = usageFile
        try? FS.mkdirp(env.appSupport)
        Task.detached {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
            p.arguments = ["-I", script, "--out", out]
            p.standardOutput = FileHandle.nullDevice
            p.standardError = FileHandle.nullDevice
            let ok: Bool
            do { try p.run(); p.waitUntilExit(); ok = p.terminationStatus == 0 } catch { ok = false }
            await MainActor.run {
                self.countingUsage = false
                if ok { self.loadUsage(); self.recompute(); self.toast = L("调用次数已更新") }
                else { self.fail(L("没统计成功：这台电脑上找不到 python3")) }
            }
        }
    }

    // MARK: - 动作

    /// 批量动作的种类：每种动作的提示都是整句，方便各语言按自己的语序翻
    enum Verb { case disable, enable, move, handle }

    /// done：全部成功时的提示
    func perform(_ verb: Verb, _ items: [SkillItem], done: String, _ act: @escaping (Actions, SkillItem) throws -> SkillOperation) {
        let actions = self.actions
        let n = items.count
        let title: String
        switch verb {
        case .disable: title = L("停用 %@ 个", n)
        case .enable: title = L("启用 %@ 个", n)
        case .move: title = L("移走 %@ 个", n)
        case .handle: title = L("处理 %@ 个", n)
        }
        let (batch, errors) = actions.runBatch(title: title, items: items) { try act(actions, $0) }
        if !batch.ops.isEmpty { lastBatch = batch }
        if errors.isEmpty {
            toast = done
        } else if batch.ops.isEmpty {
            switch verb {
            case .disable: fail(L("没停用成功：%@", errors.first!))
            case .enable: fail(L("没启用成功：%@", errors.first!))
            case .move: fail(L("没移走成功：%@", errors.first!))
            case .handle: fail(L("没处理成功：%@", errors.first!))
            }
        } else {
            fail(L("完成 %@ 个，%@ 个没成功：%@", batch.ops.count, errors.count, errors.first!))
        }
        refresh()
    }

    func disable(_ items: [SkillItem]) {
        perform(.disable, items, done: items.count == 1 ? L("已停用「%@」。新开对话后生效", items[0].name) : L("已停用 %@ 个。新开对话后生效", items.count)) { try $0.disable($1) }
    }
    func enable(_ items: [SkillItem]) {
        perform(.enable, items, done: items.count == 1 ? L("已启用「%@」。新开对话后生效", items[0].name) : L("已启用 %@ 个。新开对话后生效", items.count)) { try $0.enable($1) }
    }
    func delete(_ items: [SkillItem]) {
        perform(.move, items, done: items.count == 1 ? L("已把「%@」移到回收站，30 天内可以恢复", items[0].name)
                                                     : L("已把 %@ 个 Skill 移到回收站，30 天内可以恢复", items.count)) { try $0.delete($1) }
    }

    func apply(_ action: SuggestedAction, ids: [String]) {
        let items = ids.compactMap(item)
        switch action {
        case .delete: delete(items)
        case .disable: disable(items)
        case .none: break
        }
    }

    func undoLast() {
        guard let b = lastBatch else { return }
        do { try actions.undo(b); toast = L("已撤销，%@ 个 Skill 恢复原样", b.ops.count) }
        catch { fail(error.localizedDescription) }
        lastBatch = nil
        refresh()
    }

    func restore(_ t: TrashEntry) {
        do {
            let op = try actions.restore(t)
            lastBatch = actions.record(title: L("已恢复「%@」", t.meta.name), ops: [op])
            toast = L("已恢复「%@」", t.meta.name)
        } catch { fail(error.localizedDescription) }
        refresh()
    }

    func purge(_ t: TrashEntry) {
        do { try actions.purge(t); toast = L("已彻底删除「%@」", t.meta.name) } catch { fail(error.localizedDescription) }
        refresh()
    }

    // MARK: - 忽略

    func ignore(_ f: Finding) { ignored.insert(f.id); saveIgnored(); recompute() }
    func ignoreAll(_ k: FindingKind) {
        let list = shown.of(k)
        guard !list.isEmpty else { return }
        list.forEach { ignored.insert($0.id) }
        saveIgnored(); recompute()
        toast = L("已忽略「%@」的 %@ 条建议。清单底部可以恢复", k.label, list.count)
    }
    func restoreAll() {
        let list = trash
        var ops: [SkillOperation] = [], errs = 0
        for t in list { do { ops.append(try actions.restore(t)) } catch { errs += 1 } }
        if !ops.isEmpty { lastBatch = actions.record(title: L("已恢复 %@ 个", ops.count), ops: ops) }
        if errs == 0 { toast = L("已恢复 %@ 个", ops.count) } else { fail(L("恢复了 %@ 个，%@ 个没成功", ops.count, errs)) }
        refresh()
    }
    /// 同一个插件里一共有几个 skill（开关插件前告诉用户会连带几个）
    func pluginSiblings(_ s: SkillItem) -> Int {
        guard let p = s.plugin else { return 1 }
        return skills.filter { $0.tool == s.tool && $0.plugin == p }.count
    }
    /// 拨开关：普通 skill 直接开/关；插件里的要先确认（会连带整个插件）
    func toggle(_ s: SkillItem) {
        if s.togglesWholePlugin { pendingPlugin = s; return }
        if s.isActive { disable([s]) } else { enable([s]) }
    }
    func confirmPluginToggle() {
        guard let s = pendingPlugin else { return }
        pendingPlugin = nil
        if s.isActive { disable([s]) } else { enable([s]) }
    }
    func askDelete(_ items: [SkillItem]) { pendingDelete = items.filter(\.canDelete) }
    func confirmDelete() { let items = pendingDelete; pendingDelete = []; if !items.isEmpty { delete(items) } }

    /// 切换界面语言；nil = 跟随系统。体检建议里的文字是扫描时生成的，所以要重新算一遍
    func setLanguage(_ choice: String?) {
        Loc.set(choice)
        lang = Loc.lang
        refresh()
    }

    func go(_ t: MainTab, filter f: ListFilter? = nil) { tab = t; if let f { filter = f } }
    /// 打开某个工具体检里的某一条
    func open(_ f: Finding, in t: Tool) { focus = f; healthScope = .tool(t); tab = .health }
    /// 去处理「先处理这几个」里的一条
    func start(_ p: Priority) {
        switch p.kind {
        case .idle: healthScope = .overview; tab = .health; idleSheet = p
        case .heavy: if let id = p.targets.first { show(id) }
        case .duplicate, .long: if let f = p.finding { open(f, in: p.tool) }
        }
    }
    func clearIgnored() { ignored = []; saveIgnored(); recompute() }

    func loadIgnored() {
        if let d = FileManager.default.contents(atPath: env.stateFile),
           let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
           let arr = j["ignored"] as? [String] { ignored = Set(arr) }
    }
    func saveIgnored() {
        try? FS.mkdirp(env.appSupport)
        let d = try? JSONSerialization.data(withJSONObject: ["ignored": Array(ignored).sorted()], options: [.prettyPrinted])
        try? d?.write(to: URL(fileURLWithPath: env.stateFile))
    }

    // MARK: - 其它

    func reveal(_ s: SkillItem) {
        NSWorkspace.shared.selectFile(s.path + "/SKILL.md", inFileViewerRootedAtPath: s.path)
    }
    func openSkillMd(_ s: SkillItem) {
        NSWorkspace.shared.open(URL(fileURLWithPath: s.path + "/SKILL.md"))
    }
    /// 从体检页跳到列表里的某一个；被当前筛选挡住时把筛选放开
    func show(_ id: String) {
        search = ""; onlyOff = false
        if !rows(filter).contains(where: { $0.has(id) }) { filter = .all }
        if let r = rows(filter).first(where: { $0.has(id) }) {
            if scope == .own && !r.own { scope = .all }
            if scope == .bundled && r.own { scope = .own }
        }
        selection = id; tab = .all
    }

    /// 移走 s 会影响到的工具：共用这个目录的，加上别处指向它的快捷方式
    func affected(_ s: SkillItem) -> [Tool] {
        guard !s.isSymlink else { return [s.tool] }
        var seen = Set<Tool>()
        return ([s.tool] + s.sharedWith + ToolDiscovery.dependents(of: s, in: allItems).map(\.tool)).filter { seen.insert($0).inserted }
    }
}
