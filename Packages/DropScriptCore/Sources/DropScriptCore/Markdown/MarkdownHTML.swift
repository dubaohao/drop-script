import Foundation

/// 把 Markdown 渲染成 HTML 片段，供 EPUB 导出使用。
/// 只处理写作常用语法，输出会做完整的 HTML 转义。
public enum MarkdownHTML {
    /// 链接：[文字](地址)
    private static let linkPattern = #"\[([^\]\n]+)\]\(([^)\n]+)\)"#
    /// 加粗：**文字** 或 __文字__
    private static let boldStarPattern = #"\*\*([^\n]+?)\*\*"#
    private static let boldUnderscorePattern = #"__([^\n]+?)__"#
    /// 斜体：*文字* 或 _文字_，用前后断言避开加粗
    private static let italicStarPattern = #"(?<!\*)\*([^*\n]+?)\*(?!\*)"#
    private static let italicUnderscorePattern = #"(?<!_)_([^_\n]+?)_(?!_)"#

    /// 把 Markdown 文本转换为 HTML 片段
    public static func fragment(from markdown: String) -> String {
        let blocks = MarkdownBlocks.parse(markdown)
        var html: [String] = []
        var index = 0

        while index < blocks.count {
            switch blocks[index] {
            case let .heading(level, text):
                html.append("<h\(level)>\(renderInline(text))</h\(level)>")
                index += 1

            case let .paragraph(text):
                html.append("<p>\(renderInline(text))</p>")
                index += 1

            case .bullet:
                var items: [String] = []
                while index < blocks.count, case let .bullet(text) = blocks[index] {
                    items.append("<li>\(renderInline(text))</li>")
                    index += 1
                }
                html.append("<ul>\n\(items.joined(separator: "\n"))\n</ul>")

            case .ordered:
                var items: [String] = []
                while index < blocks.count, case let .ordered(_, text) = blocks[index] {
                    items.append("<li>\(renderInline(text))</li>")
                    index += 1
                }
                html.append("<ol>\n\(items.joined(separator: "\n"))\n</ol>")

            case let .codeBlock(language, code):
                let escaped = escape(code)
                if language.isEmpty {
                    html.append("<pre><code>\(escaped)</code></pre>")
                } else {
                    html.append("<pre><code class=\"language-\(escape(language))\">\(escaped)</code></pre>")
                }
                index += 1

            case let .quote(text):
                html.append("<blockquote><p>\(renderInline(text))</p></blockquote>")
                index += 1

            case .horizontalRule:
                html.append("<hr />")
                index += 1
            }
        }

        return html.joined(separator: "\n")
    }

    /// 渲染一行行内语法：先转义，再按行内代码切段，其余部分处理链接、加粗与斜体
    public static func renderInline(_ text: String) -> String {
        let escaped = escape(text)
        let segments = escaped.components(separatedBy: "`")

        var result = ""
        for (index, segment) in segments.enumerated() {
            if index % 2 == 1 {
                // 反引号之间的内容按行内代码处理，不再解析其他语法
                result += "<code>\(segment)</code>"
            } else {
                result += renderFormatting(segment)
            }
        }
        return result
    }

    /// 处理链接、加粗、斜体，并把换行转成 `<br />`
    private static func renderFormatting(_ text: String) -> String {
        var result = text
        result = replace(linkPattern, in: result, template: #"<a href="$2">$1</a>"#)
        result = replace(boldStarPattern, in: result, template: "<strong>$1</strong>")
        result = replace(boldUnderscorePattern, in: result, template: "<strong>$1</strong>")
        result = replace(italicStarPattern, in: result, template: "<em>$1</em>")
        result = replace(italicUnderscorePattern, in: result, template: "<em>$1</em>")
        return result.replacingOccurrences(of: "\n", with: "<br />\n")
    }

    /// 用正则替换文本，模式非法时原样返回
    private static func replace(_ pattern: String, in text: String, template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, range: range, withTemplate: template)
    }

    /// 转义 HTML/XML 特殊字符
    public static func escape(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }
}
