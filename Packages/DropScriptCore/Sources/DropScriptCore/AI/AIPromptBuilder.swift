import Foundation

/// 发送给 AI 的书稿上下文
public struct AIContext: Equatable, Sendable {
    /// 书名
    public var bookTitle: String
    /// 当前章节标题
    public var chapterTitle: String
    /// 当前章节正文
    public var body: String

    /// 创建 AI 上下文
    public init(bookTitle: String, chapterTitle: String, body: String) {
        self.bookTitle = bookTitle
        self.chapterTitle = chapterTitle
        self.body = body
    }
}

/// 组装发送给模型的提示词。
/// 只发送当前章节（按字数截断），不把整本书塞进上下文。
public enum AIPromptBuilder {
    /// 默认上下文上限
    public static let defaultMaxContextCharacters = 12_000

    /// 把系统提示与对话历史拼成最终 messages
    public static func messages(
        context: AIContext?,
        history: [AIMessage],
        maxContextCharacters: Int = defaultMaxContextCharacters
    ) -> [AIMessage] {
        let system = AIMessage(
            role: .system,
            content: systemPrompt(context: context, maxContextCharacters: maxContextCharacters)
        )
        return [system] + history
    }

    /// 生成包含书稿上下文的系统提示
    public static func systemPrompt(
        context: AIContext?,
        maxContextCharacters: Int = defaultMaxContextCharacters
    ) -> String {
        let rules = """
        你是一位中文写作助手，正在协助作者完成一本书。
        你的建议要具体、可直接使用，不要空泛鼓励，也不要复述作者的指令。
        当作者要求续写、改写或润色时，只输出正文，不要解释你的思路。
        """

        guard let context, !context.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return rules + "\n\n当前没有打开章节正文。"
        }

        let body = context.body
        let excerpt: String
        if body.count > maxContextCharacters {
            excerpt = "（前文已省略，只保留末尾 \(maxContextCharacters) 字）\n" + String(body.suffix(maxContextCharacters))
        } else {
            excerpt = body
        }

        return """
        \(rules)

        当前书稿：《\(context.bookTitle)》
        当前章节：\(context.chapterTitle)
        以下是当前章节正文，用三个尖括号包裹：
        <<<
        \(excerpt)
        >>>
        """
    }
}
