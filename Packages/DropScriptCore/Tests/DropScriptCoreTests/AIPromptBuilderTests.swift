import XCTest
@testable import DropScriptCore

final class AIPromptBuilderTests: XCTestCase {
    /// 系统提示包含书名、章节标题与正文，历史消息按原顺序接在后面
    func testBuildsMessagesWithContext() {
        let context = AIContext(bookTitle: "雨夜", chapterTitle: "第一章", body: "他在屋檐下数雨滴。")
        let history = [AIMessage(role: .user, content: "帮我续写一段")]

        let messages = AIPromptBuilder.messages(context: context, history: history)

        XCTAssertEqual(messages.count, 2)
        XCTAssertEqual(messages[0].role, .system)
        XCTAssertTrue(messages[0].content.contains("《雨夜》"))
        XCTAssertTrue(messages[0].content.contains("第一章"))
        XCTAssertTrue(messages[0].content.contains("他在屋檐下数雨滴。"))
        XCTAssertEqual(messages[1].role, .user)
        XCTAssertEqual(messages[1].content, "帮我续写一段")
    }

    /// 超长正文只保留末尾部分，并给出省略说明
    func testTruncatesLongBodyKeepingTail() {
        let body = String(repeating: "前", count: 100) + "结尾内容"
        let context = AIContext(bookTitle: "书", chapterTitle: "章", body: body)

        let prompt = AIPromptBuilder.systemPrompt(context: context, maxContextCharacters: 6)

        XCTAssertTrue(prompt.contains("结尾内容"))
        XCTAssertTrue(prompt.contains("前文已省略"))
        XCTAssertFalse(prompt.contains(String(repeating: "前", count: 100)))
    }

    /// 没有打开章节时给出明确的空上下文提示
    func testEmptyContext() {
        let prompt = AIPromptBuilder.systemPrompt(context: nil)
        XCTAssertTrue(prompt.contains("没有打开章节正文"))
    }

    /// 只有空白的正文也按空上下文处理
    func testBlankBodyIsTreatedAsEmpty() {
        let context = AIContext(bookTitle: "书", chapterTitle: "章", body: "   \n")
        let prompt = AIPromptBuilder.systemPrompt(context: context)
        XCTAssertTrue(prompt.contains("没有打开章节正文"))
    }

    /// 服务地址拼接正确，末尾斜杠会被去掉
    func testChatCompletionsURL() {
        let configuration = AIConfiguration(baseURL: "https://api.deepseek.com/", model: "deepseek-chat")
        XCTAssertEqual(
            configuration.chatCompletionsURL?.absoluteString,
            "https://api.deepseek.com/chat/completions"
        )
    }
}
