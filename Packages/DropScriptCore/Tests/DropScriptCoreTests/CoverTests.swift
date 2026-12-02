import XCTest
@testable import DropScriptCore

final class CoverTests: XCTestCase {
    private var baseDirectory: URL!
    private var paths: Paths!

    override func setUp() async throws {
        baseDirectory = FileManager.default.temporaryDirectory
            .appending(path: "DropScriptCoverTests-\(UUID().uuidString)", directoryHint: .isDirectory)
        paths = Paths(
            root: baseDirectory.appending(path: "Documents", directoryHint: .isDirectory),
            derivedRoot: baseDirectory.appending(path: "Support", directoryHint: .isDirectory)
        )
        try FileManager.default.createDirectory(at: paths.root, withIntermediateDirectories: true)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: baseDirectory)
    }

    /// 未设置封面时读取返回 nil，书库摘要里也没有封面路径
    func testCoverIsNilByDefault() async throws {
        let store = FileDocumentStore(paths: paths)
        let book = try await store.createBook(title: "无封面")

        let data = try await store.coverData(for: book.id)
        XCTAssertNil(data)

        let metas = try await store.listBooks()
        XCTAssertNil(metas.first?.coverPath)
    }

    /// 写入 PNG 封面后能读回同样的字节，书库摘要带出相对路径
    func testSetAndLoadCover() async throws {
        let store = FileDocumentStore(paths: paths)
        let book = try await store.createBook(title: "有封面")
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x01])

        try await store.setCover(png, for: book.id)

        let loaded = try await store.coverData(for: book.id)
        XCTAssertEqual(loaded, png)

        let metas = try await store.listBooks()
        XCTAssertEqual(metas.first?.coverPath, "assets/cover.png")

        let fileURL = paths.assetsDirectory(in: book.id).appending(path: "cover.png")
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)))
    }

    /// 换一张不同格式的封面时，旧格式文件会被删除
    func testReplacingCoverRemovesOldFile() async throws {
        let store = FileDocumentStore(paths: paths)
        let book = try await store.createBook(title: "换封面")
        let png = Data([0x89, 0x50, 0x4E, 0x47, 0x00])
        let jpg = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00])

        try await store.setCover(png, for: book.id)
        try await store.setCover(jpg, for: book.id)

        let pngURL = paths.assetsDirectory(in: book.id).appending(path: "cover.png")
        let jpgURL = paths.assetsDirectory(in: book.id).appending(path: "cover.jpg")
        XCTAssertFalse(FileManager.default.fileExists(atPath: pngURL.path(percentEncoded: false)))
        XCTAssertTrue(FileManager.default.fileExists(atPath: jpgURL.path(percentEncoded: false)))

        let metas = try await store.listBooks()
        XCTAssertEqual(metas.first?.coverPath, "assets/cover.jpg")
    }

    /// 文件头识别常见的封面格式
    func testFileExtensionDetection() {
        XCTAssertEqual(CoverImageFormat.fileExtension(for: Data([0xFF, 0xD8, 0xFF, 0xE0])), "jpg")
        XCTAssertEqual(CoverImageFormat.fileExtension(for: Data([0x89, 0x50, 0x4E, 0x47])), "png")
        XCTAssertEqual(CoverImageFormat.fileExtension(for: Data([0x47, 0x49, 0x46, 0x38])), "gif")
        XCTAssertNil(CoverImageFormat.fileExtension(for: Data([0x00, 0x01, 0x02])))
    }
}
