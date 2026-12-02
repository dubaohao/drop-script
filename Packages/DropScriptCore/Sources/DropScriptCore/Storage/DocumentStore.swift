import Foundation

/// 存储层发出的事件，UI 据此刷新界面
public enum StoreEvent: Sendable, Equatable {
    /// 书库发生变化（新增或删除书）
    case booksChanged
    /// 某本书的章节结构变化（新增、删除、重排）
    case chaptersChanged(BookID)
    /// 某个章节的内容被写入
    case chapterChanged(BookID, ChapterID)
    /// 收件箱条目发生变化（新增、删除或转为章节）
    case inboxChanged
}

/// 文档存储抽象。
/// 上层只认 ID，不认 URL，因此把本地实现换成 iCloud 实现时 UI 不需要改动。
public protocol DocumentStore: Sendable {
    /// 列出所有书的摘要，按最近修改时间倒序
    func listBooks() async throws -> [BookMeta]

    /// 读取一本书的完整元数据
    func loadBook(_ id: BookID) async throws -> Book

    /// 读取一本书的封面图片数据；未设置封面时返回 nil
    func coverData(for book: BookID) async throws -> Data?

    /// 写入一本书的封面图片，并更新书库中的封面路径
    func setCover(_ data: Data, for book: BookID) async throws

    /// 新建一本书
    func createBook(title: String) async throws -> Book

    /// 删除一本书及其全部内容
    func deleteBook(_ id: BookID) async throws

    /// 按书的顺序列出章节摘要
    func chapters(in book: BookID) async throws -> [ChapterMeta]

    /// 读取单个章节的完整内容
    func loadChapter(_ id: ChapterID, in book: BookID) async throws -> Chapter

    /// 保存章节，返回写入后的最新状态（revision 已递增）
    @discardableResult
    func saveChapter(_ chapter: Chapter, in book: BookID) async throws -> Chapter

    /// 新建章节并追加到书末
    func createChapter(in book: BookID, title: String) async throws -> Chapter

    /// 删除章节并从书的顺序中移除
    func deleteChapter(_ id: ChapterID, in book: BookID) async throws

    /// 重排章节顺序
    func reorderChapters(in book: BookID, order: [ChapterID]) async throws

    /// 列出某章节的本地快照，按时间从新到旧
    func snapshots(for chapter: ChapterID, in book: BookID) async throws -> [SnapshotMeta]

    /// 读取指定快照的正文
    func snapshotContent(_ id: SnapshotID, for chapter: ChapterID, in book: BookID) async throws -> String

    /// 列出收件箱条目，按创建时间从新到旧
    func listInbox() async throws -> [InboxItem]

    /// 新建一条灵感，自动生成时间戳文件名
    func createInboxItem(body: String, tags: [String], source: String) async throws -> InboxItem

    /// 删除一条灵感
    func deleteInboxItem(_ id: InboxItemID) async throws

    /// 把灵感转为指定书的章节并追加到书末，成功后从收件箱删除
    @discardableResult
    func promoteInboxItem(_ id: InboxItemID, to book: BookID, title: String) async throws -> Chapter

    /// 创建一条新的事件流，支持多个订阅者同时监听
    func makeChangeStream() -> AsyncStream<StoreEvent>
}
