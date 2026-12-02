import Foundation
import DropScriptCore

/// 书库界面的状态与动作
@Observable
final class LibraryModel {
    private(set) var books: [BookMeta] = []
    private(set) var isLoading = false
    var errorMessage: String?

    @ObservationIgnored private let store: DocumentStore

    /// 用存储实现构造书库模型
    init(store: DocumentStore = AppDependencies.store) {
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
}
