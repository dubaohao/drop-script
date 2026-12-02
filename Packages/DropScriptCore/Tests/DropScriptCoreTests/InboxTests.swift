import XCTest
@testable import DropScriptCore

final class InboxTests: XCTestCase {
    private var baseDirectory: URL!
    private var paths: Paths!

    override func setUp() async throws {
        baseDirectory = FileManager.default.temporaryDirectory
            .appending(path: "DropScriptInboxTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = Paths(
            root: baseDirectory.appending(path: "Documents", directoryHint: .isDirectory),
            derivedRoot: baseDirectory.appending(path: "Support", directoryHint: .isDirectory)
        )
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    /// 新建灵感后能读回正文、标签与来源，文件名符合时间戳格式
    func testCreateAndListInboxItem() async throws {
        let store = FileDocumentStore(paths: paths)
        let created = try await store.createInboxItem(
            body: "雨夜那场戏，可以让他在屋檐下数雨滴。",
            tags: ["灵感", "雨夜"],
            source: "manual"
        )

        XCTAssertTrue(
            created.id.rawValue.range(of: #"^\d{8}-\d{4}-[0-9a-f]{4}$"#, options: .regularExpression) != nil,
            "文件名应为 yyyyMMdd-HHmm-xxxx 形式，实际是 \(created.id.rawValue)"
        )

        let items = try await store.listInbox()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].id, created.id)
        XCTAssertEqual(items[0].body, "雨夜那场戏，可以让他在屋檐下数雨滴。")
        XCTAssertEqual(items[0].tags, ["灵感", "雨夜"])
        XCTAssertEqual(items[0].source, "manual")

        let fileURL = paths.inboxFile(created.id)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
    }

    /// 手写的 front-matter 能解析中文逗号标签，冲突副本不进入列表
    func testListParsesTagsAndSkipsConflicts() async throws {
        let store = FileDocumentStore(paths: paths)
        try FileManager.default.createDirectory(at: paths.inboxDirectory, withIntermediateDirectories: true)

        let itemURL = paths.inboxFile(InboxItemID("20261202-1930-a1b2"))
        try AtomicWriter.write(
            """
            ---
            id: 20261202-1930-a1b2
            createdAt: 2026-12-02T11:30:00Z
            tags: 灵感，对话
            source: ai
            ---
            屋檐下的雨滴
            """,
            to: itemURL
        )

        let conflictURL = paths.inboxDirectory.appending(path: "20261202-1930-a1b2.conflict-20261202-200000.md")
        try AtomicWriter.write("外来版本", to: conflictURL)

        let items = try await store.listInbox()
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].tags, ["灵感", "对话"])
        XCTAssertEqual(items[0].source, "ai")
        XCTAssertEqual(items[0].body, "屋檐下的雨滴")
    }

    /// 灵感转为章节后追加到书末，正文一致且收件箱文件被删除
    func testPromoteInboxItemCreatesChapterAndRemovesItem() async throws {
        let store = FileDocumentStore(paths: paths)
        let book = try await store.createBook(title: "雨夜")
        let item = try await store.createInboxItem(
            body: "# 屋檐下\n\n他在屋檐下数雨滴。",
            tags: ["灵感"],
            source: "manual"
        )

        let chapter = try await store.promoteInboxItem(item.id, to: book.id, title: "第一章 雨夜")

        XCTAssertEqual(chapter.title, "第一章 雨夜")
        XCTAssertEqual(chapter.body, "# 屋檐下\n\n他在屋檐下数雨滴。")

        let chapters = try await store.chapters(in: book.id)
        XCTAssertEqual(chapters.count, 1)
        XCTAssertEqual(chapters[0].id, chapter.id)

        let remaining = try await store.listInbox()
        XCTAssertTrue(remaining.isEmpty)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.inboxFile(item.id).path(percentEncoded: false)
            )
        )
    }

    /// 标题留空时用正文首行作为章节标题
    func testPromoteUsesDisplayTitleWhenTitleEmpty() async throws {
        let store = FileDocumentStore(paths: paths)
        let book = try await store.createBook(title: "测试书")
        let item = try await store.createInboxItem(
            body: "## 雨夜独白",
            tags: [],
            source: "manual"
        )

        XCTAssertEqual(item.displayTitle, "雨夜独白")

        let chapter = try await store.promoteInboxItem(item.id, to: book.id, title: "   ")
        XCTAssertEqual(chapter.title, "雨夜独白")
    }

    /// 删除灵感后列表变空且文件不存在
    func testDeleteInboxItem() async throws {
        let store = FileDocumentStore(paths: paths)
        let item = try await store.createInboxItem(body: "随手记", tags: [], source: "manual")

        try await store.deleteInboxItem(item.id)

        let remaining = try await store.listInbox()
        XCTAssertTrue(remaining.isEmpty)
        XCTAssertFalse(
            FileManager.default.fileExists(
                atPath: paths.inboxFile(item.id).path(percentEncoded: false)
            )
        )
    }
}
