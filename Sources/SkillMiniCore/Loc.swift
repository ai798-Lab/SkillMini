import Foundation

/// 界面多语言。
/// - 原文就是代码里的简体中文：`L("已停用")`、`L("已停用 %ld 个", n)`。
/// - 译文放在 `loc/<语言>.json`，键是中文原文，值是译文；找不到就显示中文原文（开发时一眼能看出漏翻）。
/// - 复数：带数量的句子，译文可以另给 `原文|one`、`原文|few` 等变体，按第一个整数参数挑（CLDR 整数规则）。
/// - 句中要高亮的部分用 ⟦ ⟧ 包起来，界面层负责上色。
public enum Loc {
    /// 支持的语言（简体中文是原文）
    public static let supported = ["zh-Hans", "zh-Hant", "en", "ja", "ko", "es", "fr", "de", "it", "pt-BR",
                                   "ru", "ar", "tr", "vi", "id", "th"]
    /// 每种语言用它自己的文字写的名字，放在语言菜单里
    public static let nativeNames: [String: String] = [
        "zh-Hans": "简体中文", "zh-Hant": "繁體中文", "en": "English", "ja": "日本語", "ko": "한국어",
        "es": "Español", "fr": "Français", "de": "Deutsch", "it": "Italiano", "pt-BR": "Português (Brasil)",
        "ru": "Русский", "ar": "العربية", "tr": "Türkçe", "vi": "Tiếng Việt", "id": "Bahasa Indonesia", "th": "ไทย"
    ]
    public static let prefKey = "SkillMiniLanguage"

    nonisolated(unsafe) public private(set) static var lang = "zh-Hans"
    nonisolated(unsafe) private static var table: [String: String] = [:]
    nonisolated(unsafe) private static var dir = ""

    public static var isRTL: Bool { lang == "ar" }
    /// 两句话拼在一起时中间要不要空格：中日文不要，其余语言要
    /// 并列名单（工具名、Skill 名）的分隔；「、」那个键是接理由用的，在很多语言里译成句号或分号
    public static var listGap: String { ["zh-Hans", "zh-Hant", "ja"].contains(lang) ? "、" : lang == "ar" ? "، " : ", " }
    public static var sentenceGap: String { ["zh-Hans", "zh-Hant", "ja"].contains(lang) ? "" : " " }
    public static var locale: Locale { Locale(identifier: lang) }

    /// 启动时调用一次：dir 是放 json 的文件夹
    public static func load(dir: String) {
        Self.dir = dir
        let env = ProcessInfo.processInfo.environment["SKILLMINI_LANG"]
        let saved = UserDefaults.standard.string(forKey: prefKey)
        use(resolve(env ?? saved, preferred: Locale.preferredLanguages))
    }

    /// 切换语言；nil 表示跟随系统
    public static func set(_ choice: String?) {
        // 同时记到 AppleLanguages：下次启动时系统自带的菜单（编辑、窗口、帮助）也换成这个语言
        if let choice {
            UserDefaults.standard.set(choice, forKey: prefKey)
            UserDefaults.standard.set([choice], forKey: "AppleLanguages")
        } else {
            UserDefaults.standard.removeObject(forKey: prefKey)
            UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        }
        use(resolve(choice, preferred: Locale.preferredLanguages))
    }

    /// 用户手动选的语言（nil = 跟随系统）
    public static var choice: String? { UserDefaults.standard.string(forKey: prefKey) }

    static func use(_ l: String) {
        lang = l
        table = [:]
        guard l != "zh-Hans",
              let d = FileManager.default.contents(atPath: dir + "/\(l).json"),
              let t = try? JSONSerialization.jsonObject(with: d) as? [String: String] else { return }
        table = t
    }

    /// 手动选择优先；否则按系统首选语言顺序找第一个支持的；都没有就用英语
    public static func resolve(_ choice: String?, preferred: [String]) -> String {
        if let c = choice, supported.contains(c) { return c }
        for p in preferred { if let m = match(p) { return m } }
        return "en"
    }

    public static func match(_ id: String) -> String? {
        let p = id.replacingOccurrences(of: "_", with: "-")
        let parts = p.split(separator: "-").map(String.init)
        guard let code = parts.first?.lowercased() else { return nil }
        let rest = parts.dropFirst().map { $0.lowercased() }
        switch code {
        case "zh":
            if rest.contains("hant") || rest.contains(where: { ["tw", "hk", "mo"].contains($0) }) { return "zh-Hant" }
            return "zh-Hans"
        case "pt": return "pt-BR"
        case "in": return "id"
        default: return supported.contains(code) ? code : nil
        }
    }

    /// 取译文并填参数。占位符一律写 %@（要换顺序写 %1$@、%2$@），数字也传进来就行。
    /// 复数按第一个整数参数挑；只为挑复数可以在末尾多传一个整数（格式里用不到的参数会被忽略）
    public static func t(_ key: String, _ args: [Any]) -> String {
        var s: String?
        if let n = args.first(where: { $0 is Int }) as? Int {
            s = table[key + "|" + plural(n, lang)]
        }
        let fmt = s ?? table[key] ?? key
        guard !args.isEmpty, fmt.contains("%") else { return fmt }
        let cv: [CVarArg] = args.map { a in
            switch a {
            case let i as Int: return NSNumber(value: i)
            case let str as String: return str as NSString
            case let sub as Substring: return String(sub) as NSString
            default: return String(describing: a) as NSString
            }
        }
        return String(format: fmt, locale: locale, arguments: cv)
    }

    /// CLDR 整数复数类别（只覆盖本 App 支持的语言）
    public static func plural(_ n: Int, _ lang: String) -> String {
        let a = abs(n)
        switch lang {
        case "en", "de", "it", "es", "tr":
            return a == 1 ? "one" : "other"
        case "fr", "pt-BR":
            return a <= 1 ? "one" : "other"
        case "ru":
            let m10 = a % 10, m100 = a % 100
            if m10 == 1 && m100 != 11 { return "one" }
            if (2...4).contains(m10) && !(12...14).contains(m100) { return "few" }
            return "many"
        case "ar":
            let m100 = a % 100
            if a == 0 { return "zero" }
            if a == 1 { return "one" }
            if a == 2 { return "two" }
            if (3...10).contains(m100) { return "few" }
            if (11...99).contains(m100) { return "many" }
            return "other"
        default:
            return "other"
        }
    }

    /// 存在简介卡里的类型 / 来源原值 → 界面上显示的说法
    public static func cardLabel(_ raw: String) -> String {
        switch raw {
        case "私有资产型": return L("私人资料")
        case "通用方法型": return L("通用方法")
        case "外部工具接入型": return L("接外部工具")
        case "自己写的": return L("自己写的")
        case "第三方": return L("第三方")
        case "插件自带": return L("插件自带")
        case "快捷方式": return L("快捷方式")
        case "arkcli 托管": return L("arkcli 托管")
        default: return raw
        }
    }
}

/// 界面文案入口：L("中文原文", 参数…)
public func L(_ key: String, _ args: Any...) -> String { Loc.t(key, args) }
