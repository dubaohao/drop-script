import XCTest
@testable import DropScriptCore

final class ConflictTests: XCTestCase {
    private var baseDirectory: URL!
    private var paths: Paths!

    override func setUp() async throws {
        baseDirectory = FileManager.default.temporaryDirectory
            .appending(path: "DropScriptConflictTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = Paths(
            root: baseDirectory.appending(path: "Documents", directoryHint: .isDirectory),
            derivedRoot: baseDirectory.appending(path: "Support", directoryHint: .isDirectory)
        )
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    /// 冲突版本另存为 .conflict 文件，当前正文保持原样
    func testConflictVersionIsArchivedBesideCurrentFile() async throws {
        let store = FileDocumentStore(paths: paths)
        let (book, chapter) = try await makeChapter(store: store, body: "当前版本")
        let chapterURL = paths.chapterFile(chapter.id, in: book.id)

        let resolver = ConflictResolver(
            source: StubSource(versions: [
                ConflictVersion(modifiedAt: Date(), data: Data("另一台设备".utf8))
            ])
        )
        let archived = try resolver.archiveConflicts(of: chapterURL, now: Date(timeIntervalSince1970: 0))

        XCTAssertEqual(archived.count, 1)
        let name = archived[0].lastPathComponent
        XCTAssertTrue(name.contains(".conflict-"))
        XCTAssertEqual(try String(contentsOf: archived[0], encoding: .utf8), "另一台设备")

        // 当前文件不能被冲突版本覆盖
        let current = try String(contentsOf: chapterURL, encoding: .utf8)
        XCTAssertTrue(current.contains("当前版本"))
    }

    /// 同一时刻的多个冲突版本生成不同文件名，内容都保留
    func testMultipleConflictsGetUniqueNames() throws {
        let directory = baseDirectory.appending(path: "docs", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appending(path: "chapter.md")
        try Data("当前".utf8).write(to: url)

        let resolver = ConflictResolver(
            source: StubSource(versions: [
                ConflictVersion(modifiedAt: Date(), data: Data("版本一".utf8)),
                ConflictVersion(modifiedAt: Date(), data: Data("版本二".utf8))
            ])
        )
        let archived = try resolver.archiveConflicts(of: url, now: Date(timeIntervalSince1970: 0))

        XCTAssertEqual(archived.count, 2)
        XCTAssertEqual(Set(archived.map(\.lastPathComponent)).count, 2)
        XCTAssertEqual(try String(contentsOf: archived[0], encoding: .utf8), "版本一")
        XCTAssertEqual(try String(contentsOf: archived[1], encoding: .utf8), "版本二")
    }

    /// 冲突副本不能出现在章节列表里
    func testConflictFilesAreExcludedFromChapterList() async throws {
        let store = FileDocumentStore(paths: paths)
        let (book, chapter) = try await makeChapter(store: store, body: "正文")

        let conflictURL = paths.chaptersDirectory(in: book.id)
            .appending(path: "\(chapter.id.rawValue).conflict-20261202-120000.md")
        try AtomicWriter.write("外来版本", to: conflictURL)

        let chapters = try await store.chapters(in: book.id)
        XCTAssertEqual(chapters.count, 1)
        XCTAssertEqual(chapters.first?.id, chapter.id)
    }

    /// 读取章节时自动归档冲突版本，且读到的仍是当前文件
    func testReadingChapterArchivesConflicts() async throws {
        let source = StubSource(versions: [
            ConflictVersion(modifiedAt: Date(), data: Data("外来版本".utf8))
        ])
        let store = FileDocumentStore(
            paths: paths,
            conflictResolver: ConflictResolver(source: source)
        )

        let book = try await store.createBook(title: "测试书")
        let chapter = try await store.createChapter(in: book.id, title: "第一章")

        let loaded = try await store.loadChapter(chapter.id, in: book.id)
        XCTAssertEqual(loaded.body, "")

        let chapterDirectory = paths.chaptersDirectory(in: book.id)
        let files = try FileManager.default.contentsOfDirectory(atPath: chapterDirectory.path(percentEncoded: false))
        let conflictFiles = files.filter { $0.contains(".conflict-") }
        XCTAssertEqual(conflictFiles.count, 1)

        let conflictURL = chapterDirectory.appending(path: conflictFiles[0])
        XCTAssertEqual(try String(contentsOf: conflictURL, encoding: .utf8), "外来版本")

        // 冲突副本不影响章节数量
        let chapters = try await store.chapters(in: book.id)
        XCTAssertEqual(chapters.count, 1)
    }

    /// 新建书与章节（不触发冲突读取），返回书与章节
    private func makeChapter(
        store: FileDocumentStore,
        body: String
    ) async throws -> (Book, Chapter) {
        let book = try await store.createBook(title: "测试书")
        var chapter = try await store.createChapter(in: book.id, title: "第一章")
        chapter.body = body
        chapter = try await store.saveChapter(chapter, in: book.id)
        return (book, chapter)
    }
}

/// 一次性返回预设冲突版本、之后返回空的假来源
private final class StubSource: ConflictVersionSource, @unchecked Sendable {
    private let lock = NSLock()
    private var versions: [ConflictVersion]

    /// 用预设版本构造假来源
    init(versions: [ConflictVersion]) {
        self.versions = versions
    }

    /// 第一次返回全部预设版本，之后返回空，模拟「已解决」。
    /// 只对 Markdown 章节文件生效，避免创建章节时读取 book.json 把预设版本提前消耗掉。
    func consumeOtherVersions(of url: URL) throws -> [ConflictVersion] {
        guard url.pathExtension == "md" else { return [] }
        lock.lock()
        defer { lock.unlock() }
        let result = versions
        versions = []
        return result
    }
}
