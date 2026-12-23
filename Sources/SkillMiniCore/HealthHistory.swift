import Foundation

/// 每次扫描记一笔，体检页据此显示「和上次比」。只存在本机。
public struct HealthSnapshot: Codable, Sendable, Equatable {
    public var date: Date
    public var score: Int
    public var squeezed: Int
    /// 启用中的、已停用的 Skill（按原始位置记，停用后搬走也认得出）
    public var active: [String]
    public var off: [String]
    /// 打分规则的版本；规则变了，前后的分数不能比
    public var rules: Int? = HealthHistory.rules
    /// Codex 当时带不带描述；这条变了，分数也不能比
    public var codexDescribes: Bool?

    public init(date: Date = Date(), score: Int, squeezed: Int, active: [String], off: [String]) {
        self.date = date; self.score = score; self.squeezed = squeezed
        self.active = active.sorted(); self.off = off.sorted()
    }
    public init(date: Date = Date(), score s: HealthScore, skills: [SkillItem], codexDescribes: Bool = false) {
        self.init(date: date, score: s.total, squeezed: s.squeezedCount,
                  active: skills.filter(\.isActive).map(Self.key), off: skills.filter { !$0.isActive }.map(Self.key))
        self.codexDescribes = codexDescribes
    }
    static func key(_ s: SkillItem) -> String { s.tool.rawValue + "|" + s.originalPath }

    /// 除时间外完全一样
    public func same(as o: HealthSnapshot) -> Bool {
        score == o.score && squeezed == o.squeezed && active == o.active && off == o.off && comparable(to: o)
    }
    /// 打分规则一样，才能比
    func comparable(to o: HealthSnapshot) -> Bool { rules == o.rules && codexDescribes == o.codexDescribes }
    /// 比 old 多装了几个
    public func added(since old: HealthSnapshot) -> Int { Set(active + off).subtracting(old.active + old.off).count }
    /// old 里启用、现在停用或不在了的
    public func stopped(since old: HealthSnapshot) -> Int { Set(old.active).subtracting(active).count }
}

public enum HealthHistory {
    static let limit = 60
    /// 2：Codex 改按 token 算，默认不算描述，并数进云端装的插件
    static let rules = 2

    public static func load(env: Env) -> [HealthSnapshot] {
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return FileManager.default.contents(atPath: env.healthHistory).flatMap { try? d.decode([HealthSnapshot].self, from: $0) } ?? []
    }

    /// 记下这一次，返回拿来比较的上一次；没变化就不重复记，仍和更早那次比
    @discardableResult
    public static func record(_ now: HealthSnapshot, env: Env) -> HealthSnapshot? {
        var list = load(env: env)
        if let last = list.last, last.same(as: now) { return list.dropLast().last { $0.comparable(to: now) } }
        let previous = list.last { $0.comparable(to: now) }
        list.append(now)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        try? FS.mkdirp(env.appSupport)
        try? e.encode(Array(list.suffix(limit))).write(to: URL(fileURLWithPath: env.healthHistory), options: .atomic)
        return previous
    }
}
