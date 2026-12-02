import Foundation
import DropScriptCore

/// 书库界面的状态与动作
@Observable
final class LibraryModel {
    private(set) var books: [BookMeta] = []
    /// 已加载的封面图片，按书的 ID 缓存；缺失的由界面用自动生成封面兜底
    private(set) var covers: [BookID: Data] = [:]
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
            await loadCovers()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 为列表中的每本书加载封面；单本失败不影响其他书
    @MainActor
    private func loadCovers() async {
        var loaded: [BookID: Data] = [:]
        for book in books {
            if let data = try? await store.coverData(for: book.id) {
                loaded[book.id] = data
            }
        }
        covers = loaded
    }

    /// 写入一本书的封面图片，成功后刷新书库
    @MainActor
    func setCover(_ data: Data, for bookID: BookID) async {
        do {
            try await store.setCover(data, for: bookID)
            await reload()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// 从用户选中的图片文件读取并写入封面
    @MainActor
    func setCover(from url: URL, for bookID: BookID) async {
        do {
            let data = try Data(contentsOf: url)
            await setCover(data, for: bookID)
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
