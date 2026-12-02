import Foundation

/// AI 服务配置。
/// v0.5 使用 OpenAI 兼容的 Chat Completions 协议，默认指向 DeepSeek。
public struct AIConfiguration: Sendable, Equatable {
    /// 服务根地址，例如 https://api.deepseek.com
    public var baseURL: String
    /// 模型名，例如 deepseek-chat / deepseek-reasoner
    public var model: String
    /// 采样温度
    public var temperature: Double
    /// 发送给模型的章节正文上限，避免超长章节把 token 打满
    public var maxContextCharacters: Int

    /// 默认 DeepSeek 配置
    public static let deepSeek = AIConfiguration()

    /// 创建 AI 配置
    public init(
        baseURL: String = "https://api.deepseek.com",
        model: String = "deepseek-chat",
        temperature: Double = 0.7,
        maxContextCharacters: Int = 12_000
    ) {
        self.baseURL = baseURL
        self.model = model
        self.temperature = temperature
        self.maxContextCharacters = maxContextCharacters
    }

    /// 拼出 Chat Completions 的完整地址；地址非法时返回 nil
    public var chatCompletionsURL: URL? {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") {
            base.removeLast()
        }
        guard !base.isEmpty else { return nil }
        return URL(string: base + "/chat/completions")
    }
}
