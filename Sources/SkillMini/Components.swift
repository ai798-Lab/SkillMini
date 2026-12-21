import SwiftUI
import SkillMiniCore

/// 一个 skill 的小标签：工具、来源、状态
struct SkillBadges: View {
    @EnvironmentObject var store: AppStore
    let s: SkillItem
    var showTool = true
    var body: some View {
        HStack(spacing: 4) {
            if showTool { Chip(s.tool.label) }
            if s.source == .plugin { Chip(L("插件 · %@", String(s.plugin?.split(separator: "@").first ?? ""))) }
            else if s.source != .personal { Chip(s.source.label) }
            switch s.state {
            case .enabled: EmptyView()
            case .disabled: Chip(L("已停用"), .amber)
            case .pluginOff: Chip(L("插件已停用"), .amber)
            }
            if s.symlinkBroken { Chip(L("快捷方式已失效"), .red) }
            else if s.isSymlink { Chip(L("快捷方式")) }
            if let m = s.managedBy { Chip(L("由 %@ 安装", m)) }
        }
    }
}

enum Fmt {
    static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Loc.locale
        f.setLocalizedDateFormatFromTemplate(Calendar.current.isDate(d, equalTo: Date(), toGranularity: .year) ? "MMMd" : "yMMMd")
        return f.string(from: d)
    }
    static func isoDay(_ d: Date) -> String { let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d) }
    static func shortDay(_ d: Date) -> String { let f = DateFormatter(); f.locale = Loc.locale; f.setLocalizedDateFormatFromTemplate("MMdd"); return f.string(from: d) }
    static func time(_ d: Date) -> String { let f = DateFormatter(); f.dateFormat = "HH:mm"; return f.string(from: d) }
    static func chars(_ n: Int) -> String {
        n >= 10_000 ? n.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)).locale(Loc.locale)) : n.formatted(.number.locale(Loc.locale))
    }
    /// 15200 → 15.2K
    static func k(_ n: Int) -> String {
        n >= 1000 ? String(format: n % 1000 == 0 ? "%.0fK" : "%.1fK", Double(n) / 1000) : "\(n)"
    }
    static func ago(_ d: Date) -> String {
        let days = Int(Date().timeIntervalSince(d) / 86400)
        return days <= 0 ? L("今天") : (days < 60 ? L("%@ 天前", days) : day(d))
    }
    static func bytes(_ n: Int) -> String { n >= 1024 ? String(format: "%.1f KB", Double(n) / 1024) : "\(n) B" }
    static func home(_ p: String) -> String {
        let h = NSHomeDirectory()
        return p.hasPrefix(h) ? "~" + p.dropFirst(h.count) : p
    }
    static func pad(_ n: Int) -> String { String(format: "%02d", n) }
}
