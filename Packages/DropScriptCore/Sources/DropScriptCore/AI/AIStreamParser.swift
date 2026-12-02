import Foundation

/// 解析 Chat Completions 的 SSE 流。
/// 每次接收一行，返回本次新增的文本片段；`[DONE]` 之后 `isFinished` 变为 true。
public struct AIStreamParser {
    /// 是否已收到结束标记
    public private(set) var isFinished = false
    private let decoder = JSONDecoder()

    /// 创建流解析器
    public init() {}

    /// 消费一行 SSE 数据，返回其中的增量文本
    public mutating func consume(line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.hasPrefix(":") else { return nil }
        guard trimmed.hasPrefix("data:") else { return nil }

        let payload = trimmed.dropFirst(5).trimmingCharacters(in: .whitespaces)
        if payload == "[DONE]" {
            isFinished = true
            return nil
        }

        guard let data = payload.data(using: .utf8),
              let chunk = try? decoder.decode(StreamChunk.self, from: data) else {
            return nil
        }
        return chunk.choices.first?.delta?.content
    }

    /// 服务端返回的单个流式分片
    private struct StreamChunk: Decodable {
        let choices: [Choice]

        struct Choice: Decodable {
            let delta: Delta?
        }

        struct Delta: Decodable {
            let content: String?
        }
    }
}
