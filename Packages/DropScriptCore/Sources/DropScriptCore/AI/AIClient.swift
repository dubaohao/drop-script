import Foundation

/// AI 客户端抽象，便于在测试或将来换服务商时替换实现
public protocol AIClient: Sendable {
    /// 发起流式对话，按片段返回模型输出的文本
    func stream(messages: [AIMessage], apiKey: String) -> AsyncThrowingStream<String, Error>
}

/// 基于 OpenAI 兼容 Chat Completions 协议的实现，默认服务商是 DeepSeek
public struct OpenAICompatibleClient: AIClient {
    private let configuration: AIConfiguration
    private let session: URLSession

    /// 用配置与会话创建客户端
    public init(configuration: AIConfiguration = .deepSeek, session: URLSession = .shared) {
        self.configuration = configuration
        self.session = session
    }

    /// 发起流式请求，逐段产出模型文本
    public func stream(messages: [AIMessage], apiKey: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    let trimmedKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedKey.isEmpty else { throw AIError.missingAPIKey }
                    guard let url = configuration.chatCompletionsURL else { throw AIError.invalidEndpoint }

                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 120
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue("Bearer \(trimmedKey)", forHTTPHeaderField: "Authorization")
                    request.httpBody = try JSONEncoder().encode(
                        ChatRequest(
                            model: configuration.model,
                            messages: messages,
                            stream: true,
                            temperature: configuration.temperature
                        )
                    )

                    let (bytes, response) = try await session.bytes(for: request)
                    guard let http = response as? HTTPURLResponse else {
                        throw AIError.emptyResponse
                    }
                    guard (200..<300).contains(http.statusCode) else {
                        throw AIError.server(status: http.statusCode, message: try await Self.errorMessage(from: bytes))
                    }

                    var parser = AIStreamParser()
                    var produced = false
                    for try await line in bytes.lines {
                        try Task.checkCancellation()
                        if let delta = parser.consume(line: line), !delta.isEmpty {
                            produced = true
                            continuation.yield(delta)
                        }
                        if parser.isFinished { break }
                    }

                    if !produced { throw AIError.emptyResponse }
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// 读取错误响应体并提取服务端给出的 message
    private static func errorMessage(from bytes: URLSession.AsyncBytes) async throws -> String {
        var data = Data()
        for try await byte in bytes {
            data.append(byte)
            if data.count > 16_384 { break }
        }
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = object["error"] as? [String: Any],
              let message = error["message"] as? String else {
            return String(data: data, encoding: .utf8) ?? ""
        }
        return message
    }

    /// Chat Completions 请求体
    private struct ChatRequest: Encodable {
        let model: String
        let messages: [AIMessage]
        let stream: Bool
        let temperature: Double
    }
}
