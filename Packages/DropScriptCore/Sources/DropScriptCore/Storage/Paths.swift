import Foundation

/// 用户内容在磁盘上的路径布局。
/// 根目录可切换：本地阶段是沙盒 Documents，接 iCloud 时换成 ubiquity 容器的 Documents，相对结构完全一致。
public struct Paths: Sendable, Equatable {
    /// 用户内容根目录
    public let root: URL
    /// 派生数据根目录（索引、缓存、快照），永远留在本地
    public let derivedRoot: URL

    /// 用指定根目录构造路径布局
    public init(root: URL, derivedRoot: URL = Paths.defaultDerivedRoot()) {
        self.root = root
        self.derivedRoot = derivedRoot
    }

    /// 默认派生数据根目录：Application Support 下的应用专属目录
    public static func defaultDerivedRoot() -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        return base.appending(path: "com.dubaohao.dropscript", directoryHint: .isDirectory)
    }

    /// 默认根目录：沙盒内直接用 App 的 Documents；未开沙盒时用户 Documents 是真实「文稿」目录，
    /// 额外套一层 DropScript 目录，避免把书稿散落进用户的文稿根目录。
    /// 定位失败时退回临时目录，保证 App 仍能启动。
    public static func defaultRoot() -> URL {
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory

        let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil
        return isSandboxed ? documents : documents.appending(path: "DropScript", directoryHint: .isDirectory)
    }

    /// 所有书的父目录
    public var booksDirectory: URL {
        root.appending(path: "Books", directoryHint: .isDirectory)
    }

    /// 收件箱目录，存放未归属任何书的灵感碎片
    public var inboxDirectory: URL {
        root.appending(path: "Inbox", directoryHint: .isDirectory)
    }

    /// 某个收件箱条目的 Markdown 文件
    public func inboxFile(_ id: InboxItemID) -> URL {
        inboxDirectory.appending(path: "\(id.rawValue).md")
    }

    /// 某本书的根目录
    public func bookDirectory(_ id: BookID) -> URL {
        booksDirectory.appending(path: id.rawValue, directoryHint: .isDirectory)
    }

    /// 某本书的 book.json
    public func bookFile(in book: BookID) -> URL {
        bookDirectory(book).appending(path: "book.json")
    }

    /// 某本书的章节目录
    public func chaptersDirectory(in book: BookID) -> URL {
        bookDirectory(book).appending(path: "chapters", directoryHint: .isDirectory)
    }

    /// 某本书的插图目录
    public func assetsDirectory(in book: BookID) -> URL {
        bookDirectory(book).appending(path: "assets", directoryHint: .isDirectory)
    }

    /// 某个章节的 Markdown 文件
    public func chapterFile(_ chapter: ChapterID, in book: BookID) -> URL {
        chaptersDirectory(in: book).appending(path: "\(chapter.rawValue).md")
    }

    /// 快照根目录，位于派生数据根下，不随书稿同步
    public var snapshotsDirectory: URL {
        derivedRoot.appending(path: "Snapshots", directoryHint: .isDirectory)
    }
}
