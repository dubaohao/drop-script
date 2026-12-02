import Foundation

/// 章节状态，用于侧栏标记写作进度
public enum ChapterStatus: String, Codable, Sendable, CaseIterable {
    case draft
    case done

    /// 界面上展示的中文名称
    public var displayName: String {
        switch self {
        case .draft: return "草稿"
        case .done: return "完成"
        }
    }
}

/// 章节列表使用的摘要信息，从 front-matter 解析得到
public struct ChapterMeta: Identifiable, Hashable, Sendable {
    public var id: ChapterID
    public var title: String
    public var status: ChapterStatus
    public var updatedAt: Date
    public var wordCount: Int

    /// 创建章节摘要
    public init(
        id: ChapterID,
        title: String,
        status: ChapterStatus,
        updatedAt: Date,
        wordCount: Int
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.updatedAt = updatedAt
        self.wordCount = wordCount
    }
}

/// 章节的完整内容：元数据 + 不含 front-matter 的正文
public struct Chapter: Identifiable, Hashable, Sendable {
    public var id: ChapterID
    public var title: String
    public var status: ChapterStatus
    public var updatedAt: Date
    /// 每次保存递增，供后续快照与冲突判断使用
    public var revision: Int
    public var body: String

    /// 创建章节；id 缺省时自动生成
    public init(
        id: ChapterID = ChapterID(),
        title: String,
        status: ChapterStatus = .draft,
        updatedAt: Date = Date(),
        revision: Int = 0,
        body: String = ""
    ) {
        self.id = id
        self.title = title
        self.status = status
        self.updatedAt = updatedAt
        self.revision = revision
        self.body = body
    }

    /// 转成列表用的摘要
    public var meta: ChapterMeta {
        ChapterMeta(
            id: id,
            title: title,
            status: status,
            updatedAt: updatedAt,
            wordCount: WordCount.count(body)
        )
    }
}
