import Foundation

/// 大纲中的一条标题
public struct OutlineItem: Identifiable, Hashable, Sendable {
    /// 标题级别，1 表示一级标题
    public let level: Int
    /// 去掉 # 与首尾空白后的标题文字
    public let title: String
    /// 标题整行的 UTF-16 起始位置
    public let location: Int
    /// 标题整行的 UTF-16 长度（不含换行符）
    public let length: Int

    /// 用标题位置作为稳定标识
    public var id: Int { location }

    /// 标题整行对应的 NSRange
    public var range: NSRange { NSRange(location: location, length: length) }

    /// 创建大纲条目
    public init(level: Int, title: String, location: Int, length: Int) {
        self.level = level
        self.title = title
        self.location = location
        self.length = length
    }
}

/// 从 Markdown 正文生成大纲
public enum MarkdownOutline {
    /// 提取所有标题，自动忽略代码块里的 # 行
    public static func headings(in text: String) -> [OutlineItem] {
        let ns = text as NSString
        var items: [OutlineItem] = []

        for token in MarkdownSyntax.tokens(in: text) {
            guard case let .heading(level) = token.kind else { continue }

            let lineRange = NSRange(location: token.location, length: token.length)
            guard lineRange.length > 0, NSMaxRange(lineRange) <= ns.length else { continue }

            let line = ns.substring(with: lineRange)
            let title = titleText(from: line)
            items.append(
                OutlineItem(
                    level: level,
                    title: title.isEmpty ? "（空标题）" : title,
                    location: token.location,
                    length: token.length
                )
            )
        }
        return items
    }

    /// 从标题行里剥掉 # 前缀与结尾的 # 后缀
    private static func titleText(from line: String) -> String {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        let withoutPrefix = trimmed.drop(while: { $0 == "#" })
        let text = String(withoutPrefix).trimmingCharacters(in: .whitespaces)
        return text.replacingOccurrences(
            of: #"\s+#+\s*$"#,
            with: "",
            options: .regularExpression
        )
    }
}
