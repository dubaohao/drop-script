import Foundation

/// 章节快照存储。
/// 快照是本地可重建数据，放在 Application Support 下，不进入用户文稿目录。
public actor SnapshotStore {
    private let root: URL
    private let limit: Int
    private let minimumInterval: TimeInterval
    private let fileManager = FileManager.default
    private let dateFormatter: DateFormatter

    /// 用快照根目录构造存储
    /// - Parameters:
    ///   - root: 所有快照的根目录
    ///   - limit: 每章保留的最大快照数
    ///   - minimumInterval: 两次自动快照之间的最小间隔（秒）
    public init(root: URL, limit: Int = 20, minimumInterval: TimeInterval = 300) {
        self.root = root
        self.limit = limit
        self.minimumInterval = minimumInterval

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyyMMdd-HHmmss-SSS"
        self.dateFormatter = formatter
    }

    /// 视情况为章节生成快照。
    /// 内容与最新快照相同、或未到最小间隔时返回 nil；首次保存总会生成。
    @discardableResult
    public func snapshotIfNeeded(
        chapter: Chapter,
        bookID: BookID,
        force: Bool = false
    ) throws -> SnapshotMeta? {
        if let newest = try newestSnapshot(chapter: chapter.id, bookID: bookID) {
            if !force, Date().timeIntervalSince(newest.createdAt) < minimumInterval {
                return nil
            }
            if let newestBody = try? String(contentsOf: newest.url, encoding: .utf8),
               newestBody == chapter.body {
                return nil
            }
        }

        let createdAt = Date()
        let id = SnapshotID(fileName(for: createdAt, revision: chapter.revision))
        let body = chapter.body
        try AtomicWriter.write(body, to: fileURL(for: id, chapter: chapter.id, bookID: bookID))

        try prune(chapter: chapter.id, bookID: bookID)

        return SnapshotMeta(
            id: id,
            createdAt: createdAt,
            revision: chapter.revision,
            wordCount: WordCount.count(body),
            preview: Self.preview(of: body)
        )
    }

    /// 列出某章节的快照，按时间从新到旧
    public func list(chapter: ChapterID, bookID: BookID) throws -> [SnapshotMeta] {
        let directory = chapterDirectory(chapter, bookID: bookID)
        guard fileManager.fileExists(atPath: directory.path(percentEncoded: false)) else {
            return []
        }

        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )

        var metas: [SnapshotMeta] = []
        for url in urls where url.pathExtension == "md" {
            guard let meta = makeMeta(at: url) else { continue }
            metas.append(meta)
        }
        return metas.sorted {
            if $0.createdAt == $1.createdAt { return $0.revision > $1.revision }
            return $0.createdAt > $1.createdAt
        }
    }

    /// 读取指定快照的正文
    public func content(of id: SnapshotID, chapter: ChapterID, bookID: BookID) throws -> String {
        try String(contentsOf: fileURL(for: id, chapter: chapter, bookID: bookID), encoding: .utf8)
    }

    /// 删除一本书的全部快照
    public func removeAll(bookID: BookID) throws {
        let directory = root.appending(path: bookID.rawValue, directoryHint: .isDirectory)
        guard fileManager.fileExists(atPath: directory.path(percentEncoded: false)) else { return }
        try fileManager.removeItem(at: directory)
    }

    /// 删除某章节的全部快照
    public func removeAll(chapter: ChapterID, bookID: BookID) throws {
        let directory = chapterDirectory(chapter, bookID: bookID)
        guard fileManager.fileExists(atPath: directory.path(percentEncoded: false)) else { return }
        try fileManager.removeItem(at: directory)
    }

    /// 某章节的快照目录
    private func chapterDirectory(_ chapter: ChapterID, bookID: BookID) -> URL {
        root
            .appending(path: bookID.rawValue, directoryHint: .isDirectory)
            .appending(path: chapter.rawValue, directoryHint: .isDirectory)
    }

    /// 某个快照文件的位置
    private func fileURL(for id: SnapshotID, chapter: ChapterID, bookID: BookID) -> URL {
        chapterDirectory(chapter, bookID: bookID).appending(path: id.rawValue)
    }

    /// 生成带时间戳与 revision 的文件名
    private func fileName(for date: Date, revision: Int) -> String {
        "\(dateFormatter.string(from: date))-r\(revision).md"
    }

    /// 从文件名与正文解析快照摘要；文件名不合规时返回 nil
    private func makeMeta(at url: URL) -> SnapshotMeta? {
        guard let (createdAt, revision) = parseFileName(url.lastPathComponent),
              let body = try? String(contentsOf: url, encoding: .utf8)
        else {
            return nil
        }

        return SnapshotMeta(
            id: SnapshotID(url.lastPathComponent),
            createdAt: createdAt,
            revision: revision,
            wordCount: WordCount.count(body),
            preview: Self.preview(of: body)
        )
    }

    /// 只按文件名找到最新快照，不读取正文
    private func newestSnapshot(
        chapter: ChapterID,
        bookID: BookID
    ) throws -> (url: URL, createdAt: Date, revision: Int)? {
        let directory = chapterDirectory(chapter, bookID: bookID)
        guard fileManager.fileExists(atPath: directory.path(percentEncoded: false)) else {
            return nil
        }

        let urls = try fileManager.contentsOfDirectory(
            at: directory,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        )

        var newest: (url: URL, createdAt: Date, revision: Int)?
        for url in urls where url.pathExtension == "md" {
            guard let (createdAt, revision) = parseFileName(url.lastPathComponent) else { continue }

            if let current = newest {
                let isNewer = createdAt > current.createdAt
                    || (createdAt == current.createdAt && revision > current.revision)
                guard isNewer else { continue }
            }
            newest = (url, createdAt, revision)
        }
        return newest
    }

    /// 从快照文件名解析时间与 revision
    private func parseFileName(_ name: String) -> (Date, Int)? {
        let base = (name as NSString).deletingPathExtension
        guard base.count >= 19 else { return nil }

        let stamp = String(base.prefix(19))
        guard let createdAt = dateFormatter.date(from: stamp) else { return nil }

        let revision: Int
        if let range = base.range(of: #"-r(\d+)$"#, options: .regularExpression) {
            revision = Int(base[range].dropFirst(2)) ?? 0
        } else {
            revision = 0
        }
        return (createdAt, revision)
    }

    /// 只保留最新的若干条快照
    private func prune(chapter: ChapterID, bookID: BookID) throws {
        let metas = try list(chapter: chapter, bookID: bookID)
        guard metas.count > limit else { return }

        for meta in metas.dropFirst(limit) {
            let url = fileURL(for: meta.id, chapter: chapter, bookID: bookID)
            try? fileManager.removeItem(at: url)
        }
    }

    /// 取正文首个非空行作为预览，去掉 Markdown 标记并截断
    private static func preview(of body: String) -> String {
        let firstLine = body
            .components(separatedBy: .newlines)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? ""

        let cleaned = firstLine
            .trimmingCharacters(in: .whitespaces)
            .trimmingCharacters(in: CharacterSet(charactersIn: "#>-*_` "))
        return String(cleaned.prefix(40))
    }
}
