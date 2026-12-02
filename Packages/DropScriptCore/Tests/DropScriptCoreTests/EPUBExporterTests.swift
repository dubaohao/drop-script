import XCTest
@testable import DropScriptCore

final class EPUBExporterTests: XCTestCase {
    /// 生成的 ZIP 以 PK 头开始，第一个条目是未压缩的 mimetype
    func testMimetypeIsFirstAndStored() throws {
        let data = try makeEPUB()

        XCTAssertEqual(Array(data.prefix(4)), [0x50, 0x4B, 0x03, 0x04])

        // 本地文件头：签名 4 + 版本 2 + 标志 2 + 压缩方式 2
        let method = readUInt16(data, offset: 8)
        XCTAssertEqual(method, 0, "mimetype 必须使用 store 方式")

        let nameLength = Int(readUInt16(data, offset: 26))
        let extraLength = Int(readUInt16(data, offset: 28))
        let nameStart = 30 + extraLength
        let name = String(data: data[nameStart..<(30 + nameLength)], encoding: .utf8)
        XCTAssertEqual(name, "mimetype")

        let contentStart = 30 + nameLength + extraLength
        let content = String(data: data[contentStart..<(contentStart + 20)], encoding: .utf8)
        XCTAssertEqual(content, "application/epub+zip")
    }

    /// 书名、作者、语言与章节正文都进入 EPUB
    func testContainsMetadataAndChapterContent() throws {
        let data = try makeEPUB()

        XCTAssertNotNil(data.range(of: Data("<dc:title>雨夜</dc:title>".utf8)))
        XCTAssertNotNil(data.range(of: Data("<dc:creator>杜保豪</dc:creator>".utf8)))
        XCTAssertNotNil(data.range(of: Data("<dc:language>zh-CN</dc:language>".utf8)))
        XCTAssertNotNil(data.range(of: Data("他在屋檐下数雨滴".utf8)))
        XCTAssertNotNil(data.range(of: Data("OEBPS/text/chapter-1.xhtml".utf8)))
        XCTAssertNotNil(data.range(of: Data("OEBPS/text/chapter-2.xhtml".utf8)))
    }

    /// 章节按 book.chapterOrder 排列，而不是按传入数组的顺序
    func testChaptersFollowBookOrder() throws {
        let book = Book(title: "雨夜")
        let first = Chapter(title: "第一章", body: "开头")
        let second = Chapter(title: "第二章", body: "结尾")
        var orderedBook = book
        orderedBook.chapterOrder = [first.id, second.id]

        let data = EPUBExporter.build(book: orderedBook, chapters: [second, first])

        let firstTitle = try XCTUnwrap(data.range(of: Data("第一章".utf8)))
        let secondTitle = try XCTUnwrap(data.range(of: Data("第二章".utf8)))
        XCTAssertLessThan(firstTitle.lowerBound, secondTitle.lowerBound)

        let firstSpine = try XCTUnwrap(data.range(of: Data(#"<itemref idref="chapter-1"/>"#.utf8)))
        let secondSpine = try XCTUnwrap(data.range(of: Data(#"<itemref idref="chapter-2"/>"#.utf8)))
        XCTAssertLessThan(firstSpine.lowerBound, secondSpine.lowerBound)
    }

    /// Markdown 正文被渲染为 HTML，特殊字符已转义
    func testMarkdownIsRenderedAndEscaped() throws {
        let book = Book(title: "测试")
        let chapter = Chapter(title: "标题", body: "# 小标题\n\n**加粗** 与 `代码`\n\n<script>")
        var orderedBook = book
        orderedBook.chapterOrder = [chapter.id]

        let data = EPUBExporter.build(book: orderedBook, chapters: [chapter])

        XCTAssertNotNil(data.range(of: Data("<h1>小标题</h1>".utf8)))
        XCTAssertNotNil(data.range(of: Data("<strong>加粗</strong>".utf8)))
        XCTAssertNotNil(data.range(of: Data("<code>代码</code>".utf8)))
        XCTAssertNotNil(data.range(of: Data("&lt;script&gt;".utf8)))
    }

    /// 构造一本包含两章的书并导出
    private func makeEPUB() throws -> Data {
        let first = Chapter(title: "第一章 雨夜", body: "他在屋檐下数雨滴。")
        let second = Chapter(title: "第二章 天亮", body: "雨停了。")
        var book = Book(title: "雨夜", author: "杜保豪")
        book.chapterOrder = [first.id, second.id]
        return EPUBExporter.build(book: book, chapters: [first, second])
    }

    /// 从指定偏移读取小端序 16 位整数
    private func readUInt16(_ data: Data, offset: Int) -> UInt16 {
        UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
    }
}
