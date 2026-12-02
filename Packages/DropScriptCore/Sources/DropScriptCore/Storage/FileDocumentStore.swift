import Foundation

/// 基于本地文件系统的文档存储实现。
/// 每本书一个目录，每章一个 .md 文件，书级元数据存 book.json。
public actor FileDocumentStore: DocumentStore {
    private let paths: Paths
    private let snapshotStore: SnapshotStore
    private let conflictResolver: ConflictResolver
    /// 广播器不参与 actor 隔离，便于从任意上下文创建订阅流
    private nonisolated let broadcaster = ChangeBroadcaster()
    private let fileManager = FileManager.default
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder
    private let isoFormatter: ISO8601DateFormatter

    /// 用路径布局构造存储实现
    /// - Parameters:
    ///   - paths: 用户内容与派生数据的路径布局
    ///   - snapshotLimit: 每章保留的快照数量上限
    ///   - snapshotInterval: 两次自动快照之间的最小间隔（秒）
    ///   - conflictResolver: iCloud 冲突版本归档器，测试可注入
    public init(
        paths: Paths,
        snapshotLimit: Int = 20,
        snapshotInterval: TimeInterval = 300,
        conflictResolver: ConflictResolver = ConflictResolver()
    ) {
        self.paths = paths
        self.snapshotStore = SnapshotStore(
            root: paths.snapshotsDirectory,
            limit: snapshotLimit,
            minimumInterval: snapshotInterval
        )
        self.conflictResolver = conflictResolver

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        self.isoFormatter = formatter
    }

    // MARK: - 书

    /// 列出所有书的摘要，按最近修改时间倒序
    public func listBooks() async throws -> [BookMeta] {
        try ensureBaseDirectories()
        let urls = try fileManager.contentsOfDirectory(
            at: paths.booksDirectory,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: [.skipsHiddenFiles]
        )

        var metas: [BookMeta] = []
        for url in urls {
            guard let book = try? readBook(at: url) else { continue }
            let chapterMetas = (try? loadChapterMetas(in: book.id)) ?? []
            metas.append(
                BookMeta(
                    id: book.id,
                    title: book.title,
                    author: book.author,
                    updatedAt: book.updatedAt,
                    chapterCount: chapterMetas.count,
                    wordCount: chapterMetas.reduce(0) { $0 + $1.wordCount }
                )
            )
        }
        return metas.sorted { $0.updatedAt > $1.updatedAt }
    }

    /// 读取一本书的完整元数据
    public func loadBook(_ id: BookID) async throws -> Book {
        try readBook(at: paths.bookDirectory(id))
    }

    /// 新建一本书，并创建章节与插图目录
    public func createBook(title: String) async throws -> Book {
        try ensureBaseDirectories()
        let now = Date()
        let book = Book(title: title, createdAt: now, updatedAt: now)
        try fileManager.createDirectory(at: paths.chaptersDirectory(in: book.id), withIntermediateDirectories: true)
        try fileManager.createDirectory(at: paths.assetsDirectory(in: book.id), withIntermediateDirectories: true)
        try writeBook(book)
        broadcaster.send(.booksChanged)
        return book
    }

    /// 删除一本书及其全部内容
    public func deleteBook(_ id: BookID) async throws {
        let directory = paths.bookDirectory(id)
        if fileManager.fileExists(atPath: directory.path(percentEncoded: false)) {
            try fileManager.removeItem(at: directory)
        }
        try? await snapshotStore.removeAll(bookID: id)
        broadcaster.send(.booksChanged)
    }

    // MARK: - 章节

    /// 按 book.json 的顺序列出章节摘要；磁盘上未登记的章节追加在末尾，避免内容“消失”
    public func chapters(in book: BookID) async throws -> [ChapterMeta] {
        try loadChapterMetas(in: book)
    }

    /// 读取单个章节的完整内容
    public func loadChapter(_ id: ChapterID, in book: BookID) async throws -> Chapter {
        try readChapter(id, in: book)
    }

    /// 保存章节，写入前递增 revision 并刷新书的修改时间
    @discardableResult
    public func saveChapter(_ chapter: Chapter, in book: BookID) async throws -> Chapter {
        let existing = try? readChapter(chapter.id, in: book)
        var updated = chapter
        updated.updatedAt = Date()
        updated.revision = (existing?.revision ?? chapter.revision) + 1

        try writeChapter(updated, in: book)
        try touchBook(book)
        // 快照失败不影响正文保存
        try? await snapshotStore.snapshotIfNeeded(chapter: updated, bookID: book)
        broadcaster.send(.chapterChanged(book, chapter.id))
        return updated
    }

    /// 新建章节并追加到书末
    public func createChapter(in book: BookID, title: String) async throws -> Chapter {
        var bookMeta = try readBook(at: paths.bookDirectory(book))
        let chapter = Chapter(title: title)
        try fileManager.createDirectory(at: paths.chaptersDirectory(in: book), withIntermediateDirectories: true)
        try writeChapter(chapter, in: book)

        bookMeta.chapterOrder.append(chapter.id)
        bookMeta.updatedAt = Date()
        try writeBook(bookMeta)
        broadcaster.send(.chaptersChanged(book))
        return chapter
    }

    /// 删除章节并从书的顺序中移除
    public func deleteChapter(_ id: ChapterID, in book: BookID) async throws {
        var bookMeta = try readBook(at: paths.bookDirectory(book))
        let url = paths.chapterFile(id, in: book)
        if fileManager.fileExists(atPath: url.path(percentEncoded: false)) {
            try fileManager.removeItem(at: url)
        }
        bookMeta.chapterOrder.removeAll { $0 == id }
        bookMeta.updatedAt = Date()
        try writeBook(bookMeta)
        try? await snapshotStore.removeAll(chapter: id, bookID: book)
        broadcaster.send(.chaptersChanged(book))
    }

    /// 重排章节顺序，只改 book.json，不动文件名
    public func reorderChapters(in book: BookID, order: [ChapterID]) async throws {
        var bookMeta = try readBook(at: paths.bookDirectory(book))
        let known = Set(bookMeta.chapterOrder)

        var newOrder = order.filter { known.contains($0) }
        // 把 order 里漏掉的章节按原顺序补在末尾，避免数据丢失
        for chapterID in bookMeta.chapterOrder where !newOrder.contains(chapterID) {
            newOrder.append(chapterID)
        }

        bookMeta.chapterOrder = newOrder
        bookMeta.updatedAt = Date()
        try writeBook(bookMeta)
        broadcaster.send(.chaptersChanged(book))
    }

    /// 创建一条新的事件流，支持多个订阅者同时监听
    public nonisolated func makeChangeStream() -> AsyncStream<StoreEvent> {
        broadcaster.makeStream()
    }

    // MARK: - 快照

    /// 列出某章节的本地快照，按时间从新到旧
    public func snapshots(for chapter: ChapterID, in book: BookID) async throws -> [SnapshotMeta] {
        try await snapshotStore.list(chapter: chapter, bookID: book)
    }

    /// 读取指定快照的正文
    public func snapshotContent(_ id: SnapshotID, for chapter: ChapterID, in book: BookID) async throws -> String {
        try await snapshotStore.content(of: id, chapter: chapter, bookID: book)
    }

    // MARK: - 私有：书

    /// 确保书库与收件箱目录存在
    private func ensureBaseDirectories() throws {
        try fileManager.createDirectory(at: paths.booksDirectory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: paths.inboxDirectory, withIntermediateDirectories: true)
    }

    /// 从书目录读取 book.json。
    /// 读取前先归档 iCloud 冲突版本，保证当前顺序不被静默覆盖。
    private func readBook(at directory: URL) throws -> Book {
        let url = directory.appending(path: "book.json")
        archiveConflicts(at: url)
        let data = try CoordinatedIO.readData(at: url)
        return try decoder.decode(Book.self, from: data)
    }

    /// 协调写入 book.json，保证 iCloud 同步下写入安全
    private func writeBook(_ book: Book) throws {
        let data = try encoder.encode(book)
        try CoordinatedIO.write(data, to: paths.bookFile(in: book.id))
    }

    /// 刷新书的修改时间，用于书库排序
    private func touchBook(_ id: BookID) throws {
        var book = try readBook(at: paths.bookDirectory(id))
        book.updatedAt = Date()
        try writeBook(book)
    }

    // MARK: - 私有：章节

    /// 按顺序汇总章节摘要，并补上未登记的章节
    private func loadChapterMetas(in book: BookID) throws -> [ChapterMeta] {
        let bookMeta = try readBook(at: paths.bookDirectory(book))

        var seen = Set<ChapterID>()
        var result: [ChapterMeta] = []

        for chapterID in bookMeta.chapterOrder {
            seen.insert(chapterID)
            if let chapter = try? readChapter(chapterID, in: book) {
                result.append(chapter.meta)
            }
        }

        let extras = try chapterFiles(in: book)
            .map { ChapterID($0.deletingPathExtension().lastPathComponent) }
            .filter { !seen.contains($0) }
            .sorted { $0.rawValue < $1.rawValue }

        for chapterID in extras {
            if let chapter = try? readChapter(chapterID, in: book) {
                result.append(chapter.meta)
            }
        }
        return result
    }

    /// 读取章节文件并解析 front-matter。
    /// 读取前先归档 iCloud 冲突版本，双方内容都保留在磁盘上。
    private func readChapter(_ id: ChapterID, in book: BookID) throws -> Chapter {
        let url = paths.chapterFile(id, in: book)
        archiveConflicts(at: url)
        let text = try CoordinatedIO.readString(at: url)
        let (frontMatter, body) = FrontMatter.parse(text)

        return Chapter(
            id: id,
            title: frontMatter["title"] ?? "未命名章节",
            status: ChapterStatus(rawValue: frontMatter["status"] ?? "") ?? .draft,
            updatedAt: isoFormatter.date(from: frontMatter["updatedAt"] ?? "") ?? Date(timeIntervalSince1970: 0),
            revision: Int(frontMatter["revision"] ?? "") ?? 0,
            body: body
        )
    }

    /// 组装 front-matter 与正文后协调写入章节文件
    private func writeChapter(_ chapter: Chapter, in book: BookID) throws {
        let frontMatter = FrontMatter([
            "id": chapter.id.rawValue,
            "title": chapter.title,
            "status": chapter.status.rawValue,
            "updatedAt": isoFormatter.string(from: chapter.updatedAt),
            "revision": String(chapter.revision),
            "wordCount": String(WordCount.count(chapter.body))
        ])
        try CoordinatedIO.write(
            frontMatter.render() + chapter.body,
            to: paths.chapterFile(chapter.id, in: book)
        )
    }

    /// 返回章节目录下所有 Markdown 文件，排除冲突副本
    private func chapterFiles(in book: BookID) throws -> [URL] {
        let directory = paths.chaptersDirectory(in: book)
        guard fileManager.fileExists(atPath: directory.path(percentEncoded: false)) else { return [] }
        return try fileManager.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "md" && !ConflictNaming.isConflictFile($0) }
    }

    /// 归档某个文件的 iCloud 冲突版本；归档失败不阻塞正文读取
    private func archiveConflicts(at url: URL) {
        try? conflictResolver.archiveConflicts(of: url)
    }
}
