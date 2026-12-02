import XCTest
@testable import DropScriptCore

final class AIStreamParserTests: XCTestCase {
    /// 解析正常的文本增量分片
    func testParsesContentDelta() {
        var parser = AIStreamParser()
        let line = #"data: {"choices":[{"delta":{"content":"你好"}}]}"#

        XCTAssertEqual(parser.consume(line: line), "你好")
        XCTAssertFalse(parser.isFinished)
    }

    /// [DONE] 标记结束，不产生文本
    func testDoneMarker() {
        var parser = AIStreamParser()

        XCTAssertNil(parser.consume(line: "data: [DONE]"))
        XCTAssertTrue(parser.isFinished)
    }

    /// 空行、注释与事件名不影响解析
    func testIgnoresNonDataLines() {
        var parser = AIStreamParser()

        XCTAssertNil(parser.consume(line: ""))
        XCTAssertNil(parser.consume(line: ": keep-alive"))
        XCTAssertNil(parser.consume(line: "event: message"))
    }

    /// 只有 reasoning_content 时没有正文增量，也不应报错
    func testIgnoresReasoningOnlyChunk() {
        var parser = AIStreamParser()
        let line = #"data: {"choices":[{"delta":{"reasoning_content":"思考中"}}]}"#

        XCTAssertNil(parser.consume(line: line))
    }

    /// 非法 JSON 被忽略，不影响后续分片
    func testMalformedChunkIsIgnored() {
        var parser = AIStreamParser()

        XCTAssertNil(parser.consume(line: "data: {not json}"))
        XCTAssertEqual(
            parser.consume(line: #"data: {"choices":[{"delta":{"content":"继续"}}]}"#),
            "继续"
        )
    }
}
