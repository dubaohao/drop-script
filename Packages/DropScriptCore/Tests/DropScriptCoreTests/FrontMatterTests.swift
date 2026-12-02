import XCTest
@testable import DropScriptCore

final class FrontMatterTests: XCTestCase {
    /// 有 front-matter 时应正确拆出字段与正文
    func testParseWithFrontMatter() {
        let text = """
        ---
        id: c01
        title: 第三章 雨夜
        revision: 12
        ---

        正文第一段
        """
        let (frontMatter, body) = FrontMatter.parse(text)

        XCTAssertEqual(frontMatter["id"], "c01")
        XCTAssertEqual(frontMatter["title"], "第三章 雨夜")
        XCTAssertEqual(frontMatter["revision"], "12")
        XCTAssertEqual(body, "\n正文第一段")
    }

    /// 没有 front-matter 时应原样返回正文
    func testParseWithoutFrontMatter() {
        let text = "# 直接就是正文"
        let (frontMatter, body) = FrontMatter.parse(text)

        XCTAssertTrue(frontMatter.fields.isEmpty)
        XCTAssertEqual(body, text)
    }

    /// 渲染后再解析应能还原字段
    func testRenderRoundTrip() {
        let original = FrontMatter(["title": "雨夜", "status": "draft"])
        let (parsed, body) = FrontMatter.parse(original.render() + "正文")

        XCTAssertEqual(parsed.fields, original.fields)
        XCTAssertEqual(body, "正文")
    }

    /// 值带双引号时应去掉引号
    func testQuotedValueIsUnquoted() {
        let text = "---\ntitle: \"雨夜\"\n---\n"
        let (frontMatter, _) = FrontMatter.parse(text)

        XCTAssertEqual(frontMatter["title"], "雨夜")
    }
}
