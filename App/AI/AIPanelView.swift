import SwiftUI
import DropScriptCore

/// 编辑器右侧的 AI 对话面板
struct AIPanelView: View {
    @Bindable var model: AIPanelModel
    /// 关闭面板的回调；内嵌与弹窗两种形态共用
    var onClose: (() -> Void)?

    @State private var showsSettings = false
    @State private var savedMessageIDs: Set<UUID> = []

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if model.hasAPIKey {
                conversation
            } else {
                setupPrompt
            }

            Divider()
            composer
        }
        .frame(minWidth: 300, maxWidth: .infinity, maxHeight: .infinity)
        .task { model.refreshAPIKey() }
        .sheet(isPresented: $showsSettings) {
            AISettingsView(model: model)
        }
        .alert(
            "提示",
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button("好", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
    }

    /// 顶部：标题、模型选择、设置与关闭
    private var header: some View {
        HStack(spacing: 8) {
            Label("AI 助手", systemImage: "sparkles")
                .font(.headline)

            Spacer(minLength: 8)

            Picker("模型", selection: $model.model) {
                ForEach(AIPanelModel.availableModels, id: \.self) { name in
                    Text(name).tag(name)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)

            Button {
                showsSettings = true
            } label: {
                Image(systemName: "gearshape")
            }
            .buttonStyle(.plain)
            .help("AI 设置")

            Button {
                model.clear()
                savedMessageIDs.removeAll()
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.plain)
            .help("清空对话")

            if let onClose {
                Button(action: onClose) {
                    Image(systemName: "xmark")
                }
                .buttonStyle(.plain)
                .help("关闭 AI 面板")
            }
        }
        .padding(12)
    }

    /// 对话列表，流式输出时自动滚到底部
    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if model.messages.isEmpty {
                        emptyHint
                    }

                    ForEach(model.messages) { message in
                        MessageBubble(
                            message: message,
                            isSaved: savedMessageIDs.contains(message.id)
                        ) {
                            Task {
                                if await model.saveToInbox(message) {
                                    savedMessageIDs.insert(message.id)
                                }
                            }
                        }
                        .id(message.id)
                    }

                    if model.isStreaming {
                        HStack(spacing: 6) {
                            ProgressView()
                                .controlSize(.small)
                            Text("正在生成…")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        .id(Self.streamingAnchor)
                    }
                }
                .padding(12)
            }
            .onChange(of: model.messages.last?.content) { _, _ in
                guard model.isStreaming else { return }
                withAnimation {
                    proxy.scrollTo(Self.streamingAnchor, anchor: .bottom)
                }
            }
        }
    }

    /// 未配置 Key 时的引导
    private var setupPrompt: some View {
        VStack(spacing: 12) {
            Image(systemName: "key.horizontal")
                .font(.largeTitle)
                .foregroundStyle(.secondary)
            Text("尚未配置 DeepSeek API Key")
                .font(.headline)
            Text("Key 只保存在本机钥匙串，不会写入书稿或同步到 iCloud。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button("配置 API Key") {
                showsSettings = true
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding()
    }

    /// 空对话提示
    private var emptyHint: some View {
        VStack(spacing: 8) {
            Image(systemName: "text.bubble")
                .font(.title2)
                .foregroundStyle(.secondary)
            Text("AI 会读取当前章节，帮你续写、改写或讨论情节")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
    }

    /// 底部输入区
    private var composer: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(
                model.hasAPIKey ? "问点什么，或让我续写…" : "请先配置 API Key",
                text: $model.input,
                axis: .vertical
            )
            .textFieldStyle(.roundedBorder)
            .lineLimit(1...5)
            .disabled(!model.hasAPIKey)
            .onSubmit { model.send() }

            if model.isStreaming {
                Button("停止") { model.stop() }
                    .buttonStyle(.bordered)
            } else {
                Button {
                    model.send()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.title2)
                }
                .buttonStyle(.plain)
                .disabled(!model.canSend)
            }
        }
        .padding(12)
    }

    /// 流式指示器的滚动锚点
    private static let streamingAnchor = "ai-streaming"
}

/// 单条对话气泡；AI 回复可一键存入灵感收件箱
private struct MessageBubble: View {
    let message: AIPanelModel.ChatMessage
    let isSaved: Bool
    let onSave: () -> Void

    var body: some View {
        HStack {
            if message.role == .user { Spacer(minLength: 20) }

            VStack(alignment: .leading, spacing: 6) {
                Text(message.role == .user ? "你" : "AI")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Text(content)
                    .font(.body)
                    .textSelection(.enabled)

                if message.role == .assistant, !message.content.isEmpty, !message.isError {
                    Button(action: onSave) {
                        Label(
                            isSaved ? "已存入 Inbox" : "存为灵感",
                            systemImage: isSaved ? "checkmark.circle" : "tray.and.arrow.down"
                        )
                        .font(.caption)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(isSaved ? Color.secondary : Color.accentColor)
                    .disabled(isSaved)
                }
            }
            .padding(10)
            .background(background, in: RoundedRectangle(cornerRadius: 10))

            if message.role != .user { Spacer(minLength: 20) }
        }
    }

    /// 行内 Markdown 渲染，失败时退回纯文本
    private var content: AttributedString {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: message.content, options: options))
            ?? AttributedString(message.content)
    }

    /// 按角色与错误状态选择气泡背景
    private var background: Color {
        if message.isError {
            return Color.red.opacity(0.1)
        }
        return message.role == .user ? Color.accentColor.opacity(0.15) : Color.secondary.opacity(0.08)
    }
}
