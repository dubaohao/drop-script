import XCTest
@testable import DropScriptCore

final class StorageBootstrapTests: XCTestCase {
    private var baseDirectory: URL!
    private var localPaths: Paths!
    private var cloudRoot: URL!

    override func setUp() async throws {
        baseDirectory = FileManager.default.temporaryDirectory
            .appending(path: "DropScriptBootstrapTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        localPaths = Paths(
            root: baseDirectory.appending(path: "Local/Documents", directoryHint: .isDirectory),
            derivedRoot: baseDirectory.appending(path: "Local/Support", directoryHint: .isDirectory)
        )
        cloudRoot = baseDirectory.appending(path: "Cloud/Documents", directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: localPaths.root, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: cloudRoot, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    /// iCloud 不可用时降级到本地根，并给出用户可读原因
    func testFallsBackToLocalWhenCloudUnavailable() async {
        let bootstrapper = StorageBootstrapper(
            localPaths: localPaths,
            cloud: StubContainer(result: .failure(.notSignedIn))
        )

        let setup = await bootstrapper.bootstrap()

        XCTAssertEqual(setup.location.kind, .local)
        XCTAssertEqual(setup.location.paths, localPaths)
        XCTAssertNotNil(setup.location.fallbackReason)
        XCTAssertNil(setup.migration)
    }

    /// iCloud 可用时把本地书稿与收件箱迁过去，并先生成备份
    func testMigratesLocalDataToCloudWithBackup() async throws {
        let localStore = FileDocumentStore(paths: localPaths)
        let book = try await localStore.createBook(title: "雨夜")
        var chapter = try await localStore.createChapter(in: book.id, title: "第一章")
        chapter.body = "第一段"
        _ = try await localStore.saveChapter(chapter, in: book.id)

        try FileManager.default.createDirectory(at: localPaths.inboxDirectory, withIntermediateDirectories: true)
        try "一个灵感".write(
            to: localPaths.inboxDirectory.appending(path: "20261202-1930-a1b2.md"),
            atomically: true,
            encoding: .utf8
        )

        let setup = await StorageBootstrapper(
            localPaths: localPaths,
            cloud: StubContainer(result: .success(cloudRoot))
        ).bootstrap()

        XCTAssertEqual(setup.location.kind, .iCloud)
        XCTAssertEqual(setup.location.paths.root, cloudRoot)
        XCTAssertEqual(setup.location.paths.derivedRoot, localPaths.derivedRoot)
        XCTAssertEqual(setup.migration?.copiedBooks, [book.id])
        XCTAssertEqual(setup.migration?.copiedInboxFiles, 1)
        XCTAssertTrue(setup.migration?.failures.isEmpty ?? false)

        // 备份必须存在，且包含迁移前的书稿
        let backup = try XCTUnwrap(setup.migration?.backupURL)
        let backedUpBook = backup
            .appending(path: "Books", directoryHint: .isDirectory)
            .appending(path: book.id.rawValue, directoryHint: .isDirectory)
        XCTAssertTrue(FileManager.default.fileExists(atPath: backedUpBook.path(percentEncoded: false)))

        // 云端能读回同一份内容
        let cloudStore = FileDocumentStore(paths: setup.location.paths)
        let books = try await cloudStore.listBooks()
        XCTAssertEqual(books.map(\.title), ["雨夜"])
        let loaded = try await cloudStore.loadChapter(chapter.id, in: book.id)
        XCTAssertEqual(loaded.body, "第一段")
    }

    /// 重复启动时迁移是幂等的：不重复复制，也不生成新备份
    func testMigrationIsIdempotent() async throws {
        let localStore = FileDocumentStore(paths: localPaths)
        let book = try await localStore.createBook(title: "雨夜")

        let bootstrapper = StorageBootstrapper(
            localPaths: localPaths,
            cloud: StubContainer(result: .success(cloudRoot))
        )
        let first = await bootstrapper.bootstrap()
        XCTAssertTrue(first.migration?.didMigrate ?? false)

        let second = await bootstrapper.bootstrap()
        XCTAssertFalse(second.migration?.didMigrate ?? true)
        XCTAssertNil(second.migration?.backupURL)
        XCTAssertEqual(second.location.kind, .iCloud)

        // 云端仍然只有一本，说明没有重复复制
        let cloudStore = FileDocumentStore(paths: second.location.paths)
        let books = try await cloudStore.listBooks()
        XCTAssertEqual(books.map(\.id), [book.id])
    }

    /// 迁移失败时降级本地，避免切到空的云端书库
    func testFallsBackToLocalWhenMigrationFails() async throws {
        let localStore = FileDocumentStore(paths: localPaths)
        _ = try await localStore.createBook(title: "雨夜")

        // 把派生数据根变成普通文件，制造「备份失败」
        try? FileManager.default.removeItem(at: localPaths.derivedRoot)
        try Data("block".utf8).write(to: localPaths.derivedRoot)

        let setup = await StorageBootstrapper(
            localPaths: localPaths,
            cloud: StubContainer(result: .success(cloudRoot))
        ).bootstrap()

        XCTAssertEqual(setup.location.kind, .local)
        XCTAssertNotNil(setup.location.fallbackReason)
        XCTAssertFalse(setup.migration?.failures.isEmpty ?? true)
        XCTAssertEqual(setup.location.paths, localPaths)
    }

    /// 云端已存在的书不被本地旧版本覆盖
    func testExistingCloudBookIsNotOverwritten() async throws {
        let localStore = FileDocumentStore(paths: localPaths)
        let book = try await localStore.createBook(title: "雨夜")
        let chapter = try await localStore.createChapter(in: book.id, title: "第一章")

        let cloudPaths = Paths(root: cloudRoot, derivedRoot: localPaths.derivedRoot)
        try FileManager.default.createDirectory(at: cloudPaths.booksDirectory, withIntermediateDirectories: true)
        try FileManager.default.copyItem(
            at: localPaths.bookDirectory(book.id),
            to: cloudPaths.bookDirectory(book.id)
        )

        // 两侧写入不同正文，模拟两台设备各自改过同一章
        let cloudStore = FileDocumentStore(paths: cloudPaths)
        var cloudChapter = try await cloudStore.loadChapter(chapter.id, in: book.id)
        cloudChapter.body = "云端版本"
        _ = try await cloudStore.saveChapter(cloudChapter, in: book.id)

        var localChapter = try await localStore.loadChapter(chapter.id, in: book.id)
        localChapter.body = "本地版本"
        _ = try await localStore.saveChapter(localChapter, in: book.id)

        let setup = await StorageBootstrapper(
            localPaths: localPaths,
            cloud: StubContainer(result: .success(cloudRoot))
        ).bootstrap()

        XCTAssertFalse(setup.migration?.didMigrate ?? true)
        XCTAssertNil(setup.migration?.backupURL)

        let reloaded = try await cloudStore.loadChapter(chapter.id, in: book.id)
        XCTAssertEqual(reloaded.body, "云端版本")
    }
}

/// 按固定结果返回的 iCloud 容器假实现
private struct StubContainer: UbiquityContainerProviding {
    let result: Result<URL, CloudUnavailableReason>

    /// 直接返回预设结果
    func cloudDocumentsDirectory() async -> Result<URL, CloudUnavailableReason> {
        result
    }
}
