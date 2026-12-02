import Foundation

/// 灵感收件箱中的一条记录，序列化为 `Inbox/<文件名>.md`。
/// 状态用位置表达：留在 `Inbox/` 表示未处理，转为章节后从收件箱删除。
public struct InboxItem: Identifiable, Hashable, Sendable {
    /// 条目标识，等于文件名去掉扩展名
    public var id: InboxItemID
    /// 创建时间，写入 front-matter，读取时回填
    public var createdAt: Date
    /// 标签，front-matter 中用逗号分隔
    public var tags: [String]
    /// 来源标记，例如 manual，供后续 AI 写入时区分
    public var source: String
    /// 灵感正文，不含 front-matter
    public var body: String

    /// 创建一条灵感记录
    public init(
        id: InboxItemID,
        createdAt: Date = Date(),
        tags: [String] = [],
        source: String = "manual",
        body: String
    ) {
        self.id = id
        self.createdAt = createdAt
        self.tags = tags
        self.source = source
        self.body = body
    }

    /// 列表与转为章节时使用的默认标题：取第一行非空文字，去掉常见 Markdown 前缀并截断
    public var displayTitle: String {
        let firstLine = body
            .components(separatedBy: .newlines)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            ?? ""

        var title = firstLine.trimmingCharacters(in: .whitespaces)
        // 去掉行首的标题标记与列表标记，避免标题里出现 Markdown 符号
        while let first = title.first, "#>*-+ ".contains(first) {
            title.removeFirst()
        }
        title = title.trimmingCharacters(in: .whitespaces)

        guard !title.isEmpty else { return "未命名灵感" }
        return title.count > 30 ? String(title.prefix(30)) : title
    }
}
