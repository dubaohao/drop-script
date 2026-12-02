import XCTest
@testable import DropScriptCore

final class MarkdownBlocksTests: XCTestCase {
    /// 标题、段落、列表、引用与分隔线按顺序解析
    func testParsesCommonBlocks() {
        let text = """
        # 第一章

        他在屋檐下数雨滴。
        数到第七滴时抬头。

        - 雨声
        - 风声

        1. 第一件事
        2. 第二件事

        > 引用一
        > 引用二

        ---
        """

        let blocks = MarkdownBlocks.parse(text)

        XCTAssertEqual(blocks.count, 8)
        XCTAssertEqual(blocks[0], .heading(level: 1, text: "第一章"))
        XCTAssertEqual(blocks[1], .paragraph("他在屋檐下数雨滴。\n数到第七滴时抬头。"))
        XCTAssertEqual(blocks[2], .bullet("雨声"))
        XCTAssertEqual(blocks[3], .bullet("风声"))
        XCTAssertEqual(blocks[4], .ordered(number: 1, text: "第一件事"))
        XCTAssertEqual(blocks[5], .ordered(number: 2, text: "第二件事"))
        XCTAssertEqual(blocks[6], .quote("引用一\n引用二"))
        XCTAssertEqual(blocks[7], .horizontalRule)
    }

    /// 分隔线不会被误判成列表或标题
    func testHorizontalRule() {
        let blocks = MarkdownBlocks.parse("文字\n\n* * *\n\n---")
        XCTAssertEqual(blocks, [
            .paragraph("文字"),
            .horizontalRule,
            .horizontalRule
        ])
    }

    /// 代码块保留原始缩进与空行，语言标记被记录
    func testCodeBlock() {
        let text = """
        ```swift
        let a = 1

        print(a)
        ```
        """

        let blocks = MarkdownBlocks.parse(text)
        XCTAssertEqual(blocks, [
            .codeBlock(language: "swift", code: "let a = 1\n\nprint(a)")
        ])
    }

    /// 未闭合的代码块也保留已收集的内容
    func testUnclosedCodeBlock() {
        let blocks = MarkdownBlocks.parse("```\n只有一行")
        XCTAssertEqual(blocks, [.codeBlock(language: "", code: "只有一行")])
    }

    /// 空文本返回空数组
    func testEmptyText() {
        XCTAssertTrue(MarkdownBlocks.parse("").isEmpty)
        XCTAssertTrue(MarkdownBlocks.parse("\n\n\n").isEmpty)
    }
}
