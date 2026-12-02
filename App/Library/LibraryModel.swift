import Foundation
import DropScriptCore

/// 书库界面的状态与动作
@Observable
final class LibraryModel {
    private(set) var books: [BookMeta] = []
    private(set) var isLoading = false
    var errorMessage: String?

    @ObservationIgnored let store: DocumentStore

    /// 用存储实现构造书库模型
    init(store: DocumentStore) {
        self.store = store
    }

    /// 重新读取书库列表
    @MainActor
    func reload() async {
        isLoading = true
        defer { isLoading = false }

        do {
            books = try await store.listBooks()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 新建一本书，成功后刷新列表
    @MainActor
    func createBook(title: String) async {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        do {
            _ = try await store.createBook(title: name)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 删除一本书，成功后刷新列表
    @MainActor
    func deleteBook(_ id: BookID) async {
        do {
            try await store.deleteBook(id)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 读取一本书的全部章节并生成 EPUB 数据，失败时记录错误并返回 nil
    @MainActor
    func makeEPUB(for bookID: BookID) async -> Data? {
        do {
            let book = try await store.loadBook(bookID)
            let metas = try await store.chapters(in: bookID)

            var chapters: [Chapter] = []
            for meta in metas {
                chapters.append(try await store.loadChapter(meta.id, in: bookID))
            }
            return EPUBExporter.build(book: book, chapters: chapters)
        } catch {
            errorMessage = error.localizedDescription
            return nil
        }
    }
}
