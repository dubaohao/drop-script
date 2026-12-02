import Foundation

/// Markdown 语法片段的类型，供编辑器做语法高亮
public enum MarkdownTokenKind: Hashable, Sendable {
    /// 标题行，附带 1~6 的级别
    case heading(level: Int)
    /// 加粗
    case bold
    /// 斜体
    case italic
    /// 行内代码
    case inlineCode
    /// 代码块（含围栏行）
    case codeFence
    /// 链接
    case link
    /// 引用标记 `>`
    case blockquoteMarker
    /// 列表标记 `-`、`*`、`1.` 等
    case listMarker
    /// 分隔线
    case horizontalRule
}

/// 一个 Markdown 语法片段，位置使用 UTF-16 下标，可直接用于 NSTextStorage
public struct MarkdownToken: Hashable, Sendable {
    public let kind: MarkdownTokenKind
    public let location: Int
    public let length: Int

    /// 创建语法片段
    public init(kind: MarkdownTokenKind, location: Int, length: Int) {
        self.kind = kind
        self.location = location
        self.length = length
    }

    /// 片段对应的 NSRange
    public var range: NSRange {
        NSRange(location: location, length: length)
    }
}

/// 轻量 Markdown 语法扫描器。
/// 只识别写作时最常用的结构，不追求完整 CommonMark 语义；输出位置供编辑器按可视区上色。
public enum MarkdownSyntax {
    /// 行内代码：`code`
    private static let inlineCodeRegex = try! NSRegularExpression(pattern: #"`[^`\n]+`"#)
    /// 链接：[文字](地址)
    private static let linkRegex = try! NSRegularExpression(pattern: #"\[[^\]\n]+\]\([^)\n]+\)"#)
    /// 加粗：**文字** 或 __文字__
    private static let boldRegex = try! NSRegularExpression(pattern: #"\*\*[^\n]+?\*\*|__[^\n]+?__"#)
    /// 斜体：*文字* 或 _文字_，通过前后断言避开加粗
    private static let italicRegex = try! NSRegularExpression(
        pattern: #"(?<!\*)\*[^*\n]+?\*(?!\*)|(?<!_)_[^_\n]+?_(?!_)"#
    )
    /// 引用标记：行首的 >
    private static let blockquoteRegex = try! NSRegularExpression(pattern: #"^\s{0,3}(>+)"#)
    /// 列表标记：行首的 -、*、+ 或 1. / 1)
    private static let listMarkerRegex = try! NSRegularExpression(pattern: #"^\s{0,3}([-*+]|\d{1,9}[.)])(?=\s)"#)
    /// 分隔线：---、***、___
    private static let horizontalRuleRegex = try! NSRegularExpression(
        pattern: #"^\s{0,3}([-*_])(\s*\1){2,}\s*$"#
    )

    /// 扫描全文，返回按位置排序的语法片段
    public static func tokens(in text: String) -> [MarkdownToken] {
        let ns = text as NSString
        guard ns.length > 0 else { return [] }

        var tokens: [MarkdownToken] = []
        var inFence = false
        var index = 0

        while index < ns.length {
            var lineStart = 0
            var lineEnd = 0
            var contentsEnd = 0
            ns.getLineStart(
                &lineStart,
                end: &lineEnd,
                contentsEnd: &contentsEnd,
                for: NSRange(location: index, length: 0)
            )

            let contentRange = NSRange(location: lineStart, length: contentsEnd - lineStart)
            let line = ns.substring(with: contentRange)
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // 代码围栏：开和关都算作代码块片段
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                inFence.toggle()
                tokens.append(MarkdownToken(kind: .codeFence, location: lineStart, length: contentRange.length))
                index = max(lineEnd, index + 1)
                continue
            }

            if inFence {
                tokens.append(MarkdownToken(kind: .codeFence, location: lineStart, length: contentRange.length))
                index = max(lineEnd, index + 1)
                continue
            }

            if !trimmed.isEmpty {
                if horizontalRuleRegex.firstMatch(in: line, range: NSRange(location: 0, length: (line as NSString).length)) != nil {
                    tokens.append(MarkdownToken(kind: .horizontalRule, location: lineStart, length: contentRange.length))
                } else if let heading = headingLevel(of: line) {
                    tokens.append(MarkdownToken(kind: .heading(level: heading), location: lineStart, length: contentRange.length))
                } else {
                    // 引用与列表标记只标符号本身，正文仍按行内语法扫描
                    let lineNS = line as NSString
                    let fullLine = NSRange(location: 0, length: lineNS.length)

                    if let match = blockquoteRegex.firstMatch(in: line, range: fullLine) {
                        let marker = match.range(at: 1)
                        tokens.append(MarkdownToken(kind: .blockquoteMarker, location: lineStart + marker.location, length: marker.length))
                    }

                    if let match = listMarkerRegex.firstMatch(in: line, range: fullLine) {
                        let marker = match.range(at: 1)
                        tokens.append(MarkdownToken(kind: .listMarker, location: lineStart + marker.location, length: marker.length))
                    }

                    tokens.append(contentsOf: inlineTokens(in: line, offset: lineStart))
                }
            }

            index = max(lineEnd, index + 1)
        }

        return tokens.sorted {
            if $0.location == $1.location { return $0.length > $1.length }
            return $0.location < $1.location
        }
    }

    /// 判断一行是否是 ATX 标题，返回级别
    private static func headingLevel(of line: String) -> Int? {
        let leadingSpaces = line.prefix { $0 == " " }.count
        guard leadingSpaces <= 3 else { return nil }

        let trimmed = line.dropFirst(leadingSpaces)
        let hashes = trimmed.prefix { $0 == "#" }
        guard (1...6).contains(hashes.count) else { return nil }

        let rest = trimmed.dropFirst(hashes.count)
        guard rest.isEmpty || rest.first == " " || rest.first == "\t" else { return nil }
        return hashes.count
    }

    /// 扫描一行中的行内语法，结果位置加上行首偏移
    private static func inlineTokens(in line: String, offset: Int) -> [MarkdownToken] {
        let lineNS = line as NSString
        let fullRange = NSRange(location: 0, length: lineNS.length)
        var result: [MarkdownToken] = []

        // 先取链接与行内代码，斜体需要避开它们的范围
        let links = linkRegex.matches(in: line, range: fullRange)
        let codes = inlineCodeRegex.matches(in: line, range: fullRange)
        let bolds = boldRegex.matches(in: line, range: fullRange)
        let italics = italicRegex.matches(in: line, range: fullRange)

        let linkRanges = links.map(\.range)
        let codeRanges = codes.map(\.range)
        let boldRanges = bolds.map(\.range)

        for match in links {
            result.append(MarkdownToken(kind: .link, location: offset + match.range.location, length: match.range.length))
        }
        for match in codes {
            result.append(MarkdownToken(kind: .inlineCode, location: offset + match.range.location, length: match.range.length))
        }
        for match in bolds {
            result.append(MarkdownToken(kind: .bold, location: offset + match.range.location, length: match.range.length))
        }
        for match in italics {
            let range = match.range
            let conflicts = (linkRanges + codeRanges + boldRanges).contains {
                NSIntersectionRange($0, range).length > 0
            }
            guard !conflicts else { continue }
            result.append(MarkdownToken(kind: .italic, location: offset + range.location, length: range.length))
        }

        return result
    }
}
