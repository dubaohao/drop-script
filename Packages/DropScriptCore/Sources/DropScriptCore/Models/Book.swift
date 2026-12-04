import Foundation

/// 一本书的完整元数据，序列化为书目录下的 book.json
public struct Book: Codable, Identifiable, Hashable, Sendable {
    public var id: BookID
    public var title: String
    public var author: String
    public var createdAt: Date
    public var updatedAt: Date
    /// 章节顺序的唯一真相源；章节文件本身不记录顺序
    public var chapterOrder: [ChapterID]
    /// 封面在书包内的相对路径，例如 assets/cover.jpg
    public var coverPath: String?

    /// 创建一本书的元数据
    public init(
        id: BookID = BookID(),
        title: String,
        author: String = "",
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        chapterOrder: [ChapterID] = [],
        coverPath: String? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.chapterOrder = chapterOrder
        self.coverPath = coverPath
    }
}

/// 书库列表使用的轻量摘要，避免为了列表去读所有章节正文
public struct BookMeta: Identifiable, Hashable, Sendable {
    public var id: BookID
    public var title: String
    public var author: String
    /// 书籍创建时间，数据层保留；界面当前只展示更新时间
    public var createdAt: Date
    public var updatedAt: Date
    public var chapterCount: Int
    public var wordCount: Int
    /// 封面在书包内的相对路径；没有设置封面时为 nil
    public var coverPath: String?

    /// 创建书库条目摘要
    public init(
        id: BookID,
        title: String,
        author: String,
        createdAt: Date,
        updatedAt: Date,
        chapterCount: Int,
        wordCount: Int,
        coverPath: String? = nil
    ) {
        self.id = id
        self.title = title
        self.author = author
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.chapterCount = chapterCount
        self.wordCount = wordCount
        self.coverPath = coverPath
    }
}
