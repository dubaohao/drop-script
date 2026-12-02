import XCTest
@testable import DropScriptCore

final class WordCountTests: XCTestCase {
    /// 中文按字计数
    func testChineseCharacters() {
        XCTAssertEqual(WordCount.count("雨夜"), 2)
    }

    /// 连续拉丁字母算一个词
    func testLatinWords() {
        XCTAssertEqual(WordCount.count("hello world"), 2)
    }

    /// 中英混排时分别计数
    func testMixedText() {
        XCTAssertEqual(WordCount.count("雨夜 hello 世界"), 5)
    }

    /// 标点与空白不计入字数
    func testPunctuationIsIgnored() {
        XCTAssertEqual(WordCount.count("雨夜，。！"), 2)
    }
}

final class FileDocumentStoreTests: XCTestCase {
    /// 建书、建章、保存、重新读取的完整闭环
    func testCreateAndPersist() async throws {
        let root = FileManager.default.temporaryDirectory
            .appending(path: "DropScriptTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }

        let store = FileDocumentStore(paths: Paths(root: root))
        let book = try await store.createBook(title: "测试书")
        let chapter = try await store.createChapter(in: book.id, title: "第一章")

        var draft = chapter
        draft.body = "雨夜，他在屋檐下数雨滴。"
        let saved = try await store.saveChapter(draft, in: book.id)
        XCTAssertEqual(saved.revision, 1)

        let reloaded = try await store.loadChapter(chapter.id, in: book.id)
        XCTAssertEqual(reloaded.body, draft.body)
        XCTAssertEqual(reloaded.title, "第一章")

        let books = try await store.listBooks()
        XCTAssertEqual(books.count, 1)
        XCTAssertEqual(books.first?.chapterCount, 1)
        XCTAssertEqual(books.first?.wordCount, WordCount.count(draft.body))
    }
}
