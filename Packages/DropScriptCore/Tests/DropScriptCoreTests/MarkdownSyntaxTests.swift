import XCTest
@testable import DropScriptCore

final class MarkdownSyntaxTests: XCTestCase {
    /// 标题应被识别为 heading，并带正确级别
    func testHeadingToken() {
        let tokens = MarkdownSyntax.tokens(in: "## 第二节\n正文")

        XCTAssertTrue(tokens.contains { $0.kind == .heading(level: 2) && $0.location == 0 })
    }

    /// 代码块里的 # 不能当标题
    func testFenceSkipsHeading() {
        let text = """
        ```swift
        # 不是标题
        ```
        """
        let tokens = MarkdownSyntax.tokens(in: text)

        XCTAssertFalse(tokens.contains { if case .heading = $0.kind { return true } else { return false } })
        XCTAssertTrue(tokens.contains { $0.kind == .codeFence })
    }

    /// 行内语法应分别产出加粗、斜体、代码与链接片段
    func testInlineTokens() {
        let tokens = MarkdownSyntax.tokens(in: "正文 **加粗** 和 *斜体*，还有 `代码` 与 [链接](https://example.com)。")
        let kinds = Set(tokens.map(\.kind))

        XCTAssertTrue(kinds.contains(.bold))
        XCTAssertTrue(kinds.contains(.italic))
        XCTAssertTrue(kinds.contains(.inlineCode))
        XCTAssertTrue(kinds.contains(.link))
    }

    /// 大纲应忽略代码块，并使用 UTF-16 位置
    func testOutlineSkipsCodeFenceAndUsesUTF16Offsets() {
        let text = "😀\n# 第一章\n```\n## 不是标题\n```\n## 第二节\n"
        let headings = MarkdownOutline.headings(in: text)

        XCTAssertEqual(headings.map(\.level), [1, 2])
        XCTAssertEqual(headings.map(\.title), ["第一章", "第二节"])
        XCTAssertEqual(headings[0].location, 3)
    }

    /// 引用与列表标记只覆盖符号本身
    func testQuoteAndListMarkers() {
        let tokens = MarkdownSyntax.tokens(in: "> 引用\n- 列表\n")
        let quote = tokens.first { $0.kind == .blockquoteMarker }
        let list = tokens.first { $0.kind == .listMarker }

        XCTAssertEqual(quote?.location, 0)
        XCTAssertEqual(quote?.length, 1)
        XCTAssertEqual(list?.location, 5)
        XCTAssertEqual(list?.length, 1)
    }

    /// 分隔线不能被误判成列表标记
    func testHorizontalRule() {
        let tokens = MarkdownSyntax.tokens(in: "---\n")
        let rule = tokens.first { $0.kind == .horizontalRule }

        XCTAssertNotNil(rule)
        XCTAssertFalse(tokens.contains { $0.kind == .listMarker })
    }
}
