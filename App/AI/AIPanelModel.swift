import Foundation
import DropScriptCore

/// AI 面板的对话状态、模型选择与流式请求控制
@MainActor
@Observable
final class AIPanelModel {
    /// 界面上展示的一条消息
    struct ChatMessage: Identifiable, Sendable {
        let id: UUID
        let role: AIRole
        var content: String
        /// 请求失败时标记，避免后续对话把错误文案当成上下文
        var isError: Bool

        /// 创建一条界面消息
        init(id: UUID = UUID(), role: AIRole, content: String, isError: Bool = false) {
            self.id = id
            self.role = role
            self.content = content
            self.isError = isError
        }
    }

    /// 可选模型，目前都是 DeepSeek 官方模型
    static let availableModels = ["deepseek-chat", "deepseek-reasoner"]
    /// 模型选择在 UserDefaults 中的键
    static let modelKey = "ai.deepseek.model"

    private(set) var messages: [ChatMessage] = []
    var input = ""
    private(set) var isStreaming = false
    var errorMessage: String?
    private(set) var hasAPIKey = false

    /// 当前模型；变化后立即写入 UserDefaults
    var model: String {
        didSet { defaults.set(model, forKey: Self.modelKey) }
    }

    @ObservationIgnored private let store: DocumentStore
    @ObservationIgnored private let contextProvider: () -> AIContext?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let baseURL = "https://api.deepseek.com"
    @ObservationIgnored private var streamTask: Task<Void, Never>?

    /// 用存储实现与上下文提供者构造面板模型
    init(
        store: DocumentStore,
        contextProvider: @escaping () -> AIContext?,
        defaults: UserDefaults = .standard
    ) {
        self.store = store
        self.contextProvider = contextProvider
        self.defaults = defaults

        let saved = defaults.string(forKey: Self.modelKey)
        self.model = Self.availableModels.contains(saved ?? "") ? (saved ?? "deepseek-chat") : "deepseek-chat"
    }

    /// 是否可以发送：已配置 Key、不在生成中、输入非空
    var canSend: Bool {
        hasAPIKey && !isStreaming && !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// 从钥匙串刷新 Key 是否存在
    func refreshAPIKey() {
        hasAPIKey = !(AIKeychain.load()?.isEmpty ?? true)
    }

    /// 保存 API Key；空字符串等同于清除
    func saveAPIKey(_ key: String) {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            clearAPIKey()
            return
        }

        do {
            try AIKeychain.save(trimmed)
            hasAPIKey = true
            errorMessage = nil
        } catch {
            errorMessage = "保存 API Key 失败：\(error.localizedDescription)"
        }
    }

    /// 清除已保存的 API Key
    func clearAPIKey() {
        AIKeychain.delete()
        hasAPIKey = false
    }

    /// 发送当前输入，并把流式回复追加到对话中
    func send() {
        guard !isStreaming else { return }
        guard hasAPIKey, let key = AIKeychain.load(), !key.isEmpty else {
            hasAPIKey = false
            errorMessage = "请先在 AI 设置中填写 DeepSeek API Key"
            return
        }

        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }

        input = ""
        messages.append(ChatMessage(role: .user, content: text))

        let assistantID = UUID()
        messages.append(ChatMessage(id: assistantID, role: .assistant, content: ""))
        isStreaming = true

        let history = messages
            .filter { $0.id != assistantID && !$0.isError }
            .map { AIMessage(role: $0.role, content: $0.content) }
        let requestMessages = AIPromptBuilder.messages(context: contextProvider(), history: history)

        let client = OpenAICompatibleClient(
            configuration: AIConfiguration(baseURL: baseURL, model: model)
        )

        streamTask = Task { [weak self] in
            do {
                for try await delta in client.stream(messages: requestMessages, apiKey: key) {
                    guard let self else { return }
                    self.append(delta, to: assistantID)
                }
                self?.finish(assistantID)
            } catch {
                self?.fail(assistantID, error: error)
            }
        }
    }

    /// 停止当前生成
    func stop() {
        streamTask?.cancel()
        streamTask = nil
        isStreaming = false

        if let index = messages.indices.last,
           messages[index].role == .assistant,
           messages[index].content.isEmpty {
            messages[index].content = "（已停止）"
        }
    }

    /// 清空当前对话
    func clear() {
        stop()
        messages.removeAll()
    }

    /// 把某条 AI 回复存入灵感收件箱，成功返回 true
    func saveToInbox(_ message: ChatMessage) async -> Bool {
        let body = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return false }

        do {
            _ = try await store.createInboxItem(body: body, tags: ["AI"], source: "ai")
            return true
        } catch {
            errorMessage = error.localizedDescription
            return false
        }
    }

    /// 把新增文本追加到指定消息
    private func append(_ delta: String, to id: UUID) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].content += delta
    }

    /// 正常结束流式输出
    private func finish(_ id: UUID) {
        if let index = messages.firstIndex(where: { $0.id == id }), messages[index].content.isEmpty {
            messages[index].content = "（模型没有返回内容）"
        }
        isStreaming = false
        streamTask = nil
    }

    /// 请求失败时把错误写进对应消息
    private func fail(_ id: UUID, error: Error) {
        if let index = messages.firstIndex(where: { $0.id == id }) {
            if messages[index].content.isEmpty {
                messages[index].content = "请求失败：\(error.localizedDescription)"
            }
            messages[index].isError = true
        }
        isStreaming = false
        streamTask = nil
    }
}
