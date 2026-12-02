import Foundation

/// 预览与导出共用的块级 Markdown 结构。
/// 只覆盖写作常用语法，不做完整 CommonMark 解析。
public enum MarkdownBlock: Hashable, Sendable {
    /// 标题，level 为 1~6
    case heading(level: Int, text: String)
    /// 段落，软换行保留为 `\n`
    case paragraph(String)
    /// 无序列表项
    case bullet(String)
    /// 有序列表项，number 为原编号
    case ordered(number: Int, text: String)
    /// 代码块，language 可能为空串
    case codeBlock(language: String, code: String)
    /// 引用块，多行合并为一个
    case quote(String)
    /// 分隔线
    case horizontalRule
}

/// 轻量块级 Markdown 解析器，输出可直接用于预览排版与 HTML 生成
public enum MarkdownBlocks {
    /// 把 Markdown 文本解析为块序列
    public static func parse(_ text: String) -> [MarkdownBlock] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.components(separatedBy: "\n")

        var blocks: [MarkdownBlock] = []
        var paragraphLines: [String] = []
        var quoteLines: [String] = []

        var inFence = false
        var fenceMarker = ""
        var fenceLanguage = ""
        var codeLines: [String] = []

        /// 把已收集的段落行合并成一个段落
        func flushParagraph() {
            guard !paragraphLines.isEmpty else { return }
            blocks.append(.paragraph(paragraphLines.joined(separator: "\n")))
            paragraphLines.removeAll()
        }

        /// 把已收集的引用行合并成一个引用块
        func flushQuote() {
            guard !quoteLines.isEmpty else { return }
            blocks.append(.quote(quoteLines.joined(separator: "\n")))
            quoteLines.removeAll()
        }

        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            // 代码块内部：只找结束围栏，其余原样收集
            if inFence {
                if trimmed.hasPrefix(fenceMarker) {
                    blocks.append(.codeBlock(language: fenceLanguage, code: codeLines.joined(separator: "\n")))
                    inFence = false
                    fenceMarker = ""
                    fenceLanguage = ""
                    codeLines.removeAll()
                } else {
                    codeLines.append(line)
                }
                continue
            }

            // 代码围栏开始
            if trimmed.hasPrefix("```") || trimmed.hasPrefix("~~~") {
                flushParagraph()
                flushQuote()
                fenceMarker = String(trimmed.prefix(3))
                fenceLanguage = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                inFence = true
                codeLines.removeAll()
                continue
            }

            // 空行结束段落与引用
            if trimmed.isEmpty {
                flushParagraph()
                flushQuote()
                continue
            }

            // 分隔线必须先于列表判断，避免 `- - -` 被当成列表
            if isHorizontalRule(trimmed) {
                flushParagraph()
                flushQuote()
                blocks.append(.horizontalRule)
                continue
            }

            if let (level, headingText) = heading(of: line) {
                flushParagraph()
                flushQuote()
                blocks.append(.heading(level: level, text: headingText))
                continue
            }

            if let quoteText = blockquote(of: line) {
                flushParagraph()
                quoteLines.append(quoteText)
                continue
            }

            if let (number, itemText) = orderedItem(of: line) {
                flushParagraph()
                flushQuote()
                blocks.append(.ordered(number: number, text: itemText))
                continue
            }

            if let itemText = bulletItem(of: line) {
                flushParagraph()
                flushQuote()
                blocks.append(.bullet(itemText))
                continue
            }

            // 普通段落行
            flushQuote()
            paragraphLines.append(trimmed)
        }

        // 文件结束时收尾：未闭合的代码块也保留内容
        if inFence {
            blocks.append(.codeBlock(language: fenceLanguage, code: codeLines.joined(separator: "\n")))
        }
        flushParagraph()
        flushQuote()
        return blocks
    }

    /// 判断去除首尾空白后的一行是否为分隔线
    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        guard let first = trimmed.first, "-*_".contains(first) else { return false }
        let compact = trimmed.filter { !$0.isWhitespace }
        guard compact.count >= 3 else { return false }
        return compact.allSatisfy { $0 == first }
    }

    /// 解析 ATX 标题，返回级别与标题文字
    private static func heading(of line: String) -> (Int, String)? {
        let leadingSpaces = line.prefix { $0 == " " }.count
        guard leadingSpaces <= 3 else { return nil }

        let rest = line.dropFirst(leadingSpaces)
        let hashes = rest.prefix { $0 == "#" }
        guard (1...6).contains(hashes.count) else { return nil }

        let afterHashes = rest.dropFirst(hashes.count)
        guard afterHashes.isEmpty || afterHashes.first == " " || afterHashes.first == "\t" else {
            return nil
        }
        return (hashes.count, afterHashes.trimmingCharacters(in: .whitespaces))
    }

    /// 解析引用行，去掉 `>` 与紧跟的一个空格
    private static func blockquote(of line: String) -> String? {
        let leadingSpaces = line.prefix { $0 == " " }.count
        guard leadingSpaces <= 3 else { return nil }

        let rest = line.dropFirst(leadingSpaces)
        guard rest.first == ">" else { return nil }

        var content = rest.dropFirst()
        if content.first == " " { content = content.dropFirst() }
        return String(content)
    }

    /// 解析无序列表项，返回去掉了标记的正文
    private static func bulletItem(of line: String) -> String? {
        let leadingSpaces = line.prefix { $0 == " " || $0 == "\t" }.count
        let rest = line.dropFirst(leadingSpaces)
        guard let marker = rest.first, "-*+".contains(marker) else { return nil }

        let afterMarker = rest.dropFirst()
        guard afterMarker.first == " " || afterMarker.first == "\t" else { return nil }
        return afterMarker.trimmingCharacters(in: .whitespaces)
    }

    /// 解析有序列表项，返回编号与正文
    private static func orderedItem(of line: String) -> (Int, String)? {
        let leadingSpaces = line.prefix { $0 == " " || $0 == "\t" }.count
        let rest = line.dropFirst(leadingSpaces)

        let digits = rest.prefix { $0.isNumber }
        guard !digits.isEmpty, digits.count <= 9, let number = Int(digits) else { return nil }

        let afterDigits = rest.dropFirst(digits.count)
        guard let separator = afterDigits.first, separator == "." || separator == ")" else { return nil }

        let afterSeparator = afterDigits.dropFirst()
        guard afterSeparator.first == " " || afterSeparator.first == "\t" else { return nil }
        return (number, afterSeparator.trimmingCharacters(in: .whitespaces))
    }
}
