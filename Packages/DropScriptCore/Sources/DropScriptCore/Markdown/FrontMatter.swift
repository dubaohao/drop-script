import Foundation

/// Markdown 文件的 front-matter 读写。
/// 只支持「键: 值」这样的扁平结构，足够存放 id、标题、状态等元数据。
public struct FrontMatter: Equatable, Sendable {
    /// 字段表，键为字段名
    public var fields: [String: String]

    /// 用字段表构造 front-matter
    public init(_ fields: [String: String] = [:]) {
        self.fields = fields
    }

    /// 按下标读写字段
    public subscript(key: String) -> String? {
        get { fields[key] }
        set { fields[key] = newValue }
    }

    /// 把完整文本拆成 front-matter 与正文；没有 front-matter 时返回空表与原文
    public static func parse(_ text: String) -> (frontMatter: FrontMatter, body: String) {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else {
            return (FrontMatter(), text)
        }
        guard let closeIndex = lines.dropFirst().firstIndex(where: {
            $0.trimmingCharacters(in: .whitespaces) == "---"
        }) else {
            return (FrontMatter(), text)
        }

        var fields: [String: String] = [:]
        for line in lines[1..<closeIndex] {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty else { continue }
            fields[key] = Self.unquote(
                String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)
            )
        }

        let body = lines[(closeIndex + 1)...].joined(separator: "\n")
        return (FrontMatter(fields), body)
    }

    /// 生成带分隔符的 front-matter 文本块；字段为空时返回空串
    public func render() -> String {
        guard !fields.isEmpty else { return "" }
        let header = fields.keys.sorted()
            .map { "\($0): \(fields[$0] ?? "")" }
            .joined(separator: "\n")
        return "---\n\(header)\n---\n"
    }

    /// 去掉值两端的双引号，兼容手写的 YAML 字符串
    private static func unquote(_ value: String) -> String {
        guard value.count >= 2, value.hasPrefix("\""), value.hasSuffix("\"") else {
            return value
        }
        return String(value.dropFirst().dropLast())
    }
}
