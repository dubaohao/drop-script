import Foundation

/// AI 请求过程中可能出现的错误
public enum AIError: LocalizedError, Sendable, Equatable {
    /// 没有配置 API Key
    case missingAPIKey
    /// 服务地址无法解析
    case invalidEndpoint
    /// 服务端返回非 2xx
    case server(status: Int, message: String)
    /// 没有收到任何内容
    case emptyResponse

    /// 面向用户的中文错误说明
    public var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "还没有配置 DeepSeek API Key"
        case .invalidEndpoint:
            return "AI 服务地址无效"
        case let .server(status, message):
            return message.isEmpty ? "AI 服务返回错误（HTTP \(status)）" : "AI 服务返回错误（HTTP \(status)）：\(message)"
        case .emptyResponse:
            return "AI 没有返回内容"
        }
    }
}
