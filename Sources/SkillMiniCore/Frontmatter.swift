import Foundation
import CryptoKit

public enum Frontmatter {
    /// 宽松解析 SKILL.md frontmatter 的 name / description（支持 | > 块标量、引号、多行折叠）。
    public static func parse(_ text: String) -> (name: String?, description: String?) {
        let lines = text.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else { return (nil, nil) }
        var body: [String] = []
        for l in lines.dropFirst() {
            if l.trimmingCharacters(in: .whitespaces) == "---" { break }
            body.append(l)
        }
        func isTopKey(_ l: String) -> Bool {
            guard let first = l.first, first != " ", first != "\t", first != "#" else { return false }
            return l.range(of: #"^[A-Za-z_][\w-]*\s*:"#, options: .regularExpression) != nil
        }
        var name: String?, desc: String?
        var i = 0
        while i < body.count {
            let l = body[i]
            if isTopKey(l) {
                let key = l.split(separator: ":", maxSplits: 1)[0].trimmingCharacters(in: .whitespaces)
                var rest = l.split(separator: ":", maxSplits: 1).count > 1
                    ? String(l.split(separator: ":", maxSplits: 1)[1]).trimmingCharacters(in: .whitespaces) : ""
                var j = i + 1
                var cont: [String] = []
                while j < body.count, !isTopKey(body[j]) {
                    cont.append(body[j].trimmingCharacters(in: .whitespaces)); j += 1
                }
                if ["|", ">", "|-", ">-", "|+", ">+"].contains(rest) { rest = "" }
                let joined = ([rest] + cont).filter { !$0.isEmpty }.joined(separator: " ")
                let value = unquote(joined)
                if key == "name" { name = value }
                if key == "description" { desc = value }
                i = j
            } else { i += 1 }
        }
        return (name?.isEmpty == false ? name : nil, desc?.isEmpty == false ? desc : nil)
    }

    static func unquote(_ s: String) -> String {
        var v = s.trimmingCharacters(in: .whitespaces)
        if v.count >= 2, let f = v.first, let l = v.last, (f == "\"" && l == "\"") || (f == "'" && l == "'") {
            v = String(v.dropFirst().dropLast())
            v = v.replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "''", with: "'")
        }
        return v
    }

    public static func sha16(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined().prefix(16).description
    }
}
