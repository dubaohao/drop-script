import XCTest
@testable import DropScriptCore

final class SnapshotTests: XCTestCase {
    private var baseDirectory: URL!
    private var store: FileDocumentStore!

    override func setUp() async throws {
        let base = FileManager.default.temporaryDirectory
            .appending(path: "DropScriptSnapshotTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        baseDirectory = base

        let paths = Paths(
            root: base.appending(path: "Documents", directoryHint: .isDirectory),
            derivedRoot: base.appending(path: "Support", directoryHint: .isDirectory)
        )
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
        store = FileDocumentStore(paths: paths, snapshotLimit: 3, snapshotInterval: 0)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    /// 首次保存应生成快照，并能读回正文
    func testFirstSaveCreatesSnapshot() async throws {
        let (book, chapter) = try await makeChapter(body: "第一版")

        let snapshots = try await store.snapshots(for: chapter.id, in: book.id)
        XCTAssertEqual(snapshots.count, 1)
        XCTAssertEqual(snapshots[0].wordCount, 3)

        let content = try await store.snapshotContent(snapshots[0].id, for: chapter.id, in: book.id)
        XCTAssertEqual(content, "第一版")
    }

    /// 内容未变化时不应重复生成快照
    func testSameBodyIsDeduplicated() async throws {
        let (book, chapter) = try await makeChapter(body: "第一版")

        var draft = try await store.loadChapter(chapter.id, in: book.id)
        draft.body = "第一版"
        _ = try await store.saveChapter(draft, in: book.id)

        let snapshots = try await store.snapshots(for: chapter.id, in: book.id)
        XCTAssertEqual(snapshots.count, 1)
    }

    /// 超过上限时应只保留最新的几条
    func testPruneKeepsNewestSnapshots() async throws {
        let (book, chapter) = try await makeChapter(body: "第 1 版")

        for index in 2...5 {
            var draft = try await store.loadChapter(chapter.id, in: book.id)
            draft.body = "第 \(index) 版"
            _ = try await store.saveChapter(draft, in: book.id)
        }

        let snapshots = try await store.snapshots(for: chapter.id, in: book.id)
        XCTAssertEqual(snapshots.count, 3)
        XCTAssertEqual(snapshots[0].preview, "第 5 版")
    }

    /// 删除章节后快照也应被清理
    func testDeleteChapterRemovesSnapshots() async throws {
        let (book, chapter) = try await makeChapter(body: "第一版")
        try await store.deleteChapter(chapter.id, in: book.id)

        let snapshots = try await store.snapshots(for: chapter.id, in: book.id)
        XCTAssertTrue(snapshots.isEmpty)
    }

    /// 新建书与章节，并写入指定正文
    private func makeChapter(body: String) async throws -> (Book, Chapter) {
        let book = try await store.createBook(title: "测试书")
        var chapter = try await store.createChapter(in: book.id, title: "第一章")
        chapter.body = body
        chapter = try await store.saveChapter(chapter, in: book.id)
        return (book, chapter)
    }
}
