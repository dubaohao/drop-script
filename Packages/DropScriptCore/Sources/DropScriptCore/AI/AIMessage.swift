import Foundation

/// AI 对话中的角色
public enum AIRole: String, Codable, Sendable, Equatable {
    case system
    case user
    case assistant
}

/// 一条 AI 对话消息，直接对应 Chat Completions 的 messages 元素
public struct AIMessage: Codable, Hashable, Sendable {
    public var role: AIRole
    public var content: String

    /// 创建一条对话消息
    public init(role: AIRole, content: String) {
        self.role = role
        self.content = content
    }
}
